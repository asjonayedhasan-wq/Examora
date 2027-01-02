// fc: Supabase file storage (bucket examelia-formulas) →
// Firestore database migration loop (akter, 2026-12-30)।
//
// প্রতিদিন quota-র মধ্যে অল্প অল্প করে সব pack (সূত্র/
// grammar/passage/answers/samples/question pack) Firestore
// 'packs' collection-এ যাবে; যতক্ষণ সব না যায়, প্রতিদিন
// আবার চালালে সেখান থেকেই resume হবে (done তালিকা ফোনে
// SharedPreferences-এ থাকে)। Source file storage থেকে
// কিছু মোছা হয় না — migration শেষ না হওয়া পর্যন্ত app
// Firestore-first, না পেলে file storage fallback-এ পড়ে,
// তাই data সবসময় ঠিকঠাক show করে।
//
// Quota (Firestore free/Spark): write 20,000/day,
// read 50,000/day, stored 1 GiB। নিরাপদ বাজেট দিনে
// 15,000 write (বাকি 5,000 অন্য কাজের জন্য হাতে থাকে)।
// একটা pack file = কয়েকটা chunk document (প্রতি chunk
// ~200k অক্ষর, 1 MiB document সীমার অনেক নিচে)।

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'firestore_service.dart';

const String kFirestorePacksCollection = 'packs';

/// দিনে সর্বোচ্চ কয়টা document write (quota 20,000-এর
/// মধ্যে নিরাপদ অংশ)।
const int kPackMigrationDailyWriteBudget = 15000;

/// প্রতি chunk-এ অক্ষর (Bengali UTF-8-তে ~3 byte/অক্ষর
/// ধরলেও ~600 KB, 1 MiB সীমার নিচে)।
const int kPackChunkChars = 200000;

const String _doneKey = 'examelia_pack_migration_done_v1';
// ff #2: done এখন path -> {sig, chunks} (sig = source
// file-এর size|updated_at)। Pack update হলে sig বদলায়,
// আবার migrate হয় — আগে path মিললেই চিরকাল পুরনো copy।
const String _doneV2Key = 'examelia_pack_migration_done_v2';
const String _dayKey = 'examelia_pack_migration_day_v1';
const String _writesKey = 'examelia_pack_migration_writes_v1';
const String _autoAttemptKey = 'examelia_pack_migration_auto_attempt_v1';
const String _autoAllDoneDayKey = 'examelia_pack_migration_all_done_day_v1';
const String _progressKey = 'examelia_pack_migration_progress_v1';
const String _todayFilesKey = 'examelia_pack_migration_today_files_v1';

/// fe: পরিচালনা → Firestore tab-এ migration অগ্রগতি স্পষ্ট
/// দেখানোর snapshot। ফোনে save থাকে, তাই app আবার খুললেও
/// শেষ অবস্থা দেখা যায়; চলাকালীন live update হয়।
class PackMigrationProgress {
  const PackMigrationProgress({
    required this.totalFiles,
    required this.doneFiles,
    required this.todayFiles,
    required this.todayWrites,
    required this.status,
    required this.lastRunAt,
    required this.message,
  });
  final int totalFiles;
  final int doneFiles;
  final int todayFiles;
  final int todayWrites;

  /// never | running | done | remaining | error
  final String status;
  final DateTime? lastRunAt;

  /// থামার কারণ / error (খালি = নেই)।
  final String message;
  int get remainingFiles =>
      totalFiles > doneFiles ? totalFiles - doneFiles : 0;
  double get fraction =>
      totalFiles <= 0 ? 0 : (doneFiles / totalFiles).clamp(0, 1).toDouble();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'total': totalFiles,
        'done': doneFiles,
        'todayFiles': todayFiles,
        'todayWrites': todayWrites,
        'status': status,
        'lastRunAt': lastRunAt?.toIso8601String(),
        'message': message,
      };

  static PackMigrationProgress? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return PackMigrationProgress(
      totalFiles: (raw['total'] as num?)?.toInt() ?? 0,
      doneFiles: (raw['done'] as num?)?.toInt() ?? 0,
      todayFiles: (raw['todayFiles'] as num?)?.toInt() ?? 0,
      todayWrites: (raw['todayWrites'] as num?)?.toInt() ?? 0,
      status: '${raw['status'] ?? 'never'}',
      lastRunAt: DateTime.tryParse('${raw['lastRunAt'] ?? ''}'),
      message: '${raw['message'] ?? ''}',
    );
  }
}

