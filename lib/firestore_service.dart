// Firestore (REST) — পরিচালনার Firestore tab-এর জন্য।
//
// Login/auth এখানে ছোঁয়া হয়নি: Supabase login আগের মতোই।
// Firestore-এ লেখা/পড়া REST দিয়ে হয়; তার জন্য দুটো জিনিস লাগবে —
//   ১) নিচের kFirestoreApiKey-তে Firebase project-এর Web API key
//      (Firebase Console → Project settings → General → Web API Key)।
//      ek round-এ akter-এর দেওয়া আসল key বসানো হয়েছে।
//   ২) Firestore Security Rules-এ questions_new / translations
//      collection-এ লেখা/পড়ার অনুমতি। শুধু API key থাকলেই হবে না —
//      rules বন্ধ থাকলে Firestore 403 PERMISSION_DENIED দেবে।
//      (API key গোপন জিনিস নয়, কিন্তু rules খুলে দিলে যে কেউ লিখতে
//      পারবে — তাই rules সাবধানে, সম্ভব হলে Firebase Auth দিয়ে।)

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Firebase project id।
const String kFirestoreProjectId = 'examelia';

/// Firestore database id — সাধারণত '(default)'।
const String kFirestoreDatabaseId = '(default)';

/// Firebase Web API key — akter Firebase Console থেকে দিয়েছেন
/// (2026-12-30, ek round)। এটি গোপন secret নয়; আসল সুরক্ষা
/// Firestore Security Rules-এ।
const String kFirestoreApiKey = 'AIzaSyD1jUSUGeg1WWOp9Gif8ZiFD2ipWopXQ9w';

/// প্রশ্নের collection।
const String kFirestoreQuestionsCollection = 'questions_new';

/// Translation-এর collection।
const String kFirestoreTranslationsCollection = 'translations';

class FirestoreException implements Exception {
  FirestoreException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// এক batch commit-এর ফলাফল।
class FirestoreImportResult {
  const FirestoreImportResult({
    required this.written,
    required this.skipped,
    required this.duplicateIds,
  });
  final int written;
  final int skipped;
  final int duplicateIds;
}

class FirestoreService {
  FirestoreService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static bool get isConfigured => kFirestoreApiKey.trim().isNotEmpty;

  /// API key না থাকলে দেখানোর স্পষ্ট বার্তা (বাংলা, English)।
  static const String missingApiKeyBn =
      'Firestore API key বসানো হয়নি — lib/firestore_service.dart-এর '
      'kFirestoreApiKey-তে Firebase Console-এর Web API Key বসাতে হবে। '
      'তার আগে Firestore import/fetch চলবে না।';
  static const String missingApiKeyEn =
      'Firestore API key is not set — put the Firebase Console Web API '
      'Key into kFirestoreApiKey in lib/firestore_service.dart. '
      'Firestore import/fetch will not work before that.';

  String get _base =>
      'https://firestore.googleapis.com/v1/projects/$kFirestoreProjectId'
      '/databases/${Uri.encodeComponent(kFirestoreDatabaseId)}/documents';

  void _requireConfigured() {
    if (!isConfigured) {
      throw FirestoreException(missingApiKeyBn);
    }
  }

  Map<String, String> get _headers => <String, String>{
        'Content-Type': 'application/json',
      };

  Uri _uri(String path, [Map<String, String>? query]) {
    return Uri.parse('$_base$path').replace(queryParameters: <String, String>{
      'key': kFirestoreApiKey.trim(),
      ...?query,
    });
  }

  /// Firestore document id: '/' থাকতে পারে না, '.'/'..' চলবে না।
  /// আসল id document-এর ভেতরে field হিসেবেই থাকে, তাই বদলালেও
  /// তথ্য হারায় না।
  static String documentIdFor(String rawId) {
    String id = rawId.trim().replaceAll('/', '_');
    if (id.isEmpty || id == '.' || id == '..') id = '_$id';
    // Firestore id সর্বোচ্চ 1500 byte; বেশি লম্বা হলে কেটে hash যোগ।
    if (utf8.encode(id).length > 1400) {
      id = '${id.substring(0, 600)}_${_fnvHash(rawId)}';
    }
    return id;
  }

