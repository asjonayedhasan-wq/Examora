// English Version translation (ft hybrid, akter 2026-12-31)।
// Database-এ stored থাকলে সেটাই আগে; না থাকলে online
// থেকে এসে database (Firestore translations)-এ store
// হবে — পরেরবার stored থেকেই আসবে, contradict নয়।
//
// পথ: ১) ফোনের cache (offline-এও চলে) → ২) Firestore
// `translations` collection-এ stored অনুবাদ (আগে import করা
// authentic অনুবাদই আগে) → ৩) না থাকলে Translate চাপে
// auto-translate হয়ে Firestore-এ save + ফোনে cache, পরে
// offline-এও একই অনুবাদ। নতুন প্রশ্নের জন্য বারবার manual
// upload লাগবে না।
//
// সৎ সীমা: auto-translate বিনামূল্যের Google Translate
// endpoint দিয়ে হয় (app-এ কোনো API key নয়); NCTB
// পরিভাষার মূল শব্দগুলো glossary দিয়ে আগেই বসানো হয়,
// তবু stored/import করা অনুবাদের মানই authentic ধরা হবে।
// Auto অনুবাদ Firestore-এ `source: 'auto'` চিহ্নসহ থাকে,
// পরে ভালো অনুবাদ import করলে একই id-তে বদলে যাবে।

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'firestore_service.dart';
import 'store.dart' show Question;

class QuestionTranslation {
  const QuestionTranslation({
    required this.stemEn,
    required this.optionsEn,
    required this.answerEn,
    required this.explanationEn,
    required this.fromStored,
  });

  final String stemEn;
  final List<String> optionsEn;
  final String answerEn;
  final String explanationEn;

  /// true = Firestore-এ আগে থেকে stored/import করা অনুবাদ,
  /// false = এইমাত্র auto-translate।
  final bool fromStored;

  Map<String, dynamic> toCacheJson() => <String, dynamic>{
        'stem_en': stemEn,
        'options_en': optionsEn,
        'answer_en': answerEn,
        'explanation_en': explanationEn,
        'stored': fromStored,
      };

  static QuestionTranslation? fromMap(Map<dynamic, dynamic> m,
      {required bool stored}) {
    final String stem = '${m['stem_en'] ?? m['stemEn'] ?? ''}'.trim();
    if (stem.isEmpty) return null;
    final Object? rawOptions = m['options_en'] ?? m['optionsEn'];
    return QuestionTranslation(
      stemEn: stem,
      optionsEn: <String>[
        if (rawOptions is List)
          for (final Object? o in rawOptions) '$o',
      ],
      answerEn: '${m['answer_en'] ?? m['answerEn'] ?? ''}'.trim(),
      explanationEn:
          '${m['explanation_en'] ?? m['explanationEn'] ?? ''}'.trim(),
      fromStored: stored,
    );
  }
}

class TranslationException implements Exception {
  TranslationException(this.message);
  final String message;
  @override
  String toString() => message;
}

class TranslationService {
  TranslationService._();
  static final TranslationService instance = TranslationService._();

  final Map<String, QuestionTranslation> _memory =
      <String, QuestionTranslation>{};
  final Map<String, Future<QuestionTranslation>> _inFlight =
      <String, Future<QuestionTranslation>>{};

  static final RegExp _bangla = RegExp(r'[\u0980-\u09FF]');

  /// বাংলা ১ম/২য় আর English বিষয়ে Translate নয় (আগের নিয়ম);
  /// stem/option-এ বাংলা না থাকলেও নয় (ইতিমধ্যে English)।
  static bool canTranslate(Question q) {
    final String s = q.subject;
    if (s.contains('বাংলা') ||
        s.contains('সহপাঠ') ||
        s.toLowerCase().contains('bangla') ||
        s.toLowerCase().contains('english') ||
        s.contains('ইংরেজি')) {
      return false;
    }
    return _bangla.hasMatch(q.stem) ||
        q.options.any(_bangla.hasMatch) ||
        _bangla.hasMatch(q.answer);
  }