/// ff #3/#23: hash+bytes একবার, isolate-এ (আগে প্রতি
/// chunk-এ পুরো pack-এর hash+encode main thread-এ হতো)।
(String, int) _packHashBytes(String json) =>
    (FirestoreService.sha256Hex(json), utf8.encode(json).length);

/// ff #23: hash যাচাই + JSON বৈধতা isolate-এ একবারে।
bool _verifyPackJson((String, String) args) {
  if (args.$2.isNotEmpty &&
      FirestoreService.sha256Hex(args.$1) != args.$2) {
    return false;
  }
  try {
    jsonDecode(args.$1);
    return true;
  } catch (_) {
    return false;
  }
}

String packChunkDocId(String path, int index) =>
    'pack_${FirestoreService.sha256Hex(path)}_$index';

class PackMigrationResult {
  const PackMigrationResult({
    required this.migratedFiles,
    required this.writesToday,
    required this.remainingFiles,
    required this.totalFiles,
    required this.stoppedReason,
  });
  final int migratedFiles;
  final int writesToday;
  final int remainingFiles;
  final int totalFiles;

  /// '' = সব শেষ; নাহলে কেন থামল (quota/আজকের বাজেট/error)।
  final String stoppedReason;
  bool get allDone => remainingFiles == 0;
}

class PackMigration {
  PackMigration({
    required this.supabaseUrl,
    required this.anonKey,
    this.bucket = 'examelia-formulas',
  });

  final String supabaseUrl;
  final String anonKey;
  final String bucket;
  final FirestoreService _firestore = FirestoreService();

  /// Auto আর manual একসাথে চললে একই pack দুবার লিখে quota
  /// নষ্ট হতো — একটাই run চলবে।
  static bool _running = false;
  static bool get isRunning => _running;

  /// UI (Firestore tab) এটা শুনে live অগ্রগতি দেখায়।
  static final ValueNotifier<PackMigrationProgress?> progress =
      ValueNotifier<PackMigrationProgress?>(null);

