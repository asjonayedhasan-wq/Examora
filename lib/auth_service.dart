// Examelia account system — Supabase Auth + database sync.
// Project URL আর publishable key প্রকাশ্য মান, অ্যাপে থাকা নিরাপদ;
// চাইলে build-time dart-define (GitHub secrets) দিয়ে বদলানো যায়:
//   EXAMELIA_SUPABASE_URL, EXAMELIA_SUPABASE_ANON_KEY
// secret/service_role key কখনো অ্যাপে থাকে না। Author কিনা সেটা সার্ভার
// (RLS/RPC) ঠিক করে, অ্যাপে email মিলিয়ে নয়।

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data.dart';
import 'store.dart';

// HSC (11) ও Admission (13) একই syllabus — দুই জায়গাতেই প্রশ্ন দেখাবে।
// এই helper data.dart-তেও আছে; এখানে আবার রাখা হলো যাতে কোনো একটা
// ফাইল GitHub-এ না পৌঁছালেও build না ভাঙে (local definition-ই আগে
// ব্যবহৃত হয়, imported-টা ঢাকা পড়ে — Dart-এ এটা বৈধ)।
bool classVisibleIn(int storedClassNo, int wantClassNo) {
  final int stored = normalizeClassNo(storedClassNo);
  final int want = normalizeClassNo(wantClassNo);
  if (stored == want) return true;
  return (stored == 11 && want == 13) || (stored == 13 && want == 11);
}

List<int> visibleClassNos(int wantClassNo) {
  final int want = normalizeClassNo(wantClassNo);
  if (want == 9) return const <int>[9, 10];
  if (want == 11) return const <int>[11, 12, 13];
  if (want == 13) return const <int>[13, 11, 12];
  return <int>[want];
}


const String _envSupabaseUrl = String.fromEnvironment('EXAMELIA_SUPABASE_URL');
const String _envSupabaseAnonKey =
    String.fromEnvironment('EXAMELIA_SUPABASE_ANON_KEY');

// GitHub secret না থাকলে workflow খালি dart-define পাঠায়, তখন এই
// প্রকাশ্য default মানগুলো ব্যবহার হবে।
const String _defaultSupabaseUrl = 'https://dahivqabuhqnbxzjxzmp.supabase.co';
const String _defaultSupabasePublishableKey =
    'sb_publishable_SMV_49C0pLQzrtgy_mjObw_rbotuyxm';

String get kSupabaseUrl =>
    _envSupabaseUrl.isEmpty ? _defaultSupabaseUrl : _envSupabaseUrl;
String get kSupabaseAnonKey => _envSupabaseAnonKey.isEmpty
    ? _defaultSupabasePublishableKey
    : _envSupabaseAnonKey;

bool get supabaseConfigured =>
    kSupabaseUrl.startsWith('https://') && kSupabaseAnonKey.length > 20;

String get _redirectTo =>
    kIsWeb ? Uri.base.origin : 'examelia://login-callback';

enum AuthPhase { loading, setupNeeded, signedOut, needsProfileSetup, signedIn }

class UserProfile {
  UserProfile({
    required this.id,
    required this.email,
    this.name = '',
    this.username = '',
  });
  final String id;
  final String email;
  String name;
  String username;
}

class AuthController extends ChangeNotifier {
  AuthController._();
  static final AuthController instance = AuthController._();

  AuthPhase phase = AuthPhase.loading;
  UserProfile? profile;
  bool isAuthor = false;
  bool syncing = false;
  String? lastSyncMessage;
  String? lastSyncError;
  DateTime? lastQuestionSyncAt;
  int? serverQuestionCount;
  bool _refreshingQuestions = false;
  StreamSubscription<AuthState>? _sub;
  Timer? _pushTimer;
  String _lastPushedHash = '';
  bool _handlingSession = false;

  SupabaseClient get _db => Supabase.instance.client;
  User? get user => supabaseConfigured ? _db.auth.currentUser : null;
  bool get signedIn => phase == AuthPhase.signedIn;

  Future<void> init() async {
    if (!supabaseConfigured) {
      phase = AuthPhase.setupNeeded;
      notifyListeners();
      return;
    }
    await Supabase.initialize(
        url: kSupabaseUrl, publishableKey: kSupabaseAnonKey);
    _sub = _db.auth.onAuthStateChange.listen((AuthState state) {
      unawaited(_onSession(state.session));
    });
    Store.instance.addListener(_schedulePush);
    await _onSession(_db.auth.currentSession);
  }

  Future<void> _onSession(Session? session) async {
    if (_handlingSession) return;
    _handlingSession = true;
    try {
      if (session == null) {
        profile = null;
        isAuthor = false;
        phase = AuthPhase.signedOut;
        notifyListeners();
        return;
      }
      final User u = session.user;
      final Map<String, dynamic> meta = u.userMetadata ?? <String, dynamic>{};
      profile = UserProfile(
        id: u.id,
        email: u.email ?? '',
        name: (meta['name'] ?? meta['full_name'] ?? '').toString(),
        username: (meta['username'] ?? '').toString(),
      );
      // Google দিয়ে প্রথমবার এলে name/username+password setup শেষ না করে
      // Home-এ যাওয়া যাবে না (MyChat-এর মতো নিয়ম, metadata flag দিয়ে)।
      if (meta['account_setup'] != true) {
        phase = AuthPhase.needsProfileSetup;
        notifyListeners();
        return;
      }
      phase = AuthPhase.signedIn;
      notifyListeners();
      unawaited(_afterLogin());
    } finally {
      _handlingSession = false;
    }
  }

  Future<void> _afterLogin() async {
    await refreshProfileAndRole();
    await syncAll();
  }

  Future<void> refreshProfileAndRole() async {
    final User? u = user;
    if (u == null) return;
    try {
      final Map<String, dynamic>? row = await _db
          .from('profiles')
          .select('id,email,name,username')
          .eq('id', u.id)
          .maybeSingle();
      if (row != null) {
        profile = UserProfile(
          id: u.id,
          email: (row['email'] ?? u.email ?? '').toString(),
          name: (row['name'] ?? '').toString(),
          username: (row['username'] ?? '').toString(),
        );
      } else {
        // Trigger কোনো কারণে profile না বানালে অ্যাপ থেকেই বানিয়ে নেয়।
        await _db.from('profiles').upsert(<String, dynamic>{
          'id': u.id,
          'email': u.email ?? '',
          'name': profile?.name ?? '',
          'username': profile?.username ?? '',
        });
      }
      final dynamic author = await _db.rpc<dynamic>('is_author');
      isAuthor = author == true;
    } catch (_) {
      // Offline হলে আগের session/cache দিয়েই অ্যাপ চলবে।
    }
    notifyListeners();
  }

