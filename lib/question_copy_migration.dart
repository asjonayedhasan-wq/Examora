// fp: Supabase ~400MB রেখে উপরের ~35MB পরীক্ষামূলক
// Firestore-এ COPY (akter, 2026-12-31)। Cut নয় — source
// থেকে কিছুই মোছা হয় না, akter পরে সিদ্ধান্ত নেবে।
// Copy-first + প্রতি batch verify (batchGet-এ id+stem মিল),
// daily Firestore write quota মেনে resumable (offset ফোনে
// save), পরিচালনা থেকে চালু/বন্ধ + progress card।
//
// কোন অংশ: HSC উচ্চতর গণিত ১ম (local ~7,154) + ২য়
// (~8,683) + রসায়ন ২য় (~8,055) = ~23,892 প্রশ্ন।
// Supabase DB ~450.8MB / ~279k row ≈ 1.6KB/row হিসাবে
// ~35-38MB — 400MB-এর উপরের অংশটুকুই। আসল সংখ্যা
// server-এ যত আছে ততই copy হবে, হিসাবটা আনুমানিক।
//
// Quota: Firestore free write 20,000/day। Pack migration-এর
// সঙ্গে একই counter ভাগ করা হয় (মোট cap 17,000/day),
// যাতে দুটো মিলে quota ছাড়িয়ে না যায়।
// Data সবসময় দেখাবে: source Supabase-এ থাকছেই, app
// দুই জায়গা থেকেই পড়ে (fetchQuestionPage merge, একই
// id-তে duplicate নয়)।

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firestore_service.dart';
import 'store.dart' show Question;

class QuestionCopyScope {
  const QuestionCopyScope(this.classNo, this.subject, this.estimated);
  final int classNo;
  final String subject;
  final int estimated;
  String get key => '$classNo|$subject';
}

const List<QuestionCopyScope> kQuestionCopyPlan = <QuestionCopyScope>[
  QuestionCopyScope(11, 'উচ্চতর গণিত ১ম পত্র', 7154),
  QuestionCopyScope(11, 'উচ্চতর গণিত ২য় পত্র', 8683),
  QuestionCopyScope(11, 'রসায়ন ২য় পত্র', 8055),
];

const int kQuestionCopyEstimatedTotal = 23892;

/// Pack migration-সহ মোট daily write cap (quota 20,000)।
const int kSharedDailyWriteCap = 17000;

const String _stateKey = 'examelia_question_copy_state_v1';
const String _enabledKey = 'examelia_question_copy_enabled_v1';
// Pack migration-এর counter-ই ভাগ করা (একই দিনের হিসাব)।
const String _packDayKey = 'examelia_pack_migration_day_v1';
const String _packWritesKey = 'examelia_pack_migration_writes_v1';

class QuestionCopyProgress {
  const QuestionCopyProgress({
    required this.copied,
    required this.verified,
    required this.skipped,
    required this.todayWrites,
    required this.status,
    required this.message,
    required this.enabled,
    required this.currentScope,
  });
  final int copied;
  final int verified;
  final int skipped;
  final int todayWrites;

  /// never | running | paused-quota | done | error | stopped
  final String status;
  final String message;
  final bool enabled;
  final String currentScope;
  double get fraction =>
      (copied / kQuestionCopyEstimatedTotal).clamp(0, 1).toDouble();
}

typedef QuestionCopyFetch = Future<List<Map<String, dynamic>>> Function(
    QuestionCopyScope scope, int offset, int limit);

class QuestionCopyMigration {
  QuestionCopyMigration({required this.fetchPage});
  final QuestionCopyFetch fetchPage;
  final FirestoreService _firestore = FirestoreService();

  static bool _running = false;
  static bool _stopRequested = false;
  static bool get isRunning => _running;
  static final ValueNotifier<QuestionCopyProgress?> progress =
      ValueNotifier<QuestionCopyProgress?>(null);

