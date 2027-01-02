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
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

// eo slow: RegExp compile একবারই (প্রতি build/card/PDF-এ নয়)।
final RegExp _eoRe1 = RegExp(r'[\x00-\x1f\x7f]');
final RegExp _eoRe2 = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
final RegExp _eoRe3 = RegExp(r'^__.*__$');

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
  FirestoreException(this.message,
      {this.statusCode, this.status, this.details});
  final String message;
  final int? statusCode;

  /// Firestore/gRPC status নাম (PERMISSION_DENIED, UNAVAILABLE…)।
  final String? status;

  /// Server-এর error.details (থাকলে) — কারণ লুকানো নয়।
  final Object? details;

  /// সাময়িক ব্যর্থতা (429/5xx/408) — retry করলে চলতে পারে।
  bool get retryable =>
      statusCode == 408 ||
      statusCode == 429 ||
      (statusCode != null && statusCode! >= 500) ||
      status == 'UNAVAILABLE' ||
      status == 'RESOURCE_EXHAUSTED' ||
      status == 'DEADLINE_EXCEEDED' ||
      status == 'ABORTED';
  @override
  String toString() => message;
}

/// এক batch commit-এর ফলাফল।
class FirestoreImportResult {
  const FirestoreImportResult({
    required this.written,
    required this.skipped,
    required this.duplicateIds,
    this.oversized = 0,
    this.invalid = 0,
  });

  /// আসলে লেখা unique document সংখ্যা (duplicate বাদে)।
  final int written;

  /// মোট বাদ (id নেই + oversized + invalid)।
  final int skipped;
  final int duplicateIds;

  /// 1 MiB সীমার বেশি বলে বাদ যাওয়া document।
  final int oversized;

  /// Encode করা যায়নি (অতিরিক্ত গভীর nesting ইত্যাদি) বলে বাদ।
  final int invalid;
}

/// এক page fetch-এর ফল — আরও আছে কিনা ([hasMore]) সহ।
class FirestorePage {
  const FirestorePage({
    required this.documents,
    required this.hasMore,
    this.nextPageToken,
  });
  final List<Map<String, dynamic>> documents;
  final bool hasMore;
  final String? nextPageToken;
}