  // ---------- Sign up / Login ----------

  /// Sign up শেষে session না পেলে (email verification বাকি) true ফেরত দেয়,
  /// তখন OTP code-এর screen দেখাতে হবে।
  Future<bool> signUp({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    final AuthResponse res = await _db.auth.signUp(
      email: email.trim(),
      password: password,
      data: <String, dynamic>{
        'name': name.trim(),
        'username': username.trim(),
        'account_setup': true,
      },
      emailRedirectTo: _redirectTo,
    );
    return res.session == null;
  }

  Future<void> verifySignupCode(String email, String code) async {
    await _db.auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: OtpType.signup,
    );
  }

  Future<void> resendSignupCode(String email) async {
    await _db.auth.resend(type: OtpType.signup, email: email.trim());
  }

  Future<void> signIn(String email, String password) async {
    await _db.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signInWithGoogle() async {
    await _db.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: _redirectTo,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  Future<void> sendPasswordResetCode(String email) async {
    await _db.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: _redirectTo,
    );
  }

  Future<void> resetPasswordWithCode(
    String email,
    String code,
    String newPassword,
  ) async {
    await _db.auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: OtpType.recovery,
    );
    await _db.auth.updateUser(UserAttributes(password: newPassword));
  }

  /// Google প্রথমবার: name/username + password set করে setup শেষ করে।
  Future<void> completeProfileSetup({
    required String name,
    required String username,
    required String password,
  }) async {
    await _db.auth.updateUser(
      UserAttributes(
        password: password,
        data: <String, dynamic>{
          'name': name.trim(),
          'username': username.trim(),
          'account_setup': true,
        },
      ),
    );
    final User? u = user;
    if (u != null) {
      await _db.from('profiles').upsert(<String, dynamic>{
        'id': u.id,
        'email': u.email ?? '',
        'name': name.trim(),
        'username': username.trim(),
      });
    }
    await _onSession(_db.auth.currentSession);
  }

  /// বর্তমান password ঠিক কিনা যাচাই (email+password দিয়ে আবার
  /// sign in করে)। Google দিয়ে ঢোকা account-এও password set করা
  /// থাকলে এটা চলবে।
  Future<bool> verifyCurrentPassword(String password) async {
    final String email = user?.email ?? '';
    if (email.isEmpty || password.isEmpty) return false;
    try {
      await _db.auth.signInWithPassword(email: email, password: password);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Privacy: বর্তমান password যাচাই করে নতুন password set করে।
  /// বর্তমানটা ভুল হলে StateError('wrong-current-password') throw করে।
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!await verifyCurrentPassword(currentPassword)) {
      throw StateError('wrong-current-password');
    }
    await _db.auth.updateUser(UserAttributes(password: newPassword));
  }

  /// Google দিয়ে sign in করা অ্যাকাউন্ট কিনা (identity দেখে)।
  bool get isGoogleUser {
    final User? u = user;
    if (u == null) return false;
    final List<UserIdentity> ids = u.identities ?? <UserIdentity>[];
    if (ids.any((UserIdentity i) => i.provider == 'google')) return true;
    final dynamic providers = u.appMetadata['providers'];
    return providers is List<dynamic> && providers.contains('google');
  }

  /// অ্যাকাউন্টে Examelia password set আছে কিনা (email identity)।
  /// Google দিয়ে প্রথমবার এলেও setup-এ username+password set হয়,
  /// তাই বেশিরভাগ Google অ্যাকাউন্টেও এটা true।
  bool get hasPasswordIdentity {
    final User? u = user;
    if (u == null) return false;
    final List<UserIdentity> ids = u.identities ?? <UserIdentity>[];
    if (ids.any((UserIdentity i) => i.provider == 'email')) return true;
    final dynamic providers = u.appMetadata['providers'];
    return providers is List<dynamic> && providers.contains('email');
  }

  /// অ্যাকাউন্ট স্থায়ীভাবে মোছা (Play Store-এর নিয়ম অনুযায়ী
  /// অ্যাপের ভিতর থেকেই):
  /// 1. সবার জন্যই Examelia app password যাচাই লাগবে (Google
  ///    অ্যাকাউন্টেও setup-এ set করা password; Google-এর password
  ///    নয়)। ভুল password হলে কিছুই মোছে না। যেই অ্যাকাউন্টে
  ///    সত্যিই কোনো password set নেই, সেখানে DELETE লিখে
  ///    নিশ্চিত করতে হবে।
  /// 2. RPC delete_my_account_data দিয়ে profiles/user_sets/
  ///    user_marks মোছা (supabase/delete_account.sql),
  /// 3. Edge Function delete-account দিয়ে login (auth) অ্যাকাউন্ট
  ///    মোছা — service role key শুধু সার্ভারে থাকে, অ্যাপে নয়।
  /// RPC ব্যর্থ হলে কিছুই মোছে না। Edge Function ব্যর্থ হলে তথ্য
  /// মুছে গেলেও login থেকে যায়, তখন
  /// StateError('delete-account-incomplete') throw করে যাতে UI
  /// আবার চেষ্টা করতে বলতে পারে (RPC আবার চালালেও সমস্যা নেই)।
  Future<void> deleteAccount(
      {String password = '', String deleteConfirm = ''}) async {
    final User? u = user;
    if (u == null) throw StateError('not-signed-in');
    if (hasPasswordIdentity) {
      if (!await verifyCurrentPassword(password)) {
        throw StateError('wrong-current-password');
      }
    } else if (deleteConfirm.trim() != 'DELETE') {
      throw StateError('delete-confirm-required');
    }
    _pushTimer?.cancel();
    await _db.rpc<dynamic>('delete_my_account_data');
    try {
      final FunctionResponse res =
          await _db.functions.invoke('delete-account', method: HttpMethod.post);
      if (res.status < 200 || res.status >= 300) {
        throw StateError('delete-account-incomplete');
      }
    } on StateError {
      rethrow;
    } catch (_) {
      throw StateError('delete-account-incomplete');
    }
    // ফোনে cache থাকা নিজের সেট/marks-ও সরিয়ে দেওয়া হয়
    // (প্রশ্নের cache থাকে, সেটা ব্যক্তিগত তথ্য নয়)।
    _lastPushedHash = '';
    await Store.instance.applySyncedSets(<QuestionSet>[]);
    await Store.instance.applySyncedMarks(
        <String, String>{}, <String, String>{}, <String, int>{});
    try {
      await _db.auth.signOut();
    } catch (_) {
      // সার্ভারে অ্যাকাউন্ট আর নেই, local session সরলেই হলো।
    }
    profile = null;
    isAuthor = false;
    phase = AuthPhase.signedOut;
    notifyListeners();
  }

