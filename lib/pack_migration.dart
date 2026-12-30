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
const String _dayKey = 'examelia_pack_migration_day_v1';
const String _writesKey = 'examelia_pack_migration_writes_v1';
const String _autoAttemptKey = 'examelia_pack_migration_auto_attempt_v1';
const String _autoAllDoneDayKey = 'examelia_pack_migration_all_done_day_v1';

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
      final String? allDoneDay = prefs.getString(_autoAllDoneDayKey);
      if (allDoneDay != null) {
        final DateTime? d = DateTime.tryParse(allDoneDay);
        if (d != null &&
            DateTime.now().difference(d) < const Duration(days: 7)) {
          return; // সব শেষ, নতুন pack সপ্তাহে একবার দেখলেই চলবে
        }
      }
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

  String _today() {
    final DateTime n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  /// Bucket-এর সব .json pack-এর path তালিকা। জানা folder
  /// গুলো ধরে list করা হয় (সূত্র class folder, packs/,
  /// passages/, grammar/, answers/, samples/, periodic/)।
  Future<List<String>> listAllPackPaths() async {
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
    final Set<String> out = <String>{};
    for (final String prefix in prefixes) {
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
              }),
            )
            .timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) break;
        final Object? decoded = jsonDecode(res.body);
        if (decoded is! List || decoded.isEmpty) break;
        int added = 0;
        for (final Object? f in decoded) {
          if (f is Map) {
            final String name = '${f['name'] ?? ''}';
            // metadata null = folder, file নয়।
            if (name.endsWith('.json') && f['metadata'] != null) {
              if (out.add('$prefix/$name')) added++;
            }
          }
        }
        if (decoded.length < 1000 || added == 0) break;
        offset += decoded.length;
      }
    }
    return out.toList()..sort();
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
    } finally {
      _running = false;
    }
  }

  Future<PackMigrationResult> _runDailyBatchInner({
    int dailyBudget = kPackMigrationDailyWriteBudget,
    void Function(int doneFiles, int totalFiles)? onProgress,
  }) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Set<String> done =
        (prefs.getStringList(_doneKey) ?? <String>[]).toSet();
    int writesToday = 0;
    if (prefs.getString(_dayKey) == _today()) {
      writesToday = prefs.getInt(_writesKey) ?? 0;
    }
    final List<String> all = await listAllPackPaths();
    final List<String> remaining =
        all.where((String p) => !done.contains(p)).toList();
    int migrated = 0;
    String stopped = '';
    for (final String path in remaining) {
      if (writesToday >= dailyBudget) {
        stopped = 'আজকের বাজেট শেষ ($dailyBudget write), কাল আবার চলবে';
        break;
      }
      final String? json = await _download(path);
      if (json == null || json.isEmpty) {
        stopped = '$path নামানো যায়নি, পরে আবার চেষ্টা হবে';
        continue;
      }
      final List<String> chunks = _chunk(json);
      if (writesToday + chunks.length > dailyBudget) {
        stopped = 'আজকের বাজেটে $path ধরবে না, কাল যাবে';
        break;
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
                'bytes': utf8.encode(json).length,
                'hash': FirestoreService.sha256Hex(json),
                'data': chunks[i],
              },
          ],
          idOf: (Map<String, dynamic> d) => '${d['id']}',
        );
        if (r.written != chunks.length) {
          stopped = '$path পুরো লেখা যায়নি (${r.written}/${chunks.length})';
          break;
        }
      } on FirestoreException catch (e) {
        // 429/quota হলে আজ থামো, কাল resume — data হারাবে না,
        // file storage fallback তো আছেই।
        stopped = e.retryable
            ? 'Firestore quota/সাময়িক সমস্যা, কাল আবার চলবে'
            : 'Firestore error: ${e.message}';
        break;
      }
      writesToday += chunks.length;
      migrated++;
      done.add(path);
      await prefs.setStringList(_doneKey, done.toList());
      await prefs.setString(_dayKey, _today());
      await prefs.setInt(_writesKey, writesToday);
      onProgress?.call(done.length, all.length);
    }
    final int remainingAfter =
        all.where((String p) => !done.contains(p)).length;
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
    for (int i = 0; i < s.length; i += kPackChunkChars) {
      final int end =
          i + kPackChunkChars > s.length ? s.length : i + kPackChunkChars;
      out.add(s.substring(i, end));
    }
    return out.isEmpty ? <String>[''] : out;
  }

  /// Firestore থেকে pack পড়া (read path)। না থাকলে/ভাঙা
  /// হলে null — caller file storage fallback-এ যাবে।
  Future<String?> fetchPack(String path) async {
    try {
      final Map<String, dynamic>? first = await _firestore.getDocument(
          kFirestorePacksCollection, packChunkDocId(path, 0));
      if (first == null) return null;
      final int count = (first['chunkCount'] as num?)?.toInt() ?? 0;
      if (count <= 0 || count > 1000) return null;
      final StringBuffer buf = StringBuffer('${first['data'] ?? ''}');
      for (int i = 1; i < count; i++) {
        final Map<String, dynamic>? part = await _firestore.getDocument(
            kFirestorePacksCollection, packChunkDocId(path, i));
        if (part == null) return null; // অর্ধেক pack নয়
        buf.write('${part['data'] ?? ''}');
      }
      final String json = buf.toString();
      final String wantHash = '${first['hash'] ?? ''}';
      if (wantHash.isNotEmpty &&
          FirestoreService.sha256Hex(json) != wantHash) {
        return null; // মিশ্র/ভাঙা — fallback-ই নিরাপদ
      }
      jsonDecode(json); // ভাঙা JSON হলে throw → null
      return json;
    } catch (_) {
      return null;
    }
  }
}
