// পরিচালনার দুই database-এর হিসাব (ez): Supabase + Firestore
// পাশাপাশি — মোট / প্রকাশিত / খসড়া / লুকানো / user + জায়গা
// (ব্যবহৃত %, বাকি)। Tab যেটাই থাকুক এই হিসাব দেখাবে।
//
// গতি: আগে cache থেকে সঙ্গে সঙ্গে, তারপর background-এ নতুন
// হিসাব। কোনো database-এর পুরো প্রশ্ন টানা হয় না — Supabase-এ
// head exact-count + storage RPC, Firestore-এ aggregation
// count (document আসে না)। শুধু Firestore-এর আকারের আনুমানিক
// হিসাবের জন্য সর্বোচ্চ ২০০+১০০ document-এর নমুনা (৬ ঘণ্টা
// cache; জোর করে refresh করলে নতুন নমুনা)।
//
// অবস্থার মানে (mapping):
//  Supabase: প্রকাশিত = is_published=true ও is_deleted=false;
//    খসড়া = is_published=false ও is_deleted=false;
//    লুকানো = is_deleted=true (unpublish-এ দুটোই বসে);
//    user = profiles table-এর সংখ্যা।
//  Firestore: move করে আনা document-এ is_published/is_deleted
//    থাকে; সরাসরি JSON import-এ এই field নাও থাকতে পারে।
//    লুকানো = is_deleted=true; খসড়া = is_published=false
//    (লুকানো বাদে); প্রকাশিত = বাকি সব (is_published=true +
//    চিহ্ন-ছাড়া, সংখ্যাটা আলাদা জানানো হয়)। Firestore-এ
//    user collection নেই (login Supabase-এ) — user "—"।
//
// জায়গা: Supabase আসল সংখ্যা examelia_storage_usage RPC থেকে
// (supabase/hidden_filter_storage_setup.sql চালানো থাকলে);
// না থাকলে ভুয়া % নয়, setup-এর কথা বলা হয়। Firestore-এর
// আসল আকার app থেকে পাওয়ার API নেই (শুধু Firebase Console /
// Cloud Monitoring) — তাই নমুনা document-এর গড় আকার × মোট
// সংখ্যা = আনুমানিক, UI-তে "~" ও "আনুমানিক" লেখা থাকে।
// Login/auth এখানে ছোঁয়া হয়নি।

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';
import 'firestore_service.dart';
import 'i18n.dart';

/// এক database-এর হিসাব।
class ManagementDbStats {
  const ManagementDbStats({
    required this.total,
    required this.published,
    required this.draft,
    required this.hidden,
    required this.users,
    required this.usedBytes,
    required this.limitBytes,
    required this.fetchedAt,
    this.unmarked = 0,
    this.translations,
    this.estimated = false,
    this.storageSetupMissing = false,
    this.fileUsedBytes,
    this.questionsBytes,
    this.sampleDocs = 0,
    this.sampleFetchedAt,
    this.countsMismatch = false,
  });

  final int total;
  final int published;
  final int draft;
  final int hidden;

  /// null = এই database-এ user নেই/প্রযোজ্য নয় (Firestore)।
  final int? users;

  /// Firestore: is_published চিহ্ন ছাড়া document (প্রকাশিত ধরা)।
  final int unmarked;

  /// Firestore translations collection-এর সংখ্যা (থাকলে)।
  final int? translations;

  /// ব্যবহৃত জায়গা (byte); null = জানা যায়নি (ভুয়া নয়)।
  final num? usedBytes;
  final num limitBytes;

  /// true হলে usedBytes আনুমানিক (Firestore নমুনা থেকে)।
  final bool estimated;

  /// Supabase storage RPC/SQL setup হয়নি।
  final bool storageSetupMissing;

  /// Supabase file storage ব্যবহৃত (byte)।
  final num? fileUsedBytes;

  /// Supabase শুধু questions table-এর আকার (byte)।
  final num? questionsBytes;

  /// Firestore আকারের নমুনায় কয়টা document দেখা হয়েছে।
  final int sampleDocs;