  /// Profile update। Username বদলালে বর্তমান password লাগবেই —
  /// ভুল/না দিলে StateError('wrong-current-password')।
  /// শুধু নাম বদলালে password লাগে না।
  Future<void> updateProfile(String name, String username,
      {String currentPassword = ''}) async {
    final User? u = user;
    if (u == null) return;
    final String newUsername = username.trim();
    if (newUsername != (profile?.username ?? '') &&
        !await verifyCurrentPassword(currentPassword)) {
      throw StateError('wrong-current-password');
    }
    await _db.from('profiles').upsert(<String, dynamic>{
      'id': u.id,
      'email': u.email ?? '',
      'name': name.trim(),
      'username': username.trim(),
    });
    await _db.auth.updateUser(
      UserAttributes(data: <String, dynamic>{
        'name': name.trim(),
        'username': username.trim(),
        'account_setup': true,
      }),
    );
    await refreshProfileAndRole();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _pushTimer?.cancel();
    super.dispose();
  }

  Future<void> signOut() async {
    await _db.auth.signOut();
    profile = null;
    isAuthor = false;
    phase = AuthPhase.signedOut;
    notifyListeners();
  }

  // ---------- Sync: sets + marks + questions ----------

  void _schedulePush() {
    if (!signedIn) return;
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_pushSetsAndMarks());
    });
  }

  String _localHash() {
    final Store s = Store.instance;
    return jsonEncode(<String, dynamic>{
      'sets': s.sets.map((QuestionSet e) => e.toJson()).toList(),
      'reactions': s.reactions,
      'priorities': s.priorities,
      'ratings': s.ratings,
    }).hashCode.toString();
  }

  Future<void> _pushSetsAndMarks() async {
    final User? u = user;
    if (u == null || !signedIn) return;
    final String hash = _localHash();
    if (hash == _lastPushedHash) return;
    final Store s = Store.instance;
    try {
      if (s.sets.isNotEmpty) {
        await _db.from('user_sets').upsert(
              s.sets
                  .map((QuestionSet e) => <String, dynamic>{
                        'id': e.id,
                        'user_id': u.id,
                        'name': e.name,
                        'question_ids': e.questionIds,
                        'created_at':
                            DateTime.fromMillisecondsSinceEpoch(e.createdAt)
                                .toUtc()
                                .toIso8601String(),
                      })
                  .toList(),
            );
      }
      await _db.from('user_marks').upsert(<String, dynamic>{
        'user_id': u.id,
        'reactions': s.reactions,
        'priorities': s.priorities,
        'ratings': s.ratings,
      });
      _lastPushedHash = hash;
    } catch (_) {
      // Offline হলে পরের বদলে আবার চেষ্টা হবে; local copy আছেই।
    }
  }

  Future<void> syncAll() async {
    if (user == null) return;
    // প্রশ্ন আগে ও আলাদাভাবে: sets/marks fail হলেও প্রশ্ন আসবে
    // (আগে একটা fail হলে প্রশ্ন sync-ই চলত না — web-এ zero, মোবাইলে পুরনো cache)।
    await refreshQuestions();
    if (syncing) return;
    syncing = true;
    notifyListeners();
    try {
      await _syncSetsAndMarks();
    } catch (_) {}
    syncing = false;
    notifyListeners();
  }

  /// Home refresh / app start / import-এর পর: Supabase থেকে প্রশ্ন আবার টানে।
  /// Fail হলে lastSyncError-এ কারণ থাকে (Home-এ দেখায়), cache অক্ষত থাকে।
  Future<bool> refreshQuestions({bool force = false}) async {
    if (user == null || _refreshingQuestions) return false;
    if (!force &&
        lastQuestionSyncAt != null &&
        DateTime.now().difference(lastQuestionSyncAt!) <
            const Duration(minutes: 2)) {
      return true;
    }
    _refreshingQuestions = true;
    syncing = true;
    notifyListeners();
    try {
      final bool complete = await syncQuestions();
      lastQuestionSyncAt = DateTime.now();
      lastSyncError = null;
      lastSyncMessage = complete
          ? (Store.instance.language == 'en'
              ? 'Synced \u2713'
              : 'Sync হয়ে গেছে \u2713')
          : (Store.instance.language == 'en'
              ? 'Most questions loaded; tap refresh again for the rest.'
              : 'বেশিরভাগ প্রশ্ন এসেছে; বাকিটার জন্য আবার refresh করো।');
      return true;
    } catch (e) {
      lastSyncError = e.toString();
      final String detail = e.toString();
      lastSyncMessage = (Store.instance.language == 'en'
              ? 'Could not load questions. Tap refresh. Error: '
              : 'প্রশ্ন আসেনি। Refresh চাপো। Error: ') +
          (detail.length > 140 ? detail.substring(0, 140) : detail);
      return false;
    } finally {
      _refreshingQuestions = false;
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> _syncSetsAndMarks() async {
    final User u = user!;
    final Store s = Store.instance;
    // প্রথম login-এ ফোনের পুরনো set/marks account-এ উঠে যায়।
    await _pushSetsAndMarks();
    final List<dynamic> setRows = await _db
        .from('user_sets')
        .select('id,name,question_ids,created_at')
        .eq('user_id', u.id)
        .order('created_at', ascending: false);
    final Map<String, QuestionSet> merged = <String, QuestionSet>{
      for (final QuestionSet e in s.sets) e.id: e,
    };
    for (final dynamic r in setRows) {
      final Map<String, dynamic> row = Map<String, dynamic>.from(r as Map);
      merged[row['id'].toString()] = QuestionSet(
        id: row['id'].toString(),
        name: (row['name'] ?? '').toString(),
        questionIds: ((row['question_ids'] as List<dynamic>?) ?? <dynamic>[])
            .map((dynamic e) => remapQuestionId(e.toString()))
            .toSet()
            .toList(),
        createdAt: DateTime.tryParse((row['created_at'] ?? '').toString())
                ?.millisecondsSinceEpoch ??
            0,
      );
    }
    final List<QuestionSet> all = merged.values.toList()
      ..sort(
          (QuestionSet a, QuestionSet b) => b.createdAt.compareTo(a.createdAt));
    await s.applySyncedSets(all);

    final Map<String, dynamic>? marks = await _db
        .from('user_marks')
        .select('reactions,priorities,ratings')
        .eq('user_id', u.id)
        .maybeSingle();
    if (marks != null) {
      Map<String, String> strMap(dynamic v) =>
          (v as Map<String, dynamic>? ?? <String, dynamic>{})
              .map((String k, dynamic e) => MapEntry(k, e.toString()));
      final Map<String, String> reactions = <String, String>{
        ...s.reactions,
        ...strMap(marks['reactions']),
      };
      final Map<String, String> priorities = <String, String>{
        ...s.priorities,
        ...strMap(marks['priorities']),
      };
      final Map<String, int> ratings = <String, int>{
        ...s.ratings,
        ...(marks['ratings'] as Map<String, dynamic>? ?? <String, dynamic>{})
            .map((String k, dynamic e) =>
                MapEntry(k, (e as num?)?.toInt() ?? 0)),
      };
      await s.applySyncedMarks(reactions, priorities, ratings);
      _lastPushedHash = '';
      await _pushSetsAndMarks();
    }
  }

  Question _questionFromRow(Map<String, dynamic> r) {
    return Question(
      id: remapQuestionId(r['id'].toString()),
      classNo: normalizeClassNo((r['class_no'] as num?)?.toInt() ?? 1),
      division: (r['division'] ?? '').toString(),
      subject: canonicalSubject((r['subject'] ?? '').toString()),
      chapter: (r['chapter'] ?? '').toString(),
      source: (r['source'] ?? 'general').toString(),
      type: (r['type'] ?? 'mcq').toString(),
      stem: (r['stem'] ?? '').toString(),
      options: ((r['options'] as List<dynamic>?) ?? <dynamic>[])
          .map((dynamic e) => e.toString())
          .toList(),
      board: (r['board'] ?? '').toString(),
      year: (r['year'] ?? '').toString(),
      institution: (r['institution'] ?? '').toString(),
      answer: (r['answer'] ?? '').toString(),
      sourceLabel: (r['source_label'] ?? '').toString(),
    );
  }

  Map<String, dynamic> questionToRow(Question q,
      {bool published = true, bool deleted = false}) {
    return <String, dynamic>{
      'id': remapQuestionId(q.id),
      'class_no': normalizeClassNo(q.classNo),
      'division': q.division,
      'subject': q.subject,
      'chapter': q.chapter,
      'source': q.source,
      'source_label': q.sourceLabel,
      'type': q.type,
      'stem': q.stem,
      'options': q.options,
      'board': q.board,
      'year': q.year,
      'institution': q.institution,
      'answer': q.answer,
      'is_published': published,
      'is_deleted': deleted,
    };
  }

  static const String _syncCursorKey = 'examelia_sync_cursor_v1';
  static const String _qCols =
      'id,class_no,division,subject,chapter,source,source_label,type,stem,options,board,year,institution,answer,updated_at';

  /// এক page, retry + timeout সহ। শেষ error-টাই throw হয় (আসল কারণ)।
  Future<List<dynamic>> _fetchPage(Future<List<dynamic>> Function() run) async {
    Object? lastErr;
    for (int attempt = 0; attempt < 4; attempt++) {
      try {
        return await run().timeout(const Duration(seconds: 60));
      } catch (e) {
        lastErr = e;
        await Future<void>.delayed(Duration(seconds: 1 + attempt * 2));
      }
    }
    throw lastErr ?? Exception('sync failed');
  }

  /// প্রশ্ন sync — পুরো ৭৫ হাজার+ প্রতি refresh-এ টানা হয় না:
  /// ১) আগে হালকা exact-count (Home-এর মোট সংখ্যা সঙ্গে সঙ্গে ঠিক),
  /// ২) cache থাকলে শুধু নতুন/বদলানো প্রশ্ন (updated_at cursor),
  /// ৩) cache ফাঁকা হলেই পুরো sync, তাও ৪ page একসাথে (parallel),
  ///    মাঝপথে কোনো page fail হলে বাকিগুলো আসে, পুরোটা বাতিল নয়।
  /// ফেরত: true = পুরো complete, false = আংশিক (আবার refresh-এ বাকি)।
  Future<bool> syncQuestions() async {
    // ১) Count আগে, retry সহ — এটা fail হলে আসল error দেখাবে।
    serverQuestionCount =
        await _exactCountRetry('questions', equals: const <String, Object>{
      'is_published': true,
      'is_deleted': false,
    });
    notifyListeners();

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    String? cursor = prefs.getString(_syncCursorKey);
    final bool hasCache = Store.instance.remoteCount > 0;
    // Cache সার্ভারের চেয়ে অনেক ছোট হলে incremental-এ হবে না:
    // আগে কোনো sync-এ বাদ পড়া প্রশ্ন cursor পেরিয়ে গেলে আর
    // কখনো আসত না (HSC বিজ্ঞান 'Coming' দেখানোর কারণ)। তখন
    // cursor বাদ দিয়ে পুরো sync।
    final int serverTotal = serverQuestionCount ?? 0;
    final int missing = serverTotal - Store.instance.remoteCount;
    if (serverTotal > 0 && missing > 50 && missing * 50 > serverTotal) {
      cursor = null;
      await prefs.remove(_syncCursorKey);
    }
    if (cursor == null &&
        hasCache &&
        !((serverQuestionCount ?? 0) - Store.instance.remoteCount > 50 &&
            ((serverQuestionCount ?? 0) - Store.instance.remoteCount) * 50 >
                (serverQuestionCount ?? 0))) {
      // পুরনো cache আছে কিন্তু cursor নেই: শেষ ১৪ দিনের নতুন প্রশ্ন
      // টেনে merge করলেই Home ঠিক হয়ে যাবে, পুরো sync লাগবে না।
      cursor = DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 14))
          .toIso8601String();
    }

    if (cursor != null) {
      // ২) Incremental: শুধু cursor-এর পরের প্রশ্ন।
      final String since = DateTime.parse(cursor)
          .subtract(const Duration(days: 2)) // overlap, merge-এ duplicate নয়
          .toUtc()
          .toIso8601String();
      final List<Question> fresh = <Question>[];
      String maxUpdated = cursor;
      const int page = 1000;
      for (int from = 0;; from += page) {
        final List<dynamic> rows = await _fetchPage(() => _db
            .from('questions')
            .select(_qCols)
            .eq('is_published', true)
            .eq('is_deleted', false)
            .gte('updated_at', since)
            .order('updated_at')
            .order('id')
            .range(from, from + page - 1));
        for (final dynamic r in rows) {
          final Map<String, dynamic> row = Map<String, dynamic>.from(r as Map);
          fresh.add(_questionFromRow(row));
          final String u = (row['updated_at'] ?? '').toString();
          if (u.compareTo(maxUpdated) > 0) maxUpdated = u;
        }
        if (rows.length < page) break;
      }
      if (fresh.isNotEmpty) {
        await Store.instance.mergeRemotePack(fresh, await _tombstonesSafe());
      }
      // cursor = সবচেয়ে নতুন row-এর সময় (এখনকার সময় নয়),
      // যাতে মাঝপথে বাদ পড়া row পরের sync-এ ধরা পড়ে।
      await prefs.setString(_syncCursorKey, maxUpdated);
      final int stillMissing =
          (serverQuestionCount ?? 0) - Store.instance.remoteCount;
      if (stillMissing > 50 && stillMissing * 50 > (serverQuestionCount ?? 0)) {
        await prefs.remove(_syncCursorKey);
        return syncQuestions();
      }
      return true;
    }

    // ৩) প্রথমবার (cache ফাঁকা): পুরো sync, ৪ page parallel।
    final int total = serverQuestionCount ?? 0;
    const int page = 1000;
    final int pages = total <= 0 ? 1 : (total + page - 1) ~/ page;
    int failedPages = 0;
    int fetched = 0;
    for (int base = 0; base < pages; base += 4) {
      final List<Future<List<Question>>> jobs = <Future<List<Question>>>[];
      for (int k = 0; k < 4 && base + k < pages; k++) {
        final int from = (base + k) * page;
        jobs.add(() async {
          final List<dynamic> rows = await _fetchPage(() => _db
              .from('questions')
              .select(_qCols)
              .eq('is_published', true)
              .eq('is_deleted', false)
              .order('id')
              .range(from, from + page - 1));
          return rows
              .map((dynamic r) =>
                  _questionFromRow(Map<String, dynamic>.from(r as Map)))
              .toList();
        }());
      }
      final List<List<Question>?> results = await Future.wait(
        jobs.map((Future<List<Question>> j) async {
          try {
            return await j;
          } catch (_) {
            return null;
          }
        }),
      );
      final List<Question> batch = <Question>[];
      for (final List<Question>? r in results) {
        if (r == null) {
          failedPages++;
        } else {
          batch.addAll(r);
        }
      }
      fetched += batch.length;
      if (batch.isNotEmpty) {
        // প্রতি batch-এই merge: মাঝপথে থামলেও যা এসেছে তা থাকে।
        // পুরো cache লেখা শুধু শেষ batch-এ (প্রতি batch-এ লিখলে
        // ৭৫ হাজার প্রশ্নের JSON বারবার লিখতে গিয়ে sync আটকে যেত)।
        final bool lastBatch = base + 4 >= pages;
        await Store.instance.mergeRemotePack(batch, await _tombstonesSafe(),
            persist: lastBatch);
        notifyListeners();
      }
    }
    if (fetched == 0 && total > 0) {
      throw Exception(
          'No questions could be downloaded (network/server). Tap refresh.');
    }
    if (failedPages == 0) {
      await prefs.setString(
          _syncCursorKey, DateTime.now().toUtc().toIso8601String());
      return true;
    }
    return false; // আংশিক: banner-এ ভুল "internet নেই" নয়, আবার refresh
  }

  Future<int> _exactCountRetry(
    String table, {
    Map<String, Object> equals = const <String, Object>{},
  }) async {
    Object? lastErr;
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        return await _exactCount(table, equals: equals)
            .timeout(const Duration(seconds: 20));
      } catch (e) {
        lastErr = e;
        await Future<void>.delayed(Duration(seconds: 1 + attempt * 2));
      }
    }
    throw lastErr ?? Exception('count failed');
  }

  Future<Set<String>> _tombstonesSafe() async {
    try {
      return await fetchTombstones();
    } catch (_) {
      return Store.instance.tombstoneIds;
    }
  }

  Future<Set<String>> fetchTombstones() async {
    final List<dynamic> rows =
        await _db.from('question_tombstones').select('id');
    return rows
        .map((dynamic r) => remapQuestionId((r as Map)['id'].toString()))
        .toSet();
  }

  /// একটা class+subject pack download করে offline cache-এ রাখে।
  Future<int> downloadPack(int classNo, String subject) async {
    classNo = normalizeClassNo(classNo);
    // পুরনো class_no 10/12 row থাকলেও SSC/HSC pack-এ আসবে;
    // HSC pack-এ Admission (13) আর Admission pack-এ HSC (11/12)-ও আসবে।
    final List<int> classNos = visibleClassNos(classNo);
    final List<Question> pack = <Question>[];
    const int page = 1000;
    for (int from = 0;; from += page) {
      final List<dynamic> rows = await _db
          .from('questions')
          .select()
          .eq('is_published', true)
          .eq('is_deleted', false)
          .inFilter('class_no', classNos)
          .eq('subject', subject)
          .order('id')
          .range(from, from + page - 1);
      pack.addAll(rows.map((dynamic r) =>
          _questionFromRow(Map<String, dynamic>.from(r as Map))));
      if (rows.length < page) break;
    }
    await Store.instance.mergeRemotePack(pack, await fetchTombstones());
    return pack.length;
  }

  // ---------- Author ----------

  /// Exact count (সার্ভার COUNT করে; 1000 row-এর সীমায় আটকায় না)।
  Future<int> _exactCount(
    String table, {
    Map<String, Object> equals = const <String, Object>{},
  }) async {
    dynamic q = _db.from(table).select('id');
    equals.forEach((String col, Object val) {
      q = q.eq(col, val);
    });
    final PostgrestResponse<dynamic> res =
        await q.limit(1).count(CountOption.exact);
    return res.count;
  }

  /// Supabase-এ এখন মোট কত প্রশ্ন আছে (মুছে ফেলা বাদে)।
  Future<int> authorQuestionCount() =>
      _exactCount('questions', equals: <String, Object>{'is_deleted': false});

  Future<Map<String, int>> authorCounts() async {
    final int published =
        await _exactCount('questions', equals: <String, Object>{
      'is_published': true,
      'is_deleted': false,
    });
    final int draft = await _exactCount('questions', equals: <String, Object>{
      'is_published': false,
      'is_deleted': false,
    });
    final int deleted = await _exactCount('questions',
        equals: <String, Object>{'is_deleted': true});
    return <String, int>{
      'questions': published + draft + deleted,
      'published': published,
      'draft': draft,
      'deleted': deleted,
      'users': await _exactCount('profiles'),
    };
  }

  /// বইয়ের built-in প্রশ্নগুলো batch আকারে Supabase-এ তোলে (upsert,
  /// একই id আবার চালালে duplicate হয় না)। প্রতি batch শেষে
  /// onProgress(হয়েছে, মোট) ডাকে। মাঝপথে error হলে কোন batch-এ
  /// থামল সেটাসহ throw করে; আবার চালালেই বাকিটা উঠবে।
  Future<int> authorMigrateBuiltIns(
    List<Question> questions, {
    void Function(int done, int total)? onProgress,
  }) async {
    const int chunk = 500;
    final int batches = (questions.length + chunk - 1) ~/ chunk;
    int done = 0;
    for (int b = 0; b < batches; b++) {
      final int start = b * chunk;
      final int end =
          start + chunk > questions.length ? questions.length : start + chunk;
      try {
        await _db.from('questions').upsert(questions
            .sublist(start, end)
            .map((Question q) => questionToRow(q))
            .toList());
      } catch (e) {
        throw StateError(Store.instance.language == 'en'
            ? 'Stopped at batch ${b + 1} of $batches — '
                '$done questions uploaded. Run again to finish the rest; '
                'no duplicates. (${friendlyAuthError(e)})'
            : '${b + 1} নম্বর batch-এ (মোট $batches batch) থেমেছে — '
                '$doneটি প্রশ্ন উঠেছে। আবার চালালে বাকিটা উঠবে, '
                'duplicate হবে না। (${friendlyAuthError(e)})');
      }
      done = end;
      onProgress?.call(done, questions.length);
    }
    await syncQuestions();
    return done;
  }

  /// ড্যাশবোর্ডের সংখ্যা: questions table থেকে শুধু দরকারি কলাম
  /// (class_no, division, subject, source, type, is_published) page
  /// করে এনে client-এ group করা হয়। প্রতি সারিতে আলাদা count query
  /// করলে শত শত query লাগত; এভাবে ১৫ হাজার+ প্রশ্নেও প্রতি ১০০০
  /// row-তে একটা করে হালকা request (কয়েকটা একসাথে parallel)।
  /// মুছে ফেলা (is_deleted) বাদ; published সংখ্যাই মূল, লুকানো আলাদা।
  Future<List<DashboardRow>> authorDashboardRows() async {
    // Cache-এ প্রশ্ন থাকলে সেখান থেকেই সঙ্গে সঙ্গে হিসাব (৭৫+ page
    // server থেকে টানতে গিয়ে dashboard অনন্ত ঘুরত)। Cache ফাঁকা
    // হলেই server থেকে page করে আনা হয়।
    if (Store.instance.remoteCount > 0) {
      final Map<String, DashboardRow> byKey = <String, DashboardRow>{};
      for (final Question q in Store.instance.questions) {
        String division = q.division.trim();
        if (q.classNo <= 8) {
          division = '';
        } else if (division.isEmpty) {
          division = 'সাধারণ';
        }
        final String key = '${q.classNo}|$division|${q.subject}|${q.source}';
        final DashboardRow d = byKey.putIfAbsent(
          key,
          () => DashboardRow(
            classNo: q.classNo,
            division: division,
            subject: q.subject,
            source: q.source,
          ),
        );
        switch (q.type) {
          case 'mcq':
            d.mcq++;
          case 'cq':
            d.cq++;
          case 'short':
            d.short++;
          default:
            d.other++;
        }
      }
      return byKey.values.toList();
    }
    const int page = 1000;
    final int total = await _exactCount('questions',
        equals: <String, Object>{'is_deleted': false});
    final int pages = (total + page - 1) ~/ page;
    final Map<String, DashboardRow> byKey = <String, DashboardRow>{};
    void absorb(List<dynamic> rows) {
      for (final dynamic r in rows) {
        final Map<String, dynamic> row = Map<String, dynamic>.from(r as Map);
        final int classNo =
            normalizeClassNo((row['class_no'] as num?)?.toInt() ?? 0);
        String division = (row['division'] ?? '').toString().trim();
        if (classNo <= 8) {
          division = '';
        } else if (division.isEmpty) {
          division = 'সাধারণ';
        }
        final String subject = (row['subject'] ?? '').toString();
        final String source = (row['source'] ?? 'general').toString();
        final String key = '$classNo|$division|$subject|$source';
        final DashboardRow d = byKey.putIfAbsent(
          key,
          () => DashboardRow(
            classNo: classNo,
            division: division,
            subject: subject,
            source: source,
          ),
        );
        if (row['is_published'] != true) {
          d.hidden++;
          continue;
        }
        switch ((row['type'] ?? '').toString()) {
          case 'mcq':
            d.mcq++;
          case 'cq':
            d.cq++;
          case 'short':
            d.short++;
          default:
            d.other++;
        }
      }
    }

    Future<List<dynamic>> fetchPage(int p) async {
      Object? lastErr;
      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          return await _db
              .from('questions')
              .select('class_no,division,subject,source,type,is_published')
              .eq('is_deleted', false)
              .order('id')
              .range(p * page, p * page + page - 1)
              .timeout(const Duration(seconds: 30));
        } catch (e) {
          lastErr = e;
          await Future<void>.delayed(Duration(seconds: 1 + attempt * 2));
        }
      }
      throw lastErr ?? Exception('dashboard page failed');
    }

    for (int start = 0; start < pages; start += 6) {
      final List<Future<List<dynamic>>> jobs = <Future<List<dynamic>>>[
        for (int p = start; p < start + 6 && p < pages; p++) fetchPage(p),
      ];
      // একটা page fail হলে পুরো dashboard বাতিল নয়।
      for (final List<dynamic>? rows in await Future.wait(
        jobs.map((Future<List<dynamic>> j) async {
          try {
            return await j;
          } catch (_) {
            return null;
          }
        }),
      )) {
        if (rows != null) absorb(rows);
      }
    }
    return byKey.values.toList();
  }

  Future<List<Map<String, dynamic>>> authorQuestions(String search) async {
    // শুধু দরকারি কলাম + timeout/retry (আগে select() সব কলাম,
    // timeout ছাড়া — অনন্ত loading হতো)।
    const String cols =
        'id,class_no,division,subject,chapter,source,source_label,type,stem,options,board,year,institution,answer,is_published,is_deleted';
    final List<dynamic> rows = await _fetchPage(() {
      dynamic q = _db.from('questions').select(cols);
      if (search.trim().isNotEmpty) {
        q = q.ilike('stem', '%${search.trim()}%');
      }
      return q.order('updated_at', ascending: false).limit(100);
    });
    return rows
        .map((dynamic r) => Map<String, dynamic>.from(r as Map))
        .toList();
  }

  Question questionFromRowPublic(Map<String, dynamic> r) => _questionFromRow(r);

  Future<void> authorUpsertQuestion(Question q, bool published) async {
    await _db.from('questions').upsert(
          questionToRow(q, published: published),
        );
    await syncQuestions();
  }

  Future<void> authorSetPublished(String id, bool published) async {
    await _db
        .from('questions')
        .update(<String, dynamic>{'is_published': published}).eq('id', id);
    await syncQuestions();
  }

  Future<void> authorDeleteQuestion(String id) async {
    // সত্যি delete না করে tombstone: built-in প্রশ্নও সবার অ্যাপ থেকে সরবে।
    await _db.from('questions').upsert(<String, dynamic>{
      'id': id,
      'is_published': false,
      'is_deleted': true,
    });
    await syncQuestions();
  }

  /// একটা chunk upsert: ৩বার retry; তবু ব্যর্থ হলে অর্ধেক অর্ধেক
  /// ভেঙে চেষ্টা — একটা খারাপ row থাকলে শুধু সেটাই বাদ যাবে,
  /// বাকি সব উঠবে। ফেরত: (উঠেছে, বাদ যাওয়া প্রশ্ন, শেষ error)।
  Future<(int, List<Question>, Object?)> _upsertPart(
    List<Question> part, {
    void Function(int uploadedInPart)? onUploaded,
  }) async {
    Object? err;
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final List<dynamic> written = await _db
            .from('questions')
            .upsert(part.map((Question q) => questionToRow(q)).toList())
            .select('id')
            .timeout(const Duration(seconds: 90));
        final Set<String> writtenIds =
            written.map((dynamic r) => (r as Map)['id'].toString()).toSet();
        final List<Question> missing = part
            .where((Question q) => !writtenIds.contains(remapQuestionId(q.id)))
            .toList();
        onUploaded?.call(part.length - missing.length);
        if (missing.isEmpty) {
          return (part.length, const <Question>[], null);
        }
        return (
          part.length - missing.length,
          missing,
          StateError(Store.instance.language == 'en'
              ? 'Server accepted the upload but did not write '
                  '${missing.length} question(s). Check পরিচালনা '
                  'permission / login, then retry.'
              : 'সার্ভার upload নিয়েছে কিন্তু ${missing.length}টি প্রশ্ন '
                  'আসলে লেখেনি। পরিচালনা permission / login দেখে '
                  'আবার চেষ্টা করো।'),
        );
      } catch (e) {
        err = e;
        // অনুমতি/column-জাতীয় স্থায়ী error-এ retry করে লাভ নেই।
        final String low = e.toString().toLowerCase();
        if (low.contains('42501') ||
            low.contains('row-level security') ||
            low.contains('pgrst204') ||
            low.contains('42703')) {
          break;
        }
        if (attempt < 2) {
          await Future<void>.delayed(
              Duration(milliseconds: 800 * (attempt + 1)));
        }
      }
    }
    if (part.length == 1) {
      return (0, part, err);
    }
    final int mid = part.length ~/ 2;
    final (int upA, List<Question> failA, Object? errA) =
        await _upsertPart(part.sublist(0, mid), onUploaded: onUploaded);
    final (int upB, List<Question> failB, Object? errB) =
        await _upsertPart(part.sublist(mid), onUploaded: onUploaded);
    return (upA + upB, <Question>[...failA, ...failB], errB ?? errA ?? err);
  }

  /// বড় ফাইলের stream import-এর এক batch (সাধারণত ২০০ প্রশ্ন)।
  /// পুরো ফাইল memory-তে না রেখে batch ধরে ধরে ওঠে, তাই কয়েক
  /// দশ MB / কয়েক দশ হাজার প্রশ্নেও app আটকায় না। একই id আবার
  /// এলে upsert-এ বদলে যায়, তাই মাঝপথে থামলে একই ফাইল আবার
  /// দিলেই বাকিটা উঠে যাবে (resume), duplicate হবে না।
  /// ফেরত: (উঠেছে, বাদ যাওয়া প্রশ্ন, শেষ error)।
  Future<(int, List<Question>, Object?)> authorBulkImportBatch(
    List<Question> questions, {
    void Function(int uploadedInBatch)? onProgress,
  }) async {
    // একই batch-এ একই id দুইবার থাকলে Postgres upsert পুরো batch
    // ফেলে দেয় ("cannot affect row a second time") — আগে dedupe
    // (শেষেরটা থাকে)।
    final Map<String, Question> byId = <String, Question>{};
    for (final Question q in questions) {
      byId[remapQuestionId(q.id)] = q;
    }
    final List<Question> unique = byId.values.toList();
    int uploaded = 0;
    final List<Question> failed = <Question>[];
    Object? lastError;
    const int chunk = 100;
    for (int start = 0; start < unique.length; start += chunk) {
      final int end =
          start + chunk > unique.length ? unique.length : start + chunk;
      final (int up, List<Question> fail, Object? err) = await _upsertPart(
        unique.sublist(start, end),
        onUploaded: (int n) {
          uploaded += n;
          onProgress?.call(uploaded);
        },
      );
      failed.addAll(fail);
      if (err != null) lastError = err;
      final Set<String> failIds =
          fail.map((Question q) => remapQuestionId(q.id)).toSet();
      final List<Question> ok = unique
          .sublist(start, end)
          .where((Question q) => !failIds.contains(remapQuestionId(q.id)))
          .toList();
      if (ok.isNotEmpty) {
        try {
          await Store.instance
              .mergeRemotePack(ok, Store.instance.tombstoneIds, persist: false);
        } catch (_) {}
      }
    }
    return (uploaded, failed, lastError);
  }

  /// onProgress(হয়েছে, মোট) — প্রতি chunk সফলভাবে উঠলেই ডাকে,
  /// তাই UI-তে দেখানো percent আসল (uploaded/total), বানানো নয়।
  Future<int> authorBulkImport(
    List<Question> questions, {
    void Function(int done, int total)? onProgress,
  }) async {
    final Map<String, Question> byId = <String, Question>{};
    for (final Question q in questions) {
      byId[remapQuestionId(q.id)] = q;
    }
    final List<Question> unique = byId.values.toList();
    onProgress?.call(0, unique.length);
    final (int uploaded, List<Question> failed, Object? lastError) =
        await authorBulkImportBatch(
      unique,
      onProgress: (int done) => onProgress?.call(done, unique.length),
    );
    if (failed.isNotEmpty) {
      final bool en = Store.instance.language == 'en';
      final String ids = failed.take(10).map((Question q) => q.id).join(', ');
      throw StateError(en
          ? '$uploaded/${unique.length} uploaded; ${failed.length} failed '
              '($ids${failed.length > 10 ? '…' : ''}). '
              'Reason: ${importErrorDetail(lastError ?? '')}'
          : '$uploaded/${unique.length}টি উঠেছে; ${failed.length}টি ওঠেনি '
              '($ids${failed.length > 10 ? '…' : ''})। '
              'কারণ: ${importErrorDetail(lastError ?? '')}');
    }
    unawaited(refreshQuestions(force: true));
    return uploaded;
  }

  Future<List<Map<String, dynamic>>> authorUsers() async {
    final List<dynamic> rows = await _db
        .from('profiles')
        .select('id,email,name,username,created_at')
        .order('created_at', ascending: false)
        .limit(500);
    final List<dynamic> authorRows =
        await _db.from('authors').select('user_id');
    final Set<String> authorIds =
        authorRows.map((dynamic r) => (r as Map)['user_id'].toString()).toSet();
    return rows.map((dynamic r) {
      final Map<String, dynamic> m = Map<String, dynamic>.from(r as Map);
      m['is_author'] = authorIds.contains(m['id'].toString());
      return m;
    }).toList();
  }

  Future<void> authorSetAuthor(String userId, bool makeAuthor) async {
    await _db.rpc<dynamic>('set_author', params: <String, dynamic>{
      'target_user': userId,
      'make_author': makeAuthor,
    });
  }
}