  String _cacheKey(String id) => 'tr_en_$id';

  Future<QuestionTranslation> translate(Question q) {
    final QuestionTranslation? hit = _memory[q.id];
    if (hit != null) return Future<QuestionTranslation>.value(hit);
    // একই প্রশ্নে বারবার চাপে একটাই কাজ চলবে।
    return _inFlight.putIfAbsent(q.id, () async {
      try {
        final QuestionTranslation t = await _translate(q);
        _memory[q.id] = t;
        return t;
      } finally {
        _inFlight.remove(q.id);
      }
    });
  }

  Future<QuestionTranslation> _translate(Question q) async {
    // ১) ফোনের cache — offline-এও।
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? cached = prefs.getString(_cacheKey(q.id));
      if (cached != null && cached.isNotEmpty) {
        final Object? decoded = jsonDecode(cached);
        if (decoded is Map) {
          final QuestionTranslation? t = QuestionTranslation.fromMap(decoded,
              stored: decoded['stored'] == true);
          if (t != null) return t;
        }
      }
    } catch (_) {
      // Cache পড়া না গেলে পরের পথ।
    }

    // ২) Firestore stored অনুবাদ।
    try {
      final Map<String, dynamic>? doc = await FirestoreService().getDocument(
        kFirestoreTranslationsCollection,
        FirestoreService.documentIdFor(q.id),
      );
      if (doc != null) {
        final QuestionTranslation? t =
            QuestionTranslation.fromMap(doc, stored: true);
        if (t != null) {
          await _saveCache(q.id, t);
          return t;
        }
      }
    } catch (_) {
      // Firestore না পেলে auto পথে যাওয়া যাবে; দুটোই
      // ব্যর্থ হলে নিচে স্পষ্ট বার্তা।
    }