  /// ff: নমুনার নিজের সময় — TTL এটা দিয়ে, fetchedAt দিয়ে
  /// নয় (নইলে ঘড়ি reset হয়ে নমুনা কখনো নতুন হতো না)।
  final DateTime? sampleFetchedAt;

  /// ff: আলাদা count query-র যোগফল মোটের সঙ্গে মেলেনি।
  final bool countsMismatch;

  final DateTime fetchedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'total': total,
    'published': published,
    'draft': draft,
    'hidden': hidden,
    'users': users,
    'unmarked': unmarked,
    'translations': translations,
    'usedBytes': usedBytes,
    'limitBytes': limitBytes,
    'estimated': estimated,
    'storageSetupMissing': storageSetupMissing,
    'fileUsedBytes': fileUsedBytes,
    'questionsBytes': questionsBytes,
    'sampleDocs': sampleDocs,
    'sampleFetchedAt': sampleFetchedAt?.millisecondsSinceEpoch,
    'countsMismatch': countsMismatch,
    'fetchedAt': fetchedAt.millisecondsSinceEpoch,
  };

  static ManagementDbStats? fromJson(Object? raw) {
    try {
      if (raw is! Map) return null;
      final Map<String, dynamic> j = Map<String, dynamic>.from(raw);
      int i(String k) => (j[k] as num?)?.toInt() ?? 0;
      int? ni(String k) => (j[k] as num?)?.toInt();
      // ff: অসম্পূর্ণ cache 0 দেখাবে না — cache-ই বাদ।
      if (j['total'] is! num ||
          j['published'] is! num ||
          j['draft'] is! num ||
          j['hidden'] is! num ||
          j['fetchedAt'] is! num) {
        return null;
      }
      return ManagementDbStats(
        total: i('total'),
        published: i('published'),
        draft: i('draft'),
        hidden: i('hidden'),
        users: ni('users'),
        unmarked: i('unmarked'),
        translations: ni('translations'),
        usedBytes: j['usedBytes'] as num?,
        limitBytes: (j['limitBytes'] as num?) ?? 0,
        estimated: j['estimated'] == true,
        storageSetupMissing: j['storageSetupMissing'] == true,
        fileUsedBytes: j['fileUsedBytes'] as num?,
        questionsBytes: j['questionsBytes'] as num?,
        sampleDocs: i('sampleDocs'),
        sampleFetchedAt: j['sampleFetchedAt'] is num
            ? DateTime.fromMillisecondsSinceEpoch(i('sampleFetchedAt'))
            : null,
        countsMismatch: j['countsMismatch'] == true,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(i('fetchedAt')),
      );
    } catch (_) {
      return null;
    }
  }
}

class ManagementStatsService {
  ManagementStatsService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  static const String _supabaseCacheKey = 'examelia_mgmt_stats_supabase_v1';
  static const String _firestoreCacheKey = 'examelia_mgmt_stats_firestore_v1';

  /// আগের authorCounts cache (instant দেখানোর বীজ)।
  static const String _authorCountsCacheKey = 'examelia_author_counts_v1';

  /// Supabase Free database সীমা (আগের storage card-এর একই হিসাব)।
  static const num supabaseDbLimitBytes = 500 * 1024 * 1024;

  /// Supabase Free file storage সীমা।
  static const num supabaseFileLimitBytes = 1024 * 1024 * 1024;

  /// Firestore Spark (Free) stored data সীমা 1 GiB।
  static const num firestoreLimitBytes = 1024 * 1024 * 1024;

  /// Firestore আকারের নমুনা কতক্ষণ চলবে (বারবার document টানা নয়)।
  static const Duration _sampleTtl = Duration(hours: 6);