/// পরিচালনা ড্যাশবোর্ডের এক সারি: class + বিভাগ + বিষয় + উৎস অনুযায়ী
/// ধরনভিত্তিক সংখ্যা (published)। লুকানো (খসড়া) আলাদা গোনা হয়।
class DashboardRow {
  DashboardRow({
    required this.classNo,
    required this.division,
    required this.subject,
    required this.source,
  });
  final int classNo;
  final String division;
  final String subject;
  final String source;
  int mcq = 0;
  int cq = 0;
  int short = 0;
  int other = 0;
  int hidden = 0;
  int get total => mcq + cq + short + other;
}

/// Import-এর আসল error কারণ (code/message সহ), generic লেখা নয়।
String importErrorDetail(Object e) {
  final String raw = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  final String low = raw.toLowerCase();
  final bool en = Store.instance.language == 'en';
  String hint = '';
  if (low.contains('42501') || low.contains('row-level security')) {
    hint = en
        ? 'Permission denied (RLS) — this account is not an author in Supabase. '
        : 'অনুমতি নেই (RLS) — এই account Supabase-এ author নয়। ';
  } else if (low.contains('21000') || low.contains('second time')) {
    hint = en ? 'Duplicate id in one batch. ' : 'এক batch-এ একই id দুইবার। ';
  } else if (low.contains('pgrst204') ||
      low.contains('42703') ||
      low.contains('column')) {
    hint = en
        ? 'A database column is missing — setup SQL may not have run. '
        : 'Database-এ column নেই — setup SQL চালানো হয়নি হয়তো। ';
  } else if (low.contains('socket') ||
      low.contains('network') ||
      low.contains('clientexception')) {
    hint = en ? 'No internet connection. ' : 'ইন্টারনেট সংযোগ নেই। ';
  }
  final String short = raw.length > 220 ? '${raw.substring(0, 220)}…' : raw;
  return '$hint[$short]';
}