  static String _fnvHash(String s) {
    int hash = 0x811c9dc5;
    for (final int b in utf8.encode(s)) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// JSON মান → Firestore REST Value।
  static Map<String, dynamic> encodeValue(Object? v) {
    if (v == null) return <String, dynamic>{'nullValue': null};
    if (v is bool) return <String, dynamic>{'booleanValue': v};
    if (v is int) return <String, dynamic>{'integerValue': '$v'};
    if (v is num) {
      final double d = v.toDouble();
      if (d.isNaN || d.isInfinite) {
        return <String, dynamic>{'stringValue': '$v'};
      }
      return <String, dynamic>{'doubleValue': d};
    }
    if (v is String) return <String, dynamic>{'stringValue': v};
    if (v is List) {
      return <String, dynamic>{
        'arrayValue': <String, dynamic>{
          'values': v.map(encodeValue).toList(),
        },
      };
    }
    if (v is Map) {
      return <String, dynamic>{
        'mapValue': <String, dynamic>{
          'fields': <String, dynamic>{
            for (final MapEntry<dynamic, dynamic> e in v.entries)
              '${e.key}': encodeValue(e.value),
          },
        },
      };
    }
    return <String, dynamic>{'stringValue': '$v'};
  }

  /// Firestore REST Value → JSON মান।
  static Object? decodeValue(Object? v) {
    if (v is! Map) return null;
    final Map<dynamic, dynamic> m = v;
    if (m.containsKey('nullValue')) return null;
    if (m.containsKey('booleanValue')) return m['booleanValue'];
    if (m.containsKey('integerValue')) {
      return int.tryParse('${m['integerValue']}') ?? m['integerValue'];
    }
    if (m.containsKey('doubleValue')) {
      final Object? d = m['doubleValue'];
      return d is num ? d.toDouble() : double.tryParse('$d');
    }
    if (m.containsKey('stringValue')) return m['stringValue'];
    if (m.containsKey('timestampValue')) return m['timestampValue'];
    if (m.containsKey('arrayValue')) {
      final Object? arr = m['arrayValue'];
      final Object? values = arr is Map ? arr['values'] : null;
      if (values is List) return values.map(decodeValue).toList();
      return <Object?>[];
    }
    if (m.containsKey('mapValue')) {
      final Object? mv = m['mapValue'];
      final Object? fields = mv is Map ? mv['fields'] : null;
      if (fields is Map) {
        return <String, dynamic>{
          for (final MapEntry<dynamic, dynamic> e in fields.entries)
            '${e.key}': decodeValue(e.value),
        };
      }
      return <String, dynamic>{};
    }
    return null;
  }

  static Map<String, dynamic> _decodeDocument(Map<dynamic, dynamic> doc) {
    final Object? fields = doc['fields'];
    final Map<String, dynamic> out = <String, dynamic>{};
    if (fields is Map) {
      for (final MapEntry<dynamic, dynamic> e in fields.entries) {
        out['${e.key}'] = decodeValue(e.value);
      }
    }
    // Document-এর নিজের id (path-এর শেষ অংশ) — field-এ id না
    // থাকলে এটাই id হিসেবে ধরা যাবে।
    final String name = '${doc['name'] ?? ''}';
    if (name.isNotEmpty) {
      out['_docId'] = name.split('/').last;
    }
    return out;
  }

  FirestoreException _errorFrom(http.Response res) {
    String detail = '';
    String status = '';
    try {
      final dynamic decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['error'] is Map) {
        final Map<dynamic, dynamic> err = decoded['error'] as Map;
        detail = '${err['message'] ?? ''}';
        status = '${err['status'] ?? ''}';
      }
    } catch (_) {
      // body JSON না হলে নিচের সাধারণ বার্তাই যাবে।
    }
    final StringBuffer msg = StringBuffer(
        'Firestore error ${res.statusCode}${status.isEmpty ? '' : ' ($status)'}');
    if (detail.isNotEmpty) msg.write(': $detail');
    if (res.statusCode == 403 || status == 'PERMISSION_DENIED') {
      msg.write(' — Firestore Security Rules-এ এই collection-এ লেখা/পড়ার '
          'অনুমতি নেই। Firebase Console → Firestore → Rules দেখো।');
    } else if (res.statusCode == 400 &&
        detail.toLowerCase().contains('api key')) {
      msg.write(' — API key ভুল/অচল মনে হচ্ছে। kFirestoreApiKey আবার দেখো।');
    } else if (res.statusCode == 404) {
      msg.write(' — project/database/collection পাওয়া যায়নি। projectId '
          '($kFirestoreProjectId) আর database ($kFirestoreDatabaseId) দেখো।');
    }
    return FirestoreException(msg.toString(), statusCode: res.statusCode);
  }