  static String _todayPacific() {
    // Firestore quota reset হয় Pacific midnight-এ
    // (pack migration-এর একই হিসাব)।
    final DateTime utc = DateTime.now().toUtc();
    DateTime nthSunday(int year, int month, int n, int hourUtc) {
      DateTime d = DateTime.utc(year, month, 1, hourUtc);
      int add = (7 - d.weekday) % 7;
      return d.add(Duration(days: add + 7 * (n - 1)));
    }

    final DateTime dstStart = nthSunday(utc.year, 3, 2, 10);
    final DateTime dstEnd = nthSunday(utc.year, 11, 1, 9);
    final bool dst = utc.isAfter(dstStart) && utc.isBefore(dstEnd);
    final DateTime pacific = utc.subtract(Duration(hours: dst ? 7 : 8));
    return '${pacific.year}-${pacific.month}-${pacific.day}';
  }

  static Future<Map<String, dynamic>> _loadState(
      SharedPreferences prefs) async {
    try {
      final String? raw = prefs.getString(_stateKey);
      if (raw != null && raw.isNotEmpty) {
        final Object? d = jsonDecode(raw);
        if (d is Map) return Map<String, dynamic>.from(d);
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  static Future<void> loadProgress() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> s = await _loadState(prefs);
    progress.value = QuestionCopyProgress(
      copied: (s['copied'] as num?)?.toInt() ?? 0,
      verified: (s['verified'] as num?)?.toInt() ?? 0,
      skipped: (s['skipped'] as num?)?.toInt() ?? 0,
      todayWrites: prefs.getString(_packDayKey) == _todayPacific()
          ? (prefs.getInt(_packWritesKey) ?? 0)
          : 0,
      status: '${s['status'] ?? 'never'}',
      message: '${s['message'] ?? ''}',
      enabled: prefs.getBool(_enabledKey) ?? false,
      currentScope: '${s['scope'] ?? ''}',
    );
  }

  static Future<void> setEnabled(bool on) async {
    // ft: switch চাপলেই সঙ্গে সঙ্গে enable দেখাবে — prefs
    // লেখা/load শেষ হওয়ার অপেক্ষায় switch আটকে থাকবে না।
    final QuestionCopyProgress? cur = progress.value;
    if (cur != null) {
      progress.value = QuestionCopyProgress(
        copied: cur.copied,
        verified: cur.verified,
        skipped: cur.skipped,
        todayWrites: cur.todayWrites,
        status: cur.status,
        message: cur.message,
        enabled: on,
        currentScope: cur.currentScope,
      );
    }
    if (!on) _stopRequested = true;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, on);
    await loadProgress();
  }

  static void requestStop() => _stopRequested = true;

  /// আজকের quota-র মধ্যে যতটা যায় copy+verify করো।
  /// আবার চালালে offset থেকে resume। Source মোছা হয় না।
  Future<void> runDailyBatch() async {
    if (_running) return;
    _running = true;
    _stopRequested = false;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> s = await _loadState(prefs);
    int copied = (s['copied'] as num?)?.toInt() ?? 0;
    int verified = (s['verified'] as num?)?.toInt() ?? 0;
    int skipped = (s['skipped'] as num?)?.toInt() ?? 0;
    final Map<String, int> offsets = <String, int>{
      for (final QuestionCopyScope sc in kQuestionCopyPlan)
        sc.key: ((s['offsets'] as Map?)?[sc.key] as num?)?.toInt() ?? 0,
    };
    final Set<String> doneScopes = <String>{
      for (final dynamic e in (s['doneScopes'] as List? ?? const <dynamic>[]))
        '$e',
    };

    Future<void> save(String status, String message, String scope) async {
      s['copied'] = copied;
      s['verified'] = verified;
      s['skipped'] = skipped;
      s['offsets'] = offsets;
      s['doneScopes'] = doneScopes.toList();
      s['status'] = status;
      s['message'] = message;
      s['scope'] = scope;
      await prefs.setString(_stateKey, jsonEncode(s));
      progress.value = QuestionCopyProgress(
        copied: copied,
        verified: verified,
        skipped: skipped,
        todayWrites: prefs.getString(_packDayKey) == _todayPacific()
            ? (prefs.getInt(_packWritesKey) ?? 0)
            : 0,
        status: status,
        message: message,
        enabled: prefs.getBool(_enabledKey) ?? false,
        currentScope: scope,
      );
    }

    try {
      if (!FirestoreService.isConfigured) {
        await save('error', 'Firestore API key বসানো হয়নি', '');
        return;
      }
      for (final QuestionCopyScope scope in kQuestionCopyPlan) {
        if (doneScopes.contains(scope.key)) continue;
        while (!_stopRequested) {
          final int usedToday =
              prefs.getString(_packDayKey) == _todayPacific()
                  ? (prefs.getInt(_packWritesKey) ?? 0)
                  : 0;
          final int budgetLeft = kSharedDailyWriteCap - usedToday;
          if (budgetLeft < 200) {
            await save(
                'paused-quota',
                'আজকের Firestore write বাজেট শেষ ($usedToday/$kSharedDailyWriteCap) — কাল আবার নিজে চলবে/চালাও, এখান থেকেই resume হবে।',
                scope.subject);
            return;
          }
          final int offset = offsets[scope.key] ?? 0;
          final List<Map<String, dynamic>> rows =
              await fetchPage(scope, offset, 200);
          if (rows.isEmpty) {
            doneScopes.add(scope.key);
            await save('running', '${scope.subject} শেষ ✓', scope.subject);
            break;
          }
          final List<Map<String, dynamic>> docs = <Map<String, dynamic>>[];
          final Map<String, String> stemById = <String, String>{};
          for (final Map<String, dynamic> row in rows) {
            final Question q = Question.fromJson(row);
            if (q.id.isEmpty || q.stem.isEmpty) {
              skipped++;
              continue;
            }
            stemById[q.id] = q.stem;
            docs.add(<String, dynamic>{
              ...q.toJson(),
              'is_published': row['is_published'] == true,
              'is_deleted': row['is_deleted'] == true,
              'copied_from_supabase': true,
            });
          }
          if (docs.isNotEmpty) {
            final FirestoreImportResult r =
                await _firestore.importQuestions(docs);
            // Quota counter: pack migration-এর সঙ্গে ভাগ।
            final int nowUsed =
                prefs.getString(_packDayKey) == _todayPacific()
                    ? (prefs.getInt(_packWritesKey) ?? 0)
                    : 0;
            await prefs.setString(_packDayKey, _todayPacific());
            await prefs.setInt(_packWritesKey, nowUsed + r.written);
            copied += r.written;
            skipped += r.skipped;
            // Verify: Firestore থেকে ফিরিয়ে পড়ে id+stem মিল।
            final Map<String, Map<String, dynamic>> back =
                await _firestore.batchGetDocuments(
              collection: kFirestoreQuestionsCollection,
              docIds: stemById.keys.toList(),
            );
            int ok = 0;
            for (final MapEntry<String, String> e in stemById.entries) {
              final Map<String, dynamic>? doc =
                  back[FirestoreService.documentIdFor(e.key)];
              if (doc != null && '${doc['stem'] ?? ''}' == e.value) ok++;
            }
            verified += ok;
            if (ok < r.written) {
              await save(
                  'error',
                  'Verify মেলেনি: ${r.written}টির মধ্যে $okটি ফিরে পাওয়া গেছে — offset এগোনো হয়নি, আবার চালালে এই batch-ই আবার হবে। Source অক্ষত।',
                  scope.subject);
              return;
            }
          }
          offsets[scope.key] = offset + rows.length;
          await save(
              'running',
              '${scope.subject}: copy+verify চলছে… মোট $copiedটি',
              scope.subject);
          if (rows.length < 200) {
            doneScopes.add(scope.key);
            await save('running', '${scope.subject} শেষ ✓', scope.subject);
            break;
          }
          await Future<void>.delayed(Duration.zero);
        }
        if (_stopRequested) {
          await save('stopped', 'থামানো হয়েছে — আবার চালালে এখান থেকেই resume।',
              scope.subject);
          return;
        }
      }
      await save(
          'done',
          'সব copy+verify শেষ ✓ মোট $copiedটি Firestore-এও আছে। Supabase source মোছা হয়নি — সিদ্ধান্ত akter-এর।',
          '');
    } catch (e) {
      await save('error', 'থেমেছে: $e — আবার চালালে resume হবে, source অক্ষত।',
          '${s['scope'] ?? ''}');
    } finally {
      _running = false;
      await loadProgress();
    }
  }
}