  static Future<PackMigrationProgress?> loadProgress() async {
    if (progress.value != null) return progress.value;
    try {
      final SharedPreferences prefs =
          await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_progressKey);
      if (raw != null && raw.isNotEmpty) {
        progress.value = PackMigrationProgress.fromJson(jsonDecode(raw));
      } else {
        // আগের version-এ শুধু done তালিকা ছিল — সেখান থেকে
        // অন্তত কত গেছে দেখাও, মোট পরের run-এ জানা যাবে।
        int done =
            (prefs.getStringList(_doneKey) ?? <String>[]).length;
        try {
          final String? rawV2 = prefs.getString(_doneV2Key);
          if (rawV2 != null && rawV2.isNotEmpty) {
            final Object? decoded = jsonDecode(rawV2);
            if (decoded is Map && decoded.length > done) {
              done = decoded.length;
            }
          }
        } catch (_) {}
        if (done > 0) {
          progress.value = PackMigrationProgress(
            totalFiles: 0,
            doneFiles: done,
            todayFiles: 0,
            todayWrites: 0,
            status: 'remaining',
            lastRunAt: null,
            message: '',
          );
        }
      }
    } catch (_) {}
    return progress.value;
  }

  static Future<void> _saveProgress(PackMigrationProgress v) async {
    progress.value = v;
    try {
      final SharedPreferences prefs =
          await SharedPreferences.getInstance();
      await prefs.setString(_progressKey, jsonEncode(v.toJson()));
    } catch (_) {}
  }

  /// fd: author login-এর পর background-এ নিজে চলবে, বোতাম
  /// চাপা লাগবে না। প্রতিদিন budget-এর মধ্যে; সব শেষ হলে
  /// সপ্তাহে একবার শুধু নতুন pack এসেছে কিনা দেখবে।
  /// ব্যর্থ হলে চুপচাপ থামবে (login/app-এ কোনো প্রভাব নয়),
  /// পরের login-এ আবার চেষ্টা (৩০ মিনিটের throttle)।
  static Future<void> autoRunInBackground({
    required String supabaseUrl,
    required String anonKey,
  }) async {
    if (_running) return;
    try {
      final SharedPreferences prefs =
          await SharedPreferences.getInstance();
      final int last = prefs.getInt(_autoAttemptKey) ?? 0;
      final int nowMs = DateTime.now().millisecondsSinceEpoch;
      if (nowMs - last < const Duration(minutes: 30).inMilliseconds) {
        return;
      }
      // hj: আগের ৭-দিনের skip বাদ — নতুন guide pack উঠলে
      // ৭ দিন আটকে থাকত। এখন ৩০ মিনিট throttle-ই যথেষ্ট;
      // সব done থাকলে run শুধু তালিকা দেখে, Firestore
      // write হয় না (quota খরচ নেই)।
      await prefs.setInt(_autoAttemptKey, nowMs);
      final PackMigrationResult r = await PackMigration(
        supabaseUrl: supabaseUrl,
        anonKey: anonKey,
      ).runDailyBatch();
      if (r.allDone && r.totalFiles > 0) {
        await prefs.setString(
            _autoAllDoneDayKey, DateTime.now().toIso8601String());
      } else {
        await prefs.remove(_autoAllDoneDayKey);
      }
    } catch (_) {
      // background কাজ — error user-কে দেখানো/আটকানো যাবে না।
    }
  }

  /// ff #7: Firestore quota দিন Pacific সময়ে reset হয় —
  /// ফোনের local তারিখে হিসাব করলে সীমানা মিলত না।
  /// America/Los_Angeles offset (DST নিয়মসহ) হাতে হিসাব।
  String _today() {
    final DateTime utc = DateTime.now().toUtc();
    // DST: মার্চের ২য় রবিবার 10:00 UTC থেকে নভেম্বরের
    // ১ম রবিবার 09:00 UTC পর্যন্ত PDT (UTC-7), নাহলে PST (-8)।
    DateTime nthSunday(int year, int month, int n, int hourUtc) {
      DateTime d = DateTime.utc(year, month, 1, hourUtc);
      final int add = (7 - d.weekday) % 7; // রবিবার = 7
      return d.add(Duration(days: add + 7 * (n - 1)));
    }

    final DateTime dstStart = nthSunday(utc.year, 3, 2, 10);
    final DateTime dstEnd = nthSunday(utc.year, 11, 1, 9);
    final int offsetHours =
        (utc.isAfter(dstStart) && utc.isBefore(dstEnd)) ? -7 : -8;
    final DateTime n = utc.add(Duration(hours: offsetHours));
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  /// Bucket-এর সব .json pack-এর path তালিকা।
  Future<List<String>> listAllPackPaths() async {
    final List<(String, String)> entries = await listAllPackEntries();
    return entries.map(((String, String) e) => e.$1).toList();
  }

  /// ff #2/#6: (path, signature) তালিকা — signature =
  /// size|updated_at, pack update ধরা পড়ে। Error গেলা
  /// হয় না: non-200 হলে throw, নাহলে অসম্পূর্ণ তালিকাকেই
  /// "সব শেষ" ধরা হতো। Prefix সীমিত parallel (8 করে),
  /// নির্দিষ্ট sort-এ pagination (বাদ/duplicate নয়)।
  Future<List<(String, String)>> listAllPackEntries() async {
    final List<String> prefixes = <String>['packs', 'periodic'];
    for (int c = 1; c <= 13; c++) {
      prefixes.addAll(<String>[
        '$c',
        'packs/$c',
        'passages/$c',
        'grammar/$c',
        'answers/$c',
        'samples/$c',
      ]);
    }
    final Map<String, String> out = <String, String>{};
    Future<void> listPrefix(String prefix) async {
      int offset = 0;
      while (true) {
        final http.Response res = await http
            .post(
              Uri.parse('$supabaseUrl/storage/v1/object/list/$bucket'),
              headers: <String, String>{
                'apikey': anonKey,
                'Content-Type': 'application/json',
              },
              body: jsonEncode(<String, dynamic>{
                'prefix': prefix,
                'limit': 1000,
                'offset': offset,
                'sortBy': <String, dynamic>{
                  'column': 'name',
                  'order': 'asc',
                },
              }),
            )
            .timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) {
          throw StateError(
              'Pack তালিকা পড়া যায়নি ($prefix, HTTP ${res.statusCode})');
        }
        final Object? decoded = jsonDecode(res.body);
        if (decoded is! List || decoded.isEmpty) break;
        for (final Object? f in decoded) {
          if (f is Map) {
            final String name = '${f['name'] ?? ''}';
            // metadata null = folder, file নয়।
            if (name.endsWith('.json') && f['metadata'] != null) {
              final Object? meta = f['metadata'];
              final Object? size = meta is Map ? meta['size'] : null;
              final String updated =
                  '${f['updated_at'] ?? (meta is Map ? meta['lastModified'] ?? '' : '')}';
              out['$prefix/$name'] = '${size ?? ''}|$updated';
            }
          }
        }
        // ff #6: added==0 হলেও থামা নয় — প্রথম 1000 entry
        // folder/non-JSON হলে পরের আসল file বাদ যেত।
        if (decoded.length < 1000) break;
        offset += decoded.length;
      }
    }

    for (int i = 0; i < prefixes.length; i += 8) {
      final int end = i + 8 > prefixes.length ? prefixes.length : i + 8;
      await Future.wait<void>(
          prefixes.sublist(i, end).map(listPrefix));
    }
    final List<(String, String)> entries = out.entries
        .map((MapEntry<String, String> e) => (e.key, e.value))
        .toList()
      ..sort(((String, String) a, (String, String) b) =>
          a.$1.compareTo(b.$1));
    return entries;
  }

  /// আজকের বাজেটের মধ্যে যতটা যায় migrate করো। আবার
  /// চালালে done বাদ দিয়ে বাকি থেকে শুরু (resumable)।
  /// সব শেষ না হওয়া পর্যন্ত প্রতিদিন একবার চালালেই চলবে।
  Future<PackMigrationResult> runDailyBatch({
    int dailyBudget = kPackMigrationDailyWriteBudget,
    void Function(int doneFiles, int totalFiles)? onProgress,
  }) async {
    if (_running) {
      return const PackMigrationResult(
        migratedFiles: 0,
        writesToday: 0,
        remainingFiles: -1,
        totalFiles: 0,
        stoppedReason: 'Migration ইতিমধ্যে চলছে',
      );
    }
    _running = true;
    try {
      return await _runDailyBatchInner(
          dailyBudget: dailyBudget, onProgress: onProgress);
    } catch (e) {
      final PackMigrationProgress? old = progress.value;
      await _saveProgress(PackMigrationProgress(
        totalFiles: old?.totalFiles ?? 0,
        doneFiles: old?.doneFiles ?? 0,
        todayFiles: old?.todayFiles ?? 0,
        todayWrites: old?.todayWrites ?? 0,
        status: 'error',
        lastRunAt: DateTime.now(),
        message: '$e',
      ));
      rethrow;
    } finally {
      _running = false;
    }
  }

  Future<PackMigrationResult> _runDailyBatchInner({
    int dailyBudget = kPackMigrationDailyWriteBudget,
    void Function(int doneFiles, int totalFiles)? onProgress,
  }) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    // ff #2: done v2 (path -> {sig, chunks}); পুরনো v1
    // তালিকার path-গুলোর sig জানা নেই — প্রথম run-এ
    // বর্তমান sig-ই baseline ধরা হয় (সব pack আবার লিখে
    // quota পোড়ানো নয়), এরপরের update ধরা পড়বে।
    final Map<String, (String, int)> done = <String, (String, int)>{};
    try {
      final String? rawV2 = prefs.getString(_doneV2Key);
      if (rawV2 != null && rawV2.isNotEmpty) {
        final Object? decoded = jsonDecode(rawV2);
        if (decoded is Map) {
          decoded.forEach((Object? k, Object? v) {
            if (v is Map) {
              done['$k'] = (
                '${v['sig'] ?? ''}',
                (v['chunks'] as num?)?.toInt() ?? 0,
              );
            }
          });
        }
      }
    } catch (_) {}
    final Set<String> legacyDone =
        (prefs.getStringList(_doneKey) ?? <String>[]).toSet();
    int writesToday = 0;
    int todayFiles = 0;
    if (prefs.getString(_dayKey) == _today()) {
      writesToday = prefs.getInt(_writesKey) ?? 0;
      todayFiles = prefs.getInt(_todayFilesKey) ?? 0;
    }
    Future<void> persistDone() async {
      await prefs.setString(
          _doneV2Key,
          jsonEncode(<String, dynamic>{
            for (final MapEntry<String, (String, int)> e in done.entries)
              e.key: <String, dynamic>{'sig': e.value.$1, 'chunks': e.value.$2},
          }));
      await prefs.setString(_dayKey, _today());
      await prefs.setInt(_writesKey, writesToday);
      await prefs.setInt(_todayFilesKey, todayFiles);
    }

    final List<(String, String)> entries = await listAllPackEntries();
    final List<String> all =
        entries.map(((String, String) e) => e.$1).toList();
    final Map<String, String> sigByPath = <String, String>{
      for (final (String, String) e in entries) e.$1: e.$2,
    };
    // Legacy baseline adoption (উপরে মন্তব্য)।
    bool adopted = false;
    for (final String path in legacyDone) {
      if (!done.containsKey(path) && sigByPath.containsKey(path)) {
        done[path] = (sigByPath[path]!, 0);
        adopted = true;
      }
    }
    if (adopted) await persistDone();
    bool isDoneCurrent(String path) =>
        done[path] != null && done[path]!.$1 == sigByPath[path];
    final List<String> remaining =
        all.where((String p) => !isDoneCurrent(p)).toList();
    int migrated = 0;
    String stopped = '';
    bool stoppedIsError = false;
    // ff #8: পরপর download fail = network-ই নেই ধরে batch
    // থামাও — আগে প্রতিটা pack-এ 60s করে ঘণ্টা চলত।
    int consecutiveDownloadFails = 0;
    Future<void> snapshot(String status, String message) =>
        _saveProgress(PackMigrationProgress(
          totalFiles: all.length,
          doneFiles: all.length - remaining.length + migrated,
          todayFiles: todayFiles,
          todayWrites: writesToday,
          status: status,
          lastRunAt: DateTime.now(),
          message: message,
        ));
    await snapshot(remaining.isEmpty ? 'done' : 'running', '');
    for (final String path in remaining) {
      if (writesToday >= dailyBudget) {
        stopped = 'আজকের বাজেট শেষ ($dailyBudget write), কাল আবার চলবে';
        break;
      }
      final String? json = await _download(path);
      if (json == null || json.isEmpty) {
        consecutiveDownloadFails++;
        stopped = '$path নামানো যায়নি, পরে আবার চেষ্টা হবে';
        stoppedIsError = true;
        if (consecutiveDownloadFails >= 3) {
          stopped = 'পরপর ৩টা pack নামানো যায়নি (network?), পরে আবার চলবে';
          break;
        }
        continue;
      }
      consecutiveDownloadFails = 0;
      // hj guide pack: chunk migration-এর পাশাপাশি প্রশ্নগুলো
      // Firestore questions_new-এও serially উঠবে (id একই,
      // replace-safe; pack file storage-এ fallback থাকবে)।
      // Budget-এ না ধরলে পুরো pack-টাই কাল যাবে — অর্ধেক নয়।
      List<Map<String, dynamic>> guideQuestions =
          <Map<String, dynamic>>[];
      if (path.contains('/guide-') && path.endsWith('.json')) {
        try {
          final dynamic decoded = jsonDecode(json);
          if (decoded is Map &&
              '${decoded['type'] ?? ''}' == 'guide_questions' &&
              decoded['questions'] is List) {
            guideQuestions = <Map<String, dynamic>>[
              for (final dynamic e in decoded['questions'] as List<dynamic>)
                if (e is Map)
                  <String, dynamic>{
                    ...Map<String, dynamic>.from(e),
                    if ('${e['stem'] ?? ''}'.trim().isEmpty &&
                        '${e['question'] ?? ''}'.trim().isNotEmpty)
                      'stem': e['question'],
                  },
            ];
          }
        } catch (_) {
          guideQuestions = <Map<String, dynamic>>[];
        }
      }
      final List<String> chunks = _chunk(json);
      final int oldChunks = done[path]?.$2 ?? 0;
      final int extraDeletes =
          oldChunks > chunks.length ? oldChunks - chunks.length : 0;
      if (writesToday +
              chunks.length +
              extraDeletes +
              guideQuestions.length >
          dailyBudget) {
        stopped = 'আজকের বাজেটে $path ধরবে না, কাল যাবে';
        break;
      }
      // ff #3: hash/bytes একবার, isolate-এ।
      final (String hash, int bytes) = await compute(_packHashBytes, json);
      // ff #7: commit-প্রতি সফল write সঙ্গে সঙ্গে হিসাবে —
      // partial fail হলেও খরচ হওয়া write গোনা থাকে।
      int countedThisPack = 0;
      void countWrites(int doneCount, int totalCount) {
        final int delta = doneCount - countedThisPack;
        if (delta <= 0) return;
        countedThisPack = doneCount;
        writesToday += delta;
        // হিসাব disk-এও — kill হলেও quota হিসাব হারাবে না।
        prefs.setString(_dayKey, _today());
        prefs.setInt(_writesKey, writesToday);
      }

      try {
        final FirestoreImportResult r = await _firestore.importDocuments(
          collection: kFirestorePacksCollection,
          documents: <Map<String, dynamic>>[
            for (int i = 0; i < chunks.length; i++)
              <String, dynamic>{
                'id': packChunkDocId(path, i),
                'path': path,
                'chunkIndex': i,
                'chunkCount': chunks.length,
                'bytes': bytes,
                'hash': hash,
                'data': chunks[i],
              },
          ],
          idOf: (Map<String, dynamic> d) => '${d['id']}',
          onProgress: countWrites,
        );
        if (r.written != chunks.length) {
          stopped = '$path পুরো লেখা যায়নি (${r.written}/${chunks.length})';
          stoppedIsError = true;
          await persistDone();
          break;
        }
        // hj: guide প্রশ্ন questions_new-এ (একই budget হিসাব)।
        if (guideQuestions.isNotEmpty) {
          int countedGuide = 0;
          final FirestoreImportResult gr =
              await _firestore.importQuestions(
            guideQuestions,
            onProgress: (int doneCount, int totalCount) {
              writesToday += doneCount - countedGuide;
              countedGuide = doneCount;
              prefs.setString(_dayKey, _today());
              prefs.setInt(_writesKey, writesToday);
            },
          );
          if (gr.written != guideQuestions.length) {
            stopped =
                '$path guide প্রশ্ন পুরো ওঠেনি (${gr.written}/${guideQuestions.length})';
            stoppedIsError = true;
            await persistDone();
            break;
          }
        }
        // ff #2: নতুন version ছোট হলে পুরনো বাড়তি chunk
        // মুছো — নাহলে storage/quota অপচয় + মিশ্র pack ঝুঁকি।
        if (extraDeletes > 0) {
          int countedDeletes = 0;
          await _firestore.deleteDocuments(
            collection: kFirestorePacksCollection,
            docIds: <String>[
              for (int i = chunks.length; i < oldChunks; i++)
                packChunkDocId(path, i),
            ],
            onProgress: (int doneCount, int totalCount) {
              writesToday += doneCount - countedDeletes;
              countedDeletes = doneCount;
              prefs.setInt(_writesKey, writesToday);
            },
          );
        }
      } on FirestoreException catch (e) {
        // 429/quota হলে আজ থামো, কাল resume — data হারাবে না,
        // file storage fallback তো আছেই।
        stopped = e.retryable
            ? 'Firestore quota/সাময়িক সমস্যা, কাল আবার চলবে'
            : 'Firestore error: ${e.message}';
        stoppedIsError = true;
        await persistDone();
        break;
      }
      migrated++;
      todayFiles++;
      done[path] = (sigByPath[path] ?? '', chunks.length);
      _packCache.remove(path);
      await persistDone();
      await snapshot('running', '');
      onProgress?.call(
          all.where(isDoneCurrent).length, all.length);
    }
    final int remainingAfter =
        all.where((String p) => !isDoneCurrent(p)).length;
    await snapshot(
      remainingAfter == 0
          ? 'done'
          : (stoppedIsError ? 'error' : 'remaining'),
      remainingAfter == 0 ? '' : stopped,
    );
    return PackMigrationResult(
      migratedFiles: migrated,
      writesToday: writesToday,
      remainingFiles: remainingAfter,
      totalFiles: all.length,
      stoppedReason: remainingAfter == 0 ? '' : stopped,
    );
  }

  Future<String?> _download(String path) async {
    try {
      final http.Response res = await http.get(
        Uri.parse('$supabaseUrl/storage/v1/object/public/$bucket/$path'),
        headers: <String, String>{'apikey': anonKey},
      ).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
      return utf8.decode(res.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  static List<String> _chunk(String s) {
    final List<String> out = <String>[];
    int i = 0;
    while (i < s.length) {
      int end = i + kPackChunkChars > s.length ? s.length : i + kPackChunkChars;
      // ff #23: surrogate pair-এর মাঝখানে কাটা নয় — সীমানা
      // এক code unit পেছাও (lone surrogate chunk Firestore
      // reject করত / hash মিলত না)।
      if (end < s.length && end > i + 1) {
        final int before = s.codeUnitAt(end - 1);
        final int after = s.codeUnitAt(end);
        if (before >= 0xD800 &&
            before <= 0xDBFF &&
            after >= 0xDC00 &&
            after <= 0xDFFF) {
          end--;
        }
      }
      out.add(s.substring(i, end));
      i = end;
    }
    return out.isEmpty ? <String>[''] : out;
  }

  // ff #4: pack memory cache (path -> (json, সময়)) —
  // প্রতি fetch-এ আবার সব chunk read নয়। ১০ মিনিট TTL,
  // সর্বোচ্চ ২০টা pack (বড় pack-এ memory চাপ নয় বলে
  // 2MB-এর বড় pack cache হয় না)।
  static final Map<String, (String, DateTime)> _packCache =
      <String, (String, DateTime)>{};

  /// Firestore থেকে pack পড়া (read path)। না থাকলে/ভাঙা
  /// হলে null — caller file storage fallback-এ যাবে।
  Future<String?> fetchPack(String path) async {
    try {
      final (String, DateTime)? hit = _packCache[path];
      if (hit != null &&
          DateTime.now().difference(hit.$2) <
              const Duration(minutes: 10)) {
        // LRU: ছোঁয়া entry শেষে।
        _packCache.remove(path);
        _packCache[path] = hit;
        return hit.$1;
      }
      final Map<String, dynamic>? first = await _firestore.getDocument(
          kFirestorePacksCollection, packChunkDocId(path, 0));
      if (first == null) return null;
      final int count = (first['chunkCount'] as num?)?.toInt() ?? 0;
      if (count <= 0 || count > 1000) return null;
      final StringBuffer buf = StringBuffer('${first['data'] ?? ''}');
      if (count > 1) {
        // ff #4: বাকি chunk এক batchGet-এ (আগে sequential
        // N+1, প্রতি chunk-এ retry+30s timeout)।
        final Map<String, Map<String, dynamic>> parts =
            await _firestore.batchGetDocuments(
          collection: kFirestorePacksCollection,
          docIds: <String>[
            for (int i = 1; i < count; i++) packChunkDocId(path, i),
          ],
          rawDocIds: true,
        );
        for (int i = 1; i < count; i++) {
          final Map<String, dynamic>? part =
              parts[packChunkDocId(path, i)];
          if (part == null) return null; // অর্ধেক pack নয়
          buf.write('${part['data'] ?? ''}');
        }
      }
      final String json = buf.toString();
      final String wantHash = '${first['hash'] ?? ''}';
      // ff #23: hash+JSON যাচাই isolate-এ, main thread-এ নয়।
      final bool ok = await compute(_verifyPackJson, (json, wantHash));
      if (!ok) return null; // মিশ্র/ভাঙা — fallback-ই নিরাপদ
      if (json.length <= 2 * 1024 * 1024) {
        _packCache[path] = (json, DateTime.now());
        while (_packCache.length > 20) {
          _packCache.remove(_packCache.keys.first);
        }
      }
      return json;
    } catch (_) {
      return null;
    }
  }
}