  Future<ManagementDbStats?> _cached(String key) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      return ManagementDbStats.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(String key, ManagementDbStats stats) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(stats.toJson()));
    } catch (_) {}
  }

  /// Cache-এর Supabase হিসাব (না থাকলে আগের counts cache থেকে
  /// শুধু সংখ্যাগুলো — জায়গা তখন অজানা, background-এ আসবে)।
  Future<ManagementDbStats?> cachedSupabase() async {
    final ManagementDbStats? hit = await _cached(_supabaseCacheKey);
    if (hit != null) return hit;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_authorCountsCacheKey);
      if (raw == null || raw.isEmpty) return null;
      final Map<String, dynamic> j = Map<String, dynamic>.from(
        jsonDecode(raw) as Map,
      );
      int i(String k) => (j[k] as num?)?.toInt() ?? 0;
      // ff: মূল field না থাকলে অসম্পূর্ণ cache বাদ;
      // users না থাকলে অজানা (—), 0 নয়।
      if (j['questions'] is! num ||
          j['published'] is! num ||
          j['draft'] is! num ||
          j['deleted'] is! num) {
        return null;
      }
      return ManagementDbStats(
        total: i('questions'),
        published: i('published'),
        draft: i('draft'),
        hidden: i('deleted'),
        users: (j['users'] as num?)?.toInt(),
        usedBytes: null,
        limitBytes: supabaseDbLimitBytes,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
    } catch (_) {
      return null;
    }
  }

  Future<ManagementDbStats?> cachedFirestore() => _cached(_firestoreCacheKey);

  /// Supabase নতুন হিসাব: ৪টা head-count (authorCounts) +
  /// storage RPC পাশাপাশি। Counts ব্যর্থ হলে throw (UI cache
  /// দেখিয়ে error note দেবে); storage RPC না থাকলে সংখ্যা
  /// ঠিক থাকে, শুধু জায়গার জায়গায় setup-এর কথা।
  Future<ManagementDbStats> fetchSupabase() async {
    final Future<Map<String, int>> countsF = AuthController.instance
        .authorCounts();
    // ff: counts throw করলেও storage future-এর error
    // unhandled হবে না।
    final Future<Map<String, dynamic>?> storageF = AuthController.instance
        .authorStorageUsage()
        .catchError((Object _) => null);
    final Map<String, int> c = await countsF;
    final Map<String, dynamic>? st = await storageF;
    num? bytesOf(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');
    final ManagementDbStats stats = ManagementDbStats(
      total: c['questions'] ?? 0,
      published: c['published'] ?? 0,
      draft: c['draft'] ?? 0,
      hidden: c['deleted'] ?? 0,
      users: c['users'],
      usedBytes: st == null ? null : bytesOf(st['database_bytes']),
      limitBytes: supabaseDbLimitBytes,
      storageSetupMissing: st == null,
      fileUsedBytes: st == null ? null : bytesOf(st['storage_bytes']),
      questionsBytes: st == null ? null : bytesOf(st['questions_bytes']),
      fetchedAt: DateTime.now(),
    );
    unawaited(_save(_supabaseCacheKey, stats));
    return stats;
  }

  String get _fsBase =>
      'https://firestore.googleapis.com/v1/projects/$kFirestoreProjectId'
      '/databases/${Uri.encodeComponent(kFirestoreDatabaseId)}/documents';

  Uri _fsUri(String path, [Map<String, String>? query]) =>
      Uri.parse('$_fsBase$path').replace(
        queryParameters: <String, String>{
          'key': kFirestoreApiKey.trim(),
          ...?query,
        },
      );

  // fj audit P57: author-only Rules হলেও হিসাব চলবে —
  // FirestoreService-এর auth token এখানেও যাবে।
  Map<String, String> get _fsHeaders => <String, String>{
        'Content-Type': 'application/json',
        if (FirestoreService.authToken != null &&
            FirestoreService.authToken!.trim().isNotEmpty)
          'Authorization': 'Bearer ${FirestoreService.authToken!.trim()}',
      };

  /// Aggregation count — document আসে না, শুধু সংখ্যা।
  /// [equals] field == bool filter (খালি হলে পুরো collection)।
  Future<int> _fsCount(
    String collection, [
    Map<String, bool> equals = const <String, bool>{},
  ]) async {
    final List<Map<String, dynamic>> filters = <Map<String, dynamic>>[
      for (final MapEntry<String, bool> e in equals.entries)
        <String, dynamic>{
          'fieldFilter': <String, dynamic>{
            'field': <String, dynamic>{'fieldPath': e.key},
            'op': 'EQUAL',
            'value': <String, dynamic>{'booleanValue': e.value},
          },
        },
    ];
    final http.Response res = await _client
        .post(
          _fsUri(':runAggregationQuery'),
          headers: _fsHeaders,
          body: jsonEncode(<String, dynamic>{
            'structuredAggregationQuery': <String, dynamic>{
              'structuredQuery': <String, dynamic>{
                'from': <Map<String, dynamic>>[
                  <String, dynamic>{'collectionId': collection},
                ],
                if (filters.isNotEmpty)
                  'where': filters.length == 1
                      ? filters.first
                      : <String, dynamic>{
                          'compositeFilter': <String, dynamic>{
                            'op': 'AND',
                            'filters': filters,
                          },
                        },
              },
              'aggregations': <Map<String, dynamic>>[
                <String, dynamic>{'count': <String, dynamic>{}, 'alias': 'n'},
              ],
            },
          }),
        )
        .timeout(const Duration(seconds: 12));
    final dynamic decoded = _fsDecode(res);
    if (decoded is! List) {
      throw StateError(
        tr(
          'Firestore হিসাব পড়া যায়নি।',
          'Could not read the Firestore counts.',
        ),
      );
    }
    int total = 0;
    bool seen = false;
    for (final dynamic row in decoded) {
      if (row is! Map) continue;
      if (row['error'] != null) _fsThrow(row['error']);
      final Object? result = row['result'];
      if (result is Map) {
        final Object? fields = result['aggregateFields'];
        if (fields is Map && fields['n'] is Map) {
          final Object? v = (fields['n'] as Map)['integerValue'];
          final int? n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
          if (n != null) {
            total += n;
            seen = true;
          }
        }
      }
    }
    if (!seen) {
      throw StateError(
        tr(
          'Firestore হিসাব পড়া যায়নি।',
          'Could not read the Firestore counts.',
        ),
      );
    }
    return total;
  }

  dynamic _fsDecode(http.Response res) {
    dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } on FormatException {
      throw StateError(
        tr(
          'Firestore উত্তর পড়া যায়নি (ভাঙা JSON)।',
          'Could not read the Firestore reply (broken JSON).',
        ),
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      if (decoded is Map && decoded['error'] != null) {
        _fsThrow(decoded['error']);
      }
      throw StateError(
        tr(
          'Firestore হিসাব আসেনি (${res.statusCode})।',
          'Firestore counts failed (${res.statusCode}).',
        ),
      );
    }
    return decoded;
  }

  Never _fsThrow(Object? error) {
    String status = '';
    String message = '';
    if (error is Map) {
      status = '${error['status'] ?? ''}';
      message = '${error['message'] ?? ''}';
    }
    if (status == 'PERMISSION_DENIED') {
      throw StateError(
        tr(
          'Firestore Rules-এ পড়ার অনুমতি নেই — হিসাব দেখা যাচ্ছে না।',
          'Firestore Rules do not allow reading — counts cannot be shown.',
        ),
      );
    }
    throw StateError(
      tr(
        'Firestore হিসাব আসেনি${status.isEmpty ? '' : ' ($status)'}।'
            '${message.isEmpty ? '' : ' $message'}',
        'Firestore counts failed${status.isEmpty ? '' : ' ($status)'}.'
            '${message.isEmpty ? '' : ' $message'}',
      ),
    );
  }

  /// এক document-এর আনুমানিক stored আকার (Firestore-এর হিসাব:
  /// document নাম + field নাম/মান + 32 byte overhead)।
  int _docBytes(String name, Map<dynamic, dynamic> fields) {
    int valueBytes(Object? v) {
      if (v is! Map) return 1;
      if (v.containsKey('stringValue')) {
        return utf8.encode('${v['stringValue']}').length;
      }
      if (v.containsKey('integerValue') || v.containsKey('doubleValue')) {
        return 8;
      }
      if (v.containsKey('booleanValue') || v.containsKey('nullValue')) {
        return 1;
      }
      if (v.containsKey('timestampValue')) return 8;
      if (v.containsKey('bytesValue')) {
        return utf8.encode('${v['bytesValue']}').length * 3 ~/ 4;
      }
      if (v.containsKey('referenceValue')) {
        return utf8.encode('${v['referenceValue']}').length;
      }
      if (v.containsKey('arrayValue')) {
        final Object? values = (v['arrayValue'] as Map?)?['values'];
        if (values is List) {
          return values.fold<int>(0, (int s, Object? e) => s + valueBytes(e));
        }
        return 0;
      }
      if (v.containsKey('mapValue')) {
        final Object? inner = (v['mapValue'] as Map?)?['fields'];
        if (inner is Map) {
          int s = 0;
          inner.forEach((Object? k, Object? val) {
            s += utf8.encode('$k').length + valueBytes(val);
          });
          return s;
        }
        return 0;
      }
      if (v.containsKey('geoPointValue')) return 16;
      return utf8.encode(jsonEncode(v)).length;
    }

    int sum = utf8.encode(name).length + 32;
    fields.forEach((Object? k, Object? val) {
      sum += utf8.encode('$k').length + valueBytes(val);
    });
    return sum;
  }

  /// নমুনা: প্রথম [pageSize] document-এর গড় আকার + কয়টা দেখা
  /// হলো। ব্যর্থ হলে null (সংখ্যার হিসাব তবু চলবে)।
  Future<(double, int)?> _fsSampleAvg(String collection, int pageSize,
      {bool descending = false}) async {
    try {
      final http.Response res = await _client
          .get(
            _fsUri('/$collection', <String, String>{
              'pageSize': '$pageSize',
              if (descending) 'orderBy': '__name__ desc',
            }),
            headers: _fsHeaders,
          )
          .timeout(const Duration(seconds: 15));
      final dynamic decoded = _fsDecode(res);
      if (decoded is! Map) return null;
      final Object? docs = decoded['documents'];
      if (docs is! List || docs.isEmpty) return (0.0, 0);
      int sum = 0;
      int n = 0;
      for (final dynamic d in docs) {
        if (d is! Map) continue;
        final Object? fields = d['fields'];
        sum += _docBytes(
          '${d['name'] ?? ''}',
          fields is Map ? fields : const {},
        );
        n++;
      }
      if (n == 0) return null;
      return (sum / n, n);
    } catch (_) {
      return null;
    }
  }

  /// ff: ছড়ানো নমুনা — id ক্রমের শুরু + শেষ দুই দিক
  /// থেকে (শুধু প্রথমগুলো প্রতিনিধি নাও হতে পারে)।
  Future<(double, int)?> _fsSampleAvgSpread(
      String collection, int pageSize) async {
    final int half = pageSize ~/ 2;
    final List<(double, int)?> parts =
        await Future.wait(<Future<(double, int)?>>[
      _fsSampleAvg(collection, half),
      _fsSampleAvg(collection, pageSize - half, descending: true),
    ]);
    if (parts[0] == null && parts[1] == null) return null;
    if (parts[0] == null) return parts[1];
    if (parts[1] == null) return parts[0];
    final int n = parts[0]!.$2 + parts[1]!.$2;
    if (n == 0) return (0.0, 0);
    return ((parts[0]!.$1 * parts[0]!.$2 + parts[1]!.$1 * parts[1]!.$2) / n, n);
  }

  /// Firestore নতুন হিসাব: ৭টা aggregation count পাশাপাশি
  /// (document আসে না) + দরকার হলে আকারের নমুনা।
  /// [forceSample] = refresh চাপলে নতুন নমুনা; নইলে ৬ ঘণ্টার
  /// cache-এর আনুমানিক আকারই থাকে (document টানা হয় না)।
  Future<ManagementDbStats> fetchFirestore({bool forceSample = false}) async {
    if (!FirestoreService.isConfigured) {
      throw StateError(
        tr(FirestoreService.missingApiKeyBn, FirestoreService.missingApiKeyEn),
      );
    }
    final ManagementDbStats? cached = await cachedFirestore();
    final bool sampleFresh = cached != null &&
        cached.usedBytes != null &&
        cached.sampleFetchedAt != null &&
        DateTime.now().difference(cached.sampleFetchedAt!) < _sampleTtl;
    final bool needSample = forceSample || !sampleFresh;

    const String q = kFirestoreQuestionsCollection;
    final Future<List<int>> countsF = Future.wait(<Future<int>>[
      _fsCount(q),
      _fsCount(q, const <String, bool>{'is_deleted': true}),
      _fsCount(q, const <String, bool>{'is_published': true}),
      _fsCount(q, const <String, bool>{'is_published': false}),
      _fsCount(q, const <String, bool>{
        'is_published': true,
        'is_deleted': true,
      }),
      _fsCount(q, const <String, bool>{
        'is_published': false,
        'is_deleted': true,
      }),
      _fsCount(kFirestoreTranslationsCollection),
    ]);
    final Future<(double, int)?> qSampleF = needSample
        ? _fsSampleAvgSpread(q, 200)
        : Future<(double, int)?>.value(null);
    final Future<(double, int)?> tSampleF = needSample
        ? _fsSampleAvgSpread(kFirestoreTranslationsCollection, 100)
        : Future<(double, int)?>.value(null);

    final List<int> r = await countsF;
    final int total = r[0];
    final int hidden = r[1];
    final int publishedMarked = r[2] - r[4];
    final int draft = r[3] - r[5];
    // চিহ্ন-ছাড়া (সরাসরি JSON import) প্রকাশিত ধরা — আলাদা জানানো হয়।
    int unmarked = total - hidden - publishedMarked - draft;
    final bool countsMismatch = unmarked < 0;
    if (unmarked < 0) unmarked = 0;
    final int published = publishedMarked + unmarked;
    final int translations = r[6];

    num? usedBytes;
    int sampleDocs = 0;
    DateTime? sampleFetchedAt = cached?.sampleFetchedAt;
    if (needSample) {
      final (double, int)? qs = await qSampleF;
      final (double, int)? ts = await tSampleF;
      if (qs != null && (translations == 0 || ts != null)) {
        sampleDocs = qs.$2 + (ts?.$2 ?? 0);
        usedBytes = qs.$1 * total + (ts == null ? 0 : ts.$1 * translations);
        if (total == 0 && translations == 0) usedBytes = 0;
        sampleFetchedAt = DateTime.now();
      } else if (qs != null) {
        // ff: translations নমুনা ব্যর্থ — আকার নীরবে 0 নয়,
        // estimate অজানা; sample সময়ও পুরনোই (আবার চেষ্টা হবে)।
        usedBytes = null;
        sampleDocs = qs.$2;
      } else {
        // নমুনা আসেনি: আগের আনুমানিক থাকলে সেটাই, নইলে অজানা।
        // sampleFetchedAt পুরনোটাই — ঘড়ি reset নয়।
        usedBytes = cached?.usedBytes;
        sampleDocs = cached?.sampleDocs ?? 0;
      }
    } else {
      usedBytes = cached.usedBytes;
      sampleDocs = cached.sampleDocs;
    }

    final ManagementDbStats stats = ManagementDbStats(
      total: total,
      published: published,
      draft: draft,
      hidden: hidden,
      users: null, // Firestore-এ user collection নেই; login Supabase-এ।
      unmarked: unmarked,
      translations: translations,
      usedBytes: usedBytes,
      limitBytes: firestoreLimitBytes,
      estimated: true,
      sampleDocs: sampleDocs,
      sampleFetchedAt: sampleFetchedAt,
      countsMismatch: countsMismatch,
      fetchedAt: DateTime.now(),
    );
    unawaited(_save(_firestoreCacheKey, stats));
    return stats;
  }
}
