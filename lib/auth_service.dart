// Examelia account system — Supabase Auth + database sync.
// Project URL আর publishable key প্রকাশ্য মান, অ্যাপে থাকা নিরাপদ;
// চাইলে build-time dart-define (GitHub secrets) দিয়ে বদলানো যায়:
//   EXAMELIA_SUPABASE_URL, EXAMELIA_SUPABASE_ANON_KEY
// secret/service_role key কখনো অ্যাপে থাকে না। Author কিনা সেটা সার্ভার
// (RLS/RPC) ঠিক করে, অ্যাপে email মিলিয়ে নয়।

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data.dart';
import 'store.dart';

const String _envSupabaseUrl =
    String.fromEnvironment('EXAMELIA_SUPABASE_URL');
const String _envSupabaseAnonKey =
    String.fromEnvironment('EXAMELIA_SUPABASE_ANON_KEY');

// GitHub secret না থাকলে workflow খালি dart-define পাঠায়, তখন এই
// প্রকাশ্য default মানগুলো ব্যবহার হবে।
const String _defaultSupabaseUrl =
    'https://dahivqabuhqnbxzjxzmp.supabase.co';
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

  Future<void> updateProfile(String name, String username) async {
    final User? u = user;
    if (u == null) return;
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
                        'created_at': DateTime.fromMillisecondsSinceEpoch(
                                e.createdAt)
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
    if (syncing || user == null) return;
    syncing = true;
    notifyListeners();
    try {
      await _syncSetsAndMarks();
      await syncQuestions();
      lastSyncMessage = 'Sync হয়ে গেছে ✓';
    } catch (_) {
      lastSyncMessage = 'ইন্টারনেট নেই — cache করা প্রশ্ন দিয়েই চলছে';
    }
    syncing = false;
    notifyListeners();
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
        createdAt:
            DateTime.tryParse((row['created_at'] ?? '').toString())
                    ?.millisecondsSinceEpoch ??
                0,
      );
    }
    final List<QuestionSet> all = merged.values.toList()
      ..sort((QuestionSet a, QuestionSet b) =>
          b.createdAt.compareTo(a.createdAt));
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
      subject: (r['subject'] ?? '').toString(),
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

  /// প্রকাশিত সব প্রশ্ন + মুছে ফেলা built-in-এর tombstone টেনে cache করে।
  Future<void> syncQuestions() async {
    final List<Question> remote = <Question>[];
    const int page = 1000;
    for (int from = 0;; from += page) {
      final List<dynamic> rows = await _db
          .from('questions')
          .select()
          .eq('is_published', true)
          .eq('is_deleted', false)
          .order('id')
          .range(from, from + page - 1);
      remote.addAll(rows.map((dynamic r) =>
          _questionFromRow(Map<String, dynamic>.from(r as Map))));
      if (rows.length < page) break;
    }
    final Set<String> tombstones = await fetchTombstones();
    await Store.instance.applyRemoteQuestions(remote, tombstones);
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
    // পুরনো class_no 10/12 row থাকলেও SSC/HSC pack-এ আসবে।
    final List<int> classNos = classNo == 9
        ? const <int>[9, 10]
        : classNo == 11
            ? const <int>[11, 12]
            : <int>[classNo];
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
    final int published = await _exactCount('questions',
        equals: <String, Object>{
          'is_published': true,
          'is_deleted': false,
        });
    final int draft = await _exactCount('questions',
        equals: <String, Object>{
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
        throw StateError(
            '${b + 1} নম্বর batch-এ (মোট $batches batch) থেমেছে — '
            '$doneটি প্রশ্ন উঠেছে। আবার চালালে বাকিটা উঠবে, '
            'duplicate হবে না। (${friendlyAuthError(e)})');
      }
      done = end;
      onProgress?.call(done, questions.length);
    }
    await syncQuestions();
    return done;
  }

  Future<List<Map<String, dynamic>>> authorQuestions(String search) async {
    dynamic q = _db.from('questions').select().order('updated_at',
        ascending: false);
    if (search.trim().isNotEmpty) {
      q = _db
          .from('questions')
          .select()
          .ilike('stem', '%${search.trim()}%')
          .order('updated_at', ascending: false);
    }
    final List<dynamic> rows = await q.limit(200);
    return rows
        .map((dynamic r) => Map<String, dynamic>.from(r as Map))
        .toList();
  }

  Question questionFromRowPublic(Map<String, dynamic> r) =>
      _questionFromRow(r);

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

  Future<int> authorBulkImport(List<Question> questions) async {
    const int chunk = 200;
    for (int i = 0; i < questions.length; i += chunk) {
      final List<Question> part = questions.sublist(
          i, i + chunk > questions.length ? questions.length : i + chunk);
      await _db
          .from('questions')
          .upsert(part.map((Question q) => questionToRow(q)).toList());
    }
    await syncQuestions();
    return questions.length;
  }

  Future<List<Map<String, dynamic>>> authorUsers() async {
    final List<dynamic> rows = await _db
        .from('profiles')
        .select('id,email,name,username,created_at')
        .order('created_at', ascending: false)
        .limit(500);
    final List<dynamic> authorRows =
        await _db.from('authors').select('user_id');
    final Set<String> authorIds = authorRows
        .map((dynamic r) => (r as Map)['user_id'].toString())
        .toSet();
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

String friendlyAuthError(Object e) {
  final String msg = e.toString().toLowerCase();
  if (msg.contains('invalid login credentials')) {
    return 'Email বা password ভুল হয়েছে';
  }
  if (msg.contains('email not confirmed')) {
    return 'Email verification বাকি আছে — code দিয়ে নিশ্চিত করো';
  }
  if (msg.contains('already registered') || msg.contains('already exists')) {
    return 'এই email দিয়ে আগেই অ্যাকাউন্ট আছে — Login করো';
  }
  if (msg.contains('rate limit') || msg.contains('too many')) {
    return 'অনেকবার চেষ্টা হয়েছে — একটু পরে আবার চেষ্টা করো';
  }
  if (msg.contains('password') && msg.contains('least')) {
    return 'Password আরেকটু বড় দাও (কমপক্ষে ৬ অক্ষর)';
  }
  if (msg.contains('socket') ||
      msg.contains('network') ||
      msg.contains('failed host') ||
      msg.contains('clientexception')) {
    return 'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না';
  }
  if (msg.contains('token') || msg.contains('otp') || msg.contains('expired')) {
    return 'Code ভুল বা মেয়াদ শেষ — নতুন code নাও';
  }
  return 'কিছু একটা সমস্যা হয়েছে — আবার চেষ্টা করো';
}