class FirestoreService {
  FirestoreService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// ff #1: Firebase Auth ID token (author login-এর পর caller
  /// বসাবে/refresh করবে)। থাকলে প্রতি request-এ Authorization
  /// header যায়, যাতে Rules শুধু author UID-কে write দিতে
  /// পারে। Token না থাকলে আগের আচরণই (public rules ছাড়া
  /// write চলবে না) — login এখানে ছোঁয়া হয়নি, token বসানো
  /// আর Rules author-only করা caller/Console-এর কাজ।
  static String? authToken;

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
        if (authToken != null && authToken!.trim().isNotEmpty)
          'Authorization': 'Bearer ${authToken!.trim()}',
      };

  Uri _uri(String path, [Map<String, String>? query]) {
    return Uri.parse('$_base$path').replace(queryParameters: <String, String>{
      'key': kFirestoreApiKey.trim(),
      ...?query,
    });
  }

  /// Firestore document id: '/' থাকতে পারে না, '.'/'..' আর
  /// '__…__' reserved, সর্বোচ্চ 1500 byte। যেসব id বদলাতে
  /// হয় সেগুলোর শেষে আসল id-র পুরো SHA-256 hash বসে —
  /// তাই 'a/b' আর 'a_b', ' a' আর 'a', কাটা লম্বা id-র
  /// জোড়া — কোনোটাই এক document-এ মিশে (collision)
  /// অন্যটাকে মুছে দেবে না। আসল id field-এও থাকে।
  static String documentIdFor(String rawId) {
    final String trimmed = rawId.trim();
    final bool reserved = trimmed.isEmpty ||
        trimmed == '.' ||
        trimmed == '..' ||
        _eoRe3.hasMatch(trimmed) ||
        trimmed.contains('/') ||
        trimmed.runes.any((int r) => r < 0x20 || r == 0x7f);
    final bool changed = reserved || trimmed != rawId;
    String id = trimmed.replaceAll('/', '_').replaceAll(_eoRe1, '_');
    if (id.isEmpty || id == '.' || id == '..') id = '_$id';
    if (_eoRe3.hasMatch(id)) id = 'x$id';
    if (!changed && utf8.encode(id).length <= 1400) return id;
    final String hash = sha256Hex(rawId);
    // Hash-সহ 1400 byte-এর ভেতরে রাখতে সামনের অংশ কাটা
    // (rune ধরে, যাতে অর্ধেক অক্ষর না থাকে)।
    String head = id;
    while (utf8.encode('${head}_$hash').length > 1400 && head.isNotEmpty) {
      head = head.substring(0, head.length - 1);
    }
    // em: কাটায় surrogate pair ভেঙে গেলে শেষের অর্ধেক
    // অক্ষর বাদ — ভাঙা unicode doc id নয়।
    if (head.isNotEmpty) {
      final int last = head.codeUnitAt(head.length - 1);
      if (last >= 0xD800 && last <= 0xDBFF) {
        head = head.substring(0, head.length - 1);
      }
    }
    return head.isEmpty ? hash : '${head}_$hash';
  }

  /// পুরো SHA-256 (hex) — doc id/translation id-র collision-
  /// রোধী hash। আগের 32-bit FNV-তে আলাদা লেখা এক id পেয়ে
  /// একে অন্যকে overwrite করতে পারত।
  static String sha256Hex(String input) {
    const List<int> k = <int>[
      0x428a2f98,
      0x71374491,
      0xb5c0fbcf,
      0xe9b5dba5,
      0x3956c25b,
      0x59f111f1,
      0x923f82a4,
      0xab1c5ed5,
      0xd807aa98,
      0x12835b01,
      0x243185be,
      0x550c7dc3,
      0x72be5d74,
      0x80deb1fe,
      0x9bdc06a7,
      0xc19bf174,
      0xe49b69c1,
      0xefbe4786,
      0x0fc19dc6,
      0x240ca1cc,
      0x2de92c6f,
      0x4a7484aa,
      0x5cb0a9dc,
      0x76f988da,
      0x983e5152,
      0xa831c66d,
      0xb00327c8,
      0xbf597fc7,
      0xc6e00bf3,
      0xd5a79147,
      0x06ca6351,
      0x14292967,
      0x27b70a85,
      0x2e1b2138,
      0x4d2c6dfc,
      0x53380d13,
      0x650a7354,
      0x766a0abb,
      0x81c2c92e,
      0x92722c85,
      0xa2bfe8a1,
      0xa81a664b,
      0xc24b8b70,
      0xc76c51a3,
      0xd192e819,
      0xd6990624,
      0xf40e3585,
      0x106aa070,
      0x19a4c116,
      0x1e376c08,
      0x2748774c,
      0x34b0bcb5,
      0x391c0cb3,
      0x4ed8aa4a,
      0x5b9cca4f,
      0x682e6ff3,
      0x748f82ee,
      0x78a5636f,
      0x84c87814,
      0x8cc70208,
      0x90befffa,
      0xa4506ceb,
      0xbef9a3f7,
      0xc67178f2,
    ];
    int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;
    final List<int> data = List<int>.of(utf8.encode(input));
    final int bitLen = data.length * 8;
    data.add(0x80);
    while (data.length % 64 != 56) {
      data.add(0);
    }
    for (int i = 7; i >= 0; i--) {
      data.add((bitLen >> (8 * i)) & 0xff);
    }
    final List<int> h = <int>[
      0x6a09e667,
      0xbb67ae85,
      0x3c6ef372,
      0xa54ff53a,
      0x510e527f,
      0x9b05688c,
      0x1f83d9ab,
      0x5be0cd19,
    ];
    final List<int> w = List<int>.filled(64, 0);
    for (int chunk = 0; chunk < data.length; chunk += 64) {
      for (int i = 0; i < 16; i++) {
        final int j = chunk + i * 4;
        w[i] = (data[j] << 24) |
            (data[j + 1] << 16) |
            (data[j + 2] << 8) |
            data[j + 3];
      }
      for (int i = 16; i < 64; i++) {
        final int s0 =
            rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
        final int s1 =
            rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }
      int a = h[0], b = h[1], c = h[2], d = h[3];
      int e = h[4], f = h[5], g = h[6], hh = h[7];
      for (int i = 0; i < 64; i++) {
        final int s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final int ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final int t1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final int s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final int maj = (a & b) ^ (a & c) ^ (b & c);
        final int t2 = (s0 + maj) & 0xffffffff;
        hh = g;
        g = f;
        f = e;
        e = (d + t1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (t1 + t2) & 0xffffffff;
      }
      h[0] = (h[0] + a) & 0xffffffff;
      h[1] = (h[1] + b) & 0xffffffff;
      h[2] = (h[2] + c) & 0xffffffff;
      h[3] = (h[3] + d) & 0xffffffff;
      h[4] = (h[4] + e) & 0xffffffff;
      h[5] = (h[5] + f) & 0xffffffff;
      h[6] = (h[6] + g) & 0xffffffff;
      h[7] = (h[7] + hh) & 0xffffffff;
    }
    return h.map((int x) => x.toRadixString(16).padLeft(8, '0')).join();
  }

  /// Nested array-এর sentinel: Firestore array-এর ভেতরে
  /// সরাসরি array রাখা যায় না — map দিয়ে মুড়ে পাঠানো হয়,
  /// decode-এ আবার array হয়ে ফেরে (তথ্য হারায় না)।
  static const String _nestedArrayKey = '__firestore_array__';
  static const String _nestedArrayMarkerKey = '__firestore_array_marker__';

  /// JSON মান → Firestore REST Value।
  /// অতিরিক্ত গভীর nesting (Firestore সীমা ২০) বা ফাঁকা
  /// field নাম হলে [FormatException] — import-এ সেই
  /// document বাদ হিসেবে গোনা হয়, পুরো batch ভাঙে না।
  static Map<String, dynamic> encodeValue(Object? v, [int depth = 0]) {
    if (depth > 20) {
      throw const FormatException('Firestore value nested too deeply');
    }
    if (v == null) return <String, dynamic>{'nullValue': null};
    if (v is bool) return <String, dynamic>{'booleanValue': v};
    if (v is Uint8List) {
      return <String, dynamic>{'bytesValue': base64Encode(v)};
    }
    if (v is int) return <String, dynamic>{'integerValue': '$v'};
    if (v is num) {
      final double d = v.toDouble();
      if (d.isNaN || d.isInfinite) {
        return <String, dynamic>{'stringValue': '$v'};
      }
      return <String, dynamic>{'doubleValue': d};
    }
    if (v is String) return <String, dynamic>{'stringValue': v};
    if (v is DateTime) {
      return <String, dynamic>{'timestampValue': v.toUtc().toIso8601String()};
    }
    if (v is List) {
      return <String, dynamic>{
        'arrayValue': <String, dynamic>{
          'values': <Map<String, dynamic>>[
            for (final Object? e in v)
              if (e is List && e is! Uint8List)
                <String, dynamic>{
                  'mapValue': <String, dynamic>{
                    'fields': <String, dynamic>{
                      _nestedArrayKey: encodeValue(e, depth + 1),
                      // ff #21: বাড়তি marker — আসল data-তে শুধু
                      // sentinel field থাকলে আর array বলে ভুল
                      // হবে না (নতুন লেখায়)। পুরনো marker-ছাড়া
                      // মোড়ক decode-এ এখনো চেনা হয় (নিচে)।
                      _nestedArrayMarkerKey: encodeValue(true, depth + 1),
                    },
                  },
                }
              else
                encodeValue(e, depth + 1),
          ],
        },
      };
    }
    if (v is Map) {
      final Map<String, dynamic> fields = <String, dynamic>{};
      for (final MapEntry<dynamic, dynamic> e in v.entries) {
        final String key = '${e.key}';
        if (key.isEmpty) {
          throw const FormatException('Firestore field name is empty');
        }
        // eo: reserved field নাম (__…__) server পুরো batch
        // reject করত — ওই document-টাই invalid গোনা হবে।
        if (_eoRe3.hasMatch(key)) {
          throw const FormatException('Firestore field name is reserved');
        }
        // eo: {1: a, '1': b} stringify-তে এক হয়ে নীরবে
        // একটা মান হারাত — invalid হিসেবে ধরা।
        if (fields.containsKey(key)) {
          throw const FormatException('Firestore field name collision');
        }
        fields[key] = encodeValue(e.value, depth + 1);
      }
      return <String, dynamic>{
        'mapValue': <String, dynamic>{'fields': fields},
      };
    }
    // ff #21: অজানা type নীরবে string হয়ে type তথ্য
    // হারাত — invalid হিসেবে ধরা হবে (import-এ গোনা হয়)।
    throw FormatException(
        'Firestore value type সমর্থিত নয়: ${v.runtimeType}');
  }

  /// Firestore REST Value → JSON মান। bytes/reference/geo
  /// আগে null হয়ে তথ্য হারাত — এখন আসল মানই ফেরে
  /// (bytes: Uint8List, reference: path লেখা, geo:
  /// {latitude, longitude})। অজানা type-ও null নয়,
  /// কাঁচা map-টাই ফেরে যাতে তথ্য না হারায়।
  static Object? decodeValue(Object? v, [int depth = 0]) {
    // ff #21: encode-এর মতো decode-এও গভীরতা সীমা —
    // গভীর nested server data-তে stack overflow নয়।
    if (depth > 64) {
      throw const FormatException('Firestore value nested too deeply');
    }
    if (v is! Map) return v;
    final Map<dynamic, dynamic> m = v;
    if (m.containsKey('nullValue')) return null;
    if (m.containsKey('booleanValue')) return m['booleanValue'];
    if (m.containsKey('integerValue')) {
      return int.tryParse('${m['integerValue']}') ?? m['integerValue'];
    }
    if (m.containsKey('doubleValue')) {
      final Object? d = m['doubleValue'];
      if (d is num) return d.toDouble();
      // REST-এ NaN/Infinity লেখা আকারে আসে।
      if (d == 'NaN') return double.nan;
      if (d == 'Infinity') return double.infinity;
      if (d == '-Infinity') return double.negativeInfinity;
      return double.tryParse('$d') ?? d;
    }
    if (m.containsKey('stringValue')) return m['stringValue'];
    if (m.containsKey('timestampValue')) return m['timestampValue'];
    if (m.containsKey('bytesValue')) {
      final Object? b = m['bytesValue'];
      if (b is String) {
        try {
          return base64Decode(b);
        } catch (_) {
          return b;
        }
      }
      return b;
    }
    if (m.containsKey('referenceValue')) return m['referenceValue'];
    if (m.containsKey('geoPointValue')) {
      final Object? g = m['geoPointValue'];
      if (g is Map) {
        // eo: মান না থাকলে 0,0 (আটলান্টিক মহাসাগর) বানানো
        // নয় — null-ই থাকবে, তথ্য নেই বোঝা যাবে।
        return <String, dynamic>{
          'latitude': (g['latitude'] as num?)?.toDouble(),
          'longitude': (g['longitude'] as num?)?.toDouble(),
        };
      }
      return g;
    }
    if (m.containsKey('arrayValue')) {
      final Object? arr = m['arrayValue'];
      final Object? values = arr is Map ? arr['values'] : null;
      if (values is List) {
        return values
            .map((Object? e) => decodeValue(e, depth + 1))
            .toList();
      }
      return <Object?>[];
    }
    if (m.containsKey('mapValue')) {
      final Object? mv = m['mapValue'];
      final Object? fields = mv is Map ? mv['fields'] : null;
      if (fields is Map) {
        // Nested-array sentinel মোড়ক খুলে আসল array।
        // ff #21: নতুন লেখায় marker-সহ; পুরনো marker-ছাড়া
        // এক-field মোড়কও চেনা হয় (আগের data ভাঙবে না)।
        if (fields.containsKey(_nestedArrayKey) &&
            (fields.length == 1 ||
                (fields.length == 2 &&
                    decodeValue(fields[_nestedArrayMarkerKey],
                            depth + 1) ==
                        true))) {
          return decodeValue(fields[_nestedArrayKey], depth + 1);
        }
        return <String, dynamic>{
          for (final MapEntry<dynamic, dynamic> e in fields.entries)
            '${e.key}': decodeValue(e.value, depth + 1),
        };
      }
      return <String, dynamic>{};
    }
    return Map<String, dynamic>.from(m.map((dynamic k, dynamic val) =>
        MapEntry<String, dynamic>(
            '$k', val is Map ? decodeValue(val, depth + 1) : val)));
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
    Object? details;
    try {
      final dynamic decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['error'] is Map) {
        final Map<dynamic, dynamic> err = decoded['error'] as Map;
        detail = '${err['message'] ?? ''}';
        status = '${err['status'] ?? ''}';
        details = err['details'];
      } else if (decoded is Map && decoded['error'] is String) {
        detail = '${decoded['error']}';
      }
    } catch (_) {
      // body JSON না হলে নিচের সাধারণ বার্তাই যাবে; কাঁচা
      // body-র ছোট অংশ detail হিসেবে থাকবে, হারাবে না।
      final String body = res.body.trim();
      if (body.isNotEmpty) {
        detail = body.length > 200 ? body.substring(0, 200) : body;
      }
    }
    // Status নাম না এলে HTTP code থেকে canonical নাম।
    if (status.isEmpty) {
      status = switch (res.statusCode) {
        400 => 'INVALID_ARGUMENT',
        401 => 'UNAUTHENTICATED',
        403 => 'PERMISSION_DENIED',
        404 => 'NOT_FOUND',
        408 => 'DEADLINE_EXCEEDED',
        409 => 'ABORTED',
        429 => 'RESOURCE_EXHAUSTED',
        500 => 'INTERNAL',
        503 => 'UNAVAILABLE',
        _ => '',
      };
    }
    // eo: server-এর বিশাল message/details UI-তে পুরোটা
    // নয় — কারণ বোঝার মতো অংশই।
    if (detail.length > 300) detail = '${detail.substring(0, 300)}…';
    final StringBuffer msg = StringBuffer(
        'Firestore error ${res.statusCode}${status.isEmpty ? '' : ' ($status)'}');
    if (detail.isNotEmpty) msg.write(': $detail');
    if (details != null) {
      final String d = '$details';
      msg.write(
          ' [details: ${d.length > 200 ? '${d.substring(0, 200)}…' : d}]');
    }
    if (res.statusCode == 401 || status == 'UNAUTHENTICATED') {
      msg.write(' — API key/auth মেলেনি। kFirestoreApiKey আর '
          'Firestore Rules দেখো।');
    } else if (res.statusCode == 403 || status == 'PERMISSION_DENIED') {
      msg.write(' — Firestore Security Rules-এ এই collection-এ লেখা/পড়ার '
          'অনুমতি নেই। Firebase Console → Firestore → Rules দেখো।');
    } else if (res.statusCode == 400 &&
        detail.toLowerCase().contains('api key')) {
      msg.write(' — API key ভুল/অচল মনে হচ্ছে। kFirestoreApiKey আবার দেখো।');
    } else if (res.statusCode == 404) {
      msg.write(' — project/database/collection পাওয়া যায়নি। projectId '
          '($kFirestoreProjectId) আর database ($kFirestoreDatabaseId) দেখো।');
    } else if (res.statusCode == 429 || status == 'RESOURCE_EXHAUSTED') {
      msg.write(' — Firestore quota/rate limit; একটু পরে আবার চেষ্টা করো।');
    } else if (res.statusCode >= 500 || status == 'UNAVAILABLE') {
      msg.write(' — Firestore server সাময়িক সমস্যা; আবার চেষ্টা করো।');
    }
    return FirestoreException(msg.toString(),
        statusCode: res.statusCode,
        status: status.isEmpty ? null : status,
        details: details);
  }

  /// সাময়িক ব্যর্থতায় (408/429/5xx, timeout, network)
  /// সর্বোচ্চ ৩ বার চেষ্টা, বাড়তে থাকা বিরতিতে। Commit
  /// upsert বলে retry-তে duplicate হয় না; স্থায়ী error
  /// (403/404/400) সঙ্গে সঙ্গে ফেরে, ঘোরানো নয়।
  static final Random _retryRandom = Random();

  Future<http.Response> _sendWithRetry(
      Future<http.Response> Function() send) async {
    Object? lastError;
    // ff #20: exponential backoff + jitter; 429/quota-তে
    // আরও লম্বা বিরতি, server Retry-After দিলে সেটাই
    // (সর্বোচ্চ ৬০s)। আগে 1s/2s-এ quota-র ওপরেই চাপ পড়ত।
    Duration nextDelay = Duration.zero;
    for (int attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(nextDelay);
      }
      nextDelay = Duration(
          seconds: 1 << attempt,
          milliseconds: _retryRandom.nextInt(500));
      try {
        final http.Response res = await send();
        if (res.statusCode >= 200 && res.statusCode < 300) return res;
        final FirestoreException err = _errorFrom(res);
        if (!err.retryable || attempt == 2) throw err;
        lastError = err;
        final int retryAfter =
            int.tryParse(res.headers['retry-after'] ?? '') ?? 0;
        if (retryAfter > 0) {
          nextDelay =
              Duration(seconds: retryAfter > 60 ? 60 : retryAfter);
        } else if (res.statusCode == 429 ||
            err.status == 'RESOURCE_EXHAUSTED') {
          nextDelay = Duration(
              seconds: 5 * (attempt + 1),
              milliseconds: _retryRandom.nextInt(1000));
        }
      } on FirestoreException {
        rethrow;
      } on TimeoutException catch (e) {
        lastError = e;
        if (attempt == 2) {
          throw FirestoreException(
              'Firestore timeout — internet দেখে আবার চেষ্টা করো।',
              status: 'DEADLINE_EXCEEDED');
        }
      } on http.ClientException catch (e) {
        lastError = e;
        if (attempt == 2) {
          throw FirestoreException(
              'Firestore-এ সংযোগ হয়নি — internet দেখে আবার চেষ্টা করো। ($e)',
              status: 'UNAVAILABLE');
        }
      } catch (e) {
        // eo: অন্য error-ও কাঁচা নয় — FirestoreException
        // আকারে, caller-এর একই handling চলবে।
        throw FirestoreException(
            'Firestore request ব্যর্থ হয়েছে (${e.runtimeType})।',
            status: 'INTERNAL');
      }
    }
    throw lastError ?? FirestoreException('Firestore request failed');
  }

  /// এক document-এর Firestore সীমা 1 MiB; তার বেশি হলে
  /// পুরো batch না ভেঙে ওই document-টাই বাদ + গোনা হয়।
  static const int maxDocumentBytes = 1024 * 1024;

  /// এক collection-এ অনেক document একসাথে লেখা (batch commit)।
  /// একই docId আবার এলে শেষটাই থাকে, কিন্তু write একবারই
  /// যায় — [FirestoreImportResult.written] unique সংখ্যা,
  /// duplicate আলাদা গোনা (আগে duplicate-সহ written
  /// বাড়ত, count মিলত না)। Firestore-এর সীমা: এক
  /// commit-এ সর্বোচ্চ 500 write — এখানে 200 করে, আর
  /// payload বড় হলে আরও ছোট ভাগে পাঠানো হয়।
  Future<FirestoreImportResult> importDocuments({
    required String collection,
    required List<Map<String, dynamic>> documents,
    required String Function(Map<String, dynamic> doc) idOf,
    void Function(int done, int total)? onProgress,
  }) async {
    _requireConfigured();
    if (!_validCollection(collection)) {
      throw FirestoreException('Firestore collection নাম ঠিক নয়: $collection',
          status: 'INVALID_ARGUMENT');
    }
    final Map<String, Map<String, dynamic>> byDocId =
        <String, Map<String, dynamic>>{};
    // ff #15: encoded আকার একবারই হিসাব — আগে size মাপা,
    // chunk ভাগ, পাঠানো মিলিয়ে তিনবার encode হতো।
    final Map<String, int> sizeByDocId = <String, int>{};
    int skipped = 0;
    int duplicates = 0;
    int oversized = 0;
    int invalid = 0;
    for (final Map<String, dynamic> doc in documents) {
      // em: idOf ব্যর্থ হলে (NaN canonical JSON ইত্যাদি)
      // পুরো import crash নয় — ওই document invalid গোনা।
      final String rawId;
      try {
        rawId = idOf(doc).trim();
      } catch (_) {
        invalid++;
        skipped++;
        continue;
      }
      if (rawId.isEmpty) {
        skipped++;
        continue;
      }
      final String docId = documentIdFor(rawId);
      final Map<String, dynamic> write;
      try {
        write = <String, dynamic>{
          'update': <String, dynamic>{
            'name': 'projects/$kFirestoreProjectId/databases/'
                '$kFirestoreDatabaseId/documents/$collection/$docId',
            'fields': <String, dynamic>{
              for (final MapEntry<String, dynamic> e in doc.entries)
                e.key: encodeValue(e.value),
            },
          },
        };
      } on FormatException {
        invalid++;
        skipped++;
        continue;
      }
      // Encoded আকারই সীমার হিসাব (নামসহ)। eo: Firestore-এর
      // আসল document আকার encoded JSON-এর চেয়ে কিছুটা
      // বড় (field নাম/overhead) — সীমার কাছেরটা পাঠালে
      // পুরো chunk reject হতো, তাই নিরাপদ মার্জিন।
      final int encodedSize = utf8.encode(jsonEncode(write)).length;
      if (encodedSize > maxDocumentBytes - 64 * 1024) {
        oversized++;
        skipped++;
        continue;
      }
      if (byDocId.containsKey(docId)) duplicates++;
      byDocId[docId] = write; // শেষটা থাকে, write একবারই।
      sizeByDocId[docId] = encodedSize;
    }
    final List<MapEntry<String, Map<String, dynamic>>> writeEntries =
        byDocId.entries.toList();
    final List<Map<String, dynamic>> writes =
        writeEntries.map((MapEntry<String, Map<String, dynamic>> e) => e.value).toList();
    if (writes.isEmpty) {
      return FirestoreImportResult(
          written: 0,
          skipped: skipped,
          duplicateIds: duplicates,
          oversized: oversized,
          invalid: invalid);
    }

    int done = 0;
    int start = 0;
    while (start < writes.length) {
      // 200 write / ~7 MB — যেটা আগে পূর্ণ হয় সেখানেই ভাগ।
      int end = start;
      int bytes = 0;
      while (end < writes.length && end - start < 200) {
        final int size = sizeByDocId[writeEntries[end].key] ?? 0;
        if (end > start && bytes + size > 7 * 1024 * 1024) break;
        bytes += size;
        end++;
      }
      final List<Map<String, dynamic>> chunk = writes.sublist(start, end);
      await _sendWithRetry(() => _client
          .post(
            _uri(':commit'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{'writes': chunk}),
          )
          .timeout(const Duration(seconds: 120)));
      done += chunk.length;
      // eo: progress callback throw করলে commit হয়ে যাওয়া
      // import-ও ব্যর্থ দেখাত — callback-এর ভুল import নয়।
      try {
        onProgress?.call(done, writes.length);
      } catch (_) {}
      start = end;
    }
    return FirestoreImportResult(
        written: done,
        skipped: skipped,
        duplicateIds: duplicates,
        oversized: oversized,
        invalid: invalid);
  }

  /// ff #2: document মোছা (batch commit delete) — pack
  /// ছোট হলে পুরনো বাড়তি chunk সরাতে। ফেরত: মোছা সংখ্যা।
  /// onProgress প্রতি commit-এ (quota হিসাবে partial-সহ)।
  Future<int> deleteDocuments({
    required String collection,
    required List<String> docIds,
    void Function(int done, int total)? onProgress,
  }) async {
    _requireConfigured();
    if (!_validCollection(collection)) {
      throw FirestoreException('Firestore collection নাম ঠিক নয়: $collection',
          status: 'INVALID_ARGUMENT');
    }
    final List<String> want = docIds
        .map((String e) => e.trim())
        .where((String e) => e.isNotEmpty)
        .toSet()
        .toList();
    int done = 0;
    for (int i = 0; i < want.length; i += 200) {
      final List<String> chunk =
          want.sublist(i, i + 200 > want.length ? want.length : i + 200);
      await _sendWithRetry(() => _client
          .post(
            _uri(':commit'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'writes': <Map<String, dynamic>>[
                for (final String id in chunk)
                  <String, dynamic>{
                    'delete': 'projects/$kFirestoreProjectId/databases/'
                        '$kFirestoreDatabaseId/documents/$collection/$id',
                  },
              ],
            }),
          )
          .timeout(const Duration(seconds: 120)));
      done += chunk.length;
      try {
        onProgress?.call(done, want.length);
      } catch (_) {}
    }
    return done;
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

  /// Translation import → translations collection। id/key
  /// field থাকলে সেটাই document id; না থাকলে সব লেখা
  /// field (source/en/bn/context…) মিলিয়ে পুরো SHA-256
  /// hash id — একই লেখা আবার দিলে একই document বদলাবে,
  /// আলাদা লেখা collision-এ মিশবে না। কোনো লেখাই না
  /// থাকলে পুরো document-এর canonical JSON-ই ভিত্তি;
  /// একদম ফাঁকা document বাদ (skipped)।
  Future<FirestoreImportResult> importTranslations(
    List<Map<String, dynamic>> translations, {
    void Function(int done, int total)? onProgress,
  }) {
    String canonicalJson(Object? v) {
      if (v is Map) {
        final List<String> keys = v.keys.map((dynamic k) => '$k').toList()
          ..sort();
        return '{${keys.map((String k) => '${jsonEncode(k)}:${canonicalJson(v[k])}').join(',')}}';
      }
      if (v is List) return '[${v.map(canonicalJson).join(',')}]';
      // em: NaN/Infinity jsonEncode crash করে — লেখা রূপেই।
      if (v is num && !v.isFinite) return jsonEncode('$v');
      return jsonEncode(v);
    }

    return importDocuments(
      collection: kFirestoreTranslationsCollection,
      documents: translations,
      idOf: (Map<String, dynamic> t) {
        final String id = '${t['id'] ?? t['key'] ?? ''}'.trim();
        if (id.isNotEmpty && id != 'null') return id;
        final List<String> parts = <String>[
          for (final String f in const <String>[
            'source',
            'en',
            'english',
            'bn',
            'bangla',
            'context',
            'subject',
            'chapter',
          ])
            if ('${t[f] ?? ''}'.trim().isNotEmpty && '${t[f]}'.trim() != 'null')
              '$f=${'${t[f]}'.trim()}',
        ];
        if (parts.isNotEmpty) return 'tr_${sha256Hex(parts.join('\u0000'))}';
        if (t.isEmpty) return '';
        return 'tr_${sha256Hex(canonicalJson(t))}';
      },
      onProgress: onProgress,
    );
  }

  // eo: reserved ('__x__')/'.'/'..' collection নামও নয় —
  // server error-এর বদলে আগেই স্পষ্ট বার্তা।

  // ── hg: সবার comment (public) — Firestore question_comments ──
  // শুধু account খোলা (login করা) user দেখবে/লিখবে — এই gate
  // app-এ (screens.dart); Firestore-এ Firebase Auth token নেই
  // বলে server-side account যাচাই এখন সম্ভব নয় (Rules খোলা)।
  static const String commentsCollection = 'question_comments';

  Future<List<Map<String, dynamic>>> fetchQuestionComments(
      String questionId) async {
    _requireConfigured();
    final List<Map<String, dynamic>> rows =
        await _runQueryDocs(<String, dynamic>{
      'from': <Map<String, dynamic>>[
        <String, dynamic>{'collectionId': commentsCollection},
      ],
      'where': <String, dynamic>{
        'fieldFilter': <String, dynamic>{
          'field': <String, dynamic>{'fieldPath': 'questionId'},
          'op': 'EQUAL',
          'value': <String, dynamic>{'stringValue': questionId},
        },
      },
      'limit': 300,
    });
    rows.sort((Map<String, dynamic> a, Map<String, dynamic> b) =>
        ((a['createdAtMs'] as num?)?.toInt() ?? 0)
            .compareTo((b['createdAtMs'] as num?)?.toInt() ?? 0));
    return rows;
  }

  Future<void> addQuestionComment(Map<String, dynamic> doc) async {
    final FirestoreImportResult r = await importDocuments(
      collection: commentsCollection,
      documents: <Map<String, dynamic>>[doc],
      idOf: (Map<String, dynamic> d) => '${d['id'] ?? ''}',
    );
    if (r.written < 1) {
      throw FirestoreException('Comment লেখা যায়নি।');
    }
  }

  /// React (♥) toggle: likedBy তালিকায় নিজের id যোগ/বাদ,
  /// পুরো document আবার লেখা হয় (একই id)।
  Future<void> toggleCommentReaction(
      Map<String, dynamic> doc, String userId) async {
    final List<String> liked = <String>[
      for (final Object? v in (doc['likedBy'] as List<dynamic>? ?? <dynamic>[]))
        v.toString(),
    ];
    if (liked.contains(userId)) {
      liked.remove(userId);
    } else {
      liked.add(userId);
    }
    final Map<String, dynamic> next = Map<String, dynamic>.of(doc)
      ..['likedBy'] = liked;
    await addQuestionComment(next);
  }

  static bool _validCollection(String collection) {
    final String c = collection.trim();
    return c.isNotEmpty &&
        c == collection &&
        !c.contains('/') &&
        c != '.' &&
        c != '..' &&
        !_eoRe3.hasMatch(c);
  }

  void _validateCollectionLimit(String collection, int limit) {
    if (!_validCollection(collection)) {
      throw FirestoreException('Firestore collection নাম ঠিক নয়: $collection',
          status: 'INVALID_ARGUMENT');
    }
    if (limit <= 0) {
      throw FirestoreException('Firestore limit 0-এর বেশি হতে হবে: $limit',
          status: 'INVALID_ARGUMENT');
    }
  }

  /// ff #19: একবারে memory-তে তোলার ঊর্ধ্বসীমা — caller
  /// বিশাল limit দিলেও page/মোট cap-এর মধ্যে থাকবে।
  static const int maxFetchLimit = 10000;
  static const int maxPageSize = 1000;

  /// এক page document + আরও আছে কিনা ([FirestorePage.hasMore])।
  /// Server-এর উত্তর যাচাই হয়: ভাঙা JSON/ভুল আকার এলে
  /// চুপচাপ ফাঁকা নয়, স্পষ্ট error — নাহলে 'কোনো data
  /// নেই' ভেবে move/import থেমে যেত।
  Future<FirestorePage> fetchDocumentsPage({
    required String collection,
    int limit = 300,
    String? pageToken,
  }) async {
    _requireConfigured();
    _validateCollectionLimit(collection, limit);
    if (limit > maxPageSize) limit = maxPageSize;
    final http.Response res = await _sendWithRetry(() => _client
        .get(
          _uri('/$collection', <String, String>{
            'pageSize': '$limit',
            if (pageToken != null && pageToken.isNotEmpty)
              'pageToken': pageToken,
          }),
          headers: _headers,
        )
        .timeout(const Duration(seconds: 60)));
    final dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } on FormatException {
      throw FirestoreException('Firestore উত্তর পড়া যায়নি (ভাঙা JSON)।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    if (decoded is! Map) {
      throw FirestoreException('Firestore উত্তর ঠিক আকারে আসেনি।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    final Object? docs = decoded['documents'];
    if (docs != null && docs is! List) {
      throw FirestoreException('Firestore documents তালিকা ঠিক নয়।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    if (docs is List) {
      for (final Object? d in docs) {
        if (d is! Map) {
          throw FirestoreException('Firestore document ঠিক আকারে আসেনি।',
              statusCode: res.statusCode, status: 'INTERNAL');
        }
        out.add(_decodeDocument(d));
      }
    }
    final Object? tokenRaw = decoded['nextPageToken'];
    if (tokenRaw != null && tokenRaw is! String) {
      throw FirestoreException('Firestore page token ঠিক নয়।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    final String? next = (tokenRaw as String?)?.trim();
    final bool hasMore = next != null && next.isNotEmpty;
    // একই token ফিরে এলে অসীম loop নয় — error।
    if (hasMore && next == pageToken) {
      throw FirestoreException('Firestore pagination একই জায়গায় আটকে গেছে।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    return FirestorePage(
        documents: out, hasMore: hasMore, nextPageToken: hasMore ? next : null);
  }

  /// এক collection থেকে document আনা (page ধরে, সর্বোচ্চ [limit])।
  Future<List<Map<String, dynamic>>> fetchDocuments({
    required String collection,
    int limit = 1000,
  }) async {
    _validateCollectionLimit(collection, limit);
    if (limit > maxFetchLimit) limit = maxFetchLimit;
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    String? pageToken;
    final Set<String> seenTokens = <String>{};
    while (out.length < limit) {
      final int pageSize = limit - out.length > 300 ? 300 : limit - out.length;
      final FirestorePage page = await fetchDocumentsPage(
          collection: collection, limit: pageSize, pageToken: pageToken);
      out.addAll(page.documents);
      if (!page.hasMore) break;
      if (page.documents.isEmpty) {
        throw FirestoreException('Firestore pagination ফাঁকা page-এ আটকে গেছে।',
            status: 'INTERNAL');
      }
      pageToken = page.nextPageToken;
      if (pageToken == null || !seenTokens.add(pageToken)) {
        throw FirestoreException('Firestore pagination একই জায়গায় আটকে গেছে।',
            status: 'INTERNAL');
      }
    }
    return out.length > limit ? out.sublist(0, limit) : out;
  }

  /// একটা document সরাসরি id দিয়ে (fc pack read path)।
  /// না থাকলে null, অন্য error হলে throw।
  Future<Map<String, dynamic>?> getDocument(
      String collection, String docId) async {
    _requireConfigured();
    if (!_validCollection(collection) || docId.trim().isEmpty) {
      throw FirestoreException('Firestore document ঠিক নয়: $collection/$docId',
          status: 'INVALID_ARGUMENT');
    }
    final http.Response res;
    try {
      // ff #20: read path-এ retry নয় (pack read N+1-কে
      // ভারী করত); caller fallback/probe সামলাবে।
      res = await _sendOnce(() => _client
          .get(_uri('/$collection/${Uri.encodeComponent(docId)}'),
              headers: _headers)
          .timeout(const Duration(seconds: 30)));
    } on FirestoreException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
    // ff #21: ভাঙা body-তে FormatException নয়,
    // FirestoreException — caller-এর একই handling চলবে।
    final Object? decoded;
    try {
      decoded = jsonDecode(res.body);
    } on FormatException {
      throw FirestoreException('Firestore উত্তর পড়া যায়নি (ভাঙা JSON)।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    if (decoded is! Map) return null;
    return _decodeDocument(decoded);
  }

  /// Translation fetch → translations collection থেকে।
  Future<List<Map<String, dynamic>>> fetchTranslations({int limit = 1000}) {
    return fetchDocuments(
        collection: kFirestoreTranslationsCollection, limit: limit);
  }

  /// fu: এক class-এর stored translation এক page (Settings
  /// download)। classNo field ধরে EQUAL query, নামের ক্রমে
  /// offset/limit page — পুরো collection টানা নয়।
  Future<List<Map<String, dynamic>>> queryTranslationsByClassPage({
    required int classNo,
    required int offset,
    required int limit,
  }) async {
    _requireConfigured();
    if (limit > maxPageSize) limit = maxPageSize;
    if (offset < 0 || limit <= 0 || classNo <= 0) {
      throw FirestoreException(
          'Firestore translation query ঠিক নয় (class $classNo, offset $offset, limit $limit)।',
          status: 'INVALID_ARGUMENT');
    }
    final http.Response res = await _sendWithRetry(() => _client
        .post(
          _uri(':runQuery'),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{
            'structuredQuery': <String, dynamic>{
              'from': <Map<String, dynamic>>[
                <String, dynamic>{
                  'collectionId': kFirestoreTranslationsCollection,
                },
              ],
              'where': <String, dynamic>{
                'fieldFilter': <String, dynamic>{
                  'field': <String, dynamic>{'fieldPath': 'classNo'},
                  'op': 'EQUAL',
                  'value': encodeValue(classNo),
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
        .timeout(const Duration(seconds: 60)));
    final dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } on FormatException {
      throw FirestoreException('Firestore উত্তর পড়া যায়নি (ভাঙা JSON)।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    if (decoded is! List) {
      if (decoded is Map && decoded['error'] != null) {
        throw _errorFrom(http.Response(jsonEncode(decoded), res.statusCode));
      }
      throw FirestoreException('Firestore উত্তর ঠিক আকারে আসেনি।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    for (final dynamic row in decoded) {
      if (row is! Map) continue;
      if (row['error'] != null) {
        throw _errorFrom(http.Response(
            jsonEncode(<String, dynamic>{'error': row['error']}),
            res.statusCode == 200 ? 400 : res.statusCode));
      }
      final Object? doc = row['document'];
      if (doc is Map) out.add(_decodeDocument(doc));
    }
    return out;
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
  /// কোনো row-তে error এলে সেটা চুপচাপ বাদ নয় — throw,
  /// নাহলে ফাঁকা page ভেবে move অর্ধেকেই থেমে যেত আর
  /// বাকি প্রশ্ন হারাত।
  Future<List<Map<String, dynamic>>> queryQuestionsPage({
    required int classNo,
    required String subject,
    required int offset,
    required int limit,
    String classField = 'classNo',
  }) async {
    _requireConfigured();
    // eo: fieldPath-এ অদ্ভুত অক্ষর থাকলে query ভাঙত/ভুল
    // field-এ খুঁজত — সাধারণ field নামই চলবে।
    if (!_eoRe2.hasMatch(classField)) {
      throw FirestoreException('Firestore class field ঠিক নয়: $classField',
          status: 'INVALID_ARGUMENT');
    }
    if (limit > maxPageSize) limit = maxPageSize;
    if (offset < 0 || limit <= 0 || subject.trim().isEmpty) {
      throw FirestoreException(
          'Firestore query ঠিক নয় (offset $offset, limit $limit)।',
          status: 'INVALID_ARGUMENT');
    }
    Map<String, dynamic> fieldFilter(String field, Object value) =>
        <String, dynamic>{
          'fieldFilter': <String, dynamic>{
            'field': <String, dynamic>{'fieldPath': field},
            'op': 'EQUAL',
            'value': encodeValue(value),
          },
        };
    final http.Response res = await _sendWithRetry(() => _client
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
                    // eo: subject-এর দুই পাশের ফাঁকা জায়গাসহ
                    // খুঁজলে কোনো প্রশ্নই মিলত না।
                    fieldFilter('subject', subject.trim()),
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
        .timeout(const Duration(seconds: 60)));
    final dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } on FormatException {
      throw FirestoreException('Firestore query উত্তর পড়া যায়নি (ভাঙা JSON)।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    if (decoded is! List) {
      // একক error object আকারে এলে সেটাই আসল কারণ।
      if (decoded is Map && decoded['error'] != null) {
        throw _errorFrom(http.Response(jsonEncode(decoded), res.statusCode));
      }
      throw FirestoreException('Firestore query উত্তর ঠিক আকারে আসেনি।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    for (final dynamic row in decoded) {
      if (row is! Map) {
        throw FirestoreException('Firestore query row ঠিক আকারে আসেনি।',
            statusCode: res.statusCode, status: 'INTERNAL');
      }
      if (row['error'] != null) {
        throw _errorFrom(http.Response(
            jsonEncode(<String, dynamic>{'error': row['error']}),
            res.statusCode == 200 ? 400 : res.statusCode));
      }
      final Object? doc = row['document'];
      if (doc == null) continue; // readTime-only row।
      if (doc is! Map) {
        throw FirestoreException('Firestore query document ঠিক আকারে আসেনি।',
            statusCode: res.statusCode, status: 'INTERNAL');
      }
      out.add(_decodeDocument(doc));
    }
    return out;
  }

  // ---- eq: Firestore read path (প্রশ্ন পড়া) ----
  // Login/auth এখানেও ছোঁয়া হয়নি। নিচের পদ্ধতিগুলো শুধু
  // questions_new পড়ে; ব্যর্থ হলে caller Supabase ফলই রাখে।

  /// Read path-এ retry নয়: একবার চেষ্টা, ছোট timeout —
  /// Firestore ধীর/বন্ধ থাকলে Practice page আটকাবে না,
  /// Supabase ফল দিয়েই চলবে (caller negative-cache রাখে)।
  Future<http.Response> _sendOnce(
      Future<http.Response> Function() send) async {
    try {
      final http.Response res = await send();
      if (res.statusCode >= 200 && res.statusCode < 300) return res;
      throw _errorFrom(res);
    } on FirestoreException {
      rethrow;
    } on TimeoutException {
      throw FirestoreException('Firestore timeout।',
          status: 'DEADLINE_EXCEEDED');
    } on http.ClientException catch (e) {
      throw FirestoreException('Firestore-এ সংযোগ হয়নি। ($e)',
          status: 'UNAVAILABLE');
    } catch (e) {
      throw FirestoreException(
          'Firestore request ব্যর্থ হয়েছে (${e.runtimeType})।',
          status: 'INTERNAL');
    }
  }

  Map<String, dynamic> _eqFilter(String field, Object value) =>
      <String, dynamic>{
        'fieldFilter': <String, dynamic>{
          'field': <String, dynamic>{'fieldPath': field},
          'op': 'EQUAL',
          'value': encodeValue(value),
        },
      };

  Map<String, dynamic> _inFilter(String field, List<Object> values) =>
      <String, dynamic>{
        'fieldFilter': <String, dynamic>{
          'field': <String, dynamic>{'fieldPath': field},
          'op': 'IN',
          'value': <String, dynamic>{
            'arrayValue': <String, dynamic>{
              'values': <Map<String, dynamic>>[
                for (final Object v in values) encodeValue(v),
              ],
            },
          },
        },
      };

  /// structuredQuery চালিয়ে document তালিকা (ভাঙা উত্তরে
  /// চুপচাপ ফাঁকা নয় — throw, caller Supabase-এ ফিরবে)।
  Future<List<Map<String, dynamic>>> _runQueryDocs(
      Map<String, dynamic> structuredQuery) async {
    final http.Response res = await _sendOnce(() => _client
        .post(
          _uri(':runQuery'),
          headers: _headers,
          body: jsonEncode(
              <String, dynamic>{'structuredQuery': structuredQuery}),
        )
        .timeout(const Duration(seconds: 8)));
    final dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } on FormatException {
      throw FirestoreException('Firestore query উত্তর পড়া যায়নি (ভাঙা JSON)।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    if (decoded is! List) {
      if (decoded is Map && decoded['error'] != null) {
        throw _errorFrom(http.Response(jsonEncode(decoded), res.statusCode));
      }
      throw FirestoreException('Firestore query উত্তর ঠিক আকারে আসেনি।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    for (final dynamic row in decoded) {
      if (row is! Map) {
        throw FirestoreException('Firestore query row ঠিক আকারে আসেনি।',
            statusCode: res.statusCode, status: 'INTERNAL');
      }
      if (row['error'] != null) {
        throw _errorFrom(http.Response(
            jsonEncode(<String, dynamic>{'error': row['error']}),
            res.statusCode == 200 ? 400 : res.statusCode));
      }
      final Object? doc = row['document'];
      if (doc == null) continue; // readTime-only row।
      if (doc is! Map) {
        throw FirestoreException('Firestore query document ঠিক আকারে আসেনি।',
            statusCode: res.statusCode, status: 'INTERNAL');
      }
      out.add(_decodeDocument(doc));
    }
    return out;
  }

  /// এক class-scope + subject-variant গুলোর সব প্রশ্ন (সর্বোচ্চ
  /// [limit], ৩০০ করে page)। class field দুই রূপেই খোঁজা হয়
  /// (classNo — app/move import; class_no — raw DB import),
  /// class মান সংখ্যা ও লেখা ('9') দুই রূপেই IN-এ থাকে।
  /// বাকি filter (chapter/source/type/board/year/search)
  /// caller client-এ করে — chapter prefix/board variant-এর
  /// মতো নিয়ম server equality-তে মিলত না, প্রশ্ন হারাত।
  /// ফেরত: (document, limit-এ কাটা পড়েছে কিনা)।
  Future<(List<Map<String, dynamic>>, bool)> queryQuestionsScope({
    required List<int> classNos,
    required List<String> subjects,
    int limit = 3000,
  }) async {
    _requireConfigured();
    if (classNos.isEmpty || subjects.isEmpty || limit <= 0) {
      return (const <Map<String, dynamic>>[], false);
    }
    if (limit > maxFetchLimit) limit = maxFetchLimit;
    final List<Object> classValues = <Object>[];
    for (final int c in classNos.toSet()) {
      classValues.add(c);
      classValues.add('$c');
    }
    final List<String> wantSubjects = <String>{
      for (final String sub in subjects)
        if (sub.trim().isNotEmpty) sub.trim(),
    }.toList();
    final Map<String, Map<String, dynamic>> byDoc =
        <String, Map<String, dynamic>>{};
    bool truncated = false;
    // ff #5: offset pagination বাদ — __name__ cursor
    // (startAt, before:false)। Offset-এ বাদ যাওয়া
    // document-ও read গোনা হতো, data বদলালে প্রশ্ন
    // বাদ/দুবার আসত। Subject IN করা হয়নি: class field-এ
    // ইতিমধ্যে IN আছে, Firestore query-তে দ্বিতীয় IN
    // চলবে না — তাই subject ধরে আলাদা query-ই থাকে।
    for (final String classField in const <String>['classNo', 'class_no']) {
      for (final String sub in wantSubjects) {
        String? cursorDocId;
        String? lastSeenDocId;
        while (true) {
          if (byDoc.length >= limit) {
            // ff #5: ঠিক limit-এ পৌঁছালেই "কাটা পড়েছে"
            // নয় — আরও একটা আছে কিনা probe করে তবেই।
            if (!truncated && lastSeenDocId != null) {
              final List<Map<String, dynamic>> probe =
                  await _runQueryDocs(<String, dynamic>{
                'from': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'collectionId': kFirestoreQuestionsCollection,
                  },
                ],
                'where': <String, dynamic>{
                  'compositeFilter': <String, dynamic>{
                    'op': 'AND',
                    'filters': <Map<String, dynamic>>[
                      _inFilter(classField, classValues),
                      _eqFilter('subject', sub),
                    ],
                  },
                },
                'orderBy': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'field': <String, dynamic>{'fieldPath': '__name__'},
                    'direction': 'ASCENDING',
                  },
                ],
                'startAt': <String, dynamic>{
                  'values': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'referenceValue':
                          'projects/$kFirestoreProjectId/databases/'
                              '$kFirestoreDatabaseId/documents/'
                              '$kFirestoreQuestionsCollection/$lastSeenDocId',
                    },
                  ],
                  'before': false,
                },
                'limit': 5,
              });
              truncated = probe.any((Map<String, dynamic> d) =>
                  !byDoc.containsKey('${d['_docId'] ?? d['id'] ?? ''}'));
            }
            break;
          }
          final int pageSize =
              limit - byDoc.length > 300 ? 300 : limit - byDoc.length;
          final List<Map<String, dynamic>> docs =
              await _runQueryDocs(<String, dynamic>{
            'from': <Map<String, dynamic>>[
              <String, dynamic>{
                'collectionId': kFirestoreQuestionsCollection,
              },
            ],
            'where': <String, dynamic>{
              'compositeFilter': <String, dynamic>{
                'op': 'AND',
                'filters': <Map<String, dynamic>>[
                  _inFilter(classField, classValues),
                  _eqFilter('subject', sub),
                ],
              },
            },
            'orderBy': <Map<String, dynamic>>[
              <String, dynamic>{
                'field': <String, dynamic>{'fieldPath': '__name__'},
                'direction': 'ASCENDING',
              },
            ],
            if (cursorDocId != null)
              'startAt': <String, dynamic>{
                'values': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'referenceValue':
                        'projects/$kFirestoreProjectId/databases/'
                            '$kFirestoreDatabaseId/documents/'
                            '$kFirestoreQuestionsCollection/$cursorDocId',
                  },
                ],
                'before': false,
              },
            'limit': pageSize,
          });
          String? lastDocId;
          for (final Map<String, dynamic> d in docs) {
            final String key = '${d['_docId'] ?? d['id'] ?? ''}';
            if (key.isNotEmpty) {
              byDoc[key] = d;
              lastDocId = key;
            }
          }
          if (docs.length < pageSize || lastDocId == null) break;
          if (lastDocId == cursorDocId) break; // cursor আটকে গেলে loop নয়
          cursorDocId = lastDocId;
          lastSeenDocId = lastDocId;
        }
        if (truncated) break;
      }
      if (truncated) break;
    }
    return (byDoc.values.toList(), truncated);
  }

  /// ff #4: যেকোনো collection-এর document id ধরে আনা
  /// (:batchGet, ২০০ করে) — pack chunk-এর sequential
  /// N+1 read-এর বদলে এক round-trip। [rawDocIds] true
  /// হলে id হুবহু document id (pack chunk), নাহলে
  /// [documentIdFor] নিয়মে বদলানো হয় (প্রশ্ন id)।
  /// ফেরত: docId -> document (না থাকলে entry নেই)।
  Future<Map<String, Map<String, dynamic>>> batchGetDocuments({
    required String collection,
    required List<String> docIds,
    bool rawDocIds = false,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    _requireConfigured();
    if (!_validCollection(collection)) {
      throw FirestoreException('Firestore collection নাম ঠিক নয়: $collection',
          status: 'INVALID_ARGUMENT');
    }
    final Map<String, Map<String, dynamic>> out =
        <String, Map<String, dynamic>>{};
    final List<String> want = docIds
        .map((String e) => e.trim())
        .where((String e) => e.isNotEmpty)
        .toSet()
        .toList();
    for (int i = 0; i < want.length; i += 200) {
      final List<String> chunk =
          want.sublist(i, i + 200 > want.length ? want.length : i + 200);
      final http.Response res = await _sendOnce(() => _client
          .post(
            _uri(':batchGet'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'documents': <String>[
                for (final String id in chunk)
                  'projects/$kFirestoreProjectId/databases/'
                      '$kFirestoreDatabaseId/documents/'
                      '$collection/${rawDocIds ? id : documentIdFor(id)}',
              ],
            }),
          )
          .timeout(timeout));
      final dynamic decoded;
      try {
        decoded = jsonDecode(res.body);
      } on FormatException {
        throw FirestoreException('Firestore উত্তর পড়া যায়নি (ভাঙা JSON)।',
            statusCode: res.statusCode, status: 'INTERNAL');
      }
      if (decoded is! List) {
        if (decoded is Map && decoded['error'] != null) {
          throw _errorFrom(http.Response(jsonEncode(decoded), res.statusCode));
        }
        throw FirestoreException('Firestore উত্তর ঠিক আকারে আসেনি।',
            statusCode: res.statusCode, status: 'INTERNAL');
      }
      for (final dynamic row in decoded) {
        if (row is! Map) continue;
        if (row['error'] != null) {
          throw _errorFrom(http.Response(
              jsonEncode(<String, dynamic>{'error': row['error']}),
              res.statusCode == 200 ? 400 : res.statusCode));
        }
        final Object? found = row['found'];
        if (found is Map) {
          final Map<String, dynamic> doc = _decodeDocument(found);
          final String docId = '${doc['_docId'] ?? ''}';
          if (docId.isNotEmpty) out[docId] = doc;
        }
        // 'missing' row: ওই id Firestore-এ নেই — স্বাভাবিক।
      }
    }
    return out;
  }

  /// id ধরে প্রশ্ন আনা (:batchGet, ২০০ করে) — saved set/Live-এর
  /// Firestore প্রশ্নের জন্য। Document id import-এর সময়
  /// [documentIdFor] দিয়ে বসেছিল, এখানেও একই নিয়ম।
  Future<List<Map<String, dynamic>>> fetchQuestionsByIds(
      List<String> ids) async {
    final Map<String, Map<String, dynamic>> byDocId =
        await batchGetDocuments(
            collection: kFirestoreQuestionsCollection,
            docIds: ids,
            timeout: const Duration(seconds: 8));
    return byDocId.values.toList();
  }

  /// এক class-scope + subject-এর Firestore প্রশ্ন সংখ্যা
  /// (aggregation count — document আসে না)। classNo/class_no
  /// দুই field-এর count যোগ হয়; একই document-এ দুটো field-ই
  /// থাকলে দ্বিগুণ হতে পারে বলে caller এটা শুধু Supabase-এ
  /// বইটাই না থাকলে (নতুন বই দেখাতে) ব্যবহার করে।
  // ff #22: count-এর ছোট TTL cache — Home/shelf বারবার
  // একই aggregation চালিয়ে read quota পোড়াত।
  static final Map<String, (int, DateTime)> _countCache =
      <String, (int, DateTime)>{};

  Future<int> countQuestionsScope({
    required List<int> classNos,
    required String subject,
  }) async {
    _requireConfigured();
    final String sub = subject.trim();
    if (classNos.isEmpty || sub.isEmpty) return 0;
    final String cacheKey = '${(classNos.toSet().toList()..sort()).join(',')}|$sub';
    final (int, DateTime)? hit = _countCache[cacheKey];
    if (hit != null &&
        DateTime.now().difference(hit.$2) < const Duration(minutes: 2)) {
      return hit.$1;
    }
    final List<Object> classValues = <Object>[
      for (final int c in classNos) ...<Object>[c, '$c'],
    ];
    int total = 0;
    for (final String classField in const <String>['classNo', 'class_no']) {
      final http.Response res = await _sendOnce(() => _client
          .post(
            _uri(':runAggregationQuery'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'structuredAggregationQuery': <String, dynamic>{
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
                        _inFilter(classField, classValues),
                        _eqFilter('subject', sub),
                      ],
                    },
                  },
                },
                'aggregations': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'count': <String, dynamic>{},
                    'alias': 'n',
                  },
                ],
              },
            }),
          )
          .timeout(const Duration(seconds: 8)));
      final dynamic decoded;
      try {
        decoded = jsonDecode(res.body);
      } on FormatException {
        throw FirestoreException('Firestore count উত্তর পড়া যায়নি।',
            statusCode: res.statusCode, status: 'INTERNAL');
      }
      if (decoded is! List) {
        if (decoded is Map && decoded['error'] != null) {
          throw _errorFrom(http.Response(jsonEncode(decoded), res.statusCode));
        }
        throw FirestoreException('Firestore count উত্তর ঠিক আকারে আসেনি।',
            statusCode: res.statusCode, status: 'INTERNAL');
      }
      for (final dynamic row in decoded) {
        if (row is! Map) continue;
        if (row['error'] != null) {
          throw _errorFrom(http.Response(
              jsonEncode(<String, dynamic>{'error': row['error']}),
              res.statusCode == 200 ? 400 : res.statusCode));
        }
        final Object? result = row['result'];
        if (result is Map) {
          final Object? fields = result['aggregateFields'];
          if (fields is Map) {
            final Object? v = decodeValue(fields['n']);
            if (v is num) total += v.toInt();
          }
        }
      }
    }
    if (_countCache.length > 256) _countCache.clear();
    _countCache[cacheKey] = (total, DateTime.now());
    return total;
  }

  /// gq: একটা document নির্দিষ্ট id-তে লেখা (Live Exam)।
  /// createOnly হলে একই id আগে থাকলে ব্যর্থ (code দখল
  /// আটকাতে) — FirestoreException status ALREADY_EXISTS।
  Future<void> putDocument({
    required String collection,
    required String docId,
    required Map<String, dynamic> fields,
    bool createOnly = false,
  }) async {
    _requireConfigured();
    if (!_validCollection(collection) || docId.trim().isEmpty) {
      throw FirestoreException('Firestore document ঠিক নয়: $collection/$docId',
          status: 'INVALID_ARGUMENT');
    }
    await _sendWithRetry(() => _client
        .patch(
          _uri('/$collection/${Uri.encodeComponent(docId)}',
              createOnly
                  ? <String, String>{'currentDocument.exists': 'false'}
                  : null),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{
            'fields': <String, dynamic>{
              for (final MapEntry<String, dynamic> e in fields.entries)
                e.key: encodeValue(e.value),
            },
          }),
        )
        .timeout(const Duration(seconds: 60)));
  }

  /// gq: এক field-এর মান ধরে document খোঁজা (Live Exam:
  /// tutor_id/student_id/code ধরে তালিকা)। পুরো collection
  /// টানা নয়, limit পর্যন্তই।
  Future<List<Map<String, dynamic>>> queryByField({
    required String collection,
    required String field,
    required Object value,
    int limit = 200,
  }) async {
    _requireConfigured();
    if (!_validCollection(collection) || !_eoRe2.hasMatch(field)) {
      throw FirestoreException('Firestore query ঠিক নয়: $collection.$field',
          status: 'INVALID_ARGUMENT');
    }
    final http.Response res = await _sendWithRetry(() => _client
        .post(
          _uri(':runQuery'),
          headers: _headers,
          body: jsonEncode(<String, dynamic>{
            'structuredQuery': <String, dynamic>{
              'from': <Map<String, dynamic>>[
                <String, dynamic>{'collectionId': collection},
              ],
              'where': <String, dynamic>{
                'fieldFilter': <String, dynamic>{
                  'field': <String, dynamic>{'fieldPath': field},
                  'op': 'EQUAL',
                  'value': encodeValue(value),
                },
              },
              'limit': limit,
            },
          }),
        )
        .timeout(const Duration(seconds: 60)));
    final dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } on FormatException {
      throw FirestoreException('Firestore উত্তর পড়া যায়নি (ভাঙা JSON)।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    if (decoded is! List) {
      throw FirestoreException('Firestore উত্তর ঠিক আকারে আসেনি।',
          statusCode: res.statusCode, status: 'INTERNAL');
    }
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    for (final dynamic row in decoded) {
      if (row is! Map) continue;
      if (row['error'] != null) {
        throw _errorFrom(http.Response(
            jsonEncode(<String, dynamic>{'error': row['error']}),
            res.statusCode == 200 ? 400 : res.statusCode));
      }
      final Object? doc = row['document'];
      if (doc is Map) out.add(_decodeDocument(doc));
    }
    return out;
  }
}