  /// এক collection-এ অনেক document একসাথে লেখা (batch commit)।
  /// একই id আবার দিলে আগের document বদলে যাবে (upsert), duplicate
  /// হবে না। Firestore-এর সীমা: এক commit-এ সর্বোচ্চ 500 write —
  /// এখানে 200 করে, আর payload বড় হলে আরও ছোট ভাগে পাঠানো হয়।
  Future<FirestoreImportResult> importDocuments({
    required String collection,
    required List<Map<String, dynamic>> documents,
    required String Function(Map<String, dynamic> doc) idOf,
    void Function(int done, int total)? onProgress,
  }) async {
    _requireConfigured();
    final List<Map<String, dynamic>> writes = <Map<String, dynamic>>[];
    final Set<String> seen = <String>{};
    int skipped = 0;
    int duplicates = 0;
    for (final Map<String, dynamic> doc in documents) {
      final String rawId = idOf(doc).trim();
      if (rawId.isEmpty) {
        skipped++;
        continue;
      }
      final String docId = documentIdFor(rawId);
      if (!seen.add(docId)) duplicates++;
      writes.add(<String, dynamic>{
        'update': <String, dynamic>{
          'name': 'projects/$kFirestoreProjectId/databases/'
              '$kFirestoreDatabaseId/documents/$collection/$docId',
          'fields': <String, dynamic>{
            for (final MapEntry<String, dynamic> e in doc.entries)
              e.key: encodeValue(e.value),
          },
        },
      });
    }
    if (writes.isEmpty) {
      return FirestoreImportResult(
          written: 0, skipped: skipped, duplicateIds: duplicates);
    }

    int done = 0;
    int start = 0;
    while (start < writes.length) {
      // 200 write / ~7 MB — যেটা আগে পূর্ণ হয় সেখানেই ভাগ।
      int end = start;
      int bytes = 0;
      while (end < writes.length && end - start < 200) {
        final int size = utf8.encode(jsonEncode(writes[end])).length;
        if (end > start && bytes + size > 7 * 1024 * 1024) break;
        bytes += size;
        end++;
      }
      final List<Map<String, dynamic>> chunk = writes.sublist(start, end);
      final http.Response res = await _client
          .post(
            _uri(':commit'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{'writes': chunk}),
          )
          .timeout(const Duration(seconds: 120));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw _errorFrom(res);
      }
      done += chunk.length;
      onProgress?.call(done, writes.length);
      start = end;
    }
    return FirestoreImportResult(
        written: done, skipped: skipped, duplicateIds: duplicates);
  }

  /// প্রশ্ন import → questions_new collection। id field-ই document id;
  /// id না থাকলে সেই প্রশ্ন বাদ (skipped হিসাবে জানানো হয়)।
  Future<FirestoreImportResult> importQuestions(
    List<Map<String, dynamic>> questions, {
    void Function(int done, int total)? onProgress,
  }) {
    return importDocuments(
      collection: kFirestoreQuestionsCollection,
      documents: questions,
      idOf: (Map<String, dynamic> q) => '${q['id'] ?? ''}',
      onProgress: onProgress,
    );
  }

  /// Translation import → translations collection। id/key field থাকলে
  /// সেটাই document id; না থাকলে source/en/bn লেখা থেকে স্থির hash id
  /// (একই লেখা আবার দিলে একই document বদলাবে, duplicate নয়)।
  Future<FirestoreImportResult> importTranslations(
    List<Map<String, dynamic>> translations, {
    void Function(int done, int total)? onProgress,
  }) {
    return importDocuments(
      collection: kFirestoreTranslationsCollection,
      documents: translations,
      idOf: (Map<String, dynamic> t) {
        final String id = '${t['id'] ?? t['key'] ?? ''}'.trim();
        if (id.isNotEmpty) return id;
        final String basis =
            '${t['source'] ?? t['en'] ?? t['english'] ?? t['bn'] ?? t['bangla'] ?? ''}'
                .trim();
        return basis.isEmpty ? '' : 'tr_${_fnvHash(basis)}';
      },
      onProgress: onProgress,
    );
  }