    // ৩) Auto-translate → save (Firestore + cache)।
    final QuestionTranslation t = await _autoTranslate(q);
    await _saveCache(q.id, t);
    // Save ব্যর্থ হলেও অনুবাদ দেখানো আটকাবে না; পরের বার
    // আবার চেষ্টা হবে (cache তো ফোনে আছেই)।
    try {
      await FirestoreService().importTranslations(<Map<String, dynamic>>[
        <String, dynamic>{
          'id': q.id,
          'stem_en': t.stemEn,
          'options_en': t.optionsEn,
          'answer_en': t.answerEn,
          'explanation_en': t.explanationEn,
          'subject': q.subject,
          'chapter': q.chapter,
          'classNo': q.classNo,
          'source': 'auto',
        },
      ]);
    } catch (_) {}
    return t;
  }

  /// ft Management batch: database-এ stored না থাকলে online
  /// translate করে store করো। true = নতুন store, false =
  /// আগেই stored ছিল (online ডাকা হয়নি)।
  Future<bool> ensureStored(Question q) async {
    final Map<String, dynamic>? doc = await FirestoreService().getDocument(
      kFirestoreTranslationsCollection,
      FirestoreService.documentIdFor(q.id),
    );
    if (doc != null &&
        QuestionTranslation.fromMap(doc, stored: true) != null) {
      return false;
    }
    final QuestionTranslation t = await _autoTranslate(q);
    await _saveCache(q.id, t);
    await FirestoreService().importTranslations(<Map<String, dynamic>>[
      <String, dynamic>{
        'id': q.id,
        'stem_en': t.stemEn,
        'options_en': t.optionsEn,
        'answer_en': t.answerEn,
        'explanation_en': t.explanationEn,
        'subject': q.subject,
        'chapter': q.chapter,
        'classNo': q.classNo,
        'source': 'auto',
      },
    ]);
    _memory[q.id] = t;
    return true;
  }

  // ---- fu: Settings translation download ----
  // Stored অনুবাদ আগেই ফোনে নামিয়ে cache — Translate চাপলে
  // সঙ্গে সঙ্গে, offline-এও। সব, অথবা শুধু এক class।
  bool _downloadStop = false;
  void stopDownload() => _downloadStop = true;

  Future<int> _cacheDocs(List<Map<String, dynamic>> docs) async {
    int saved = 0;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final Map<String, dynamic> doc in docs) {
      final String id = '${doc['id'] ?? doc['_docId'] ?? ''}'.trim();
      if (id.isEmpty || id == 'null') continue;
      final QuestionTranslation? t =
          QuestionTranslation.fromMap(doc, stored: true);
      if (t == null) continue;
      await prefs.setString(_cacheKey(id), jsonEncode(t.toCacheJson()));
      _memory[id] = t;
      saved++;
    }
    return saved;
  }

  Future<void> _recordDownload(String scope, int count) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt('tr_dl_${scope}_count', count);
      await prefs.setString(
          'tr_dl_${scope}_at', DateTime.now().toIso8601String());
    } catch (_) {}
  }

  /// আগে download করা সংখ্যা (scope: 'all' বা 'class9')।
  Future<int> downloadedCount(String scope) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getInt('tr_dl_${scope}_count') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// সব stored translation page ধরে download। ফেরত মোট saved।
  Future<int> downloadAll({void Function(int saved)? onProgress}) async {
    _downloadStop = false;
    int saved = 0;
    String? pageToken;
    while (!_downloadStop) {
      final FirestorePage page = await FirestoreService().fetchDocumentsPage(
        collection: kFirestoreTranslationsCollection,
        limit: 300,
        pageToken: pageToken,
      );
      saved += await _cacheDocs(page.documents);
      onProgress?.call(saved);
      if (!page.hasMore) break;
      pageToken = page.nextPageToken;
    }
    if (!_downloadStop) await _recordDownload('all', saved);
    return saved;
  }

  /// শুধু এক class-এর stored translation। classNo field ধরে
  /// query; পুরনো import-এ classNo না থাকলে id-র class চিহ্ন
  /// (c3tb…, -c1math…) মিলিয়ে scan — তবু না পেলে 0।
  Future<int> downloadClass(int classNo,
      {void Function(int saved)? onProgress}) async {
    _downloadStop = false;
    int saved = 0;
    int offset = 0;
    while (!_downloadStop) {
      final List<Map<String, dynamic>> docs =
          await FirestoreService().queryTranslationsByClassPage(
        classNo: classNo,
        offset: offset,
        limit: 300,
      );
      if (docs.isEmpty) break;
      saved += await _cacheDocs(docs);
      onProgress?.call(saved);
      offset += docs.length;
      if (docs.length < 300) break;
    }
    if (saved == 0 && !_downloadStop) {
      final RegExp mark = RegExp(
          '(^|[-_])c$classNo(tb|ex|math|mcq|cq|short|[-_])');
      String? pageToken;
      while (!_downloadStop) {
        final FirestorePage page =
            await FirestoreService().fetchDocumentsPage(
          collection: kFirestoreTranslationsCollection,
          limit: 300,
          pageToken: pageToken,
        );
        saved += await _cacheDocs(<Map<String, dynamic>>[
          for (final Map<String, dynamic> d in page.documents)
            if (mark.hasMatch('${d['id'] ?? d['_docId'] ?? ''}')) d,
        ]);
        onProgress?.call(saved);
        if (!page.hasMore) break;
        pageToken = page.nextPageToken;
      }
    }
    if (!_downloadStop && saved > 0) {
      await _recordDownload('class$classNo', saved);
    }
    return saved;
  }

  Future<void> _saveCache(String id, QuestionTranslation t) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey(id), jsonEncode(t.toCacheJson()));
    } catch (_) {}
  }

  Future<QuestionTranslation> _autoTranslate(Question q) async {
    final String stemEn = await _translateText(q.stem);
    final List<String> optionsEn = <String>[];
    for (final String o in q.options) {
      optionsEn.add(await _translateText(o));
    }
    // উত্তর option-এর সঙ্গে হুবহু মিলিয়ে রাখা (আগের নিয়ম):
    // answer কোনো option হলে সেই option-এর অনুবাদই উত্তর।
    String answerEn = '';
    final int answerIndex = q.options.indexWhere(
        (String o) => o.trim() == q.answer.trim() && q.answer.trim().isNotEmpty);
    if (answerIndex >= 0 && answerIndex < optionsEn.length) {
      answerEn = optionsEn[answerIndex];
    } else if (q.answer.trim().isNotEmpty) {
      answerEn = await _translateText(q.answer);
    }
    final String explanationEn = q.explanation.trim().isEmpty
        ? ''
        : await _translateText(q.explanation);
    if (stemEn.trim().isEmpty) {
      throw TranslationException(
          'অনুবাদ হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো।');
    }
    return QuestionTranslation(
      stemEn: stemEn,
      optionsEn: optionsEn,
      answerEn: answerEn,
      explanationEn: explanationEn,
      fromStored: false,
    );
  }

  // NCTB পরিভাষা (translation prompt-এর তালিকা থেকে মূলগুলো):
  // auto-translate-এর আগে বসালে textbook-এর শব্দই থাকে।
  static const Map<String, String> _glossary = <String, String>{
    'সৃজনশীল প্রশ্ন': 'creative question',
    'বহুনির্বাচনি প্রশ্ন': 'multiple choice question',
    'সংক্ষিপ্ত প্রশ্ন': 'short question',
    'উদ্দীপক': 'stimulus',
    'পূর্ণমান': 'full marks',
    'বাস্তব সংখ্যা': 'real number',
    'মূলদ সংখ্যা': 'rational number',
    'অমূলদ সংখ্যা': 'irrational number',
    'উপসেট': 'subset',
    'ছেদ সেট': 'intersection set',
    'সংযোগ সেট': 'union set',
    'সমীকরণ': 'equation',
    'অসমতা': 'inequality',
    'বহুপদী': 'polynomial',
    'উৎপাদক': 'factor',
    'সমানুপাত': 'proportion',
    'শতকরা': 'percentage',
    'সরল মুনাফা': 'simple profit',
    'চক্রবৃদ্ধি মুনাফা': 'compound profit',
    'সমান্তর ধারা': 'arithmetic series',
    'গুণোত্তর ধারা': 'geometric series',
    'ত্রিভুজ': 'triangle',
    'চতুর্ভুজ': 'quadrilateral',
    'বৃত্ত': 'circle',
    'ব্যাসার্ধ': 'radius',
    'পরিধি': 'circumference',
    'ক্ষেত্রফল': 'area',
    'আয়তন': 'volume',
    'পরিমিতি': 'mensuration',
    'ত্রিকোণমিতি': 'trigonometry',
    'সমকোণ': 'right angle',
    'সূক্ষ্মকোণ': 'acute angle',
    'স্থূলকোণ': 'obtuse angle',
    'লম্ব': 'perpendicular',
    'সমান্তরাল': 'parallel',
    'স্পর্শক': 'tangent',
    'উপপাদ্য': 'theorem',
    'স্থানাঙ্ক': 'coordinate',
    'ঢাল': 'slope',
    'সম্ভাবনা': 'probability',
    'পরিসংখ্যান': 'statistics',
    'মধ্যক': 'median',
    'প্রচুরক': 'mode',
    'লেখচিত্র': 'graph',
    'বেগ': 'velocity',
    'ত্বরণ': 'acceleration',
    'ভরবেগ': 'momentum',
    'ক্ষমতা': 'power',
    'শক্তি': 'energy',
    'চাপ': 'pressure',
    'ঘনত্ব': 'density',
    'তাপমাত্রা': 'temperature',
    'তড়িৎ প্রবাহ': 'electric current',
    'বিভব পার্থক্য': 'potential difference',
    'রোধ': 'resistance',
    'লেন্স': 'lens',
    'প্রতিসরণ': 'refraction',
    'প্রতিফলন': 'reflection',
    'তরঙ্গ': 'wave',
    'কম্পাঙ্ক': 'frequency',
    'তরঙ্গদৈর্ঘ্য': 'wavelength',
    'মৌল': 'element',
    'যৌগ': 'compound',
    'পরমাণু': 'atom',
    'অণু': 'molecule',
    'আয়ন': 'ion',
    'ক্ষার': 'alkali',
    'লবণ': 'salt',
    'জারণ': 'oxidation',
    'বিজারণ': 'reduction',
    'পর্যায় সারণি': 'periodic table',
    'যোজ্যতা': 'valency',
    'মোল': 'mole',
    'দ্রবণ': 'solution',
    'ঘনমাত্রা': 'concentration',
    'কোষ': 'cell',
    'টিস্যু': 'tissue',
    'সালোকসংশ্লেষণ': 'photosynthesis',
    'শ্বসন': 'respiration',
    'পরিপাক': 'digestion',
    'রক্ত সংবহন': 'blood circulation',
    'স্নায়ু': 'nerve',
    'হরমোন': 'hormone',
    'জিন': 'gene',
    'বংশগতি': 'heredity',
    'বিবর্তন': 'evolution',
    'বাস্তুতন্ত্র': 'ecosystem',
  };

  static final RegExp _protected = RegExp(
      r'\[figure:[^\]]*\]|\$[^$]*\$|\\\([^)]*\\\)|\\\[[\s\S]*?\\\]');

  Future<String> _translateText(String raw) async {
    String text = raw.trim();
    if (text.isEmpty) return '';
    if (!_bangla.hasMatch(text)) return text;
    // সূত্র/চিত্র হুবহু: placeholder বসিয়ে পরে ফেরত।
    final List<String> keep = <String>[];
    text = text.replaceAllMapped(_protected, (Match m) {
      keep.add(m.group(0)!);
      return ' @@${keep.length - 1}@@ ';
    });
    final List<String> terms = _glossary.keys.toList()
      ..sort((String a, String b) => b.length.compareTo(a.length));
    for (final String term in terms) {
      if (text.contains(term)) {
        text = text.replaceAll(term, ' ${_glossary[term]} ');
      }
    }
    // লম্বা লেখা লাইন ধরে ভাগ (endpoint-এর সীমা এড়াতে)।
    final List<String> chunks = <String>[];
    String current = '';
    for (final String line in text.split('\n')) {
      if (current.isNotEmpty && current.length + line.length > 1400) {
        chunks.add(current);
        current = line;
      } else {
        current = current.isEmpty ? line : '$current\n$line';
      }
    }
    if (current.isNotEmpty) chunks.add(current);
    final List<String> out = <String>[];
    for (final String chunk in chunks) {
      out.add(await _translateChunk(chunk));
    }
    String result = out.join('\n');
    for (int i = 0; i < keep.length; i++) {
      result = result.replaceAll(RegExp('@@\\s*$i\\s*@@'), keep[i]);
    }
    return result.trim();
  }

  Future<String> _translateChunk(String chunk) async {
    if (!_bangla.hasMatch(chunk)) return chunk;
    final Uri uri = Uri.https(
      'translate.googleapis.com',
      '/translate_a/single',
      <String, String>{
        'client': 'gtx',
        'sl': 'bn',
        'tl': 'en',
        'dt': 't',
        'q': chunk,
      },
    );
    final http.Response res;
    try {
      res = await http.get(uri).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw TranslationException(
          'অনুবাদ হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো।');
    }
    if (res.statusCode != 200) {
      throw TranslationException(
          'অনুবাদ হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো।');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw TranslationException('অনুবাদ পড়া যায়নি — আবার চেষ্টা করো।');
    }
    // [[[translated, original, ...], ...], ...]
    final StringBuffer sb = StringBuffer();
    if (decoded is List && decoded.isNotEmpty && decoded.first is List) {
      for (final Object? part in decoded.first as List) {
        if (part is List && part.isNotEmpty && part.first is String) {
          sb.write(part.first as String);
        }
      }
    }
    final String result = sb.toString().trim();
    if (result.isEmpty) {
      throw TranslationException('অনুবাদ হয়নি — আবার চেষ্টা করো।');
    }
    return result;
  }
}