String friendlyAuthError(Object e) {
  final bool en = Store.instance.language == 'en';
  String t(String bn, String english) => en ? english : bn;
  final String msg = e.toString().toLowerCase();
  if (msg.contains('wrong-current-password')) {
    return t('বর্তমান password ভুল হয়েছে — আবার লেখো',
        'Current password is wrong — try again');
  }
  if (msg.contains('duplicate') ||
      msg.contains('unique') ||
      msg.contains('23505')) {
    return t('এই username আগেই অন্য কেউ নিয়েছে — অন্য username দাও',
        'This username is already taken — choose another');
  }
  if (msg.contains('invalid login credentials')) {
    return t('Email বা password ভুল হয়েছে', 'Wrong email or password');
  }
  if (msg.contains('email not confirmed')) {
    return t('Email verification বাকি আছে — code দিয়ে নিশ্চিত করো',
        'Email verification pending — confirm with the code');
  }
  if (msg.contains('already registered') || msg.contains('already exists')) {
    return t('এই email দিয়ে আগেই অ্যাকাউন্ট আছে — Login করো',
        'An account with this email already exists — log in');
  }
  if (msg.contains('rate limit') || msg.contains('too many')) {
    return t('অনেকবার চেষ্টা হয়েছে — একটু পরে আবার চেষ্টা করো',
        'Too many attempts — try again in a bit');
  }
  if (msg.contains('password') && msg.contains('least')) {
    return t('Password আরেকটু বড় দাও (কমপক্ষে ৬ অক্ষর)',
        'Use a longer password (at least 6 characters)');
  }
  if (msg.contains('socket') ||
      msg.contains('network') ||
      msg.contains('failed host') ||
      msg.contains('clientexception')) {
    return t('ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না', 'No internet connection');
  }
  if (msg.contains('token') || msg.contains('otp') || msg.contains('expired')) {
    return t('Code ভুল বা মেয়াদ শেষ — নতুন code নাও',
        'Wrong or expired code — get a new one');
  }
  final String raw = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  final String short = raw.length > 160 ? '${raw.substring(0, 160)}…' : raw;
  return t('কিছু একটা সমস্যা হয়েছে — আবার চেষ্টা করো [$short]',
      'Something went wrong — please try again [$short]');
}