  /// এক collection থেকে document আনা (page ধরে, সর্বোচ্চ [limit])।
  Future<List<Map<String, dynamic>>> fetchDocuments({
    required String collection,
    int limit = 1000,
  }) async {
    _requireConfigured();
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    String? pageToken;
    while (out.length < limit) {
      final int pageSize = limit - out.length > 300 ? 300 : limit - out.length;
      final http.Response res = await _client
          .get(
            _uri('/$collection', <String, String>{
              'pageSize': '$pageSize',
              if (pageToken != null && pageToken.isNotEmpty)
                'pageToken': pageToken,
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 60));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw _errorFrom(res);
      }
      final dynamic decoded = jsonDecode(res.body);
      if (decoded is! Map) break;
      final Object? docs = decoded['documents'];
      if (docs is List) {
        for (final Object? d in docs) {
          if (d is Map) out.add(_decodeDocument(d));
        }
      }
      pageToken = decoded['nextPageToken'] as String?;
      if (pageToken == null || pageToken.isEmpty) break;
      if (docs is! List || docs.isEmpty) break;
    }
    return out;
  }

  /// Translation fetch → translations collection থেকে।
  Future<List<Map<String, dynamic>>> fetchTranslations({int limit = 1000}) {
    return fetchDocuments(
        collection: kFirestoreTranslationsCollection, limit: limit);
  }

  /// সংযোগ পরীক্ষা: questions_new থেকে ১টা document পড়ার চেষ্টা।
  /// সফল হলে ফেরত কয়টা পাওয়া গেল (0 বা 1); ব্যর্থ হলে
  /// FirestoreException (কারণসহ)।
  Future<int> testConnection() async {
    final List<Map<String, dynamic>> docs = await fetchDocuments(
        collection: kFirestoreQuestionsCollection, limit: 1);
    return docs.length;
  }

  /// Class/subject বেছে প্রশ্নের এক page (move-এর জন্য)।
  /// structuredQuery: classField (সাধারণত classNo) + subject
  /// দুটোতেই EQUAL filter, document নামের ক্রমে, offset/limit
  /// page। পুরো collection একবারে নয়।
  Future<List<Map<String, dynamic>>> queryQuestionsPage({
    required int classNo,
    required String subject,
    required int offset,
    required int limit,
    String classField = 'classNo',
  }) async {
    _requireConfigured();
    Map<String, dynamic> fieldFilter(String field, Object value) =>
        <String, dynamic>{
          'fieldFilter': <String, dynamic>{
            'field': <String, dynamic>{'fieldPath': field},
            'op': 'EQUAL',
            'value': encodeValue(value),
          },
        };
    final http.Response res = await _client
        .post(
          _uri(':runQuery'),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{
            'structuredQuery': <String, dynamic>{
              'from': <Map<String, dynamic>>[
                <String, dynamic>{
                  'collectionId': kFirestoreQuestionsCollection,
                },
              ],
              'where': <String, dynamic>{
                'compositeFilter': <String, dynamic>{
                  'op': 'AND',
                  'filters': <Map<String, dynamic>>[
                    fieldFilter(classField, classNo),
                    fieldFilter('subject', subject),
                  ],
                },
              },
              'orderBy': <Map<String, dynamic>>[
                <String, dynamic>{
                  'field': <String, dynamic>{'fieldPath': '__name__'},
                  'direction': 'ASCENDING',
                },
              ],
              'offset': offset,
              'limit': limit,
            },
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _errorFrom(res);
    }
    final dynamic decoded = jsonDecode(res.body);
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    if (decoded is List) {
      for (final dynamic row in decoded) {
        if (row is Map && row['document'] is Map) {
          out.add(_decodeDocument(row['document'] as Map));
        }
      }
    }
    return out;
  }
}
