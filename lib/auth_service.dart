// Examelia account system — Supabase Auth + database sync.
// Project URL আর publishable key প্রকাশ্য মান, অ্যাপে থাকা নিরাপদ;
// চাইলে build-time dart-define (GitHub secrets) দিয়ে বদলানো যায়:
//   EXAMELIA_SUPABASE_URL, EXAMELIA_SUPABASE_ANON_KEY
// secret/service_role key কখনো অ্যাপে থাকে না। Author কিনা সেটা সার্ভার
// (RLS/RPC) ঠিক করে, অ্যাপে email মিলিয়ে নয়।

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data.dart';
import 'download_engine.dart';
import 'firestore_service.dart';
import 'pack_migration.dart';
import 'pack_file_stub.dart' if (dart.library.io) 'pack_file_io.dart';
import 'store.dart';

// Admission (13) প্রশ্ন HSC (11)-তেও দেখাবে; HSC প্রশ্ন Admission-এ নয়।
// এই helper data.dart-তেও আছে; এখানে আবার রাখা হলো যাতে কোনো একটা
// ফাইল GitHub-এ না পৌঁছালেও build না ভাঙে (local definition-ই আগে
// ব্যবহৃত হয়, imported-টা ঢাকা পড়ে — Dart-এ এটা বৈধ)।
bool classVisibleIn(int storedClassNo, int wantClassNo) {
  final int stored = normalizeClassNo(storedClassNo);
  final int want = normalizeClassNo(wantClassNo);
  if (stored == want) return true;
  // একমুখী alias: Admission (13) প্রশ্ন HSC (11)-তেও দেখাবে,
  // কিন্তু HSC প্রশ্ন Admission-এ কখনোই নয়।
  return stored == 13 && want == 11;
}

/// Supabase Storage key-তে বাংলা অক্ষর চলবে না (InvalidKey 400) —
/// তাই subject থেকে ASCII slug বানানো হয়। সূত্র pack upload ও
/// download, আর অনিশ্চিত chunk — সব জায়গায় এই একই mapping,
/// যাতে দুই দিকের path সবসময় মেলে। Pack-এর ভেতরে subject
/// নাম বাংলাতেই থাকে, শুধু file-এর key ASCII।
String storageSlugForSubject(String subject) {
  const Map<String, String> words = <String, String>{
    'গণিত': 'gonit',
    'উচ্চতর': 'ucchotor',
    'পদার্থবিজ্ঞান': 'podarthobiggan',
    'পদার্থ': 'podartho',
    'রসায়ন': 'rosayon',
    'জীববিজ্ঞান': 'jibbiggan',
    'বিজ্ঞান': 'biggan',
    'তথ্য': 'tottho',
    'যোগাযোগ': 'jogajog',
    'প্রযুক্তি': 'projukti',
    'ফিন্যান্স': 'finance',
    'ব্যাংকিং': 'banking',
    'বীমা': 'bima',
    'হিসাববিজ্ঞান': 'hisabbiggan',
    'বাংলা': 'bangla',
    'ইংরেজি': 'english',
    'পত্র': 'potro',
    '১ম': '1st',
    '২য়': '2nd',
    'ও': 'o',
  };
  final String sub = canonicalSubject(subject).trim();
  final List<String> parts = <String>[];
  bool unknown = false;
  for (final String w in sub.split(RegExp(r'[\s,]+'))) {
    if (w.isEmpty) continue;
    final String? mapped = words[w];
    if (mapped != null) {
      parts.add(mapped);
    } else if (RegExp(r'^[A-Za-z0-9&+.-]+$').hasMatch(w)) {
      parts.add(w.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'));
    } else {
      unknown = true;
    }
  }
  String slug = parts
      .where((String p) => p.isNotEmpty)
      .join('-')
      .replaceAll(RegExp(r'-+'), '-');
  if (slug.isEmpty || unknown) {
    // অজানা বাংলা শব্দ থাকলে hash যোগ — দুটো আলাদা subject
    // একই slug-এ ধাক্কা খাবে না, আর mapping স্থির থাকবে।
    int h = 2166136261;
    for (final int c in sub.codeUnits) {
      h = ((h ^ c) * 16777619) & 0xffffffff;
    }
    final String hash = h.toRadixString(16).padLeft(8, '0');
    slug = slug.isEmpty ? 'subject-$hash' : '$slug-$hash';
  }
  return slug;
}

/// সূত্র pack-এর storage path (ASCII key): <classNo>/<slug>.json
String formulaPackPath(int classNo, String subject) =>
    '${normalizeClassNo(classNo)}/${storageSlugForSubject(formulaSubjectFor(classNo, subject))}.json';

/// Passage pack (English 1st, Class 6–HSC): সূত্রের একই file-storage bucket-এ
/// আলাদা passages/ folder — নতুন bucket/SQL লাগে না, author policy-ও
/// একই। Path: passages/<classNo>/<slug>.json
/// English বিষয়ের একটাই slug: 'English 1st Paper' আর
/// 'ইংরেজি ১ম পত্র' দুই নামেই একই pack path — নাহলে upload
/// এক path-এ, download অন্য path-এ গিয়ে 404 (akter
/// ২০২৬-১২-২৫ Seen/Unseen load না হওয়া)। Class-ও normalize:
/// HSC 12 দিয়ে খুললেও pack passages/11/-তেই থাকে।
String englishPackSlug(String subject) {
  final String sub = canonicalSubject(subject).trim().toLowerCase();
  if (sub.contains('1st') || sub.contains('১ম') || sub.contains('first')) {
    return 'english-1st-paper';
  }
  if (sub.contains('2nd') || sub.contains('২য়') || sub.contains('second')) {
    return 'english-2nd-paper';
  }
  if (sub == 'english' || sub == 'ইংরেজি') return 'english';
  return storageSlugForSubject(subject);
}

String passagePackPath(int classNo, String subject) =>
    'passages/${normalizeClassNo(classNo)}/${englishPackSlug(subject)}.json';

/// Grammar rules pack (akter, ২০২৬-১২-২৫): SSC/HSC/Admission
/// English grammar-এর নিয়ম+example, প্রশ্নের আগে hide/show।
/// সূত্র/Passage-এর একই bucket, grammar/ folder — নতুন
/// bucket/SQL লাগে না। Path: grammar/<classNo>/<slug>.json
/// Pack: {"type":"grammar_rules","classNo":9,
/// "subject":"English 2nd Paper","topics":[{"chapter":...,
/// "keywords":[...],"title":...,"rules":[{"rule":...,
/// "example":...,"note":...}]}]}
String grammarRulesPackPath(int classNo, String subject) =>
    'grammar/${normalizeClassNo(classNo)}/'
    '${englishPackSlug(subject)}.json';

/// English Sample pack: samples/<class>/english-<paper>-paper.json
/// (1st/2nd/admission আলাদা)। Login-এর সঙ্গে সম্পর্ক নেই,
/// শুধু file-storage pack path।
String englishSamplePackPathFor(int classNo, String paper) =>
    'samples/${normalizeClassNo(classNo)}/english-$paper-paper.json';

/// Sample pack path বিষয় অনুযায়ী: english / bangla আলাদা
/// ফাইল, একটা আরেকটাকে overwrite করবে না।
String samplePackPathFor(String kind, int classNo, String paper) =>
    'samples/${normalizeClassNo(classNo)}/$kind-$paper-paper.json';

/// CQ উত্তর pack (akter, ২০২৬-১২-২২): শুধু সৃজনশীলের পূর্ণ
/// উত্তর file storage-এ, সেখান থেকে load হবে — database-এ
/// space কম। MCQ উত্তর database-এই থাকে। সূত্রের একই public
/// bucket, answers/ folder। Path: answers/<classNo>/<slug>.json
/// Pack format: {"type":"cq_answers","classNo":9,"subject":"গণিত",
/// "version":1,"answers":{"<questionId>":"পূর্ণ উত্তর"}}
String cqAnswerPackPath(int classNo, String subject) =>
    'answers/${normalizeClassNo(classNo)}/'
    '${storageSlugForSubject(canonicalSubject(subject))}.json';

/// CQ উত্তর pack JSON থেকে id→উত্তর map। ভাঙা/অন্য format হলে
/// খালি map — app আগের মতোই চলবে, crash নয়।
/// Upload JSON থেকে CQ pack তালিকা: single, cq_answers_multi
/// ({packs:[...]}), সরাসরি array — তিনটাই। সূত্রের packs-এর
/// সাথে গুলিয়ে ফেলা যাবে না বলে type মিলিয়ে দেখা হয়।
List<dynamic> cqPacksFromDecoded(Object? decoded) {
  String typeOf(Object? m) =>
      m is Map ? '${m['type'] ?? ''}'.trim().toLowerCase() : '';
  if (decoded is Map &&
      typeOf(decoded) == 'cq_answers_multi' &&
      decoded['packs'] is List) {
    return List<dynamic>.from(decoded['packs'] as List<dynamic>);
  }
  if (decoded is List &&
      decoded.isNotEmpty &&
      decoded.every((dynamic e) =>
          typeOf(e) == 'cq_answers' && (e as Map)['answers'] is Map)) {
    return List<dynamic>.from(decoded);
  }
  if (decoded is Map &&
      typeOf(decoded) == 'cq_answers' &&
      decoded['answers'] is Map) {
    return <dynamic>[decoded];
  }
  return <dynamic>[];
}

Map<String, String> parseCqAnswerPack(Object? decoded) {
  final Map<String, String> out = <String, String>{};
  if (decoded is Map && decoded['answers'] is Map) {
    (decoded['answers'] as Map).forEach((Object? k, Object? v) {
      final String ans = '$v'.trim();
      if ('$k'.isNotEmpty && ans.isNotEmpty) out['$k'] = ans;
    });
  }
  return out;
}

/// প্রশ্ন pack (বড় প্রকল্পের পদ্ধতি, akter ২০২৬-১২-২২): বিষয়ের
/// সব প্রশ্ন আগে থেকে তৈরি একটা file হিসেবে file storage-এ
/// থাকে (সূত্র/Passage-এর একই public bucket, packs/ folder)।
/// User download মানে একটা file নামানো — database-এ হাজার
/// হাজার row query নয়, session/RLS-এর ওপরও নির্ভর নয়
/// (public read)। Database শুধু pack বানানোর সময় (পরিচালনা)
/// আর pack না থাকলে fallback-এ ব্যবহৃত হয়।
/// Path: packs/<classNo>/<slug>.json, তালিকা packs/manifest.json
String questionPackSubject(int classNo, String subject) =>
    banglaSubjectForEnglishVersion(subject) ?? canonicalSubject(subject);

String questionPackPath(int classNo, String subject) =>
    'packs/${normalizeClassNo(classNo)}/'
    '${storageSlugForSubject(questionPackSubject(classNo, subject))}.json';

const String questionPackManifestPath = 'packs/manifest.json';

/// Manifest থেকে একটা pack-এর entry (count/bytes/version)।
/// Manifest না থাকলে/ভাঙা হলে null — তখন database fallback।
Map<String, dynamic>? questionPackManifestEntry(
    Object? manifest, int classNo, String subject) {
  if (manifest is! Map) return null;
  final Object? packs = manifest['packs'];
  if (packs is! List) return null;
  final String wantPath = questionPackPath(classNo, subject);
  for (final Object? e in packs) {
    if (e is Map && e['path']?.toString() == wantPath) {
      return Map<String, dynamic>.from(e);
    }
  }
  return null;
}

/// Pack file-এর JSON থেকে প্রশ্নের row তালিকা। ভাঙা/খালি
/// pack হলে খালি তালিকা — caller database fallback-এ যাবে,
/// ভুয়া সফল download দেখাবে না।
List<Map<String, dynamic>> decodeQuestionPackRows(String raw) {
  try {
    final Object? decoded = jsonDecode(raw);
    final Object? rows = decoded is Map ? decoded['questions'] : decoded;
    if (rows is! List) return <Map<String, dynamic>>[];
    return rows
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> r) => Map<String, dynamic>.from(r))
        .where((Map<String, dynamic> r) =>
            (r['id'] ?? '').toString().isNotEmpty &&
            (r['stem'] ?? '').toString().isNotEmpty)
        .toList();
  } catch (_) {
    return <Map<String, dynamic>>[];
  }
}

/// Session সত্যিই ব্যবহারযোগ্য কিনা: শুধু session object
/// থাকলেই নয়, মেয়াদ শেষ হলে refresh লাগবে। মেয়াদ-শেষ
/// session নিয়ে query করলে RLS চুপচাপ 0 row দেয় (akter,
/// Build 110-এও Intermediate download fail, ২০২৬-১২-২২)।
/// Server query-তে অধ্যায় filter-এর regex: হুবহু নাম অথবা
/// সীমানাসহ prefix ('অধ্যায় ১' -> 'অধ্যায় ১: গুণ ও ভাগ'),
/// কিন্তু 'অধ্যায় ১০' নয়। chapterMatches-এর server রূপ।
String chapterFilterRegex(String chapter) {
  final String t = chapter.trim();
  final String esc = RegExp.escape(t);
  // eg root access: stored chapter শুধু topic নামে থাকলেও
  // ('পরিমিতি') full filter ('অধ্যায় ১৬: পরিমিতি') মিলবে,
  // আবার filter শুধু topic হলে stored full নামও মিলবে।
  // Boundary ছাড়া substring নয়, তাই অন্য অধ্যায় ঢুকবে না।
  final int colon = t.indexOf(':');
  if (colon >= 0 && colon + 1 < t.length) {
    final String topic = RegExp.escape(t.substring(colon + 1).trim());
    if (topic.isNotEmpty) {
      return '^($esc|$topic)([: \\-–—।(].*)?\$';
    }
  }
  return '^(.*[: \\-–—।(])?$esc([: \\-–—।(].*)?\$';
}

/// পূর্ণ অধ্যায় নাম থেকে সাধারণ prefix ('অধ্যায় ১: গুণ ও ভাগ'
/// -> 'অধ্যায় ১'), database-এ সাধারণ নামে থাকা row-এর জন্য।
String? genericChapterPrefix(String chapter) {
  final RegExpMatch? m =
      RegExp(r'^(অধ্যায় [০-৯]+)[: ]').firstMatch(chapter.trim());
  return m?.group(1);
}

bool packSessionUsable(
        {required bool hasSession,
        required bool isExpired,
        int? expiresAtSec,
        int? nowSec}) =>
    hasSession &&
    !isExpired &&
    // মেয়াদ শেষের ৫ মিনিট আগেই refresh (2026-12-28-bv):
    // query চলার মধ্যে expire হয়ে RLS 0 row দিত, HSC slot
    // 0 দেখাত logout/login ছাড়া ঠিক হতো না।
    (expiresAtSec == null || nowSec == null || expiresAtSec - nowSec > 300);

/// Pack RPC প্রথম page-এ খালি list দিলে সেটা "বিষয় ফাঁকা"
/// প্রমাণ নয় (akter, ২০২৬-১২-২৫: author পুরো-class download-এ
/// সব subject 0%-এ failed, অথচ সাধারণ অধ্যায় download চলছিল)।
/// RPC-র auth/RLS/filter-এ ০ এলে direct table query-তেই
/// যাচাই হবে — অধ্যায় download-এর প্রমাণিত পথ। মাঝপথের
/// page (afterId আছে) খালি মানেই সত্যিই শেষ।
bool packRpcEmptyNeedsDirectFallback(Object? res, String afterId) =>
    res is List && res.isEmpty && afterId.isEmpty;

/// উপ-অধ্যায় SQL (examelia-subchapter-run-once.sql) চালানোর
/// আগের অবস্থা চেনা: column-ই নেই (PGRST204/42703/schema
/// cache) — তখন sub_chapter ছাড়া retry, app ভাঙবে না।
bool isSubChapterColumnMissingError(Object e) {
  final String low = e.toString().toLowerCase();
  return low.contains('sub_chapter') &&
      (low.contains('pgrst204') ||
          low.contains('42703') ||
          low.contains('does not exist') ||
          low.contains('schema cache') ||
          low.contains('could not find'));
}

/// RPC-র নতুন p_sub_chapter param এখনো নেই (SQL চালানো হয়নি):
/// PGRST202 / function খুঁজে পাওয়া যাচ্ছে না। তখন পুরনো
/// signature-এ retry (filter ফাঁকা থাকলে হুবহু একই ফল)।
bool isSubChapterRpcMissingError(Object e) {
  final String low = e.toString().toLowerCase();
  return low.contains('p_sub_chapter') ||
      (low.contains('pgrst202') &&
          (low.contains('examelia_question_page') ||
              low.contains('examelia_pack_page')));
}

/// English 1st Paper Class 6, 7, 8, SSC (9/10) ও HSC (11/12) —
/// সব ক্লাসেই chapter > lesson (passage আছে এমন lesson) >
/// passage > অর্থ > word meaning > প্রশ্ন এই সাজ (akter)।
bool isEnglishSecondPaper(int classNo, String subject) {
  if (!const <int>[6, 7, 8, 9, 11, 13].contains(normalizeClassNo(classNo))) {
    return false;
  }
  final String sub = canonicalSubject(subject).trim().toLowerCase();
  return sub == 'english 2nd paper' ||
      sub == 'english second paper' ||
      sub.contains('ইংরেজি ২য়') ||
      sub.contains('english ২য়');
}

bool isEnglishFirstPaper(int classNo, String subject) {
  if (!const <int>[6, 7, 8, 9, 11].contains(normalizeClassNo(classNo))) {
    return false;
  }
  final String sub = canonicalSubject(subject).trim().toLowerCase();
  return sub == 'english 1st paper' ||
      sub == 'english first paper' ||
      sub.contains('ইংরেজি ১ম') ||
      sub.contains('english ১ম');
}

bool isSscEnglishFirstPaper(int classNo, String subject) =>
    normalizeClassNo(classNo) == 9 && isEnglishFirstPaper(classNo, subject);

/// সূত্র pack-এর subject নাম upload/download দুই দিকেই এক:
/// Admission (13) তালিকায় subject পত্র ছাড়া (পদার্থবিজ্ঞান),
/// কিন্তু সূত্র JSON-এ ১ম/২য় পত্র আলাদা থাকতে পারে — pack
/// পত্র ছাড়া নামে উঠবে, নাহলে download-এ মিলবে না।
String formulaSubjectFor(int classNo, String subject) {
  String sub = canonicalSubject(subject).trim();
  if (normalizeClassNo(classNo) == 13) {
    sub = sub
        .replaceAll(RegExp(r'\s*[১২]ম\s*পত্র$'), '')
        .replaceAll(RegExp(r'\s*২য়\s*পত্র$'), '')
        .trim();
  }
  return sub;
}

List<int> visibleClassNos(int wantClassNo) {
  final int want = normalizeClassNo(wantClassNo);
  if (want == 9) return const <int>[9, 10];
  if (want == 11) return const <int>[11, 12, 13];
  if (want == 13) return const <int>[13]; // Admission: শুধু Admission
  return <int>[want];
}

/// Pack download সত্যিই fail হলে (session নেই / সার্ভার 0 row
/// দিল / network ভাঙল) — UI plain Bengali বার্তা + retry দেখাবে,
/// চুপচাপ ফাঁকা অধ্যায়-তালিকায় ফিরবে না (akter-এর video,
/// ২০২৬-১২-২২: download popup -> সব অধ্যায়ে 'Download করলেই
/// প্রশ্ন আসবে' -> মোট ০টি -> আবার download, loop)।
class PackDownloadException implements Exception {
  const PackDownloadException(this.kind, [this.detail = '']);
  final String kind; // session | empty | network
  final String detail;
  @override
  String toString() => 'PackDownloadException($kind)';
}

/// 0 প্রশ্ন এলে সেটা সফল download নয় — cache-এও প্রশ্ন না
/// থাকলে failure হিসেবে দেখাতে হবে। আংশিক এসে থাকলে বা
/// cache-এ প্রশ্ন থাকলে সেই প্রশ্নই খুলবে।
/// Pack download-এ কোন কোন division-এর row আসবে। সাধারণ
/// বিষয় (বাংলা ১ম পত্র, English, ICT) যেকোনো বিভাগের screen
/// থেকে খুললেও download হবে: row সাধারণ/ফাঁকা/অন্য বিভাগের
/// নামে থাকলেও বাদ পড়বে না — দেখানোর filter client-এই।
/// HSC-তে সব বিভাগই ধরা হয় (Admission row-ও আসে)।
List<String>? packDivisionsFor(int classNo, String subject, String division) {
  classNo = normalizeClassNo(classNo);
  division = canonicalDivision(division);
  if (classNo <= 8 || division.isEmpty) return null;
  return <String>{
    division,
    '',
    'সাধারণ',
    'English Version',
    ...?sharedSubjectDivisions['$classNo|$subject'],
    // SSC/HSC/Admission: সব বিভাগের row-ই pack-এ আসবে
    // (Admission বাংলা মানবিক/বিজ্ঞান/ব্যবসায় সব নামেই আছে)।
    if (classNo == 9 || classNo == 11 || classNo == 13) ...const <String>[
      'বিজ্ঞান',
      'মানবিক',
      'ব্যবসায় শিক্ষা',
      // ee: কারিগরি row pack/download-এ বাদ পড়ত।
      'কারিগরি',
      'কারিগরি বোর্ড',
      'Technical',
      'Vocational',
    ],
  }.toList();
}

bool packZeroIsFailure({
  required int fetched,
  required int alreadyFetched,
  required bool hasCache,
}) =>
    fetched + alreadyFetched == 0 && !hasCache;

/// daricomma ধাঁচে pagination (akter, ২০২৬-১২-২২): একবারে
/// ২৫টা প্রশ্ন database থেকে, নিচে Next/আগের/নম্বর পেজ।
/// পুরো বিষয় download করে তালিকা দেখানো নয়।
const int kQuestionsPerPage = 25;

int questionPageCount(int total, {int perPage = kQuestionsPerPage}) =>
    total <= 0 ? 1 : (total + perPage - 1) ~/ perPage;

int clampQuestionPage(int page, int total, {int perPage = kQuestionsPerPage}) {
  final int pages = questionPageCount(total, perPage: perPage);
  if (page < 1) return 1;
  if (page > pages) return pages;
  return page;
}

/// এক লাইনে কয়টা item (নম্বর + …) ধরবে, width অনুযায়ী
/// (akter preview অনুমোদন ২০২৬-১২-২২): নম্বর কখনো দ্বিতীয়
/// লাইনে নামবে না। একটা বাটন ~৩৪px, দুই পাশে < > তীর।
int paginationSlotsForWidth(double width) {
  final int slots = ((width - 80) / 34).floor();
  if (slots < 5) return 5;
  if (slots > 17) return 17;
  return slots;
}

/// নম্বর পেজের সারি এক লাইনে: যতগুলো ধরে ততগুলো নম্বর,
/// তারপর … আর শেষ পেজ (preview: < 1 2 3 4 5 6 7 … 49 >,
/// মাঝে < 1 … 8 9 10 11 12 … 49 >, শেষে < 1 … 43..49 >)।
/// null মানে ellipsis (…). [slots] = এক লাইনে মোট item।
List<int?> paginationWindow(int current, int totalPages, {int slots = 9}) {
  if (totalPages < 1) return const <int?>[];
  final int s = slots < 5 ? 5 : slots;
  if (totalPages <= s) {
    return List<int?>.generate(totalPages, (int i) => i + 1);
  }
  final int cur =
      current < 1 ? 1 : (current > totalPages ? totalPages : current);
  // শুরুর দিকে: 1..(s-2) … শেষ।
  if (cur <= s - 4) {
    return <int?>[
      for (int i = 1; i <= s - 2; i++) i,
      null,
      totalPages,
    ];
  }
  // শেষের দিকে: 1 … শেষের (s-2)টা নম্বর।
  if (cur >= totalPages - (s - 5)) {
    return <int?>[
      1,
      null,
      for (int i = totalPages - (s - 3); i <= totalPages; i++) i,
    ];
  }
  // মাঝে: 1 … বর্তমানকে মাঝে রেখে (s-4)টা নম্বর … শেষ।
  final int count = s - 4;
  int start = cur - (count ~/ 2);
  if (start < 2) start = 2;
  if (start + count - 1 > totalPages - 1) start = totalPages - count;
  return <int?>[
    1,
    null,
    for (int i = start; i < start + count; i++) i,
    null,
    totalPages,
  ];
}

/// এক পেজ প্রশ্ন + মোট সংখ্যা (server pagination-এর ফল)।
class QuestionPageResult {
  const QuestionPageResult({
    required this.questions,
    required this.total,
    required this.page,
  });
  final List<Question> questions;
  final int total;
  final int page;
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

/// REGRESSION GUARD — MyChat-এর হুবহু পদ্ধতি, বদলাবে না:
/// মোবাইলে browser OAuth/deep-link নয়, native Google Sign-In
/// (account picker) → ID token → Supabase signInWithIdToken।
/// Browser পথে Gmail select হলেও deep link/fragment হারিয়ে
/// login হতো না বারবার। Web-এ শুধু OAuth redirect।
/// এই Web Client ID Examelia-র নিজের (Web Client 1) —
/// MyChat-এর ID নয়। Examelia Supabase → Authentication →
/// Providers → Google → Authorized Client IDs-এ থাকতে হবে,
/// আর একই Google Cloud project-এ Android OAuth client
/// (package com.examelia.examelia + signing SHA-1) থাকতে হবে।
const String kGoogleWebClientId =
    '264047323558-41gqjmd90gqks45d3ij8tu5o30ot0vs7.apps.googleusercontent.com';
const bool kUseNativeGoogleSignInOnMobile = true;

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

/// Logout-এর পর ফোনে থেকে যাওয়া account (akter, ২০২৬-১২-২১):
/// পরের বার account-এ tap করলেই ঢোকা যাবে — password save করা
/// থাকলে সরাসরি, Google হলে Google দিয়ে; save না থাকলে শুধু
/// password দিলেই হবে, email আবার লিখতে হবে না। Password নিজে
/// এখানে থাকে না — secure storage-এ (Keystore-encrypted) থাকে।
class SavedAccount {
  const SavedAccount({
    required this.email,
    this.name = '',
    this.username = '',
    this.provider = 'password',
    this.hasSavedPassword = false,
  });
  final String email;
  final String name;
  final String username;

  /// 'password' বা 'google'।
  final String provider;
  final bool hasSavedPassword;

  bool get isGoogle => provider == 'google';

  /// Tap করলেই (আর কিছু না লিখে) ঢোকা যাবে কিনা।
  bool get oneClick => isGoogle || hasSavedPassword;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'email': email,
        'name': name,
        'username': username,
        'provider': provider,
        'hasSavedPassword': hasSavedPassword,
      };

  static SavedAccount? fromJson(dynamic m) {
    if (m is! Map) return null;
    final String email = (m['email'] ?? '').toString().trim();
    if (email.isEmpty || !email.contains('@')) return null;
    return SavedAccount(
      email: email,
      name: (m['name'] ?? '').toString(),
      username: (m['username'] ?? '').toString(),
      provider: m['provider'] == 'google' ? 'google' : 'password',
      hasSavedPassword: m['hasSavedPassword'] == true,
    );
  }
}

/// Session storage যা package নিজে মুছতে পারে না।
/// supabase_flutter-এর SupabaseAuth signedOut event পেলেই
/// removePersistedSession() ডাকে — token refresh-এর সাময়িক
/// fail/race-এও। আগের SharedPreferencesLocalStorage সেটা মেনে
/// session মুছে ফেলত, পরেরবার login চাইত। এখানে শুধু user
/// নিজে sign out করলেই (explicitClear) মোছা হয়। Session দুই
/// আলাদা store-এ থাকে: legacy SharedPreferences + DataStore
/// (SharedPreferencesAsync) — একটা হারালেও অন্যটা থেকে ফিরবে।
class ExameliaSessionStorage extends LocalStorage {
  static bool explicitClear = false;
  static const String backupKey = 'examelia_session_backup_v1';

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;

  @override
  Future<String?> accessToken() async {
    final List<String> all = await AuthController.readStoredSessions();
    return all.isEmpty ? null : all.first;
  }

  @override
  Future<void> removePersistedSession() async {
    if (!explicitClear) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(AuthController.kPersistSessionKey);
    await prefs.remove(backupKey);
    try {
      final SharedPreferencesAsync asyncPrefs = SharedPreferencesAsync();
      await asyncPrefs.remove(AuthController.kPersistSessionKey);
      await asyncPrefs.remove(backupKey);
    } catch (_) {}
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    await AuthController.writeStoredSession(persistSessionString);
  }
}

class AuthController extends ChangeNotifier {
  AuthController._();
  static final AuthController instance = AuthController._();

  AuthPhase phase = AuthPhase.loading;
  UserProfile? profile;
  // ft: User mode / Author mode (শুধু আসল author-এর জন্য,
  // Settings-এর একদম উপরে দুই menu)। Default Author mode।
  // User mode-এ isAuthor false হয়ে যায় — পরিচালনা, pencil,
  // hidden alert, screenshot-ছাড় সব বন্ধ, সাধারণ user-এর
  // মতোই দেখবে। আসল পরিচয় isRealAuthor-এ থাকে, mode
  // switch শুধু তখনই দেখায়। Server অধিকার বদলায় না।
  bool _isAuthorReal = false;
  bool authorModeEnabled = true;
  // fz: Author web dashboard-এর kill switch (server flag)।
  // Dashboard থেকে disable করলে app-এ author-এর সবকিছু
  // (Management/mode/red alert/pencil) সবার জন্য বন্ধ —
  // author নিজেও app থেকে ফেরাতে পারবে না, শুধু dashboard
  // থেকে enable করতে হবে। SQL না চালানো পর্যন্ত RPC নেই,
  // তখন আগের মতোই চালু (default true)।
  bool appAuthorControlEnabled = true;
  static const String _appAuthorControlKey =
      'examelia_app_author_control_v1';
  // fv security: cached/stale role কখনো যথেষ্ট নয় — live
  // session-এর user-এর সঙ্গে মিললেই author। Guest/logout/
  // session-শেষে Management/mode/red alert/pencil সব বন্ধ।
  bool get isRealAuthor =>
      appAuthorControlEnabled &&
      _isAuthorReal &&
      phase == AuthPhase.signedIn &&
      user != null &&
      _authorUid == user!.id;
  bool get isAuthor => isRealAuthor && authorModeEnabled;
  set isAuthor(bool v) {
    _isAuthorReal = v;
    if (!v) _isOwnerReal = false;
  }
  // hd: মূল মালিক (owner) বনাম পরিচালক (manager) — শুধু
  // মালিকই আরেকজনকে পরিচালক বানাতে/সরাতে পারবে (server-এও
  // set_author RPC-তে is_owner যাচাই, hd.sql)। পরিচালকের
  // বাকি সব পরিচালনা ক্ষমতা আগের মতোই। SQL চালানোর আগে
  // is_owner RPC নেই বলে false — তখন পরিচালক বানানোর
  // বোতাম কারো কাছেই দেখাবে না, বাকি সব চলবে।
  bool _isOwnerReal = false;
  String _ownerUid = '';
  bool get isOwner =>
      _isOwnerReal &&
      phase == AuthPhase.signedIn &&
      user != null &&
      _ownerUid == user!.id;
  bool get isManager => isRealAuthor && !isOwner;
  static const String _authorModeKey = 'examelia_author_mode_v1';
  Future<void> loadAuthorMode() async {
    try {
      final SharedPreferences prefs =
          await SharedPreferences.getInstance();
      authorModeEnabled = prefs.getBool(_authorModeKey) ?? true;
      appAuthorControlEnabled =
          prefs.getBool(_appAuthorControlKey) ?? true;
    } catch (_) {}
  }

  Future<void> setAuthorMode(bool authorMode) async {
    authorModeEnabled = authorMode;
    notifyListeners();
    try {
      final SharedPreferences prefs =
          await SharedPreferences.getInstance();
      await prefs.setBool(_authorModeKey, authorMode);
    } catch (_) {}
  }

  /// fz: dashboard kill switch server থেকে পড়া। Fail হলে
  /// শেষ জানা মানই থাকে (disable জানা থাকলে বন্ধই থাকবে)।
  Future<void> refreshAppAuthorControl() async {
    try {
      final dynamic v = await _db
          .rpc<dynamic>('examelia_app_author_control')
          .timeout(const Duration(seconds: 10));
      if (v is bool && v != appAuthorControlEnabled) {
        appAuthorControlEnabled = v;
        notifyListeners();
        try {
          final SharedPreferences prefs =
              await SharedPreferences.getInstance();
          await prefs.setBool(_appAuthorControlKey, v);
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// fi: Author Settings থেকে দেওয়া screenshot access।
  bool screenshotAllowed = false;
  /// fk guest: login ছাড়া published প্রশ্ন পড়া (anon key)।
  /// main guest shell খুললে true বসায়; login flow অপরিবর্তিত।
  bool guestRead = false;
  String _authorUid = '';
  Future<void>? _roleRefreshJob;
  DateTime? _lastRoleAttemptAt;
  String _roleAttemptUid = '';
  bool syncing = false;

  /// Logout-এর পর থেকে যাওয়া account (one-click login-এর জন্য)।
  SavedAccount? savedAccount;
  static const String _savedAccountKey = 'examelia_saved_account_v1';
  static const String _savedPasswordKey = 'examelia_saved_password_v1';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  /// Main-shell remount epoch: explicit logout-এর পরেই বাড়ে, যাতে
  /// আগের user-এর tab/scroll নতুন login-এ না থাকে। Background
  /// থেকে ফিরলে এটা বদলায় না — যেখানে ছিল সেখানেই থাকবে।
  int shellEpoch = 0;
  String? lastSyncMessage;
  String? lastSyncError;
  DateTime? lastQuestionSyncAt;
  int? serverQuestionCount;

  /// সত্যিই নতুন প্রশ্ন আছে কিনা (server count > শেষ দেখা count)।
  /// না থাকলে Home-এ কোনো pill/icon/text-ই নয় (akter)।
  bool hasNewQuestions = false;
  static const String _seenCountKey = 'examelia_seen_question_count_v1';
  int? serverSubjectCount;
  int? serverChapterCount;
  Future<bool>? _refreshJob;
  StreamSubscription<AuthState>? _sub;
  Timer? _pushTimer;
  String _lastPushedHash = '';

  /// সেভ করা সেট account-এ ওঠার অবস্থা (Saved tab-এ দেখায়):
  /// আগে push fail হলে নীরবে হারাত, পরের বদল না হলে আর
  /// চেষ্টাই হতো না। এখন fail হলে backoff-এ নিজে retry হয়
  /// আর অবস্থাটা চোখে দেখা যায়; ফোনের copy সবসময়ই থাকে।
  bool setPushPending = false;
  bool setPushFailed = false;
  DateTime? lastSetPushAt;
  int _pushFailures = 0;
  Timer? _pushRetryTimer;
  // user_sets.option_order column এখনো তৈরি হয়নি জানা গেলে
  // true: push/pull থেকে বাদ, বাকি সব আগের মতোই চলে
  // (SQL: supabase/examelia-set-option-order-run-once.sql —
  // চালালে optionOrder-ও account-এ উঠবে, না চালালেও কিছু
  // ভাঙবে না, শুধু অন্য ফোনে অপশন ক্রম যাবে না)।
  bool _optionOrderColMissing = false;
  bool _handlingSession = false;
  Future<void>? _initJob;
  bool _supabaseReady = false;
  Session? _pendingSession;
  Object? lastAuthError;
  DateTime? _googleLaunchedAt;
  bool _hasPendingSession = false;
  Timer? _bootWatchdog;
  bool _userSignedOut = false;
  static const String kPersistSessionKey = 'supabase.auth.token';

  /// নিজের backup copy: package কোনো কারণে persisted session
  /// মুছে ফেললেও (refresh race/kill) এখান থেকে session ফিরবে।
  /// শুধু user নিজে sign out করলেই backup মোছে।
  static const String _sessionBackupKey = 'examelia_session_backup_v1';

  static int? _expiresOf(String json) {
    try {
      final dynamic m = jsonDecode(json);
      if (m is Map && m['expires_at'] is num) {
        return (m['expires_at'] as num).toInt();
      }
    } catch (_) {}
    return null;
  }

  static String? _uidOf(String json) {
    try {
      final dynamic m = jsonDecode(json);
      if (m is Map && m['user'] is Map) {
        return (m['user'] as Map)['id']?.toString();
      }
    } catch (_) {}
    return null;
  }

  static String? _refreshOf(String json) {
    try {
      final dynamic m = jsonDecode(json);
      if (m is Map) return m['refresh_token']?.toString();
    } catch (_) {}
    return null;
  }

  /// দুই store থেকেই session পড়া, নতুনটা আগে, একই refresh
  /// token-এর duplicate বাদ (পুরনো token আবার ব্যবহারে
  /// Supabase পুরো session family বাতিল করে দিতে পারে)।
  static Future<List<String>> readStoredSessions() async {
    final List<String> out = <String>[];
    void add(String? v) {
      if (v == null || v.isEmpty) return;
      final String? r = _refreshOf(v);
      if (out.any((String e) => e == v || (r != null && _refreshOf(e) == r))) {
        return;
      }
      out.add(v);
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      // reload নয়: legacy prefs ফাইলে বড় question cache থাকতে
      // পারে, reload মানে পুরো ফাইল আবার পড়া — boot ধীর হয়।
      add(prefs.getString(kPersistSessionKey));
      add(prefs.getString(_sessionBackupKey));
    } catch (_) {}
    try {
      final SharedPreferencesAsync asyncPrefs = SharedPreferencesAsync();
      add(await asyncPrefs.getString(kPersistSessionKey));
      add(await asyncPrefs.getString(_sessionBackupKey));
    } catch (_) {}
    // gv leak root: expiry দিয়ে সাজালে আগের account-এর
    // session (পরে refresh হওয়া) নতুন account-এর আগে
    // এসে author-এর notification/উত্তরপত্র খুলে দিত।
    // Store-এর ক্রমই আসল (সর্বশেষ login আগে লেখা হয়);
    // expiry sort আর নয়।
    return out;
  }

  static Future<void> writeStoredSession(String encoded) async {
    final int? newExp = _expiresOf(encoded);
    final List<String> existing = await readStoredSessions();
    // gv: অন্য account login হলে expiry যাই হোক নতুন
    // session-ই বসবে — পুরনো author session থেকে যাবে না।
    // একই account-এ শুধু পুরনো token নতুনটাকে overwrite
    // করতে পারবে না।
    if (existing.isNotEmpty &&
        newExp != null &&
        _uidOf(existing.first) == _uidOf(encoded) &&
        (_expiresOf(existing.first) ?? 0) > newExp) {
      return;
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(kPersistSessionKey, encoded);
      await prefs.setString(_sessionBackupKey, encoded);
    } catch (_) {}
    try {
      final SharedPreferencesAsync asyncPrefs = SharedPreferencesAsync();
      await asyncPrefs.setString(kPersistSessionKey, encoded);
      await asyncPrefs.setString(_sessionBackupKey, encoded);
    } catch (_) {}
  }

  static const String _cachedUidKey = 'examelia_cached_uid_v1';
  String? _cachedUid;
  bool _hasStoredSession = false;
  bool _recovering = false;
  int _recoverFailures = 0;
  Timer? _recoverRetryTimer;

  static int? _sessionExpiresAt(String? json) {
    if (json == null || json.isEmpty) return null;
    try {
      final dynamic m = jsonDecode(json);
      if (m is Map && m['expires_at'] is num) {
        return (m['expires_at'] as num).toInt();
      }
    } catch (_) {}
    return null;
  }

  /// Session নিজে হাতে একই key-তে + backup key-তে লিখে যাচাই:
  /// login/token-refresh-এর পরপরই app বন্ধ হলেও session হারাবে না।
  /// পুরনো session দিয়ে নতুন session overwrite হবে না।
  Future<void> _persistSessionNow(Session? session) async {
    if (session == null) return;
    await writeStoredSession(jsonEncode(session.toJson()));
    _hasStoredSession = true;
  }

  Future<void> _clearStoredSession() async {
    _setupPendingUid = null;
    _hasStoredSession = false;
    _recoverRetryTimer?.cancel();
    _recoverRetryTimer = null;
    ExameliaSessionStorage.explicitClear = true;
    try {
      await ExameliaSessionStorage().removePersistedSession();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cachedUidKey);
      await prefs.remove(_cachedSignedInKey);
      await prefs.remove(_setupPendingKey);
      try {
        final SharedPreferencesAsync asyncPrefs = SharedPreferencesAsync();
        await asyncPrefs.remove(_cachedUidKey);
        await asyncPrefs.remove(_cachedSignedInKey);
        await asyncPrefs.remove(_setupPendingKey);
      } catch (_) {}
    } catch (_) {}
    ExameliaSessionStorage.explicitClear = false;
    _cachedUid = null;
    cachedSignedIn = false;
  }

  /// MyChat-এর মতো signupHold: email code যাচাই + username/password
  /// set শেষ না হওয়া পর্যন্ত session থাকলেও Home-এ যাবে না।
  bool signupHold = false;
  String? _recoveryVerifiedEmail;

  /// eh author security: author login-এ password-এর পরেও
  /// Gmail code লাগবে। Hold থাকলে session থাকলেও Home নয়;
  /// app বন্ধ করে খুললেও hold থাকে (bypass নয়)।
  String? _authorOtpUid;
  String authorOtpEmail = '';
  bool get authorOtpHold => _authorOtpUid != null;
  static const String _authorOtpKey = 'examelia_author_otp_uid_v1';
  static const String _authorOtpEmailKey = 'examelia_author_otp_email_v1';

  /// eh: login/signup-এর পর app-এ ঢোকার আগমুহূর্তে
  /// customize screen (একবার, save/skip পর্যন্ত)।
  bool pendingCustomizeGate = false;
  void dismissCustomizeGate() {
    pendingCustomizeGate = false;
    notifyListeners();
  }

  Future<void> _rememberAuthorOtp(String? uid, [String email = '']) async {
    _authorOtpUid = uid;
    authorOtpEmail = uid == null ? '' : email;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (uid == null) {
        await prefs.remove(_authorOtpKey);
        await prefs.remove(_authorOtpEmailKey);
      } else {
        await prefs.setString(_authorOtpKey, uid);
        await prefs.setString(_authorOtpEmailKey, email);
      }
    } catch (_) {}
    try {
      final SharedPreferencesAsync a = SharedPreferencesAsync();
      if (uid == null) {
        await a.remove(_authorOtpKey);
        await a.remove(_authorOtpEmailKey);
      } else {
        await a.setString(_authorOtpKey, uid);
        await a.setString(_authorOtpEmailKey, email);
      }
    } catch (_) {}
  }

  /// এই install-এর পরিচয় (block-এর জন্য)। Reinstall-এ বদলায় —
  /// সৎ সীমা report-এ আছে।
  Future<String> deviceInstallId() async {
    const String key = 'examelia_install_id_v1';
    try {
      final String? old = await _secureStorage.read(key: key);
      if (old != null && old.isNotEmpty) return old;
    } catch (_) {}
    final Random r = Random.secure();
    final String id = List<int>.generate(16, (_) => r.nextInt(256))
        .map((int b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    try {
      await _secureStorage.write(key: key, value: id);
    } catch (_) {}
    return id;
  }

  /// Block করা device author Gmail দিয়ে ঢুকতে পারবে না।
  /// SQL না চললে/network fail হলে fail-open (author আটকাবে না)।
  Future<bool> _authorDeviceBlocked(String email) async {
    try {
      final dynamic r = await _db.rpc<dynamic>(
        'author_device_blocked_for',
        params: <String, dynamic>{
          'p_email': normalizeAuthEmail(email),
          'p_device_id': await deviceInstallId(),
        },
      ).timeout(const Duration(seconds: 4));
      return r == true;
    } catch (_) {
      return false;
    }
  }

  /// Author login চেষ্টা হলে author-এর notification-এ যাবে।
  Future<void> _reportAuthorAttempt(String email) async {
    try {
      await _db.rpc<dynamic>(
        'report_author_login_attempt',
        params: <String, dynamic>{
          'p_email': normalizeAuthEmail(email),
          'p_device_id': await deviceInstallId(),
        },
      ).timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<bool> _isAuthorNow() async {
    try {
      final dynamic r = await _db
          .rpc<dynamic>('is_author')
          .timeout(const Duration(seconds: 8));
      if (r == true) return true;
    } catch (_) {}
    try {
      final String uid = user?.id ?? '';
      if (uid.isEmpty) return false;
      final Map<String, dynamic>? row = await _db
          .from('authors')
          .select('user_id')
          .eq('user_id', uid)
          .maybeSingle()
          .timeout(const Duration(seconds: 8));
      return row != null;
    } catch (_) {
      return false;
    }
  }

  /// Password/Google ঠিক হওয়ার পর author হলে Gmail code
  /// ছাড়া ঢুকতে দেবে না। Author না হলে কিছুই বদলায় না।
  Future<void> _authorGateAfterLogin(String email) async {
    if (!await _isAuthorNow()) return;
    final String uid = user?.id ?? '';
    await _rememberAuthorOtp(uid, normalizeAuthEmail(email));
    phase = AuthPhase.signedOut;
    notifyListeners();
    unawaited(_reportAuthorAttempt(email));
    await _db.auth
        .signInWithOtp(
          email: normalizeAuthEmail(email),
          shouldCreateUser: false,
        )
        .timeout(const Duration(seconds: 25));
    throw const AuthException('author_otp_required');
  }

  Future<void> resendAuthorCode() async {
    await init();
    await _db.auth
        .signInWithOtp(
          email: normalizeAuthEmail(authorOtpEmail),
          shouldCreateUser: false,
        )
        .timeout(const Duration(seconds: 25));
  }

  Future<void> verifyAuthorCode(String code) async {
    await init();
    final AuthResponse r = await _db.auth
        .verifyOTP(
          email: normalizeAuthEmail(authorOtpEmail),
          token: normalizeAuthCode(code),
          type: OtpType.email,
        )
        .timeout(const Duration(seconds: 25));
    await _rememberAuthorOtp(null);
    _userSignedOut = false;
    await _persistSessionNow(r.session ?? _db.auth.currentSession);
    await _onSession(r.session ?? _db.auth.currentSession);
  }

  Future<void> cancelAuthorOtp() async {
    await _rememberAuthorOtp(null);
    _userSignedOut = true;
    await _clearStoredSession();
    await _rememberSignedIn(false);
    try {
      await _db.auth.signOut();
    } catch (_) {}
    phase = AuthPhase.signedOut;
    notifyListeners();
  }

  /// Google দিয়ে নতুন account এসে username+password setup বাকি
  /// থাকলে এই uid মনে থাকে: app বন্ধ করে আবার খুললেও Home নয়,
  /// setup screen-ই আসবে (akter, ২০২৬-১২-২২)।
  String? _setupPendingUid;
  static const String _setupPendingKey = 'examelia_setup_pending_uid_v1';
  bool get setupPending => _setupPendingUid != null;

  Future<void> _rememberSetupPending(String? uid) async {
    _setupPendingUid = uid;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (uid == null) {
        await prefs.remove(_setupPendingKey);
      } else {
        await prefs.setString(_setupPendingKey, uid);
      }
    } catch (_) {}
    try {
      final SharedPreferencesAsync asyncPrefs = SharedPreferencesAsync();
      if (uid == null) {
        await asyncPrefs.remove(_setupPendingKey);
      } else {
        await asyncPrefs.setString(_setupPendingKey, uid);
      }
    } catch (_) {}
  }

  /// আগেরবার login করা থাকলে Home/বই cache থেকে সঙ্গে সঙ্গে
  /// দেখাবে (network-এর অপেক্ষা নয়); session যাচাই background-এ।
  bool cachedSignedIn = false;
  static const String _cachedSignedInKey = 'examelia_cached_signed_in_v1';

  /// Local login প্রমাণ (cached flag / stored session) পড়া শেষ
  /// হয়েছে কিনা। শেষ না হওয়া পর্যন্ত "login নেই" সিদ্ধান্ত নেওয়া
  /// যাবে না — আগের bug: প্রমাণ পড়া ধীর হলে (বড় prefs ফাইল /
  /// ধীর server) watchdog আগেই login interface দেখিয়ে দিত,
  /// তারপর session এলে Home-এ যেত (akter, ২০২৬-১২-২১ রাত)।
  bool localAuthChecked = false;

  /// আগে login করার local প্রমাণ আছে কিনা।
  bool get hasLocalLoginEvidence => cachedSignedIn || _hasStoredSession;

  /// প্রমাণ পেলেই (phase loading থাকলে) সঙ্গে সঙ্গে Home; দেরিতে
  /// প্রমাণ এলেও notify করে UI বদলাতে হবে — আগের code phase
  /// বদলালেও notify করত না, তাই loading screen আটকে থাকত।
  void _applyLocalEvidence() {
    if (signupHold || authorOtpHold || _userSignedOut) return;
    if (setupPending && phase == AuthPhase.loading) {
      phase = AuthPhase.needsProfileSetup;
      notifyListeners();
      return;
    }
    if (hasLocalLoginEvidence && phase == AuthPhase.loading) {
      phase = AuthPhase.signedIn;
      notifyListeners();
    }
  }

  /// প্রথম frame-এর আগের দ্রুত check: শুধু local store (network
  /// নয়, reload নয়)। দুই store পাশাপাশি পড়া হয় — যেটা আগে
  /// প্রমাণ দেয় সেটাই যথেষ্ট; legacy prefs ফাইলে বড় question
  /// cache থাকলে সেটা পড়তে দেরি হলেও ছোট DataStore
  /// (SharedPreferencesAsync) থেকে প্রমাণ আগে আসবে। প্রমাণ
  /// থাকলে phase সঙ্গে সঙ্গে signedIn — Home সরাসরি, অপেক্ষা
  /// screen বা login interface-এর ঝলক নয়। দুই store-ই পড়া
  /// শেষে প্রমাণ না থাকলে তবেই সত্যিই logout ধরে login page।
  Future<void> loadCachedSignedInFast() async {
    bool anyReadOk = false;
    Future<void> fromLegacy() async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        anyReadOk = true;
        cachedSignedIn =
            cachedSignedIn || (prefs.getBool(_cachedSignedInKey) ?? false);
        _cachedUid ??= prefs.getString(_cachedUidKey);
        _setupPendingUid ??= prefs.getString(_setupPendingKey);
        _authorOtpUid ??= prefs.getString(_authorOtpKey);
        if (authorOtpEmail.isEmpty) {
          authorOtpEmail = prefs.getString(_authorOtpEmailKey) ?? '';
        }
        final String? s1 = prefs.getString(kPersistSessionKey);
        final String? s2 = prefs.getString(_sessionBackupKey);
        _hasStoredSession = _hasStoredSession ||
            (s1 != null && s1.isNotEmpty) ||
            (s2 != null && s2.isNotEmpty);
        _applyLocalEvidence();
      } catch (_) {}
    }

    Future<void> fromAsync() async {
      try {
        final SharedPreferencesAsync asyncPrefs = SharedPreferencesAsync();
        final bool? flag = await asyncPrefs.getBool(_cachedSignedInKey);
        anyReadOk = true;
        cachedSignedIn = cachedSignedIn || (flag ?? false);
        _cachedUid ??= await asyncPrefs.getString(_cachedUidKey);
        _setupPendingUid ??= await asyncPrefs.getString(_setupPendingKey);
        _authorOtpUid ??= await asyncPrefs.getString(_authorOtpKey);
        if (authorOtpEmail.isEmpty) {
          authorOtpEmail =
              await asyncPrefs.getString(_authorOtpEmailKey) ?? '';
        }
        final String? s1 = await asyncPrefs.getString(kPersistSessionKey);
        final String? s2 = await asyncPrefs.getString(_sessionBackupKey);
        _hasStoredSession = _hasStoredSession ||
            (s1 != null && s1.isNotEmpty) ||
            (s2 != null && s2.isNotEmpty);
        _applyLocalEvidence();
      } catch (_) {}
    }

    await Future.wait<void>(<Future<void>>[fromLegacy(), fromAsync()]);
    localAuthChecked = true;
    if (!signupHold && !authorOtpHold && !_userSignedOut && phase == AuthPhase.loading) {
      if (setupPending) {
        phase = AuthPhase.needsProfileSetup;
        notifyListeners();
      } else if (hasLocalLoginEvidence) {
        phase = AuthPhase.signedIn;
        notifyListeners();
      } else if (anyReadOk) {
        // দুই store পড়া শেষ, প্রমাণ নেই = সত্যিই logout করা।
        // অপেক্ষা screen ধরে না রেখে সরাসরি login page।
        phase = AuthPhase.signedOut;
        notifyListeners();
      }
    }
  }

  Future<void> loadCachedSignedIn() async {
    // reload নয় (বড় prefs ফাইল আবার পড়লে boot ধীর হয়);
    // প্রমাণ একবার পেলে এই boot-এ আর কমবে না (monotonic)।
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      cachedSignedIn =
          cachedSignedIn || (prefs.getBool(_cachedSignedInKey) ?? false);
      _cachedUid ??= prefs.getString(_cachedUidKey);
      _setupPendingUid ??= prefs.getString(_setupPendingKey);
    } catch (_) {}
    try {
      final SharedPreferencesAsync asyncPrefs = SharedPreferencesAsync();
      cachedSignedIn = cachedSignedIn ||
          (await asyncPrefs.getBool(_cachedSignedInKey) ?? false);
      _cachedUid ??= await asyncPrefs.getString(_cachedUidKey);
      _setupPendingUid ??= await asyncPrefs.getString(_setupPendingKey);
    } catch (_) {}
    _hasStoredSession =
        _hasStoredSession || (await readStoredSessions()).isNotEmpty;
    localAuthChecked = true;
    _applyLocalEvidence();
    // Cached Home session/RPC-এর আগেই আসে (বিশেষ করে web-এ):
    // একই cached user-এর আগের server-verified role-ও সঙ্গে সঙ্গে
    // load না হলে hamburger-এ পরিচালনা থাকবে না। Server পরে
    // আবার যাচাই করে; সাধারণ user-এর cache false-ই থাকে।
    // fv: session যাচাইয়ের আগে cached author role load নয়।
    await loadSavedAccount();
    if (cachedSignedIn || _hasStoredSession) notifyListeners();
  }

  Future<void> _rememberSignedIn(bool value, {String? uid}) async {
    cachedSignedIn = value;
    if (value && uid != null) _cachedUid = uid;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_cachedSignedInKey, value);
      try {
        await SharedPreferencesAsync().setBool(_cachedSignedInKey, value);
      } catch (_) {}
      if (value && uid != null) {
        await prefs.setString(_cachedUidKey, uid);
        try {
          await SharedPreferencesAsync().setString(_cachedUidKey, uid);
        } catch (_) {}
      } else if (!value) {
        await prefs.remove(_cachedUidKey);
        try {
          await SharedPreferencesAsync().remove(_cachedUidKey);
        } catch (_) {}
        _cachedUid = null;
        _isAuthorReal = false;
        _authorUid = '';
      }
    } catch (_) {}
  }

  SupabaseClient get _db => Supabase.instance.client;

  // fm guest root: browser-এ পুরনো/মেয়াদ-শেষ session থেকে
  // গেলে মূল client ওই expired JWT-ই পাঠায় — guestRead
  // bypass থাকলেও shelf/question query 401/0 row দেয়,
  // তাই তাকে "কোনো বই আসেনি"। Guest read-এর জন্য আলাদা
  // anon client (session ছোঁয় না, login অপরিবর্তিত)।
  SupabaseClient? _anonDbCache;
  SupabaseClient get _anonDb => _anonDbCache ??= SupabaseClient(
        kSupabaseUrl,
        kSupabaseAnonKey,
        accessToken: () async => kSupabaseAnonKey,
      );
  SupabaseClient get _readDb => guestRead ? _anonDb : _db;
  User? get user => supabaseConfigured ? _db.auth.currentUser : null;
  bool get signedIn => phase == AuthPhase.signedIn;

  Future<void> init() {
    unawaited(loadAuthorMode());
    // Spinner কখনোই forever নয়: ৬ সেকেন্ডে session সিদ্ধান্ত না
    // এলে login page দেখাবে, init background-এ চলতেই থাকবে —
    // session পরে এলে listener নিজে Home-এ নিয়ে যাবে।
    _bootWatchdog ??= Timer(const Duration(seconds: 6), forceShowLogin);
    // একবারই চলবে; Google tap-সহ সবাই এই একই কাজের জন্য অপেক্ষা করে,
    // তাই initialize শেষ হওয়ার আগে login চাপলেও ভাঙবে না।
    final Future<void> job = _initJob ??= _initInner();
    // Poison clear: _initInner throw করলে ব্যর্থ Future-টাই
    // চিরকাল cache হয়ে প্রতিটা init() একই error ফেরত দিত,
    // retry-র পথই ছিল না। Error হলেই cache ছাড়ো — পরের
    // init() নতুন করে চেষ্টা করবে। সফল পথ/session restore
    // একদম আগের মতোই।
    unawaited(job.then((_) {}, onError: (Object _) {
      if (identical(_initJob, job)) _initJob = null;
    }));
    // Init ঝুলে থাকলেও login button চিরকাল busy থাকবে না;
    // init background-এ চলবে, session এলে listener ধরবে।
    return job.timeout(const Duration(seconds: 20), onTimeout: () {});
  }

  /// Loading আটকে গেলে fallback সিদ্ধান্ত। Local প্রমাণ পড়া
  /// শেষ না হলে কখনোই signedOut নয় — প্রমাণ না জানা অবস্থায়
  /// login interface দেখানোই ছিল flash-এর কারণ। প্রমাণ পড়া
  /// আবার চালিয়ে watchdog পিছিয়ে দেওয়া হয়; প্রমাণ এলেই
  /// _applyLocalEvidence Home-এ নিয়ে যাবে, server যত ধীরই হোক।
  void forceShowLogin() {
    if (phase != AuthPhase.loading) return;
    bool hasSession = false;
    try {
      hasSession = _supabaseReady && _db.auth.currentSession != null;
    } catch (_) {}
    if (setupPending) {
      phase = AuthPhase.needsProfileSetup;
      notifyListeners();
      return;
    }
    if (hasSession || hasLocalLoginEvidence) {
      phase = AuthPhase.signedIn;
      notifyListeners();
      return;
    }
    if (!localAuthChecked) {
      unawaited(loadCachedSignedInFast());
      _bootWatchdog?.cancel();
      _bootWatchdog = Timer(const Duration(seconds: 2), forceShowLogin);
      return;
    }
    phase = AuthPhase.signedOut;
    notifyListeners();
  }

  Future<void> _initInner() async {
    if (!supabaseConfigured) {
      phase = AuthPhase.setupNeeded;
      notifyListeners();
      return;
    }
    // Timeout দিয়ে initialize ফেলে দেওয়া যাবে না: ধীর network-এ
    // session refresh-এ ২০ সেকেন্ডের বেশি লাগলে আগের code listener
    // বসানোর আগেই থেমে যেত — login থাকলেও logout দেখাত, আর
    // Google থেকে ফিরে এলেও session ধরার কেউ থাকত না।
    // Error হলে আবার চেষ্টা, তবু listener বসানো পর্যন্ত যাওয়া হয়।
    Object? lastErr;
    for (int attempt = 0; attempt < 3 && !_supabaseReady; attempt++) {
      try {
        await Supabase.initialize(
            url: kSupabaseUrl,
            publishableKey: kSupabaseAnonKey,
            authOptions: FlutterAuthClientOptions(
              // PKCE-তে Google থেকে ফেরা code exchange-এ বারবার
              // otp_expired/flow_state_expired হচ্ছিল (verifier
              // overwrite/মেয়াদ)। Implicit flow-তে token সরাসরি
              // deep link-এ আসে, code exchange-ই নেই।
              authFlowType: AuthFlowType.implicit,
              detectSessionInUri: true,
              // Session storage key নির্দিষ্ট: update-এর পরেও
              // একই জায়গা থেকে login ফিরবে।
              localStorage: ExameliaSessionStorage(),
            ));
        _supabaseReady = true;
      } catch (e) {
        lastErr = e;
        // ইতিমধ্যে initialize হয়ে থাকলে সেটাই ব্যবহার হবে।
        try {
          _db;
          _supabaseReady = true;
        } catch (_) {
          await Future<void>.delayed(Duration(seconds: 2 + attempt * 3));
        }
      }
    }
    if (!_supabaseReady) {
      // Weak/no internet-এ Supabase চালু না হলেও আগের login
      // থাকলে login page কখনোই নয় (akter, ২০২৬-১২-২১):
      // cached Home + cache-এর প্রশ্ন চলবে, background-এ আবার
      // init চেষ্টা হবে। শুধু কখনো login না করা থাকলেই login page।
      _initJob = null;
      await loadCachedSignedIn();
      if (!_userSignedOut && (cachedSignedIn || _hasStoredSession)) {
        phase = setupPending ? AuthPhase.needsProfileSetup : AuthPhase.signedIn;
        notifyListeners();
        _recoverRetryTimer?.cancel();
        _recoverRetryTimer = Timer(const Duration(seconds: 30), () {
          if (!_userSignedOut && !_supabaseReady) unawaited(init());
        });
        return;
      }
      phase = AuthPhase.signedOut;
      notifyListeners();
      if (lastErr != null) throw lastErr;
      return;
    }
    _sub ??= _db.auth.onAuthStateChange.listen((AuthState state) {
      if (state.session != null) {
        lastAuthError = null;
        _googleLaunchedAt = null;
        // Auto token-refresh-এর নতুন session-ও সঙ্গে সঙ্গে backup-এ:
        // refresh-এর ঠিক পরেই app kill হলেও পুরনো (burned) refresh
        // token দিয়ে পরেরবার login চাইবে না।
        unawaited(_persistSessionNow(state.session));
      }
      // initialSession-এর ফাঁকা event দিয়ে restored session মুছবে না।
      final Session? session = state.session ?? _db.auth.currentSession;
      if (state.event == AuthChangeEvent.signedOut) {
        // Spurious signedOut (token refresh race) দিয়ে login ভাঙবে না:
        // session এখনো থাকলে সেটাই রাখা হয়, না থাকলে refresh চেষ্টা।
        final Session? cur = _db.auth.currentSession;
        if (_userSignedOut) {
          unawaited(_onSession(null));
        } else if (cur != null) {
          unawaited(_onSession(cur));
        } else {
          // Package-এর recoverSession() initialize-এর পর async চলে;
          // তার আগেই signedOut সিদ্ধান্ত নিলে login থাকলেও login
          // page আসে। Stored session থাকলে সেটা recover করো।
          unawaited(_recoverSession());
        }
      } else {
        unawaited(_onSession(session));
      }
    }, onError: (Object e) {
      // Deep link থেকে session বানাতে fail হলে (আগে চুপচাপ
      // হারিয়ে যেত) login screen-এ আসল error দেখানো হবে।
      lastAuthError = e;
      _googleLaunchedAt = null;
      notifyListeners();
    });
    Store.instance.addListener(_schedulePush);
    if (_db.auth.currentSession == null) {
      // Package নিজেই initialize-এর পর unawaited recoverSession()
      // চালায়। একই refresh token দিয়ে আমরাও একসঙ্গে recover
      // করলে token rotation/reuse-এ session বাতিল হতে পারে —
      // তাই আগে package-এর recovery শেষ হওয়ার অপেক্ষা, তারপর
      // দরকার হলে একবারই নিজের recover।
      for (int i = 0; i < 24 && _db.auth.currentSession == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (_db.auth.currentSession == null) {
        await _recoverSession();
      } else {
        await _onSession(_db.auth.currentSession);
      }
    } else {
      await _onSession(_db.auth.currentSession);
    }
    if (phase == AuthPhase.loading) {
      // Session/stored session থাকলে কখনোই জোর করে signedOut নয়;
      // recover সাময়িক fail হলে Home-এ থেকে background-এ আবার চেষ্টা।
      final bool keepSignedIn = _db.auth.currentSession != null ||
          cachedSignedIn ||
          _hasStoredSession;
      phase = setupPending
          ? AuthPhase.needsProfileSetup
          : (keepSignedIn ? AuthPhase.signedIn : AuthPhase.signedOut);
      notifyListeners();
      if (_db.auth.currentSession == null && keepSignedIn) {
        _scheduleRecoverRetry();
      }
    }
  }

  /// Boot-এ error হলেও session থাকলে login screen দেখাবে না;
  /// local প্রমাণ পড়া শেষ না হলেও signedOut সিদ্ধান্ত নয়।
  void markBootFailed() {
    forceShowLogin();
  }

  Future<void> _onSession(Session? session) async {
    if (_handlingSession) {
      // Event ফেলে না দিয়ে শেষেরটা queue-তে রাখা হয়।
      _pendingSession = session;
      _hasPendingSession = true;
      return;
    }
    _handlingSession = true;
    try {
      await _handleSession(session);
      while (_hasPendingSession) {
        final Session? next = _pendingSession;
        _pendingSession = null;
        _hasPendingSession = false;
        await _handleSession(next);
      }
    } finally {
      _handlingSession = false;
    }
  }

  Future<void> _handleSession(Session? session) async {
    try {
      if (session == null) {
        _isAuthorReal = false;
        _authorUid = '';
        // Local প্রমাণ পড়া শেষ হওয়ার আগেই ফাঁকা session event
        // এলে (initialSession) আগে প্রমাণ পড়ে নাও — নইলে
        // login থাকলেও login interface ঝলক দেবে।
        if (!_userSignedOut && !localAuthChecked) {
          await loadCachedSignedInFast();
        }
        if (authorOtpHold) {
          phase = AuthPhase.signedOut;
          notifyListeners();
          return;
        }
        if (!_userSignedOut && (cachedSignedIn || _hasStoredSession)) {
          phase =
              setupPending ? AuthPhase.needsProfileSetup : AuthPhase.signedIn;
          notifyListeners();
          _scheduleRecoverRetry();
          return;
        }
        profile = null;
        isAuthor = false;
        if (_userSignedOut) await _rememberSignedIn(false);
        phase = AuthPhase.signedOut;
        notifyListeners();
        return;
      }
      final User u = session.user;
      if (!signupHold) _userSignedOut = false;
      if (signupHold) {
        // Signup-এর মাঝখানে: code মিললেও username+password বাকি।
        phase = AuthPhase.signedOut;
        notifyListeners();
        return;
      }
      if (authorOtpHold && _authorOtpUid == u.id) {
        // eh: Gmail code বাকি — session থাকলেও Home নয়।
        phase = AuthPhase.signedOut;
        notifyListeners();
        return;
      }
      // আগের local প্রমাণ session পাওয়ার আগেই ধরে রাখতে হবে:
      // আগে cachedSignedIn=true লিখে ফেলায় নতুন Google user-কেও
      // "আগে login করা" ধরে setup বাদ যাচ্ছিল (akter, ২০২৬-১২-২২)।
      final bool hadLocalEvidenceForUser =
          cachedSignedIn && _cachedUid == u.id && !setupPending;
      cachedSignedIn = true;
      _cachedUid = u.id;
      localAuthChecked = true;
      final Map<String, dynamic> meta = u.userMetadata ?? <String, dynamic>{};
      profile = UserProfile(
        id: u.id,
        email: u.email ?? '',
        name: (meta['name'] ?? meta['full_name'] ?? '').toString(),
        username: (meta['username'] ?? '').toString(),
      );
      // Google দিয়ে প্রথমবার এলে name/username+password setup শেষ না করে
      // Home-এ যাওয়া যাবে না (MyChat-এর মতো নিয়ম, metadata flag দিয়ে)।
      if (meta['account_setup'] != true &&
          !await _setupAlreadyDone(u.id,
              hadLocalEvidence: hadLocalEvidenceForUser)) {
        await _rememberSetupPending(u.id);
        await _rememberSignedIn(true, uid: u.id);
        phase = AuthPhase.needsProfileSetup;
        notifyListeners();
        return;
      }
      await _rememberSetupPending(null);
      unawaited(_rememberSetupDone(u.id));
      await _rememberSignedIn(true, uid: u.id);
      // User বদলালে আগের author flag থাকবে না: ordinary user
      // পরিচালনা দেখবে না (server যাচাই শেষ হওয়ার আগেও)।
      if (_authorUid != u.id) {
        isAuthor = false;
        _authorUid = u.id;
      }
      await _loadCachedRole(u.id);
      if (!Store.instance.customizeEnabled &&
          !Store.instance.customizeCardDismissed) {
        pendingCustomizeGate = true;
      }
      phase = AuthPhase.signedIn;
      notifyListeners();
      unawaited(_afterLogin());
    } catch (_) {
      // Session handling-এর ভুলে app আটকাবে না, spinner-ও নয়।
      if (phase == AuthPhase.loading) {
        phase = setupPending
            ? AuthPhase.needsProfileSetup
            : ((session != null || cachedSignedIn || _hasStoredSession)
                ? AuthPhase.signedIn
                : AuthPhase.signedOut);
        notifyListeners();
      }
    }
  }

  String _setupDoneKey(String uid) => 'examelia_setup_done_$uid';

  Future<void> _rememberSetupDone(String uid) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_setupDoneKey(uid), true);
    } catch (_) {}
  }

  /// Google login-এ metadata-র account_setup flag হারিয়ে গেলেও
  /// পুরনো user-কে আবার নতুন password set করতে বলা হবে না:
  /// এই ফোনে আগে setup শেষ হয়ে থাকলে, বা profiles-এ username
  /// থাকলেই setup শেষ ধরা হয় (flag-টা ফিরিয়ে লিখে দেওয়া হয়)।
  Future<bool> _setupAlreadyDone(String uid,
      {bool hadLocalEvidence = false}) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_setupDoneKey(uid)) == true) return true;
    } catch (_) {}
    try {
      final Map<String, dynamic>? row = await _db
          .from('profiles')
          .select('username,name')
          .eq('id', uid)
          .maybeSingle()
          .timeout(const Duration(seconds: 3));
      final String username = (row?['username'] ?? '').toString().trim();
      if (username.isNotEmpty) {
        // শুধু profiles-এ username থাকলেই setup শেষ নয়:
        // weak password fail হলেও আগে profile লেখা হয়ে যেত,
        // তখন password ছাড়াই Home, logout-এর পর lockout
        // (login audit, ২০২৬-১২-২৩)। Username prefill করে
        // setup screen-এ পাঠানো হবে, শক্ত password দিলেই শেষ।
        if (hadLocalEvidence) return true;
        final String emailPrefix =
            (profile?.email ?? '').split('@').first.trim().toLowerCase();
        if (profile != null &&
            profile!.username.isEmpty &&
            username.toLowerCase() != emailPrefix) {
          profile!.username = username;
        }
        return false;
      }
      // Profile row থাকলেও username ফাঁকা = setup শেষ হয়নি।
      // নতুন Google account-কে username+password দিতেই হবে।
      return false;
    } catch (_) {
      // Query fail (weak internet): এই ফোনে আগে থেকে login করা
      // complete user-কে আটকানো হবে না; কিন্তু একদম নতুন
      // Google login-এ প্রমাণ ছাড়া Home-ও নয় — setup আসবে।
      return hadLocalEvidence;
    }
  }

  String _lastAfterLoginUid = '';
  DateTime? _lastAfterLoginAt;

  Future<void> _afterLogin() async {
    final String uid = user?.id ?? '';
    // fy: অন্য account-এর saved set এক মুহূর্তও দেখা নয় —
    // sync-এর আগেই owner বাঁধা/সরানো।
    if (uid.isNotEmpty) await Store.instance.bindSetsOwner(uid);
    // Role refresh কখনো sync-dedupe-এ আটকাবে না: web session
    // recover-এর প্রথম RPC fail/false হলে পরের session event-এই
    // আবার যাচাই হতে হবে, নইলে পরিচালনা সারাক্ষণ লুকিয়ে থাকে।
    await refreshProfileAndRole();
    // fd: author হলে pack migration background-এ নিজে চলবে
    // (বোতাম চাপা লাগবে না)। Login আটকায় না — দেরি করে,
    // unawaited, error চুপচাপ। Ordinary user-এর জন্য নয়।
    if (isAuthor) {
      unawaited(Future<void>.delayed(const Duration(seconds: 15), () {
        if (isAuthor) {
          unawaited(PackMigration.autoRunInBackground(
            supabaseUrl: kSupabaseUrl,
            anonKey: kSupabaseAnonKey,
          ));
        }
      }));
    }
    final DateTime now = DateTime.now();
    if (uid.isNotEmpty &&
        uid == _lastAfterLoginUid &&
        _lastAfterLoginAt != null &&
        now.difference(_lastAfterLoginAt!) < const Duration(minutes: 2)) {
      return;
    }
    _lastAfterLoginUid = uid;
    _lastAfterLoginAt = now;
    await syncAll();
  }

  String _roleCacheKey(String uid) => 'examelia_is_author_$uid';

  Future<void> _loadCachedRole(String uid) async {
    bool? cached;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      cached = prefs.getBool(_roleCacheKey(uid)); // eh: reload নয় (3.7MB আবার পড়া)
    } catch (_) {}
    if (cached == null) {
      try {
        cached = await SharedPreferencesAsync().getBool(_roleCacheKey(uid));
      } catch (_) {}
    }
    final bool sameUser = user?.id == uid; // fv: cached uid প্রমাণ নয়
    if (cached != null && sameUser && _isAuthorReal != cached) {
      _authorUid = uid;
      isAuthor = cached;
      notifyListeners();
    }
  }

  Future<void> _saveCachedRole(String uid, bool value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_roleCacheKey(uid), value);
    } catch (_) {}
    try {
      await SharedPreferencesAsync().setBool(_roleCacheKey(uid), value);
    } catch (_) {}
  }

  /// Hamburger/Home খুললেই role আবার যাচাই (throttled/coalesced):
  /// boot-এর RPC fail হলে drawer খোলার মুহূর্তেই পরিচালনা ফিরবে।
  void ensureAuthorRoleRefresh() {
    final String uid = user?.id ?? '';
    if (uid.isEmpty || _roleRefreshJob != null) return;
    final DateTime? last = _lastRoleAttemptAt;
    if (_roleAttemptUid == uid &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 15)) {
      return;
    }
    unawaited(refreshProfileAndRole());
  }

  Future<void> refreshProfileAndRole() {
    final Future<void>? running = _roleRefreshJob;
    if (running != null) return running;
    final Future<void> job = _refreshProfileAndRoleInner();
    _roleRefreshJob = job;
    return job.whenComplete(() {
      if (identical(_roleRefreshJob, job)) _roleRefreshJob = null;
    });
  }

  Future<void> _refreshProfileAndRoleInner() async {
    final User? u = user;
    if (u == null) return;
    final String uid = u.id;
    _roleAttemptUid = uid;
    _lastRoleAttemptAt = DateTime.now();
    unawaited(refreshAppAuthorControl());
    await _loadCachedRole(uid);
    bool? serverAuthor;
    for (int attempt = 0; attempt < 3 && serverAuthor == null; attempt++) {
      try {
        final dynamic author = await _db
            .rpc<dynamic>('is_author')
            .timeout(const Duration(seconds: 15));
        if (user?.id != uid) return;
        serverAuthor = author == true;
      } catch (_) {
        if (attempt < 2) {
          await Future<void>.delayed(
              Duration(milliseconds: 700 * (attempt + 1)));
        }
      }
    }
    // RPC false/fail হলে authors table-এ নিজের row দিয়েও যাচাই:
    // web session timing-এ এক পথ false দিলেও author হারাবে না।
    if (serverAuthor != true) {
      try {
        final Map<String, dynamic>? row = await _db
            .from('authors')
            .select('user_id')
            .eq('user_id', uid)
            .maybeSingle()
            .timeout(const Duration(seconds: 15));
        if (user?.id != uid) return;
        if (row != null) serverAuthor = true;
      } catch (_) {}
    }
    if (serverAuthor != null && user?.id == uid) {
      _authorUid = uid;
      isAuthor = serverAuthor;
      notifyListeners();
      await _saveCachedRole(uid, isRealAuthor);
    }
    // hd: মালিক কিনা (best-effort; hd.sql না চালালে false)।
    try {
      final dynamic ow = await _db
          .rpc<dynamic>('is_owner')
          .timeout(const Duration(seconds: 10));
      if (user?.id == uid) {
        _ownerUid = uid;
        _isOwnerReal = ow == true;
        notifyListeners();
      }
    } catch (_) {
      if (user?.id == uid) {
        _isOwnerReal = false;
      }
    }
    // fi: screenshot access (best-effort; SQL না চালালে false)।
    // hd: পরিচালক/মালিকের Premium সবসময় auto-ON।
    if (isRealAuthor) {
      screenshotAllowed = true;
      notifyListeners();
    }
    try {
      final dynamic st = await _db
          .rpc<dynamic>('examelia_premium_status')
          .timeout(const Duration(seconds: 10));
      if (user?.id == uid && st is Map) {
        screenshotAllowed =
            isRealAuthor || st['premium_screenshot'] == true;
        notifyListeners();
      }
    } catch (_) {}
    try {
      final Map<String, dynamic>? row = await _db
          .from('profiles')
          .select('id,email,name,username')
          .eq('id', uid)
          .maybeSingle()
          .timeout(const Duration(seconds: 15));
      if (user?.id != uid) return;
      if (row != null) {
        final String rowName = (row['name'] ?? '').toString().trim();
        final String rowUsername =
            (row['username'] ?? '').toString().trim();
        final String localName = (profile?.name ?? '').trim();
        final String localUsername = (profile?.username ?? '').trim();
        profile = UserProfile(
          id: uid,
          email: (row['email'] ?? u.email ?? '').toString(),
          name: rowName.isNotEmpty ? rowName : localName,
          // eg: বেছে নেওয়া username ফাঁকা/পুরনো row দিয়ে মুছবে না।
          username: rowUsername.isNotEmpty ? rowUsername : localUsername,
        );
        if (rowUsername.isEmpty && localUsername.isNotEmpty) {
          try {
            await _db.from('profiles').upsert(<String, dynamic>{
              'id': uid,
              'email': u.email ?? '',
              'name': profile!.name,
              'username': localUsername,
            }).timeout(const Duration(seconds: 10));
          } catch (_) {}
        }
      } else {
        await _db.from('profiles').upsert(<String, dynamic>{
          'id': uid,
          'email': u.email ?? '',
          'name': profile?.name ?? '',
          'username': profile?.username ?? '',
        }).timeout(const Duration(seconds: 15));
      }
    } catch (_) {
      // Offline হলে আগের session/cache দিয়েই অ্যাপ চলবে।
    }
    notifyListeners();
  }

  // ---------- Sign up / Login ----------

  /// MyChat-এর হুবহু signup: আগে শুধু email, Gmail/email-এ
  /// verification code যাবে। Code মিললে তবেই username +
  /// নতুন password + confirm password।
  Future<void> sendSignupCode(String email) async {
    await init();
    signupHold = true;
    try {
      await _db.auth
          .signInWithOtp(
            email: normalizeAuthEmail(email),
            shouldCreateUser: true,
          )
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      signupHold = false;
      rethrow;
    }
  }

  /// Code যাচাই। এই email-এ আগেই account থাকলে false ফেরত
  /// দেয় (password বদলানো হয় না, login করতে বলতে হবে);
  /// নতুন account হলে true — এরপর username+password setup।
  Future<bool> verifySignupCode(String email, String code) async {
    await init();
    signupHold = true;
    final AuthResponse r = await _db.auth
        .verifyOTP(
          email: normalizeAuthEmail(email),
          token: normalizeAuthCode(code),
          type: OtpType.email,
        )
        .timeout(const Duration(seconds: 25));
    final User? u = r.user ?? _db.auth.currentUser;
    if (u == null) {
      signupHold = false;
      throw const AuthException('Verification failed');
    }
    // আগের account কিনা বয়স দিয়ে নয়, setup শেষের flag দিয়ে:
    // code পাঠালেই account তৈরি হয়, mail দেরি হলে ১৫ মিনিটের
    // বয়স-নিয়মে নতুন user চিরতরে আটকে যেত — password set
    // হয়নি অথচ login করতে বলত (login audit, ২০২৬-১২-২৩)।
    // Setup শেষ (account_setup) থাকলেই existing; নইলে বয়স
    // যাই হোক setup-এ যাবে (OTP প্রমাণ আছে)।
    final Map<String, dynamic> meta = u.userMetadata ?? <String, dynamic>{};
    if (meta['account_setup'] == true) {
      signupHold = false;
      _userSignedOut = true;
      await _clearStoredSession();
      await _rememberSignedIn(false);
      await _db.auth.signOut();
      return false;
    }
    return true;
  }

  Future<void> resendSignupCode(String email) async {
    await init();
    await _db.auth
        .signInWithOtp(
          email: normalizeAuthEmail(email),
          shouldCreateUser: true,
        )
        .timeout(const Duration(seconds: 25));
  }

  /// Signup বাতিল: session ফেলে আবার signup tab-এ।
  Future<void> cancelSignup() async {
    signupHold = false;
    _userSignedOut = true;
    try {
      await _clearStoredSession();
    } catch (_) {}
    try {
      await _rememberSignedIn(false);
    } catch (_) {}
    try {
      await _db.auth.signOut().timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  void abandonSignupHold() {
    signupHold = false;
  }

  void _scheduleRecoverRetry() {
    if (_userSignedOut || signupHold) return;
    _recoverRetryTimer?.cancel();
    final int secs = 20 * (_recoverFailures + 1);
    _recoverRetryTimer = Timer(Duration(seconds: secs > 120 ? 120 : secs), () {
      if (!_userSignedOut &&
          _supabaseReady &&
          _db.auth.currentSession == null) {
        unawaited(_recoverSession());
      }
    });
  }

  Future<void> _recoverSession() async {
    // Package-এর নিজের recovery + আমাদের backup: দুটো জায়গা থেকেই
    // চেষ্টা। আগে একটাই stored string ছিল — package refresh fail করে
    // সেটা মুছে ফেললেই পরেরবার login চাইত। এখন backup থেকে ফিরবে,
    // আর সাময়িক network fail-এ login page নয়, Home-এ থেকে retry।
    if (_recovering || _userSignedOut) return;
    _recovering = true;
    try {
      final List<String> candidates = await readStoredSessions();
      _hasStoredSession = _hasStoredSession || candidates.isNotEmpty;
      localAuthChecked = true;
      Object? lastError;
      for (final String stored in candidates.toSet()) {
        try {
          final AuthResponse r = await _db.auth
              .recoverSession(stored)
              .timeout(const Duration(seconds: 10));
          if (r.session != null) {
            _recoverFailures = 0;
            await _persistSessionNow(r.session);
            await _onSession(r.session);
            return;
          }
        } catch (e) {
          lastError = e;
        }
      }
      if (_db.auth.currentSession != null) {
        _recoverFailures = 0;
        await _onSession(_db.auth.currentSession);
        return;
      }
      if (signupHold || _userSignedOut) return;
      if (candidates.isEmpty && !cachedSignedIn) {
        // সত্যিই কোনো stored session নেই তবেই login page।
        await _onSession(null);
        return;
      }
      // Stored session আছে কিন্তু recover এখন হলো না (weak/no
      // internet বা সাময়িক server সমস্যা): login page নয়।
      _recoverFailures++;
      // Token সত্যিই বাতিল হলেও নিজে থেকে login page নয় —
      // akter-এর নিয়ম: explicit sign out ছাড়া session শেষ নয়।
      // Cached Home চলবে, background-এ retry হবে।
      if (phase == AuthPhase.loading || phase == AuthPhase.signedOut) {
        phase = setupPending ? AuthPhase.needsProfileSetup : AuthPhase.signedIn;
        notifyListeners();
      }
      _scheduleRecoverRetry();
    } finally {
      _recovering = false;
    }
  }

  /// hj: login-এর local ধাপ ঝুললে timeout-এ ছেড়ে দাও —
  /// spinner চিরকাল নয়। Error-ও গেলা হয় (ধাপগুলো
  /// best-effort; session listener পরে ধরবে)।
  Future<void> _guardLoginStep(Future<void> job, int seconds) async {
    try {
      await job.timeout(Duration(seconds: seconds));
    } catch (_) {}
  }

  Future<void> signIn(String email, String password) async {
    await init();
    signupHold = false;
    _userSignedOut = false;
    if (await _authorDeviceBlocked(email)) {
      throw const AuthException('author_device_blocked');
    }
    final AuthResponse r = await _db.auth
        .signInWithPassword(
          email: normalizeAuthEmail(email),
          password: password,
        )
        .timeout(const Duration(seconds: 25));
    // hj login hang fix: password ঠিক হওয়ার পরের local
    // ধাপ (session লেখা/secure storage/prefs) web-এ ঝুলে
    // গেলে spinner চিরকাল ঘুরত, error-ও আসত না। এখন
    // প্রতিটা non-critical ধাপে timeout — ঝুললে এগিয়ে
    // যাবে, login আটকাবে না। Author gate আগের মতোই
    // কড়া (security, timeout-এ bypass নয়)।
    await _guardLoginStep(
        _persistSessionNow(r.session ?? _db.auth.currentSession), 5);
    // eh: author হলে Gmail code ছাড়া ঢুকবে না (throw করে)।
    await _authorGateAfterLogin(email);
    await _guardLoginStep(
        _onSession(r.session ?? _db.auth.currentSession), 10);
    // eg: save করা পুরনো password থাকলে প্রমাণিত নতুনটাই বসবে।
    final SavedAccount? prevSaved = savedAccount;
    if (prevSaved != null &&
        prevSaved.hasSavedPassword &&
        prevSaved.email.toLowerCase() == normalizeAuthEmail(email)) {
      await _guardLoginStep(
          _secureStorage.write(key: _savedPasswordKey, value: password), 3);
    }
    await _guardLoginStep(
        _rememberAccountIdentity(normalizeAuthEmail(email), google: false),
        5);
  }

  /// Login হওয়া account-টাই saved account হিসেবে থাকবে, যাতে
  /// logout-এর পর tap করে ফেরা যায়। অন্য account হলে আগের
  /// save করা password মুছে যাবে (ভুল account-এর password নয়)।
  Future<void> _rememberAccountIdentity(String email,
      {required bool google}) async {
    if (email.isEmpty) return;
    final SavedAccount? prev = savedAccount;
    final bool same =
        prev != null && prev.email.toLowerCase() == email.toLowerCase();
    if (!same || google) {
      try {
        await _secureStorage.delete(key: _savedPasswordKey);
      } catch (_) {}
    }
    await _storeSavedAccount(SavedAccount(
      email: email,
      name: profile?.name ?? (same ? prev.name : ''),
      username: profile?.username ?? (same ? prev.username : ''),
      provider: google ? 'google' : 'password',
      hasSavedPassword: same && prev.hasSavedPassword && !google,
    ));
  }

  Future<void> signInWithGoogle() async {
    await init();
    signupHold = false;
    _userSignedOut = false;
    lastAuthError = null;
    if (kIsWeb) {
      await _db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: _redirectTo,
        queryParams: const <String, String>{'prompt': 'select_account'},
      );
      return;
    }
    // MyChat-এর হুবহু: native account picker, browser/deep-link নয়।
    final GoogleSignIn gs = GoogleSignIn(
      serverClientId: kGoogleWebClientId,
      scopes: const <String>['email', 'profile'],
    );
    await gs.signOut(); // প্রতিবার account বেছে নেওয়ার সুযোগ
    final GoogleSignInAccount? acc = await gs.signIn();
    if (acc == null) throw StateError('google-cancelled');
    final GoogleSignInAuthentication auth = await acc.authentication;
    final String? idToken = auth.idToken;
    if (idToken == null) {
      throw const AuthException('Google ID token পাওয়া যায়নি');
    }
    final AuthResponse r = await _db.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: auth.accessToken,
    );
    await _persistSessionNow(r.session ?? _db.auth.currentSession);
    await _authorGateAfterLogin(user?.email ?? acc.email);
    await _onSession(r.session ?? _db.auth.currentSession);
    await _rememberAccountIdentity((user?.email ?? acc.email).trim(),
        google: true);
  }

  /// App-এ ফিরে এলে session যাচাই: session থাকলে Home, না থাকলে
  /// stored/backup session থেকে recover (user নিজে sign out করে
  /// থাকলে নয়)। Weak internet-এ session হারাবে না।
  Future<void> checkSession() async {
    if (signupHold || _userSignedOut) return;
    if (!_supabaseReady) {
      // Weak internet-এ app-এ ফিরলেও login page নয়।
      if (cachedSignedIn || _hasStoredSession) {
        if (phase == AuthPhase.signedOut || phase == AuthPhase.loading) {
          phase =
              setupPending ? AuthPhase.needsProfileSetup : AuthPhase.signedIn;
          notifyListeners();
        }
        unawaited(init());
      }
      return;
    }
    final Session? session = _db.auth.currentSession;
    if (session != null) {
      _googleLaunchedAt = null;
      if (phase == AuthPhase.signedOut || phase == AuthPhase.loading) {
        await _onSession(session);
      } else {
        // Signed-in অবস্থায় ফিরলেও role আবার যাচাই: boot-এ
        // isAuthor false আটকে থাকলে পরিচালনা আর ফিরত না।
        ensureAuthorRoleRefresh();
      }
    } else if (_hasStoredSession || cachedSignedIn) {
      await _recoverSession();
    }
  }

  Future<void> sendPasswordResetCode(String email) async {
    await init();
    await _db.auth
        .resetPasswordForEmail(
          normalizeAuthEmail(email),
          redirectTo: _redirectTo,
        )
        .timeout(const Duration(seconds: 25));
  }

  Future<void> resetPasswordWithCode(
    String email,
    String code,
    String newPassword,
  ) async {
    // Password নিয়ম আগে: weak password-এ code যাচাই হয়ে
    // code পুড়ে যেত, তারপর session recover হয়ে password
    // না বদলেই Home-এ ঢুকে যেত (login audit, ২০২৬-১২-২৩)।
    final String? policy = passwordPolicyError(newPassword);
    if (policy != null) throw AuthException('weak_password: $policy');
    await init();
    signupHold = true;
    try {
      // একবার code যাচাই হয়ে গেলে retry-তে শুধু update:
      // একই code দ্বিতীয়বার চলে না।
      if (_recoveryVerifiedEmail != normalizeAuthEmail(email)) {
        await _db.auth
            .verifyOTP(
              email: normalizeAuthEmail(email),
              token: normalizeAuthCode(code),
              type: OtpType.recovery,
            )
            .timeout(const Duration(seconds: 25));
        _recoveryVerifiedEmail = normalizeAuthEmail(email);
      }
      await _db.auth
          .updateUser(UserAttributes(password: newPassword))
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      // Code যাচাই হয়ে থাকলে session ধরে রাখা হবে যাতে
      // শক্ত password দিয়ে আবার চেষ্টা করা যায়; Home-এ
      // ঢোকানো হবে না (signupHold true থাকে)।
      if (_recoveryVerifiedEmail == null) signupHold = false;
      rethrow;
    }
    _recoveryVerifiedEmail = null;
    signupHold = false;
    _userSignedOut = true;
    // Password বদলে গেছে — একই account হলে save করা পুরনোটা
    // আর চলবে না; অন্য account-এর save অযথা মুছবে না।
    final bool sameSaved = savedAccount != null &&
        savedAccount!.email.toLowerCase() == normalizeAuthEmail(email);
    if (sameSaved) {
      try {
        await _secureStorage.delete(key: _savedPasswordKey);
      } catch (_) {}
    }
    if (sameSaved) {
      await _storeSavedAccount(SavedAccount(
        email: savedAccount!.email,
        name: savedAccount!.name,
        username: savedAccount!.username,
        provider: savedAccount!.provider,
      ));
    }
    await _clearStoredSession();
    await _rememberSignedIn(false);
    await _db.auth.signOut();
  }

  /// Signup code-এর পর / Google প্রথমবার: username + নতুন
  /// password set করে setup শেষ করে (MyChat-এর মতো, নাম লাগে না)।
  Future<void> completeProfileSetup({
    String name = '',
    required String username,
    required String password,
  }) async {
    final String uname = username.trim();
    final String? usernameError = usernamePolicyError(uname);
    if (usernameError != null) {
      throw AuthException('invalid username: $usernameError');
    }
    final String keepName =
        name.trim().isNotEmpty ? name.trim() : (profile?.name ?? '');
    final String? policy = passwordPolicyError(password);
    if (policy != null) throw AuthException('weak_password: $policy');
    final User? u = user;
    if (u == null) {
      // Session নেই: setup screen-এ আটকে না থেকে login-এ ফেরত।
      _setupPendingUid = null;
      phase = AuthPhase.signedOut;
      notifyListeners();
      throw const AuthException('invalid login credentials');
    }
    // আগে username অন্য কেউ নিয়েছে কিনা দেখা, তারপর password
    // + flag একসাথে, শেষে profile। আগে profile লিখে weak
    // password fail হলে password ছাড়াই Home হয়ে যেত, পরে
    // logout করলে আর ঢোকা যেত না (login audit, ২০২৬-১২-২৩)।
    try {
      final List<dynamic> taken = await _db
          .from('profiles')
          .select('id')
          .ilike('username', uname)
          .neq('id', u.id)
          .limit(1)
          .timeout(const Duration(seconds: 15));
      if (taken.isNotEmpty) {
        throw const AuthException('duplicate username unique 23505');
      }
    } on AuthException {
      rethrow;
    } catch (_) {
      // Check fail (weak net) হলেও setup আটকাবে না; profile
      // upsert-এর unique নিয়ম শেষ রক্ষা।
    }
    try {
      await _db.auth
          .updateUser(
            UserAttributes(
              password: password,
              data: <String, dynamic>{
                'name': keepName,
                'username': uname,
                'account_setup': true,
              },
            ),
          )
          .timeout(const Duration(seconds: 25));
    } on TimeoutException {
      // Response হারিয়ে গেলেও server-এ কাজ হয়ে যেতে পারে
      // (২০২৬-১২-২৩: screen আটকে ছিল, reopen-এ Home)।
      // Server থেকে যাচাই: account_setup বসে থাকলে সফল ধরা
      // হবে, না বসলে timeout error — ভুয়া সফল নয়।
      bool doneOnServer = false;
      try {
        final UserResponse r =
            await _db.auth.getUser().timeout(const Duration(seconds: 10));
        final Map<String, dynamic> meta =
            r.user?.userMetadata ?? <String, dynamic>{};
        doneOnServer = meta['account_setup'] == true &&
            (meta['username'] ?? '').toString() == uname;
      } catch (_) {}
      if (!doneOnServer) rethrow;
    } on AuthException catch (e) {
      // Password আগেই set (আগের চেষ্টায় হয়ে গেছে): শুধু
      // metadata flag বসিয়ে এগিয়ে যাওয়া, weak বলা নয়।
      final String m = e.toString().toLowerCase();
      if (!m.contains('same_password') &&
          !m.contains('same as the old password')) {
        rethrow;
      }
      await _db.auth
          .updateUser(UserAttributes(data: <String, dynamic>{
            'name': keepName,
            'username': uname,
            'account_setup': true,
          }))
          .timeout(const Duration(seconds: 25));
    }
    // Profile শেষে (best-effort): fail হলে metadata থেকে
    // _refreshProfileAndRole আবার তৈরি করে।
    try {
      await _db.from('profiles').upsert(<String, dynamic>{
        'id': u.id,
        'email': u.email ?? '',
        'name': keepName,
        'username': uname,
      }).timeout(const Duration(seconds: 20));
    } catch (_) {
      // eg: চুপচাপ গিলে নয় — row-তে অন্য username থাকলে
      // duplicate বলে জানানো হবে, বেছে নেওয়াটা হারাবে না।
      try {
        final Map<String, dynamic>? row = await _db
            .from('profiles')
            .select('username')
            .eq('id', u.id)
            .maybeSingle()
            .timeout(const Duration(seconds: 10));
        final String rowUsername =
            (row?['username'] ?? '').toString().trim();
        if (rowUsername.isNotEmpty &&
            rowUsername.toLowerCase() != uname.toLowerCase()) {
          throw const AuthException('duplicate username unique 23505');
        }
      } on AuthException {
        rethrow;
      } catch (_) {}
    }
    // eg: নতুন password set হয়েছে — save করা পুরনোটা বদলে যাবে।
    if (savedAccount != null &&
        savedAccount!.hasSavedPassword &&
        savedAccount!.email.toLowerCase() ==
            (u.email ?? '').trim().toLowerCase()) {
      try {
        await _secureStorage.write(key: _savedPasswordKey, value: password);
      } catch (_) {}
    }
    signupHold = false;
    _userSignedOut = false;
    // সফল হলে সঙ্গে সঙ্গে Home: আগে _onSession-এর queue-র
    // পেছনে অপেক্ষা করতে হতো — auth-state event-এর handler
    // ধীর/আটকে থাকলে setup screen-ই থেকে যেত, reopen ছাড়া
    // Home আসত না (akter, ২০২৬-১২-২৩)। Setup শেষ জানা
    // আছে বলেই phase সরাসরি signedIn; বাকি local লেখা আর
    // role refresh background-এ, Home আটকে নয়।
    profile = UserProfile(
      id: u.id,
      email: u.email ?? '',
      name: keepName,
      username: uname,
    );
    cachedSignedIn = true;
    _cachedUid = u.id;
    localAuthChecked = true;
    _setupPendingUid = null;
    // Local লেখা Home-এর আগেই (ছোট timeout): ঠিক এই মুহূর্তে
    // app বন্ধ হলে reopen-এ আবার setup আসত।
    try {
      await Future.wait<void>(<Future<void>>[
        _rememberSetupPending(null),
        _rememberSetupDone(u.id),
        _rememberSignedIn(true, uid: u.id),
      ]).timeout(const Duration(seconds: 3));
    } catch (_) {}
    if (!Store.instance.customizeEnabled &&
        !Store.instance.customizeCardDismissed) {
      pendingCustomizeGate = true;
    }
    phase = AuthPhase.signedIn;
    notifyListeners();
    unawaited(() async {
      try {
        await _loadCachedRole(u.id);
        await _persistSessionNow(_db.auth.currentSession);
      } catch (_) {}
      unawaited(_afterLogin());
    }());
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
    final String? policy = passwordPolicyError(newPassword);
    if (policy != null) throw AuthException('weak_password: $policy');
    if (!await verifyCurrentPassword(currentPassword)) {
      throw StateError('wrong-current-password');
    }
    await _db.auth.updateUser(UserAttributes(password: newPassword));
    // Save করা password থাকলে নতুনটাই থাকবে, নাহলে one-click
    // login পুরনো password দিয়ে fail করত।
    if (savedAccount?.hasSavedPassword ?? false) {
      try {
        await _secureStorage.write(key: _savedPasswordKey, value: newPassword);
      } catch (_) {}
    }
    await signOut();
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
    _pushRetryTimer?.cancel();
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
    await Store.instance.applySyncedSets(<QuestionSet>[], replaceAll: true);
    await Store.instance.applySyncedMarks(
        <String, String>{}, <String, String>{}, <String, int>{},
        replaceAll: true);
    _userSignedOut = true;
    await forgetSavedAccount();
    await _clearStoredSession();
    await _rememberSignedIn(false);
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

  Future<bool> _usernameTaken(String username, String uid) async {
    try {
      final List<dynamic> taken = await _db
          .from('profiles')
          .select('id')
          .ilike('username', username)
          .neq('id', uid)
          .limit(1)
          .timeout(const Duration(seconds: 10));
      return taken.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Profile update। Username বদলালে বর্তমান password লাগবেই —
  /// ভুল/না দিলে StateError('wrong-current-password')।
  /// শুধু নাম বদলালে password লাগে না।
  Future<void> updateProfile(String name, String username,
      {String currentPassword = ''}) async {
    final User? u = user;
    if (u == null) return;
    final String newUsername = username.trim();
    final String? usernameError = usernamePolicyError(newUsername);
    if (usernameError != null) {
      throw AuthException('invalid username: $usernameError');
    }
    if (newUsername.toLowerCase() !=
            (profile?.username ?? '').trim().toLowerCase() &&
        await _usernameTaken(newUsername, u.id)) {
      throw const AuthException('duplicate username unique 23505');
    }
    if (newUsername != (profile?.username ?? '') &&
        !await verifyCurrentPassword(currentPassword)) {
      throw StateError('wrong-current-password');
    }
    await _db.from('profiles').upsert(<String, dynamic>{
      'id': u.id,
      'email': u.email ?? '',
      'name': name.trim(),
      'username': newUsername,
    });
    await _db.auth.updateUser(
      UserAttributes(data: <String, dynamic>{
        'name': name.trim(),
        'username': newUsername,
        'account_setup': true,
      }),
    );
    await refreshProfileAndRole();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _pushTimer?.cancel();
    _pushRetryTimer?.cancel();
    super.dispose();
  }

  /// ফোনে থেকে যাওয়া account পড়া (login screen-এ দেখানোর জন্য)।
  Future<void> loadSavedAccount() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_savedAccountKey);
      savedAccount =
          raw == null ? null : SavedAccount.fromJson(jsonDecode(raw));
    } catch (_) {
      savedAccount = null;
    }
  }

  Future<void> _storeSavedAccount(SavedAccount? account) async {
    savedAccount = account;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (account == null) {
        await prefs.remove(_savedAccountKey);
      } else {
        await prefs.setString(_savedAccountKey, jsonEncode(account.toJson()));
      }
    } catch (_) {}
    notifyListeners();
  }

  /// Saved account পুরোপুরি ভুলে যাওয়া (password-সহ)।
  Future<void> forgetSavedAccount() async {
    try {
      await _secureStorage.delete(key: _savedPasswordKey);
    } catch (_) {}
    await _storeSavedAccount(null);
  }

  /// Logout (akter-এর নিয়ম): সরাসরি logout নয় — আগে password
  /// save করার option। [savePassword] true হলে password secure
  /// storage-এ (plain text নয়) থাকবে, পরের বার account tap
  /// করলেই ঢোকা যাবে। False হলে account থেকে যাবে, পরের বার
  /// শুধু password দিলেই হবে। Google account-এ password লাগে
  /// না — tap করলেই Google দিয়ে ঢুকবে।
  /// Password ভুল হলে StateError('wrong-current-password') —
  /// তখন logout হয় না।
  Future<void> signOutWithChoice({
    required bool savePassword,
    String password = '',
  }) async {
    final User? u = user;
    final String email = (u?.email ?? profile?.email ?? '').trim();
    final bool google = isGoogleUser;
    if (savePassword && !google) {
      if (!await verifyCurrentPassword(password)) {
        throw StateError('wrong-current-password');
      }
      await _secureStorage.write(key: _savedPasswordKey, value: password);
    } else {
      try {
        await _secureStorage.delete(key: _savedPasswordKey);
      } catch (_) {}
    }
    if (email.isNotEmpty) {
      await _storeSavedAccount(SavedAccount(
        email: email,
        name: profile?.name ?? '',
        username: profile?.username ?? '',
        provider: google ? 'google' : 'password',
        hasSavedPassword: savePassword && !google,
      ));
    }
    await signOut();
  }

  /// Saved account-এ tap করে login: Google হলে Google দিয়ে,
  /// password save থাকলে সেটা দিয়ে। Save না থাকলে
  /// StateError('no-saved-password') — UI তখন শুধু password
  /// চাইবে, email আবার লিখতে হবে না।
  Future<void> signInSavedAccount() async {
    final SavedAccount? account = savedAccount;
    if (account == null) throw StateError('no-saved-account');
    if (account.isGoogle) {
      await signInWithGoogle();
      return;
    }
    String? password;
    try {
      // hj: secure storage read web-এ ঝুললে one-click
      // login চিরকাল spinner — timeout-এ password চাইবে।
      password = await _secureStorage
          .read(key: _savedPasswordKey)
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    if (password == null || password.isEmpty) {
      throw StateError('no-saved-password');
    }
    try {
      await signIn(account.email, password);
    } catch (e) {
      // শুধু password সত্যিই ভুল হলেই save করা password
      // মোছা হবে; network/timeout-এ নয় (weak net-এ মুছে
      // গেলে one-click চিরতরে হারাত)।
      if (!e.toString().toLowerCase().contains('invalid login credentials')) {
        rethrow;
      }
      try {
        await _secureStorage.delete(key: _savedPasswordKey);
      } catch (_) {}
      await _storeSavedAccount(SavedAccount(
        email: account.email,
        name: account.name,
        username: account.username,
        provider: account.provider,
      ));
      throw StateError('no-saved-password');
    }
  }

  Future<void> signOut() async {
    _userSignedOut = true;
    // Set push retry logout-এর পর চলবে না (ফোনের সেট থাকে,
    // পরের login-এ sync-এ উঠবে)।
    _pushRetryTimer?.cancel();
    setPushPending = false;
    setPushFailed = false;
    _pushFailures = 0;
    shellEpoch++;
    // Logout-এর পর আগের tab অবস্থা restore হবে না।
    // eb: formula nav stack file-ও মুছবে — নাহলে পরের
    // account-এ আগের জনের সূত্র screen restore হতো।
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove('examelia_shell_nav_v1');
      await prefs.remove('examelia_nav_stack_v1');
      if (packFilesSupported) {
        await deletePackFile('examelia_nav_stack_v1.json');
      }
    } catch (_) {}
    try {
      await _clearStoredSession();
      await _rememberSignedIn(false);
      ExameliaSessionStorage.explicitClear = true;
      try {
        await _db.auth.signOut().timeout(const Duration(seconds: 15));
      } finally {
        ExameliaSessionStorage.explicitClear = false;
      }
    } catch (_) {
      // Server signOut fail হলেও local logout হবেই: বাতিল
      // বাটন মৃত থাকবে না।
    } finally {
      // gd: logout-এর সঙ্গে সঙ্গে saved set তালাবদ্ধ — guest
      // Browse/reload-এ আগের user-এর কিছুই দেখা যাবে না।
      Store.instance.lockSets();
      profile = null;
      isAuthor = false;
      _authorUid = '';
      _setupPendingUid = null;
      signupHold = false;
      phase = AuthPhase.signedOut;
      notifyListeners();
    }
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
      // ef: মোছা set-এর id hash-এ না থাকলে শুধু delete-এ
      // hash বদলাত না, delete server-এ push-ই হতো না।
      'deletedSetIds': s.deletedSetIds.toList()..sort(),
    }).hashCode.toString();
  }

  void _schedulePushRetry() {
    _pushRetryTimer?.cancel();
    // ৫s → ১৫s → ৪৫s → তারপর প্রতি ২ মিনিটে: internet
    // ফিরলেই সেট account-এ উঠে যাবে, user-কে কিছু করতে
    // হবে না। সফল হলেই retry বন্ধ।
    final int secs = _pushFailures <= 1
        ? 5
        : _pushFailures == 2
            ? 15
            : _pushFailures == 3
                ? 45
                : 120;
    _pushRetryTimer = Timer(Duration(seconds: secs), () {
      unawaited(_pushSetsAndMarks());
    });
  }

  // ef: push single-flight — parallel push-এ পুরনো snapshot
  // নতুনের পরে পৌঁছে মোছা set ফিরিয়ে আনতে পারত। চলমান
  // থাকলে আবার চাওয়া হলে শেষে সর্বশেষ snapshot দিয়ে
  // আরেকবার চলবে।
  Future<bool>? _pushJob;
  bool _pushAgain = false;

  Future<bool> _pushSetsAndMarks() {
    final Future<bool>? running = _pushJob;
    if (running != null) {
      _pushAgain = true;
      return running;
    }
    final Future<bool> job = () async {
      bool ok = true;
      do {
        _pushAgain = false;
        ok = await _pushSetsAndMarksOnce();
      } while (_pushAgain && ok);
      return ok;
    }();
    _pushJob = job;
    return job.whenComplete(() {
      if (identical(_pushJob, job)) _pushJob = null;
    });
  }

  Future<bool> _pushSetsAndMarksOnce() async {
    final User? u = user;
    if (u == null || !signedIn) return false;
    // fy: owner অন্য account হলে তার set এই account-এ
    // push কখনো নয়।
    await Store.instance.bindSetsOwner(u.id);
    final String hash = _localHash();
    if (hash == _lastPushedHash) {
      if (setPushPending || setPushFailed) {
        setPushPending = false;
        setPushFailed = false;
        notifyListeners();
      }
      return true;
    }
    final Store s = Store.instance;
    if (!setPushPending) {
      setPushPending = true;
      notifyListeners();
    }
    // ef: snapshot — push চলার মধ্যে বদল হলে এই push-এর
    // হিসাব বদলাবে না; বদলটা পরের push-এ যাবে (hash মিলবে
    // না বলে)। বিশেষ করে clearDeletedSetIds শুধু সত্যিই
    // delete হওয়া id-গুলোই সরাবে।
    final Set<String> deletedSnapshot = Set<String>.of(s.deletedSetIds);
    final List<QuestionSet> setsSnapshot = List<QuestionSet>.of(s.sets);
    final Map<String, String> reactionsSnapshot =
        Map<String, String>.of(s.reactions);
    final Map<String, String> prioritiesSnapshot =
        Map<String, String>.of(s.priorities);
    final Map<String, int> ratingsSnapshot = Map<String, int>.of(s.ratings);
    try {
      if (deletedSnapshot.isNotEmpty) {
        await _db
            .from('user_sets')
            .delete()
            .eq('user_id', u.id)
            .inFilter('id', deletedSnapshot.toList())
            .timeout(const Duration(seconds: 15));
        await s.clearDeletedSetIds(deletedSnapshot);
      }
      if (setsSnapshot.isNotEmpty) {
        List<Map<String, dynamic>> rows({required bool withOptionOrder}) =>
            setsSnapshot
                .map((QuestionSet e) => <String, dynamic>{
                      'id': e.id,
                      'user_id': u.id,
                      'name': e.name,
                      'question_ids': e.questionIds,
                      'created_at':
                          DateTime.fromMillisecondsSinceEpoch(e.createdAt)
                              .toUtc()
                              .toIso8601String(),
                      if (withOptionOrder && e.optionOrder.isNotEmpty)
                        'option_order': e.optionOrder,
                    })
                .toList();
        try {
          await _db
              .from('user_sets')
              .upsert(rows(withOptionOrder: !_optionOrderColMissing))
              .timeout(const Duration(seconds: 15));
        } catch (e) {
          // option_order column না থাকলে (SQL চালানো হয়নি)
          // ওটা ছাড়াই আবার পাঠাও — সেট ওঠা আটকাবে না।
          if (_optionOrderColMissing ||
              !e.toString().contains('option_order')) {
            rethrow;
          }
          _optionOrderColMissing = true;
          await _db
              .from('user_sets')
              .upsert(rows(withOptionOrder: false))
              .timeout(const Duration(seconds: 15));
        }
      }
      await _db.from('user_marks').upsert(<String, dynamic>{
        'user_id': u.id,
        'reactions': reactionsSnapshot,
        'priorities': prioritiesSnapshot,
        'ratings': ratingsSnapshot,
      }).timeout(const Duration(seconds: 15));
      _lastPushedHash = hash;
      _pushFailures = 0;
      _pushRetryTimer?.cancel();
      setPushPending = false;
      setPushFailed = false;
      lastSetPushAt = DateTime.now();
      notifyListeners();
      // Push চলার মধ্যে আবার বদল হয়ে থাকলে সেটাও উঠুক।
      if (_localHash() != _lastPushedHash) _pushAgain = true;
      return true;
    } catch (_) {
      // Offline/server ব্যস্ত: ফোনের copy অক্ষত, অবস্থা
      // Saved tab-এ দেখা যাবে আর নিজে নিজে retry হবে —
      // আগের মতো নীরবে হারাবে না।
      _pushFailures++;
      setPushPending = false;
      setPushFailed = true;
      notifyListeners();
      _schedulePushRetry();
      return false;
    }
  }

  Future<void> syncAll() async {
    if (user == null) {
      // fk guest: শুধু প্রশ্ন sync, sets/marks নয়।
      if (guestRead) await refreshQuestions();
      return;
    }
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

  /// শুধু count মিলিয়ে দেখে নতুন প্রশ্ন আছে কিনা — প্রশ্ন টানে না।
  /// Internet না থাকলে চুপচাপ কিছুই দেখায় না, banner নয়।
  /// ea: আলাদা exact-count query বাদ — home-stats RPC-র
  /// total-ই একমাত্র count পথ (dedupe + ১০ মিনিট TTL সহ)।
  /// আগে দুটো count query পাশাপাশি চলত।
  Future<void> checkNewQuestions() async {
    try {
      final int? total = await _loadHomeStats();
      if (total == null) return; // offline: pill/banner নয়
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final int? seen = prefs.getInt(_seenCountKey);
      if (seen == null) {
        // প্রথমবার: এখনকার count-ই ভিত্তি, pill নয়।
        await prefs.setInt(_seenCountKey, total);
        hasNewQuestions = false;
      } else {
        hasNewQuestions = total > seen;
      }
      notifyListeners();
    } catch (_) {
      // Offline/server ব্যস্ত: কোনো banner/pill নয়।
    }
  }

  Future<void> _markQuestionsSeen() async {
    hasNewQuestions = false;
    final int? total = serverQuestionCount;
    if (total != null) {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_seenCountKey, total);
    }
    notifyListeners();
  }

  /// Home refresh / app start / import-এর পর: Supabase থেকে প্রশ্ন আবার টানে।
  /// Fail হলে lastSyncError-এ কারণ থাকে (Home-এ দেখায়), cache অক্ষত থাকে।
  Future<bool> refreshQuestions({bool force = false}) {
    // Refresh চলমান থাকলে সঙ্গে সঙ্গে false নয় — ওই কাজটাই শেষ
    // হওয়া পর্যন্ত অপেক্ষা করে তার ফলই ফেরত দেয়। (আগে Home
    // খোলার auto-refresh চলার মধ্যে pull করলেই ১ সেকেন্ডের মধ্যে
    // 'check internet' banner এসে যেত, internet ঠিক থাকলেও।)
    final Future<bool>? running = _refreshJob;
    if (running != null) return running;
    if (!force &&
        lastQuestionSyncAt != null &&
        DateTime.now().difference(lastQuestionSyncAt!) <
            const Duration(minutes: 2)) {
      return Future<bool>.value(true);
    }
    final Future<bool> job = _refreshQuestionsInner();
    _refreshJob = job;
    return job.whenComplete(() {
      if (identical(_refreshJob, job)) _refreshJob = null;
    });
  }

  Future<bool> _refreshQuestionsInner() async {
    // Cache load শেষ না হলে remoteCount ভুলভাবে ০ দেখায় আর
    // cache থাকা সত্ত্বেও error banner আসে — আগে load শেষ হোক।
    try {
      await Store.instance.load().timeout(const Duration(seconds: 30));
    } catch (_) {}
    // Session তৈরি হতে একটু সময় লাগতে পারে (app সবে খুলেছে):
    // সঙ্গে সঙ্গে fail না করে সর্বোচ্চ ৫ সেকেন্ড অপেক্ষা।
    for (int i = 0; user == null && !guestRead && i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (user == null && !guestRead) {
      // Session এখনো তৈরি হয়নি/offline: cache-এর প্রশ্ন থাকলে
      // সেটাই চলবে, error banner নয়।
      if (Store.instance.questions.isNotEmpty) {
        lastSyncError = null;
        return true;
      }
      return false;
    }
    syncing = true;
    notifyListeners();
    try {
      final bool complete = await syncQuestions();
      if (complete) await _markQuestionsSeen();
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
      // একবার fail হলেই error নয়: ২ সেকেন্ড পরে আরেকবার চেষ্টা।
      // Banner আসবে শুধু দ্বিতীয়বারও fail হলে (আর cache ফাঁকা হলে)।
      if (Store.instance.questions.isEmpty) {
        await Future<void>.delayed(const Duration(seconds: 2));
        try {
          await syncQuestions();
          lastQuestionSyncAt = DateTime.now();
          lastSyncError = null;
          lastSyncMessage = Store.instance.language == 'en'
              ? 'Synced \u2713'
              : 'Sync হয়ে গেছে \u2713';
          return true;
        } catch (_) {
          // নিচে আসল error-টাই দেখাবে।
        }
      }
      // Cache-এ প্রশ্ন থাকলে timeout-এর ভুল error banner দেখানো হয় না:
      // পুরনো প্রশ্ন দিয়েই অ্যাপ চলবে, পরের refresh-এ আবার চেষ্টা হবে।
      if (Store.instance.questions.isNotEmpty) {
        lastSyncError = null;
        lastSyncMessage = Store.instance.language == 'en'
            ? 'Showing saved questions; new ones will load on next refresh.'
            : 'সেভ করা প্রশ্ন দেখাচ্ছে; নতুন প্রশ্ন পরের refresh-এ আসবে।';
        return true;
      }
      // ওই banner/text আর নেই
      // (akter, ২০২৬-১২-২১) — pull-down refresh-ই থাকবে,
      // cached Home/প্রশ্ন যেমন আছে তেমনই দেখাবে।
      lastSyncError = null;
      lastSyncMessage = null;
      return false;
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> _syncSetsAndMarks() async {
    final User u = user!;
    final Store s = Store.instance;
    // প্রথম login-এ ফোনের পুরনো set/marks account-এ উঠে যায়।
    // ef: push ব্যর্থ হলে pull ফোনের নতুন বদল overwrite
    // করবে না — একই id-তে ফোনেরটাই জিতবে, marks-এও ফোনের
    // মান জিতবে; server-এর নতুন set তবু আসবে। Push সফল
    // হলে আগের মতোই server copy জেতে।
    final bool pushOk = await _pushSetsAndMarks();
    Future<List<dynamic>> pullSets({required bool withOptionOrder}) => _db
        .from('user_sets')
        .select(withOptionOrder
            ? 'id,name,question_ids,created_at,option_order'
            : 'id,name,question_ids,created_at')
        .eq('user_id', u.id)
        .order('created_at', ascending: false)
        .timeout(const Duration(seconds: 15));
    List<dynamic> setRows;
    try {
      setRows = await pullSets(withOptionOrder: !_optionOrderColMissing);
    } catch (e) {
      // option_order column না থাকলে ওটা ছাড়াই টানো —
      // sync আটকাবে না (SQL চালালে ক্রমও আসবে)।
      if (_optionOrderColMissing || !e.toString().contains('option_order')) {
        rethrow;
      }
      _optionOrderColMissing = true;
      setRows = await pullSets(withOptionOrder: false);
    }
    final Map<String, QuestionSet> merged = <String, QuestionSet>{
      for (final QuestionSet e in s.sets) e.id: e,
    };
    for (final dynamic r in setRows) {
      final Map<String, dynamic> row = Map<String, dynamic>.from(r as Map);
      if (s.deletedSetIds.contains(row['id'].toString())) continue;
      if (!pushOk && merged.containsKey(row['id'].toString())) continue;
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
        // Account-এ optionOrder থাকলে (SQL চালানো থাকলে)
        // সেটাই আসবে; না থাকলে applySyncedSets ফোনেরটা
        // বাঁচিয়ে রাখে।
        optionOrder: ((row['option_order'] as Map<String, dynamic>?) ??
                <String, dynamic>{})
            .map((String k, dynamic v) => MapEntry<String, List<int>>(
                remapQuestionId(k),
                ((v as List<dynamic>?) ?? <dynamic>[])
                    .map((dynamic e) => (e as num).toInt())
                    .toList())),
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
      final Map<String, String> serverReactions = strMap(marks['reactions']);
      final Map<String, String> serverPriorities =
          strMap(marks['priorities']);
      final Map<String, int> serverRatings =
          (marks['ratings'] as Map<String, dynamic>? ?? <String, dynamic>{})
              .map((String k, dynamic e) =>
                  MapEntry(k, (e as num?)?.toInt() ?? 0));
      final Map<String, String> reactions = pushOk
          ? <String, String>{...s.reactions, ...serverReactions}
          : <String, String>{...serverReactions, ...s.reactions};
      final Map<String, String> priorities = pushOk
          ? <String, String>{...s.priorities, ...serverPriorities}
          : <String, String>{...serverPriorities, ...s.priorities};
      final Map<String, int> ratings = pushOk
          ? <String, int>{...s.ratings, ...serverRatings}
          : <String, int>{...serverRatings, ...s.ratings};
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
      explanation: (r['explanation'] ?? '').toString(),
      sourceLabel: (r['source_label'] ?? '').toString(),
      // RPC/pack row-তে sub_chapter, pack file-এ subChapter-ও
      // থাকতে পারে; SQL-এর আগের row-তে কিছুই নেই -> ফাঁকা।
      subChapter:
          normalizeSubChapter(r['sub_chapter'] ?? r['subChapter'] ?? ''),
      // ef: passage linkage — row-তে key-ই না থাকলে (পুরনো
      // RPC/pack) unknown sentinel, যাতে merge-এ আগের
      // linkage ফাঁকা দিয়ে মুছে না যায়; key থাকলে ফাঁকা
      // মানেই সত্যিই unlink।
      passageId: (r.containsKey('passage_id') ||
              r.containsKey('passageId'))
          ? (r['passage_id'] ?? r['passageId'] ?? '').toString()
          : kUnknownPassageId,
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
      // সাল canonical (English digit) — বাংলা/English মিশ্র
      // সাল filter-এ হারাত (dz audit)।
      'year': canonicalYear(q.year),
      'institution': q.institution,
      'answer': q.answer,
      // dz root fix (HSC common+Commerce import 2,900 fail):
      // explanation/sub_chapter সবসময় পাঠানো হয়, খালি হলেও
      // ''। আগে শর্তসাপেক্ষ key ছিল — এক batch-এ ব্যাখ্যাওয়ালা
      // + ব্যাখ্যাহীন মিশলে PostgREST key-ছাড়া row-তে NULL
      // বসাত, NOT NULL column-এ পুরো batch fail হতো।
      // Column সত্যিই না থাকলে (SQL চালানো হয়নি) upsert
      // error ধরে flag বসিয়ে column ছাড়া retry হয়
      // (_upsertPart/authorUpsertQuestion/authorMigrateBuiltIns)।
      if (!_explColMissing) 'explanation': q.explanation,
      if (!_subColMissing) 'sub_chapter': q.subChapter,
      // ef: passage linkage upsert-এও যাবে (column না থাকলে
      // flag বসিয়ে ছাড়া retry — explanation/sub-এর মতোই)।
      // eg: unknown (row-তে key ছিল না) হলে passage_id-ই
      // পাঠানো নয় — '' পাঠালে আসল linkage মুছে যেত।
      if (!_passageColMissing && q.passageId != kUnknownPassageId)
        'passage_id': q.passageId,
      'is_published': published,
      'is_deleted': deleted,
    };
  }

  static const String _syncCursorKey = 'examelia_sync_cursor_v1';
  // explanation column SQL চালানোর আগ পর্যন্ত select-এ থাকলে
  // error এলে column ছাড়া retry হয় (_fetchPage) — sync ভাঙে না।
  static bool _explColMissing = false;

  /// explanation column না থাকার error কিনা (upsert retry-র জন্য)।
  static bool _isExplColMissingError(Object e) {
    final String m = e.toString().toLowerCase();
    return m.contains('explanation') &&
        (m.contains('pgrst204') ||
            m.contains('42703') ||
            m.contains('could not find') ||
            m.contains('does not exist') ||
            m.contains('schema cache'));
  }
  // উপ-অধ্যায় column এখনো তৈরি হয়নি জানা গেলে true: select/
  // upsert থেকে sub_chapter বাদ, filter তখন local cache-এ।
  static bool _subColMissing = false;

  // ef: passage_id column এখনো তৈরি হয়নি জানা গেলে true।
  static bool _passageColMissing = false;
  // gw: hide_reason column SQL-এর আগে missing হতে পারে।
  static bool _hideReasonColMissing = false;

  static bool _isPassageColMissingError(Object e) {
    final String m = e.toString().toLowerCase();
    return m.contains('passage_id') &&
        (m.contains('pgrst204') ||
            m.contains('42703') ||
            m.contains('could not find') ||
            m.contains('does not exist') ||
            m.contains('schema cache'));
  }

  /// Server-এ উপ-অধ্যায় filter চলবে কিনা (column আছে বলে
  /// জানা/ধরা হলে true; SQL না চালানো থাকলে প্রথম চেষ্টাতেই
  /// false হয়ে UI local filter-এ যাবে)।
  bool get subChapterServerUsable => !_subColMissing;

  static String get _qCols =>
      'id,class_no,division,subject,chapter,source,source_label,type,stem,options,board,year,institution,answer${_explColMissing ? '' : ',explanation'}${_subColMissing ? '' : ',sub_chapter'}${_passageColMissing ? '' : ',passage_id'},updated_at';

  /// এক page, retry + timeout সহ। শেষ error-টাই throw হয় (আসল কারণ)।
  Future<List<dynamic>> _fetchPage(Future<List<dynamic>> Function() run,
      {int attempts = 3,
      Duration timeout = const Duration(seconds: 25)}) async {
    Object? lastErr;
    int attempt = 0;
    while (true) {
      try {
        return await run().timeout(timeout);
      } catch (e) {
        lastErr = e;
        // Column-missing (explanation/sub_chapter SQL এখনো
        // চালানো হয়নি) retry attempt খায় না: flag বসিয়ে
        // column ছাড়া সঙ্গে সঙ্গে আবার — দুটোই missing হলেও
        // আসল চেষ্টার সংখ্যা কমে না।
        if (!_explColMissing && _isExplColMissingError(e)) {
          _explColMissing = true;
          continue;
        }
        if (!_subColMissing && isSubChapterColumnMissingError(e)) {
          _subColMissing = true;
          continue;
        }
        if (!_passageColMissing && _isPassageColMissingError(e)) {
          _passageColMissing = true;
          continue;
        }
        if (!_hideReasonColMissing &&
            e.toString().toLowerCase().contains('hide_reason')) {
          _hideReasonColMissing = true;
          continue;
        }
        attempt++;
        if (attempt >= attempts) break;
        await Future<void>.delayed(Duration(seconds: 1 + (attempt - 1) * 2));
      }
    }
    throw lastErr ?? Exception('sync failed');
  }

  /// প্রশ্ন sync — হালকা (speed fix):
  /// ১) আগে head exact-count (কোনো row আসে না, Home-এর মোট ঠিক হয়),
  /// ২) তারপর শুধু updated_at cursor-এর পরের নতুন/বদলানো প্রশ্ন,
  ///    সর্বোচ্চ [_syncMaxPages] page — বাকি পরের refresh-এ আসবে।
  /// Cache ফাঁকা হলেও পুরো ৭৫ হাজার+ টানা হয় না (ওটাই Postgres
  /// 57014 statement timeout-এর কারণ ছিল); বিষয় খুললে শুধু ওই
  /// বিষয়ের pack আসে (downloadPack)। প্রতি page আলাদা merge হয়,
  /// তাই মাঝপথে fail হলেও যা এসেছে তা থাকে (partial merge)।
  /// ফেরত: true = cursor পর্যন্ত সব এসেছে, false = আংশিক/বাকি আছে।
  static const int _syncMaxPages = 6;

  Future<bool> syncQuestions() async {
    // ১) Count আগে (head query), retry সহ।
    // Count শুধু Home-এর হিসাব: background-এ, প্রশ্ন fetch-এর
    // আগে await নয় (আগে ৩ বার ২০s timeout-এ sync আটকে থাকত)।
    // একটাই count পথ: home-stats RPC total+subjects+chapters
    // একসঙ্গে দেয়; RPC না থাকলে _loadHomeStats নিজেই exact
    // count fallback চালায়। আগে দুটো count একসঙ্গে চলত।
    unawaited(_loadHomeStats());

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    // ed: sync cursor keyset (updated_at + id)। আগে শুধু
    // updated_at + offset range ছিল: একই updated_at-এ
    // ৬০০০-এর বেশি row থাকলে (bulk import-এ হয়) cursor
    // ওই timestamp-এই আটকে প্রতি refresh একই প্রথম ৬০০০
    // আবার টানত, বাকি কখনো আসত না; pagination চলাকালে
    // row বদলালে offset সরে row বাদও পড়তে পারত। এখন
    // শেষ row-এর (updated_at,id) জোড়াই cursor — পরের
    // page ঠিক তার পর থেকে, বাদ/আটকানো নেই। পুরনো
    // plain-timestamp cursor-ও পড়া হয় (id ফাঁকা = ওই
    // সময় থেকে gte, আগের মতোই), নতুনটা JSON-এ সেভ হয়।
    String cursorU = '';
    String cursorId = '';
    final String? rawCursor = prefs.getString(_syncCursorKey);
    if (rawCursor != null && rawCursor.startsWith('{')) {
      try {
        final dynamic decoded = jsonDecode(rawCursor);
        if (decoded is Map) {
          cursorU = '${decoded['u'] ?? ''}';
          cursorId = '${decoded['i'] ?? ''}';
        }
      } catch (_) {}
    } else if (rawCursor != null) {
      cursorU = rawCursor;
    }
    if (DateTime.tryParse(cursorU) == null) {
      // Cursor না থাকলে/ভাঙা হলে শেষ ৭ দিন থেকে শুরু
      // (পুরো ইতিহাস নয়); পুরনো প্রশ্ন বিষয়-pack খুললেই আসে।
      cursorU = DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 7))
          .toIso8601String();
      cursorId = '';
    }
    // id থাকলে server-এর timestamp হুবহু রাখা হয় (eq মিলের
    // জন্য precision জরুরি); id না থাকলে UTC ISO-তে সাজানো।
    String sinceU = cursorId.isEmpty
        ? DateTime.parse(cursorU).toUtc().toIso8601String()
        : cursorU;
    String sinceId = cursorId;
    const int page = 1000;
    bool complete = false;
    // সব page জমিয়ে একবার merge: প্রতি page-এ পুরো তালিকা
    // rebuild + সব screen refilter হতো (chapter tap আটকাত)।
    final List<Question> allFresh = <Question>[];
    Future<void> saveCursor() => prefs.setString(_syncCursorKey,
        jsonEncode(<String, String>{'u': sinceU, 'i': sinceId}));
    // PostgREST or() মানের ভেতরে comma/paren থাকলে quote
    // লাগে; ভেতরের quote/backslash escape করে বসানো হয়।
    String orValue(String v) =>
        v.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    for (int p = 0; p < _syncMaxPages; p++) {
      final String pageU = sinceU;
      final String pageId = sinceId;
      final List<dynamic> rows;
      try {
        rows = await _fetchPage(
          () {
            dynamic q = _readDb
                .from('questions')
                .select(_qCols)
                .eq('is_published', true)
                .eq('is_deleted', false);
            if (pageId.isEmpty) {
              q = q.gte('updated_at', pageU);
            } else {
              q = q.or('updated_at.gt."${orValue(pageU)}",'
                  'and(updated_at.eq."${orValue(pageU)}",'
                  'id.gt."${orValue(pageId)}")');
            }
            return q.order('updated_at').order('id').limit(page);
          },
          attempts: 2,
        );
      } catch (e) {
        // এক page fail হলেও আগের page-গুলো merge হয়, তারপরই
        // cursor সেভ — পরের refresh ঠিক বাকিটা টানবে, হয়ে
        // যাওয়া অংশ আবার নয়। Merge-এর আগে cursor নয়:
        // merge ব্যর্থ হলে cursor এগোলে row হারাত।
        if (allFresh.isNotEmpty) {
          await Store.instance.mergeRemotePack(
              allFresh, await _tombstonesSafe(),
              tombstonesAuthoritative: true);
          // ef: cache disk-এ লেখা শেষ হওয়ার পরেই cursor —
          // আগে merge-এর debounce (5s) শেষ হওয়ার আগেই
          // cursor সেভ হতো, kill হলে cursor এগিয়ে থাকত
          // কিন্তু প্রশ্ন cache-এ থাকত না।
          // eg: flush সত্যিই সফল হলেই cursor — ব্যর্থ হলে
          // পরের sync একই row আবার টানবে, হারাবে না।
          if (await Store.instance.flushRemoteCache()) {
            await saveCursor();
          }
          notifyListeners();
        }
        if (Store.instance.questions.isNotEmpty) return false;
        rethrow;
      }
      final List<Question> fresh = <Question>[];
      for (int i = 0; i < rows.length; i++) {
        final Map<String, dynamic> row =
            Map<String, dynamic>.from(rows[i] as Map);
        fresh.add(_questionFromRow(row));
        final String u = (row['updated_at'] ?? '').toString();
        final String id = (row['id'] ?? '').toString();
        if (u.isNotEmpty && id.isNotEmpty) {
          sinceU = u;
          sinceId = id;
        }
        // ১০০০ row এক frame-এ convert নয়: মাঝে মাঝে UI-কে
        // frame দেওয়া, Home tap/scroll আটকাবে না।
        if (i > 0 && i % 100 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }
      allFresh.addAll(fresh);
      if (rows.length < page) {
        complete = true;
        break;
      }
    }
    bool flushed = true;
    if (allFresh.isNotEmpty) {
      await Store.instance.mergeRemotePack(
          allFresh, await _tombstonesSafe(),
          tombstonesAuthoritative: true);
      // ef: উপরের মতোই — cache flush-এর পর cursor।
      // eg: flush ব্যর্থ হলে cursor এগোবে না।
      flushed = await Store.instance.flushRemoteCache();
      notifyListeners();
    }
    if (flushed) await saveCursor();
    return complete;
  }

  // ea: home-stats dedupe + TTL — একই সময়ে একটাই RPC,
  // সফল হলে ১০ মিনিট cache (Home খোলা/sync/checkNew
  // তিন পথেই আগে আলাদা আলাদা count চলত)।
  Future<int?>? _homeStatsJob;
  DateTime? _homeStatsAt;

  /// Home-এর বিষয়/অধ্যায় সংখ্যা server থেকে (RPC থাকলে)।
  /// supabase/speed_indexes.sql চালানো না থাকলে চুপচাপ cache-এর
  /// সংখ্যাই থাকে — কোনো error দেখায় না।
  /// ফেরত: মোট প্রশ্ন সংখ্যা, না পেলে আগের জানা/null।
  Future<int?> _loadHomeStats() {
    final Future<int?>? running = _homeStatsJob;
    if (running != null) return running;
    final DateTime? at = _homeStatsAt;
    if (at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 10)) {
      return Future<int?>.value(serverQuestionCount);
    }
    final Future<int?> job = _loadHomeStatsInner();
    _homeStatsJob = job;
    return job.whenComplete(() {
      if (identical(_homeStatsJob, job)) _homeStatsJob = null;
    });
  }

  Future<int?> _loadHomeStatsInner() async {
    try {
      final dynamic res = await _db
          .rpc<dynamic>('examelia_home_stats')
          .timeout(const Duration(seconds: 10));
      final List<dynamic> rows = res is List<dynamic> ? res : <dynamic>[res];
      if (rows.isEmpty) return null;
      final Map<String, dynamic> row =
          Map<String, dynamic>.from(rows.first as Map);
      final int? total = (row['total'] as num?)?.toInt();
      final int? subjects = (row['subjects'] as num?)?.toInt();
      final int? chapters = (row['chapters'] as num?)?.toInt();
      final bool changed = (total != null && total != serverQuestionCount) ||
          subjects != serverSubjectCount ||
          chapters != serverChapterCount;
      if (total != null) serverQuestionCount = total;
      serverSubjectCount = subjects;
      serverChapterCount = chapters;
      if (total != null) _homeStatsAt = DateTime.now();
      if (changed) notifyListeners();
      return serverQuestionCount;
    } catch (_) {
      // RPC তৈরি হয়নি: শুধু মোট সংখ্যার exact count fallback।
      try {
        final int total =
            await _exactCountRetry('questions', equals: const <String, Object>{
          'is_published': true,
          'is_deleted': false,
        });
        if (total != serverQuestionCount) {
          serverQuestionCount = total;
          notifyListeners();
        }
        _homeStatsAt = DateTime.now();
        return total;
      } catch (_) {
        return null;
      }
    }
  }

  Future<int> _exactCountRetry(
    String table, {
    Map<String, Object> equals = const <String, Object>{},
  }) async {
    Object? lastErr;
    for (int attempt = 0; attempt < 1; attempt++) {
      try {
        return await _exactCount(table, equals: equals)
            .timeout(const Duration(seconds: 8));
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

  /// Server-এর পুরো tombstone তালিকা, id keyset ধরে পেজে
  /// পেজে। ed: আগে limit(10000) ছিল — তার বেশি হলে বাকিগুলো
  /// চুপচাপ বাদ যেত, আর এখন authoritative replace হওয়ায়
  /// বাদ যাওয়া tombstone-এর প্রশ্ন ফিরে আসত। পুরো তালিকা
  /// না এলে throw — _tombstonesSafe তখন local set-ই রাখে
  /// (replace হয় না), আংশিক তালিকা দিয়ে replace নয়।
  Future<Set<String>> fetchTombstones() async {
    final Set<String> out = <String>{};
    String after = '';
    while (true) {
      dynamic q = _db.from('question_tombstones').select('id');
      if (after.isNotEmpty) q = q.gt('id', after);
      final List<dynamic> rows =
          await (q.order('id').limit(1000) as Future<List<dynamic>>)
              .timeout(const Duration(seconds: 10));
      if (rows.isEmpty) break;
      String lastRaw = '';
      for (final dynamic r in rows) {
        // Keyset cursor server-এর আসল id — remap করা id দিয়ে
        // gt করলে ক্রম মিলত না, row বাদ/loop হতে পারত।
        lastRaw = (r as Map)['id'].toString();
        out.add(remapQuestionId(lastRaw));
      }
      if (rows.length < 1000) break;
      if (lastRaw.isEmpty || lastRaw == after) {
        throw StateError('tombstone page stuck');
      }
      after = lastRaw;
    }
    return out;
  }

  /// চলমান pack download (একই বিষয় দুইবার একসাথে টানা হয় না)।
  final Map<String, Future<int>> _packJobs = <String, Future<int>>{};
  static const String _packStampKey = 'examelia_pack_stamp_v1';

  /// বিষয়ের পুরনো বানানও যাতে pack-এ আসে (canonicalSubject-এর উল্টো)।
  List<String> _subjectVariants(String subject) {
    const Map<String, List<String>> variants = <String, List<String>>{
      'খ্রিস্টধর্ম শিক্ষা': <String>[
        'খ্রিষ্টধর্ম শিক্ষা',
        'খ্রীষ্টধর্ম শিক্ষা'
      ],
      'বৌদ্ধধর্ম শিক্ষা': <String>['বৌদ্ধ ধর্ম শিক্ষা'],
      'হিন্দুধর্ম শিক্ষা': <String>['হিন্দু ধর্ম শিক্ষা'],
      'English': <String>['English for Today'],
      'গণিত': <String>['প্রাথমিক গণিত'],
      'বিজ্ঞান': <String>['প্রাথমিক বিজ্ঞান'],
    };
    // HSC বিষয়ের pack-এ Admission-এর পত্র-ছাড়া বিষয়ের প্রশ্নও
    // আসবে (আলাদা Admission tile নেই; ভেতরে filter-এ পাওয়া যাবে)।
    // English Version প্রশ্নও একই pack-এ আসবে: বাংলা বইয়ের
    // pack-এ EV নাম, EV tile-এর pack-এ বাংলা নামসহ।
    final String? evName = englishVersionName(subject);
    final String? banglaName = banglaSubjectForEnglishVersion(subject);
    return <String>{
      subject,
      ...?variants[subject],
      ...admissionSubjectsForHsc(subject),
      if (evName != null) evName,
      if (banglaName != null) banglaName,
      if (banglaName != null) ...admissionSubjectsForHsc(banglaName),
    }.toList();
  }

  /// একটা class+subject pack: শুধু ওই বিষয়ের প্রশ্ন, id ধরে
  /// keyset pagination-এ (offset নয়, তাই গভীর page-ও দ্রুত),
  /// প্রতি page merge — মাঝপথে থামলেও আসা প্রশ্ন থাকে।
  /// [division] দিলে ওই বিভাগ + সাধারণ + ফাঁকা বিভাগের row আসে
  /// (সাধারণ বিষয় যাতে বাদ না পড়ে; দেখানোর filter client-এই)।
  /// Download চলছে কিনা + কত প্রশ্ন এসেছে (UI spinner-এর জন্য)।
  final ValueNotifier<int> packDownloaded = ValueNotifier<int>(0);

  /// (এসেছে, মোট) — download popup-এ percent দেখানোর জন্য।
  final ValueNotifier<(int, int)> packProgress =
      ValueNotifier<(int, int)>((0, 0));

  /// packProgress-এর বর্তমান মালিক (class|division|subject|chapter):
  /// একসঙ্গে একাধিক download চললে অন্য unit-এর progress
  /// নিজের বলে forward হবে না (cross-talk guard)।
  String _packProgressOwner = '';

  void _reportPackProgress(String owner, int done, int total) {
    _packProgressOwner = owner;
    packProgress.value = (done, total);
  }
  bool isDownloadingPack(int classNo, String subject) =>
      _packJobs.keys.any((String k) =>
          k.startsWith('${normalizeClassNo(classNo)}|') &&
          k.contains('|$subject|'));

  // RPC একবার fail হলেই পুরো session বন্ধ নয় (akter,
  // ২০২৬-১২-২৫): ৯০ সেকেন্ড পর আবার চেষ্টা হবে; এর মধ্যে
  // direct query-তেই পেজ আসবে। সফল হলেই সঙ্গে সঙ্গে চালু।
  DateTime? _questionPageRpcRetryAt;
  bool get _questionPageRpcUsable =>
      _questionPageRpcRetryAt == null ||
      DateTime.now().isAfter(_questionPageRpcRetryAt!);
  void _disableQuestionPageRpcBriefly() {
    _questionPageRpcRetryAt = DateTime.now().add(const Duration(seconds: 90));
  }

  // নতুন RPC param (p_sub_chapter) server-এ এখনো নেই জানা
  // গেলে true — তখন পুরনো signature/direct query fallback।
  bool _pageRpcSubMissing = false;

  /// Server pagination: এক পেজে ২৫টা প্রশ্ন সরাসরি database
  /// থেকে (daricomma ধাঁচে, akter ২০২৬-১২-২২)। পুরো বিষয়
  /// download নয়। আগে RPC examelia_question_page
  /// (supabase/examelia-pagination-run-once.sql), SQL না চালানো
  /// থাকলে সরাসরি table query range+count fallback।
  /// Filter: chapter/source/type/board/year/search server-এই।
  /// 'admission' source = HSC-তে Admission (13) প্রশ্ন;
  /// 'english_version' source = EV প্রশ্ন। Reaction/priority/
  /// rating ফোনের marks — ওগুলো UI local filter-এ থাকে।

  final Set<String> _taxonomyJobs = <String>{};
  final Map<String, int> _taxonomyFetchedAt = <String, int>{};

  /// Server chapter taxonomy (akter, 2026-12-25): আসল chapter
  /// নাম+count server থেকে — cache-এর 2 chapter বা বানানো
  /// অধ্যায় ১-১২ দিয়ে list নয়। RPC থাকলে এক query
  /// (supabase/examelia-chapter-taxonomy-run-once.sql), না
  /// থাকলে chapter column-এর capped direct scan। ফল
  /// Store-এ cache (prefs-এও, offline চলবে)। একই
  /// class+subject 10 মিনিটে একবারের বেশি নয়।
  Future<void> ensureChapterTaxonomy(int classNo, String subject) async {
    classNo = normalizeClassNo(classNo);
    final String key = '$classNo|$subject';
    if (_taxonomyJobs.contains(key)) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_taxonomyFetchedAt[key] ?? 0) < 10 * 60 * 1000 &&
        Store.instance.hasChapterTaxonomy(classNo, subject)) {
      return;
    }
    _taxonomyJobs.add(key);
    try {
      await Store.instance.loadChapterTaxonomyCache();
      if (!await _ensurePackSession()) return;
      final List<int> classNos = visibleClassNos(classNo)
          .where((int c) => c != 13 || classNo == 13)
          .toList();
      final List<String> subjects = _subjectVariants(subject);
      Map<String, int> counts = <String, int>{};
      bool rpcOk = false;
      try {
        final dynamic res = await _readDb.rpc<dynamic>(
          'examelia_chapter_taxonomy',
          params: <String, dynamic>{
            'p_classes': classNos,
            'p_subjects': subjects,
          },
        ).timeout(const Duration(seconds: 15));
        if (res is List<dynamic>) {
          rpcOk = true;
          for (final dynamic r in res) {
            if (r is! Map) continue;
            final String ch = '${r['chapter'] ?? ''}'.trim();
            if (ch.isEmpty) continue;
            counts[ch] =
                (counts[ch] ?? 0) + ((r['total'] as num?)?.toInt() ?? 0);
          }
        }
      } catch (_) {
        counts = <String, int>{};
      }
      bool authoritative = rpcOk;
      if (counts.isEmpty && !rpcOk) {
        // Direct fallback শুধু RPC না থাকলেই (RPC চললে ফাঁকা
        // মানেই সত্যিই chapter নেই — ২০ হাজার row scan করে
        // chapter list দেরি করানো নয়, akter ২০২৬-১২-২৫)।
        // ef: (chapter,id) keyset — আগে order(chapter) +
        // offset pagination-এ tie অনির্দিষ্ট ছিল, duplicate/
        // missing হতো, আর 5000 cap-এ count কম থাকত।
        // Keyset-এ পুরোটাই আসে, cap নেই।
        String lastChapter = '';
        String lastId = '';
        bool firstPage = true;
        String orValue(String v) =>
            v.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
        while (true) {
          dynamic q = _readDb
              .from('questions')
              .select('chapter,id')
              .eq('is_published', true)
              .eq('is_deleted', false)
              .inFilter('class_no', classNos)
              .inFilter('subject', subjects);
          if (!firstPage) {
            q = q.or('chapter.gt."${orValue(lastChapter)}",'
                'and(chapter.eq."${orValue(lastChapter)}",'
                'id.gt."${orValue(lastId)}")');
          }
          final List<dynamic> rows = await (q
                  .order('chapter')
                  .order('id')
                  .limit(1000) as Future<List<dynamic>>)
              .timeout(const Duration(seconds: 15));
          firstPage = false;
          for (final dynamic r in rows) {
            if (r is! Map) continue;
            lastChapter = '${r['chapter'] ?? ''}';
            lastId = '${r['id'] ?? ''}';
            final String ch = lastChapter.trim();
            if (ch.isEmpty) continue;
            counts[ch] = (counts[ch] ?? 0) + 1;
          }
          if (rows.length < 1000) {
            authoritative = true;
            break;
          }
          if (lastId.isEmpty) break;
        }
      }
      // eq: Firestore-only প্রশ্নের অধ্যায়ও taxonomy-তে —
      // নাহলে নতুন অধ্যায়ের প্রশ্ন থাকলেও অধ্যায় list-এ
      // আসত না। Overlap id বাদ, হিসাব দ্বিগুণ নয়।
      try {
        final (List<Question>, Set<String>, bool)? fs =
            await _firestoreScope(classNos, subjects)
                .timeout(const Duration(milliseconds: 800),
                    onTimeout: () => null);
        if (fs != null) {
          for (final Question q in fs.$1) {
            if (fs.$2.contains(q.id)) continue;
            final String ch = q.chapter.trim();
            if (ch.isEmpty) continue;
            if (Store.instance.tombstoneIds.contains(q.id)) continue;
            counts[ch] = (counts[ch] ?? 0) + 1;
          }
        }
      } catch (_) {}
      if (counts.isNotEmpty || authoritative) {
        // ef (31): server authoritative খালি হলেও পুরনো
        // chapter/count থেকে যাবে না — clear হবে। আংশিক
        // scan-এ fetchedAt বসবে না, পরেরবার আবার চেষ্টা।
        if (authoritative) _taxonomyFetchedAt[key] = now;
        Store.instance.setChapterTaxonomy(classNo, subject, counts,
            authoritative: authoritative);
      }
    } catch (_) {
      // Offline/server ধীর: cache-এর taxonomy-ই চলবে।
    } finally {
      _taxonomyJobs.remove(key);
    }
  }

  // ---- Shelf counts (cs, 2026-12-29) ----
  // তাকের বই/প্রশ্ন সংখ্যা server aggregate থেকে — ফোনের
  // cache থেকে নয় (cache খালি থাকলে cr-এ সব 0 দেখাত)।
  // RPC examelia_shelf_counts থাকলে এক query; না থাকলে
  // (SQL এখনো চালানো হয়নি) বিষয় ধরে হালকা head-count
  // fallback — row আসে না, শুধু সংখ্যা। ফল prefs-এ ছোট
  // cache, 6 ঘণ্টা; ব্যর্থ হলে error দেখাবে, চুপচাপ 0 নয়।
  bool _shelfCountsJob = false;
  int _shelfCountsAt = 0;
  // eb: fail হলে negative TTL — আগে fail-এর পর প্রতিবার
  // Home/shelf খুললেই RPC (30s×2) + ~160 head-count আবার
  // চলত (retry loop)। এখন fail-এর পর ১৫ মিনিট, পরপর
  // fail হলে ৩০ মিনিট অপেক্ষা; force (manual refresh)
  // সবসময় চলবে।
  int _shelfCountsRetryAt = 0;
  int _shelfCountsFailStreak = 0;

  void _shelfCountsFailed(int now) {
    _shelfCountsFailStreak++;
    final int waitMin = _shelfCountsFailStreak >= 2 ? 30 : 15;
    _shelfCountsRetryAt = now + waitMin * 60 * 1000;
  }
  static const String _shelfCountsCacheKey = 'examelia_shelf_counts_v1';

  Future<void> ensureShelfCounts({bool force = false}) async {
    if (_shelfCountsJob) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (!force &&
        Store.instance.shelfCountsLoaded &&
        now - _shelfCountsAt < 6 * 60 * 60 * 1000) {
      return;
    }
    if (!force &&
        now < _shelfCountsRetryAt &&
        !(Store.instance.shelfCountsError.isNotEmpty &&
            Store.instance.shelfServerCounts.isEmpty)) {
      return;
    }
    _shelfCountsJob = true;
    try {
      // আগের সেভ করা হিসাব আগে: তাক সঙ্গে সঙ্গে আসল সংখ্যা
      // দেখাবে, server থেকে টাটকাটা পেছনে আসবে।
      if (Store.instance.shelfServerCounts.isEmpty) {
        try {
          final SharedPreferences prefs =
              await SharedPreferences.getInstance();
          final String? raw = prefs.getString(_shelfCountsCacheKey);
          if (raw != null && raw.isNotEmpty) {
            final Map<(int, String, bool), int> cached =
                <(int, String, bool), int>{};
            (jsonDecode(raw) as Map<String, dynamic>)
                .forEach((String k, dynamic v) {
              final List<String> parts = k.split('|');
              if (parts.length != 3) return;
              final int? c = int.tryParse(parts[0]);
              final int n = (v as num?)?.toInt() ?? 0;
              if (c != null && n > 0) {
                cached[(c, parts[1], parts[2] == '1')] = n;
              }
            });
            if (cached.isNotEmpty) {
              Store.instance.setShelfServerCounts(cached);
            }
          }
        } catch (_) {}
      }
      if (!await _ensurePackSession()) {
        _shelfCountsFailed(now);
        if (Store.instance.shelfServerCounts.isEmpty) {
          Store.instance.setShelfCountsError('session');
        }
        return;
      }
      Map<(int, String, bool), int> counts =
          <(int, String, bool), int>{};
      // cv: RPC aggregate বড় table-এ ৮ সেকেন্ডের বেশি লাগতে
      // পারে (SQL-এ statement_timeout 60s) — 8s timeout-এ
      // পড়ে ~160 head-count fallback-এ গেলে হিসাব কখনোই
      // শেষ হতো না, back এলেই আবার Searching (akter 15:05)।
      // এখন 30s, timeout হলে একবার আবার RPC-ই, fallback নয়।
      Future<dynamic> callShelfRpc() => _readDb
          .rpc<dynamic>('examelia_shelf_counts')
          .timeout(const Duration(seconds: 30));
      try {
        dynamic res;
        try {
          res = await callShelfRpc();
        } catch (e) {
          if (!'$e'.toLowerCase().contains('timeout')) rethrow;
          res = await callShelfRpc();
        }
        if (res is List<dynamic>) {
          for (final dynamic r in res) {
            if (r is! Map) continue;
            final int c =
                normalizeClassNo((r['class_no'] as num?)?.toInt() ?? 0);
            final String sub = canonicalSubject('${r['subject'] ?? ''}');
            final int n = (r['n'] as num?)?.toInt() ?? 0;
            if (sub.isEmpty || n <= 0) continue;
            final bool ev = r['english_version'] == true ||
                questionIsEnglishVersion(
                    sub, '', '${r['division'] ?? ''}');
            final (int, String, bool) k = (c, sub, ev);
            counts[k] = (counts[k] ?? 0) + n;
          }
        }
      } catch (_) {
        counts = <(int, String, bool), int>{};
      }
      bool partial = false;
      if (counts.isEmpty) {
        final (Map<(int, String, bool), int> head, bool complete) =
            await _shelfCountsByHeadCount();
        counts = head;
        partial = !complete;
      }
      // eq: Firestore-এর নতুন বই তাকে (শুধু Supabase-এ
      // না-থাকা বই; দ্বিগুণ হিসাব নয়)।
      counts = await _mergeFirestoreShelfCounts(counts);
      if (counts.isEmpty) {
        _shelfCountsFailed(now);
        if (Store.instance.shelfServerCounts.isEmpty) {
          Store.instance.setShelfCountsError('empty');
        }
        return;
      }
      if (partial) {
        // eb: আংশিক head-count (কিছু বিষয় fail) দেখানো যাবে,
        // কিন্তু cache/prefs/6-ঘণ্টা TTL-এ বসবে না — নাহলে
        // কম হিসাবটাই আসল বলে থেকে যেত। ১৫ মিনিট পর আবার।
        _shelfCountsFailed(now);
        Store.instance.setShelfServerCounts(counts);
        return;
      }
      _shelfCountsAt = now;
      _shelfCountsFailStreak = 0;
      _shelfCountsRetryAt = 0;
      Store.instance.setShelfServerCounts(counts);
      unawaited(() async {
        try {
          final SharedPreferences prefs =
              await SharedPreferences.getInstance();
          await prefs.setString(
            _shelfCountsCacheKey,
            jsonEncode(counts.map(((int, String, bool) k, int v) =>
                MapEntry<String, int>(
                    '${k.$1}|${k.$2}|${k.$3 ? 1 : 0}', v))),
          );
        } catch (_) {}
      }());
    } catch (_) {
      _shelfCountsFailed(now);
      if (Store.instance.shelfServerCounts.isEmpty) {
        Store.instance.setShelfCountsError('network');
      }
    } finally {
      _shelfCountsJob = false;
    }
  }

  /// RPC না থাকলে fallback: জানা বিষয় তালিকা ধরে head-count
  /// (row নয়, শুধু সংখ্যা), 12টা করে parallel। English
  /// Version বিষয়ের নামেই চেনা যায়; source_label-এ EV
  /// লেখা বাংলা-নামের প্রশ্ন এই পথে বাংলা হিসাবেই থাকে
  /// (RPC চালালে সেটাও আলাদা হবে)।
  /// ফেরত: (হিসাব, সব বিষয় সফল কিনা)। একটা বিষয় fail
  /// হলেও complete=false — আংশিক হিসাব cache হবে না (eb)।
  Future<(Map<(int, String, bool), int>, bool)>
      _shelfCountsByHeadCount() async {
    final List<(int, String)> jobs = <(int, String)>[];
    for (final int c in classOptions) {
      final Set<String> subs = <String>{};
      for (final String d in divisions) {
        subs.addAll(subjectsFor(c, d));
      }
      subs.addAll(subjectsFor(c, ''));
      final Set<String> withEv = <String>{...subs};
      for (final String sub in subs) {
        final String? ev = englishVersionName(sub);
        if (ev != null) withEv.add(ev);
      }
      for (final String sub in withEv) {
        jobs.add((c, sub));
      }
    }
    final Map<(int, String, bool), int> out =
        <(int, String, bool), int>{};
    bool complete = true;
    for (int i = 0; i < jobs.length; i += 6) {
      final List<(int, String)> batch =
          jobs.sublist(i, i + 6 > jobs.length ? jobs.length : i + 6);
      final List<int?> ns = await Future.wait(batch.map(
          ((int, String) j) async {
        try {
          final List<int> classNos = visibleClassNos(j.$1)
              .where((int c) => c != 13 || j.$1 == 13)
              .toList();
          dynamic q = _readDb.from('questions').count(CountOption.exact);
          q = q
              .eq('is_published', true)
              .eq('is_deleted', false)
              .inFilter('class_no', classNos)
              .eq('subject', j.$2);
          return await q.timeout(const Duration(seconds: 20)) as int;
        } catch (_) {
          return null;
        }
      }));
      for (int j = 0; j < batch.length; j++) {
        final int? n = ns[j];
        if (n == null) {
          complete = false;
          continue;
        }
        if (n <= 0) continue;
        final (int c, String sub) = batch[j];
        final (int, String, bool) k =
            (c, canonicalSubject(sub), isEnglishVersionSubject(sub));
        out[k] = (out[k] ?? 0) + n;
      }
    }
    return (out, complete);
  }

  // eq: Firestore shelf হিসাবের negative-cache — ব্যর্থ হলে
  // ১৫ মিনিট আর aggregation query নয়।
  int _fsShelfRetryAt = 0;

  /// eq: তাকে Firestore-এর নতুন বই — Supabase-এ যে
  /// class+subject-এর প্রশ্নই নেই, Firestore-এ থাকলে সেই
  /// বইটা তাকে আসবে (aggregation count, document আসে না)।
  /// Supabase-এ বই থাকলে হিসাব বদলানো হয় না: aggregation-এ
  /// id dedupe হয় না বলে move করা copy যোগ করলে হিসাব
  /// দ্বিগুণ হতো — ভেতরে ঢুকলে page-এর মোট ঠিকই আসে
  /// (overlap বাদ দিয়ে)। ব্যর্থ/ধীর হলে আগের হিসাবই থাকে।
  Future<Map<(int, String, bool), int>> _mergeFirestoreShelfCounts(
      Map<(int, String, bool), int> counts) async {
    if (!FirestoreService.isConfigured) return counts;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (now < _fsShelfRetryAt) return counts;
    try {
      final Map<(int, String, bool), (int, String)> jobs =
          <(int, String, bool), (int, String)>{};
      for (final int c in classOptions) {
        final Set<String> subs = <String>{};
        for (final String d in divisions) {
          subs.addAll(subjectsFor(c, d));
        }
        subs.addAll(subjectsFor(c, ''));
        final Set<String> withEv = <String>{...subs};
        for (final String sub in subs) {
          final String? ev = englishVersionName(sub);
          if (ev != null) withEv.add(ev);
        }
        for (final String sub in withEv) {
          final (int, String, bool) k =
              (c, canonicalSubject(sub), isEnglishVersionSubject(sub));
          if ((counts[k] ?? 0) > 0) continue; // বই আছেই।
          jobs.putIfAbsent(k, () => (c, sub));
        }
      }
      final List<MapEntry<(int, String, bool), (int, String)>> list =
          jobs.entries.toList();
      final Map<(int, String, bool), int> out =
          Map<(int, String, bool), int>.of(counts);
      Future<void> run() async {
        for (int i = 0; i < list.length; i += 24) {
          final List<MapEntry<(int, String, bool), (int, String)>> batch =
              list.sublist(
                  i, i + 24 > list.length ? list.length : i + 24);
          final List<int> ns = await Future.wait(batch.map(
              (MapEntry<(int, String, bool), (int, String)> e) async {
            try {
              final List<int> classNos = visibleClassNos(e.value.$1)
                  .where((int c) => c != 13 || e.value.$1 == 13)
                  .toList();
              return await _firestoreRead.countQuestionsScope(
                  classNos: classNos, subject: e.value.$2);
            } catch (_) {
              return 0;
            }
          }));
          for (int j = 0; j < batch.length; j++) {
            if (ns[j] > 0) out[batch[j].key] = ns[j];
          }
        }
      }

      await run().timeout(const Duration(seconds: 20));
      return out;
    } catch (_) {
      _fsShelfRetryAt = now + 15 * 60 * 1000;
      return counts;
    }
  }

  // ds (akter): Board তালিকা এক query-তে — আগে 12 board +
  // 12 সাল = 24টা count probe, SSC Islam-এ ১.৫ মিনিট আটকে
  // fail হতো। RPC না থাকলে (SQL বাকি) খালি map: screen
  // তখন count ছাড়াই board/সাল সঙ্গে সঙ্গে দেখায়, আটকায় না।
  // eb: cache-এ ১০ মিনিট TTL (আগে app চলা পর্যন্ত চিরকাল
  // বাসি হিসাব), আর key-তে division — কারিগরি আর সাধারণের
  // একই নামের বিষয়ের হিসাব মিশবে না।
  static final Map<String, (Map<(String, String), int>, int)>
      _boardCountsCache =
      <String, (Map<(String, String), int>, int)>{};

  Future<Map<(String, String), int>> fetchBoardCounts(
      int classNo, String subject,
      {String division = ''}) async {
    final String key = '${normalizeClassNo(classNo)}|$division|$subject';
    final (Map<(String, String), int>, int)? hit = _boardCountsCache[key];
    if (hit != null &&
        DateTime.now().millisecondsSinceEpoch - hit.$2 <
            10 * 60 * 1000) {
      return hit.$1;
    }
    final Map<(String, String), int> out = <(String, String), int>{};
    try {
      if (await _ensurePackSession()) {
        final dynamic res = await _readDb.rpc<dynamic>('examelia_board_counts',
            params: <String, dynamic>{
              'p_class': normalizeClassNo(classNo),
              'p_subjects': _subjectVariants(subject),
            }).timeout(const Duration(seconds: 12));
        if (res is List<dynamic>) {
          for (final dynamic r in res) {
            if (r is! Map) continue;
            final String b = canonicalBoard('${r['board'] ?? ''}');
            final String y = canonicalYear('${r['year'] ?? ''}');
            final int n = (r['n'] as num?)?.toInt() ?? 0;
            if (b.isEmpty || n <= 0) continue;
            out[(b, y)] = (out[(b, y)] ?? 0) + n;
          }
        }
      }
    } catch (_) {
      // RPC/session ব্যর্থ: নিচে Firestore হিসাব তবু আসবে;
      // দুটোই ফাঁকা হলে আগের মতোই খালি map।
    }
    // eq: Firestore-only বোর্ড প্রশ্নের board/সালও chooser-এ
    // — নাহলে নতুন board paper খোলার পথই থাকত না।
    // Overlap id বাদ, হিসাব দ্বিগুণ নয়।
    try {
      final int normClass = normalizeClassNo(classNo);
      final List<int> classNos = visibleClassNos(normClass)
          .where((int c) => c != 13 || normClass == 13)
          .toList();
      final (List<Question>, Set<String>, bool)? fs =
          await _firestoreScope(classNos, _subjectVariants(subject))
              .timeout(const Duration(milliseconds: 800),
                  onTimeout: () => null);
      if (fs != null) {
        for (final Question q in fs.$1) {
          if (fs.$2.contains(q.id) || q.source != 'board') continue;
          if (Store.instance.tombstoneIds.contains(q.id)) continue;
          final String b = canonicalBoard(q.board);
          if (b.isEmpty) continue;
          final (String, String) k = (b, canonicalYear(q.year));
          out[k] = (out[k] ?? 0) + 1;
        }
      }
    } catch (_) {}
    if (out.isNotEmpty) {
      _boardCountsCache[key] =
          (out, DateTime.now().millisecondsSinceEpoch);
    }
    return out;
  }

  // eg: খালি page-এ force-refresh throttle — সত্যিই খালি
  // chapter/search-এ প্রতি বার session refresh নয়।
  DateTime? _emptyPageForceRefreshAt;

  // ---- eq: Firestore read path (questions_new) ----
  // নতুন upload Firestore-এ গেলেও প্রশ্ন সব screen-এ দেখা
  // যাবে: Practice/Make/Auto/Self/Live/Board সবই
  // fetchQuestionPage দিয়ে আসে, তাই merge এখানেই (root)।
  // Login/signup/auth এখানে ছোঁয়া হয়নি — এই অংশ শুধু
  // প্রশ্ন পড়ে; Firestore ব্যর্থ/ধীর হলে Supabase ফলই থাকে।
  // একই id দুই জায়গায় থাকলে Firestore-এরটাই দেখায়
  // (নতুন upload/move-এর copy-ই টাটকা ধরা হয়), duplicate
  // হয় না: Supabase-এও আছে এমন id overlap হিসেবে বাদ
  // দিয়ে মোট হিসাব হয়।
  final FirestoreService _firestoreRead = FirestoreService();

  /// Scope cache: key -> (প্রশ্ন, Supabase-এও থাকা id,
  /// আনার সময়, limit-এ কাটা কিনা)। ১০ মিনিট TTL, সর্বোচ্চ
  /// ৬ scope — প্রতি page/filter-এ Firestore আবার পড়া নয়
  /// (quota: free tier-এ দিনে ৫০ হাজার read)।
  final Map<String, (List<Question>, Set<String>, int, bool)>
      _fsScopeCache =
      <String, (List<Question>, Set<String>, int, bool)>{};
  final Map<String,
          Future<(List<Question>, Set<String>, bool)?>>
      _fsScopeJobs =
      <String, Future<(List<Question>, Set<String>, bool)?>>{};

  /// Firestore পড়া ব্যর্থ হলে ২ মিনিট আর চেষ্টা নয় —
  /// প্রতি page-এ ব্যর্থ request-এর অপেক্ষা নয়।
  DateTime? _fsReadRetryAt;

  /// এক scope-এ সর্বোচ্চ কত Firestore প্রশ্ন আনা হবে।
  /// এর বেশি থাকলে কাটা পড়বে (truncated) — পুরো
  /// collection একবারে টানা কখনোই নয়।
  static const int _fsScopeLimit = 3000;

  /// Firestore document -> Question (figure foldসহ
  /// Question.fromJson-ই করে)। মোছা/অপ্রকাশিত/id-stem
  /// ছাড়া document বাদ।
  Question? _questionFromFirestoreDoc(Map<String, dynamic> doc) {
    if (doc['is_deleted'] == true || doc['is_published'] == false) {
      return null;
    }
    final Map<String, dynamic> raw = Map<String, dynamic>.from(doc)
      ..remove('_docId');
    // hj: guide/Firestore record-এ প্রশ্ন 'question' field-এ
    // থাকে, Question.fromJson চায় 'stem' — map না করলে
    // stem ফাঁকা ধরে প্রশ্নই বাদ যেত (guide দেখা যেত না)।
    if ('${raw['stem'] ?? ''}'.trim().isEmpty &&
        '${raw['question'] ?? ''}'.trim().isNotEmpty) {
      raw['stem'] = raw['question'];
    }
    if ('${raw['id'] ?? ''}'.trim().isEmpty) {
      raw['id'] = '${doc['_docId'] ?? ''}';
    }
    final Question q = Question.fromJson(raw);
    if (q.id.isEmpty || q.stem.trim().isEmpty) return null;
    return q;
  }

  /// hj guide manifest cache (১০ মিনিট)।
  List<Map<String, dynamic>>? _guideManifestCache;
  DateTime? _guideManifestCacheAt;

  /// File storage guide pack থেকে এই scope-এর প্রশ্ন।
  /// Manifest: packs/guide-manifest.json (Firestore-first,
  /// না পেলে file storage)। Pack-ও একই পথে; subject
  /// canonical মিলিয়ে, class মিললেই নামে।
  Future<List<Question>> _guidePackQuestions(
      List<int> classNos, List<String> subjects) async {
    if (!supabaseConfigured) return <Question>[];
    List<Map<String, dynamic>> packs;
    final DateTime? at = _guideManifestCacheAt;
    if (_guideManifestCache != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 10)) {
      packs = _guideManifestCache!;
    } else {
      final String? raw =
          await _downloadPackStreaming('packs/guide-manifest.json');
      if (raw == null || raw.isEmpty) return <Question>[];
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['packs'] is! List) {
        return <Question>[];
      }
      packs = (decoded['packs'] as List<dynamic>)
          .whereType<Map>()
          .map((Map e) => Map<String, dynamic>.from(e))
          .toList();
      _guideManifestCache = packs;
      _guideManifestCacheAt = DateTime.now();
    }
    final Set<int> classSet = classNos.map(normalizeClassNo).toSet();
    final Set<String> subjectSet =
        subjects.map(canonicalSubject).toSet();
    final List<Question> out = <Question>[];
    for (final Map<String, dynamic> pack in packs) {
      final int c = normalizeClassNo(
          (pack['classNo'] as num?)?.toInt() ??
              int.tryParse('${pack['classNo']}') ??
              0);
      if (!classSet.contains(c)) continue;
      if (subjectSet.isNotEmpty &&
          !subjectSet
              .contains(canonicalSubject('${pack['subject'] ?? ''}'))) {
        continue;
      }
      final String path = '${pack['path'] ?? ''}'.trim();
      if (path.isEmpty) continue;
      try {
        final String? raw = await _downloadPackStreaming(path);
        if (raw == null || raw.isEmpty) continue;
        final dynamic decoded = jsonDecode(raw);
        if (decoded is! Map || decoded['questions'] is! List) continue;
        for (final dynamic e in decoded['questions'] as List<dynamic>) {
          if (e is! Map) continue;
          final Question? q = _questionFromFirestoreDoc(
              Map<String, dynamic>.from(e));
          if (q != null) out.add(q);
        }
      } catch (_) {
        // এক pack ব্যর্থ হলে বাকিগুলো চলবে।
      }
    }
    return out;
  }

  /// এক class-scope + subject-variant গুলোর Firestore প্রশ্ন
  /// (cacheসহ) + কোন id Supabase-এও আছে (overlap)।
  /// ব্যর্থ হলে null — caller Supabase ফলই রাখবে।
  Future<(List<Question>, Set<String>, bool)?> _firestoreScope(
      List<int> classNos, List<String> subjects) {
    if (!FirestoreService.isConfigured) {
      return Future<(List<Question>, Set<String>, bool)?>.value(null);
    }
    final String key = '${classNos.join(',')}|${subjects.join('|')}';
    final (List<Question>, Set<String>, int, bool)? hit =
        _fsScopeCache[key];
    if (hit != null &&
        DateTime.now().millisecondsSinceEpoch - hit.$3 <
            10 * 60 * 1000) {
      // LRU: hit হলে শেষে সরাও।
      _fsScopeCache.remove(key);
      _fsScopeCache[key] = hit;
      return Future<(List<Question>, Set<String>, bool)?>.value(
          (hit.$1, hit.$2, hit.$4));
    }
    final DateTime? retryAt = _fsReadRetryAt;
    if (retryAt != null && DateTime.now().isBefore(retryAt)) {
      return Future<(List<Question>, Set<String>, bool)?>.value(null);
    }
    final Future<(List<Question>, Set<String>, bool)?>? running =
        _fsScopeJobs[key];
    if (running != null) return running;
    final Future<(List<Question>, Set<String>, bool)?> job = () async {
      try {
        final (List<Map<String, dynamic>> docs, bool truncated) =
            await _firestoreRead.queryQuestionsScope(
          classNos: classNos,
          subjects: subjects,
          limit: _fsScopeLimit,
        );
        final Map<String, Question> byId = <String, Question>{};
        for (final Map<String, dynamic> doc in docs) {
          final Question? q = _questionFromFirestoreDoc(doc);
          if (q != null) byId[q.id] = q; // শেষটা থাকে।
        }
        // hj guide pack: file storage-এর guide প্রশ্নও এই
        // scope-এ মেশে (Firestore-এরটা জেতে, id-dedupe)।
        // Pack ছোট (অধ্যায়ভিত্তিক), cache-এর পর instant;
        // ব্যর্থ হলে Firestore/Supabase ফলই থাকে।
        try {
          final List<Question> guideQs =
              await _guidePackQuestions(classNos, subjects);
          for (final Question q in guideQs) {
            byId.putIfAbsent(q.id, () => q);
          }
        } catch (_) {}
        final List<Question> questions = byId.values.toList()
          ..sort((Question a, Question b) => a.id.compareTo(b.id));
        // Overlap: কোন id Supabase-এও প্রকাশিত আছে —
        // মোট হিসাব দ্বিগুণ হবে না। Session/নেট না থাকলে
        // overlap অজানা (খালি set): প্রশ্ন তবু দেখাবে,
        // page-এর ভেতরে id dedupe থাকবেই।
        final Set<String> overlap = <String>{};
        try {
          final List<String> ids = byId.keys.toList();
          for (int i = 0; i < ids.length; i += 200) {
            final List<String> chunk = ids.sublist(
                i, i + 200 > ids.length ? ids.length : i + 200);
            final List<dynamic> rows = await _db
                .from('questions')
                .select('id')
                .eq('is_published', true)
                .eq('is_deleted', false)
                .inFilter('id', chunk)
                .timeout(const Duration(seconds: 8));
            for (final dynamic r in rows) {
              if (r is Map) overlap.add(remapQuestionId('${r['id']}'));
            }
          }
        } catch (_) {
          overlap.clear();
        }
        _fsScopeCache.remove(key);
        _fsScopeCache[key] = (
          questions,
          overlap,
          DateTime.now().millisecondsSinceEpoch,
          truncated,
        );
        while (_fsScopeCache.length > 6) {
          _fsScopeCache.remove(_fsScopeCache.keys.first);
        }
        // Local cache-এও মেশাও (persist নয়): search/local
        // তালিকা/session-এর ভেতরে offline-এও পাওয়া যাবে।
        // বড় scope-এ পুরো cache rebuild এড়াতে ২০০০-এর
        // বেশি হলে এই merge নয় (page তবু চলবে)।
        final List<Question> only = <Question>[
          for (final Question q in questions)
            if (!overlap.contains(q.id)) q,
        ];
        if (only.isNotEmpty && only.length <= 2000) {
          try {
            await Store.instance.mergeRemotePack(
                only, Store.instance.tombstoneIds,
                persist: false);
          } catch (_) {}
        }
        return (questions, overlap, truncated);
      } catch (_) {
        _fsReadRetryAt =
            DateTime.now().add(const Duration(minutes: 2));
        return null;
      } finally {
        _fsScopeJobs.remove(key);
      }
    }();
    _fsScopeJobs[key] = job;
    return job;
  }

  /// Firestore প্রশ্নে page filter (Supabase direct query-র
  /// একই নিয়ম client-এ): chapter prefix, board/year
  /// variant, EV, source/type/search — কোনোটাতেই প্রশ্ন
  /// হারাবে না।
  bool _firestoreQuestionMatches(
    Question q, {
    required Set<int> classSet,
    required Set<String> subjectSet,
    required List<String>? divisions,
    required String chapter,
    required String subChapter,
    required List<String> realSources,
    required bool includeAdmission,
    required bool onlyEv,
    required bool excludeEv,
    required Set<String> effectiveTypes,
    required Set<String> boards,
    required String year,
    required String search,
  }) {
    if (!classSet.contains(normalizeClassNo(q.classNo))) return false;
    if (!subjectSet.contains(canonicalSubject(q.subject))) return false;
    if (Store.instance.tombstoneIds.contains(q.id)) return false;
    if (divisions != null) {
      final Set<String> divSet = divisions.map(canonicalDivision).toSet();
      if (!divSet.contains(canonicalDivision(q.division))) return false;
    }
    if (chapter.isNotEmpty && !chapterMatches(q.chapter, chapter)) {
      return false;
    }
    if (subChapter.isNotEmpty &&
        !subChapterMatches(q.subChapter, subChapter)) {
      return false;
    }
    if (!(includeAdmission && normalizeClassNo(q.classNo) == 13) &&
        realSources.isNotEmpty &&
        !realSources.contains(q.source)) {
      return false;
    }
    final bool ev = questionIsEnglishVersion(q.subject, q.sourceLabel,
        q.division);
    if (onlyEv && !ev) return false;
    if (excludeEv && ev) return false;
    if (effectiveTypes.isNotEmpty && !effectiveTypes.contains(q.type)) {
      return false;
    }
    if (boards.isNotEmpty &&
        (q.source != 'board' || !boardMatches(boards, q.board))) {
      return false;
    }
    if (year.isNotEmpty && canonicalYear(q.year) != canonicalYear(year)) {
      return false;
    }
    if (search.isNotEmpty &&
        !q.stem.toLowerCase().contains(search.toLowerCase())) {
      return false;
    }
    return true;
  }

  /// Server pagination + Firestore merge: Supabase page-এর
  /// সঙ্গে Firestore-এর শুধু-নতুন প্রশ্ন (id dedupe,
  /// Firestore জেতে) একই page ক্রমে আসে — page p-তে
  /// Firestore-only তালিকার ওই অংশটাই থাকে, তাই সব page
  /// মিলিয়ে প্রতিটা প্রশ্ন ঠিক একবারই আসে (chapter
  /// download/board paper-এর মোট হিসাবও মেলে)।
  /// Firestore ধীর হলে Supabase page আটকায় না: ৪ সেকেন্ড
  /// অপেক্ষার পর Supabase ফলই যায়, scope cache পেছনে
  /// ভরে পরের page-এ মিশবে। Supabase ব্যর্থ হলেও
  /// Firestore প্রশ্ন থাকলে সেটাই দেখায়।
  Future<QuestionPageResult> fetchQuestionPage({
    required int classNo,
    required String division,
    required String subject,
    required String chapter,
    required Set<String> sources,
    required String type,
    Set<String> types = const <String>{},
    required Set<String> boards,
    required String year,
    required String search,
    required int page,
    String subChapter = '',
    int limit = kQuestionsPerPage,
    bool sessionRetried = false,
    int? offsetOverride,
    bool needTotal = true,
  }) async {
    final int normClass = normalizeClassNo(classNo);
    final int wantPage = page < 1 ? 1 : page;
    final int offset = offsetOverride ?? (wantPage - 1) * kQuestionsPerPage;
    // Supabase body-র একই scope হিসাব (Firestore query-র জন্য)।
    final bool includeAdmission =
        normClass == 11 && sources.contains('admission');
    final List<int> classNos = visibleClassNos(normClass)
        .where((int c) => c != 13 || includeAdmission || normClass == 13)
        .toList();
    List<String> subjects = _subjectVariants(subject);
    final bool evSubject = isEnglishVersionSubject(subject);
    final bool onlyEv = evSubject;
    final bool excludeEv = !evSubject && !sources.contains('english_version');
    if (excludeEv) {
      final String? evName = englishVersionName(subject);
      if (evName != null) {
        subjects = subjects.where((String x) => x != evName).toList();
      }
    }
    final List<String> realSources = sources
        .where((String s) => s != 'admission' && s != 'english_version')
        .toList();
    final Set<String> effectiveTypes = types.isNotEmpty
        ? types
        : (type.isEmpty ? const <String>{} : <String>{type});
    final List<String>? divisions =
        packDivisionsFor(normClass, subject, division);
    // Firestore scope Supabase page-এর সঙ্গে সমান্তরালে।
    final Future<(List<Question>, Set<String>, bool)?> fsFuture =
        _firestoreScope(classNos, subjects);

    QuestionPageResult? supa;
    Object? supaError;
    try {
      supa = await _fetchQuestionPageSupabase(
        classNo: classNo,
        division: division,
        subject: subject,
        chapter: chapter,
        sources: sources,
        type: type,
        types: types,
        boards: boards,
        year: year,
        search: search,
        page: page,
        subChapter: subChapter,
        limit: limit,
        sessionRetried: sessionRetried,
        offsetOverride: offsetOverride,
        needTotal: needTotal,
      );
    } catch (e) {
      supaError = e;
    }

    // gd: প্রশ্ন থাকা সত্ত্বেও total=0 এলে (session/RLS/timeout
    // পরের ফাঁকা ফল) 'প্রশ্ন নেই' নয় — taxonomy/local হিসাব
    // বললে error, UI retry দেখাবে।
    if (supa != null &&
        supa.total == 0 &&
        supa.questions.isEmpty &&
        chapter.isNotEmpty) {
      final Map<String, int> tax =
          Store.instance.chapterTaxonomyCounts(normClass, subject);
      final int known = tax.entries
          .where((MapEntry<String, int> e) =>
              chapterMatches(e.key, chapter))
          .fold<int>(0, (int a, MapEntry<String, int> e) => a + e.value);
      if (known > 0) {
        supa = null;
        supaError = const PackDownloadException('empty-but-exists');
      }
    }
    (List<Question>, Set<String>, bool)? fs;
    try {
      fs = await fsFuture.timeout(const Duration(milliseconds: 800),
          onTimeout: () => null);
    } catch (_) {
      fs = null;
    }
    if (fs == null) {
      if (supaError != null) throw supaError;
      return supa!;
    }
    final Set<int> classSet = classNos.map(normalizeClassNo).toSet();
    final Set<String> subjectSet = subjects.map(canonicalSubject).toSet();
    final List<Question> filtered = <Question>[
      for (final Question q in fs.$1)
        if (_firestoreQuestionMatches(
          q,
          classSet: classSet,
          subjectSet: subjectSet,
          divisions: divisions,
          chapter: chapter,
          subChapter: subChapter,
          realSources: realSources,
          includeAdmission: includeAdmission,
          onlyEv: onlyEv,
          excludeEv: excludeEv,
          effectiveTypes: effectiveTypes,
          boards: boards,
          year: year,
          search: search.trim(),
        ))
          q,
    ];
    if (filtered.isEmpty) {
      if (supaError != null) throw supaError;
      return supa!;
    }
    final Map<String, Question> fsById = <String, Question>{
      for (final Question q in filtered) q.id: q,
    };
    List<Question> sliceOf(List<Question> all) {
      if (offset >= all.length) return const <Question>[];
      final int end =
          offset + limit > all.length ? all.length : offset + limit;
      return all.sublist(offset, end);
    }

    // Supabase ব্যর্থ/ফাঁকা: Firestore প্রশ্নই page।
    if (supa == null || (supa.total == 0 && supa.questions.isEmpty)) {
      return QuestionPageResult(
        questions: sliceOf(filtered),
        total: needTotal ? filtered.length : -1,
        page: wantPage,
      );
    }
    final List<Question> only = <Question>[
      for (final Question q in filtered)
        if (!fs.$2.contains(q.id)) q,
    ];
    final Set<String> pageIds = <String>{
      for (final Question q in supa.questions) q.id,
    };
    final List<Question> merged = <Question>[
      // একই id-তে Firestore-এর copy জেতে।
      for (final Question q in supa.questions) fsById[q.id] ?? q,
      for (final Question q in sliceOf(only))
        if (!pageIds.contains(q.id)) q,
    ];
    return QuestionPageResult(
      questions: merged,
      total: !needTotal || supa.total < 0
          ? -1
          : supa.total + only.length,
      page: wantPage,
    );
  }

  Future<QuestionPageResult> _fetchQuestionPageSupabase({
    required int classNo,
    required String division,
    required String subject,
    required String chapter,
    required Set<String> sources,
    required String type,
    // একাধিক ধরন একসঙ্গে (MCQ+CQ, MCQ+Short…): খালি হলে
    // type-ই ('' = সব ধরন) — akter, ২০২৬-১২-২৪।
    Set<String> types = const <String>{},
    required Set<String> boards,
    required String year,
    required String search,
    required int page,
    // উপ-অধ্যায় filter: '' সব, kSubChapterGeneral শুধু
    // untagged, নির্দিষ্ট মান শুধু ওই tag (canonical '8.1')।
    String subChapter = '',
    // Progressive loading: প্রথম chunk ছোট (৫টা) এনে সঙ্গে
    // সঙ্গে দেখানো, বাকি পেজ পেছনে (akter, ২০২৬-১২-২৫)।
    int limit = kQuestionsPerPage,
    bool sessionRetried = false,
    // dc progressive: পেজের ভেতরে offset (প্রথম ৫টার পর
    // বাকি ২০টা আলাদা fetch) আর count ছাড়া rows-only
    // fetch — exact count first paint আটকাবে না, total
    // পরের (background) fetch-এ আসবে। needTotal=false
    // হলে ফেরত total = -1 (অজানা)।
    int? offsetOverride,
    bool needTotal = true,
  }) async {
    classNo = normalizeClassNo(classNo);
    final int wantPage = page < 1 ? 1 : page;
    if (!await _ensurePackSession()) {
      throw const PackDownloadException('session');
    }
    final bool includeAdmission =
        classNo == 11 && sources.contains('admission');
    final List<int> classNos = visibleClassNos(classNo)
        .where((int c) => c != 13 || includeAdmission || classNo == 13)
        .toList();
    List<String> subjects = _subjectVariants(subject);
    final List<String>? divisions =
        packDivisionsFor(classNo, subject, division);
    final List<String> realSources = sources
        .where((String s) => s != 'admission' && s != 'english_version')
        .toList();
    final bool evSubject = isEnglishVersionSubject(subject);
    final bool onlyEv = evSubject;
    final bool excludeEv = !evSubject && !sources.contains('english_version');
    if (excludeEv) {
      final String? evName = englishVersionName(subject);
      if (evName != null) {
        subjects = subjects.where((String x) => x != evName).toList();
      }
    }
    final String q = search.trim();
    final int offset = offsetOverride ?? (wantPage - 1) * kQuestionsPerPage;
    final Set<String> effectiveTypes = types.isNotEmpty
        ? types
        : (type.isEmpty ? const <String>{} : <String>{type});

    // RPC-তে p_type একটাই ধরন নেয়: ২-৩ ধরন বাছলে direct
    // query-তে inFilter('type', …) হবে, একই pagination/count।
    if (_questionPageRpcUsable && effectiveTypes.length <= 1) {
      // আগে নতুন signature (p_sub_chapterসহ); SQL চালানো না
      // থাকলে ওই param-ই নেই — filter ফাঁকা থাকলে পুরনো
      // signature-এ retry, filter থাকলে direct query-তে
      // (সেখানে column থাকলে eq, না থাকলে local filter-এর
      // জন্য PackDownloadException('subchapter'))।
      Future<dynamic> callPageRpc({required bool withSubChapter}) {
        return _readDb.rpc<dynamic>(
          'examelia_question_page',
          params: <String, dynamic>{
            'p_classes': classNos,
            'p_subjects': subjects,
            'p_divisions': divisions,
            'p_chapter': chapter,
            'p_sources': realSources,
            'p_include_admission': includeAdmission,
            'p_only_ev': onlyEv,
            'p_exclude_ev': excludeEv,
            'p_ev_subject': evSubject ? subject : '',
            'p_type': effectiveTypes.isEmpty ? '' : effectiveTypes.first,
            'p_boards': expandBoards(boards),
            'p_year': year,
            'p_search': q,
            'p_offset': offset,
            'p_limit': limit,
            if (withSubChapter) 'p_sub_chapter': subChapter,
          },
        ).timeout(const Duration(seconds: 6));
      }

      try {
        dynamic res;
        try {
          res = await callPageRpc(withSubChapter: !_pageRpcSubMissing);
        } catch (e) {
          if (!_pageRpcSubMissing && isSubChapterRpcMissingError(e)) {
            _pageRpcSubMissing = true;
            if (subChapter.isNotEmpty) rethrow;
            res = await callPageRpc(withSubChapter: false);
          } else {
            rethrow;
          }
        }
        if (res is List<dynamic>) {
          _questionPageRpcRetryAt = null;
          int total = 0;
          final List<Question> out = <Question>[];
          for (final dynamic r in res) {
            final Map<String, dynamic> row =
                Map<String, dynamic>.from(r as Map);
            total = (row['total_count'] as num?)?.toInt() ?? total;
            out.add(_questionFromRow(row));
          }
          if (out.isEmpty && wantPage > 1 && needTotal) {
            // শেষ পেজ পেরিয়ে গেলে মোট জানতে প্রথম পেজের count।
            final QuestionPageResult first = await _fetchQuestionPageSupabase(
              classNo: classNo,
              division: division,
              subject: subject,
              chapter: chapter,
              sources: sources,
              type: type,
              types: types,
              boards: boards,
              year: year,
              search: search,
              page: 1,
              subChapter: subChapter,
            );
            return QuestionPageResult(
                questions: out, total: first.total, page: wantPage);
          }
          if (total == 0 && out.isNotEmpty && !needTotal) {
            return QuestionPageResult(
                questions: out, total: -1, page: wantPage);
          }
          if (total == 0) {
            // RPC 0 মানেই ফাঁকা নয় (chapter খালি থাকলেও):
            // direct query-তে যাচাই হবে (akter, 2026-12-25 —
            // প্রথম load blank, filter বদলালে প্রশ্ন আসত)।
            // পুরনো RPC অধ্যায় হুবহু মেলাত: সাধারণ নাম
            // ('অধ্যায় ১') database-এর পূর্ণ নামের
            // ('অধ্যায় ১: গুণ ও ভাগ') সঙ্গে মিলত না, সরাসরি
            // অধ্যায়ে ঢুকলেই ফাঁকা দেখাত। ০ এলে direct
            // query-তে সীমানা-prefix মিল দিয়ে আবার দেখা হয়।
          } else {
            return QuestionPageResult(
                questions: out, total: total, page: wantPage);
          }
        } else {
          _disableQuestionPageRpcBriefly();
        }
      } catch (e) {
        if (subChapter.isNotEmpty && isSubChapterRpcMissingError(e)) {
          // শুধু নতুন param-টা নেই: direct query-তে filter
          // হবে; RPC বাকি filter-এর জন্য চালুই থাকবে।
        } else {
          // RPC না থাকলে (SQL না চালানো) fallback; session
          // সমস্যা হলে fallback-ও 0 দেবে — UI plain বার্তা।
          _disableQuestionPageRpcBriefly();
        }
      }
    }

    // Direct fallback: একই filter, range দিয়ে ২৫টা + exact count।
    dynamic buildQuery({required bool countOnly}) {
      dynamic query = countOnly
          ? _readDb.from('questions').count(CountOption.exact)
          : _readDb.from('questions').select(_qCols);
      query = query
          .eq('is_published', true)
          .eq('is_deleted', false)
          .inFilter('class_no', classNos)
          .inFilter('subject', subjects);
      if (divisions != null) {
        query = query.inFilter('division', divisions);
      }
      if (chapter.isNotEmpty) {
        final String? generic = genericChapterPrefix(chapter);
        query = query.or(
            'chapter.match."${chapterFilterRegex(chapter)}"${generic == null ? '' : ',chapter.eq."$generic"'}');
      }
      if (subChapter.isNotEmpty) {
        // Column SQL-এ not null default '' — untagged মানেই ''।
        query = query.eq(
            'sub_chapter', subChapter == kSubChapterGeneral ? '' : subChapter);
      }
      if (includeAdmission) {
        // Admission row-র আসল source যাই হোক আসবে; বাকিদের
        // source filter মিলতে হবে।
        if (realSources.isNotEmpty) {
          query =
              query.or('class_no.eq.13,source.in.(${realSources.join(',')})');
        }
      } else if (realSources.isNotEmpty) {
        query = query.inFilter('source', realSources);
      }
      if (onlyEv) {
        query = query.or(
            'division.eq.English Version,source_label.ilike.%English Version%,subject.eq.$subject');
      } else if (excludeEv) {
        query = query
            .neq('division', 'English Version')
            .not('source_label', 'ilike', '%English Version%');
        final String? evName = englishVersionName(subject);
        if (evName != null) query = query.neq('subject', evName);
      }
      if (effectiveTypes.isNotEmpty) {
        query = query.inFilter('type', effectiveTypes.toList());
      }
      if (boards.isNotEmpty) {
        query = query.eq('source', 'board').inFilter('board', expandBoards(boards));
      }
      if (year.isNotEmpty) query = query.inFilter('year', yearVariants(year));
      if (q.isNotEmpty) {
        query = query.ilike(
            'stem', '%${q.replaceAll('%', '').replaceAll('_', '')}%');
      }
      return query;
    }

    // Count আর rows একসঙ্গে: আগে count শেষ, তারপর rows —
    // দুটো round-trip ধারাবাহিকভাবে অপেক্ষা করাত।
    // dc: needTotal=false (প্রথম chunk) হলে count query-ই
    // চলে না — rows এলেই first paint, total পরে আসে।
    final Future<List<dynamic>> rowsFuture = _fetchPage(
      () => buildQuery(countOnly: false)
          .order('id')
          .range(offset, offset + limit - 1),
      attempts: 2,
      timeout: const Duration(seconds: 6),
    );
    final int total;
    final List<dynamic> rows;
    try {
      if (needTotal) {
        final Future<int> totalFuture =
            (buildQuery(countOnly: true) as Future<int>)
                .timeout(const Duration(seconds: 6));
        final List<dynamic> both = await Future.wait<dynamic>(
            <Future<dynamic>>[totalFuture, rowsFuture]);
        total = both[0] as int;
        rows = both[1] as List<dynamic>;
      } else {
        total = -1;
        rows = await rowsFuture;
      }
    } catch (e) {
      if (subChapter.isNotEmpty && isSubChapterColumnMissingError(e)) {
        _subColMissing = true;
        throw const PackDownloadException('subchapter');
      }
      rethrow;
    }
    if (total == 0) {
      // Server-rejected session-এ RLS 0 row (bv): একবার
      // force refresh করে আবার — logout/login লাগবে না।
      // eg: ৬০ সেকেন্ডে একবারই — খালি ফল মানেই session
      // সমস্যা নয়, প্রতি খালি page-এ refresh hammer নয়।
      final DateTime nowEmpty = DateTime.now();
      final bool throttleOk = _emptyPageForceRefreshAt == null ||
          nowEmpty.difference(_emptyPageForceRefreshAt!) >
              const Duration(seconds: 60);
      if (!sessionRetried && throttleOk) {
        _emptyPageForceRefreshAt = nowEmpty;
      }
      if (!sessionRetried &&
          throttleOk &&
          await _ensurePackSession(forceRefresh: true)) {
        return _fetchQuestionPageSupabase(
          classNo: classNo,
          division: division,
          subject: subject,
          chapter: chapter,
          sources: sources,
          type: type,
          types: types,
          boards: boards,
          year: year,
          search: search,
          page: page,
          subChapter: subChapter,
          limit: limit,
          sessionRetried: true,
          // ef: offset/total ছাড়া retry হলে chunk duplicate/
          // বাদ পড়ত — সব param হুবহু যাবে।
          offsetOverride: offsetOverride,
          needTotal: needTotal,
        );
      }
      return QuestionPageResult(
          questions: const <Question>[], total: 0, page: wantPage);
    }
    return QuestionPageResult(
      questions: rows
          .map((dynamic r) =>
              _questionFromRow(Map<String, dynamic>.from(r as Map)))
          .toList(),
      total: total,
      page: wantPage,
    );
  }

  /// অধ্যায় download (শুধু অধ্যায় ধরে, বিষয় ধরে নয় —
  /// akter ২০২৬-১২-২২): percent packProgress-এ আসে,
  /// শেষ হলে অধ্যায় offline marker বসে।
  /// Chapter download via the SAME page RPC that loads the
  /// question list (proven working on phone: list loads, total
  /// shows). The separate pack query timed out server-side
  /// (akter 2026-12-25 screenshot: total 1347, download failed
  /// while questions loaded). Pages fetched 4-parallel, merged
  /// once, progress reported.
  /// ফেরত: (local-এ সত্যিই থাকা fetched প্রশ্ন, server মোট,
  /// অধ্যায় pack file-এ লেখা+পড়ে যাচাই সফল কিনা, error code)
  /// — marker-এর আগে যাচাইয়ের জন্য।
  Future<(int, int, bool, String)> _downloadChapterViaPages(
      int classNo, String subject, String chapter,
      {String division = '', DownloadProgressSink? sink}) async {
    await Store.instance.load();
    final Set<String> sources = _defaultPageSources(classNo, subject);
    Future<QuestionPageResult> page(int pg) => fetchQuestionPage(
          classNo: classNo,
          division: division,
          subject: subject,
          chapter: chapter,
          sources: sources,
          type: '',
          boards: const <String>{},
          year: '',
          search: '',
          page: pg,
        );
    // ed: resume যাচাই — cursor page বিশ্বাস করার আগে .part-এ
    // সত্যিই তত প্রশ্ন আছে কিনা। আগে cursor এগিয়ে থাকলেও
    // .part হারালে/অর্ধেক হলে মাঝের page আর নামত না, আর
    // finish-এর expectedTotal ছিল seenIds.length নিজেই —
    // আংশিক অধ্যায়ই "সফল download" হয়ে marker বসত।
    // এখন: .part-এ প্রশ্ন cursor-এর হিসাবের চেয়ে এক page-এর
    // বেশি কম হলে শুরু থেকে (seen id dedupe-এ থাকে, শুধু
    // বাদ পড়া page আবার নামে — হয়ে যাওয়া অংশ আবার নয়)।
    final (String tmp, Set<String> seenIds) =
        await Store.instance.resumeChapterPackStream(classNo, subject, chapter);
    int startPage = int.tryParse(sink?.unit.cursor ?? '') ?? 1;
    if (startPage < 1) startPage = 1;
    final int expectedBefore = (startPage - 1) * kQuestionsPerPage;
    if (startPage > 1 && seenIds.length + kQuestionsPerPage < expectedBefore) {
      startPage = 1;
    }
    QuestionPageResult first = await page(startPage);
    if (first.total > 0 && startPage > questionPageCount(first.total)) {
      // Cursor মোট page-এর বাইরে (অধ্যায় ছোট হয়েছে/পুরনো
      // cursor): শুরু থেকে যাচাই, পুরনো .part দিয়ে সফল নয়।
      startPage = 1;
      first = await page(1);
    }
    if (first.total <= 0 || first.questions.isEmpty) {
      if (startPage <= 1) {
        throw const PackDownloadException('empty', 'D0');
      }
    }
    final int pages = questionPageCount(first.total);
    // Streaming (akter, ২০২৬-১২-২৫): page batch আসে,
    // CQ/Short উত্তর বসে, সঙ্গে সঙ্গে temp pack file-এ
    // append — ১৩৪৭ প্রশ্ন একসঙ্গে memory-তে জমে না,
    // শেষে এক বিশাল encode-ও নয়। শুধু id set থাকে
    // (dedupe/count), প্রশ্ন নয়। Percent batch ধরে
    // (প্রতি ১০০ প্রশ্নে একবার) — UI scroll আটকায় না।
    int lastPct = -1;
    void reportProgress({int nextPage = 0}) {
      final int pct =
          first.total == 0 ? 100 : (seenIds.length * 100) ~/ first.total;
      _reportPackProgress(
          '$classNo|$division|$subject|$chapter', seenIds.length, first.total);
      packDownloaded.value = seenIds.length;
      sink?.report(
        doneQuestions: seenIds.length,
        totalQuestions: first.total,
        cursor: nextPage > 0 ? '$nextPage' : sink.unit.cursor,
      );
      if (pct == lastPct) return;
      lastPct = pct;
    }

    try {
      Future<void> writeBatch(List<Question> qs) async {
        final List<Question> fresh = <Question>[
          for (final Question q in qs)
            if (seenIds.add(q.id)) q,
        ];
        if (fresh.isEmpty) return;
        // CQ/Short উত্তরও offline: batch ধরে বসে file-এ যায়।
        try {
          await fillCqAnswersFromPack(fresh);
        } catch (_) {}
        await Store.instance.appendChapterPackStream(tmp, fresh);
        reportProgress();
      }

      Future<void> fetchPages(int from, int to) async {
        for (int start = from; start <= to; start += 4) {
          sink?.throwIfStopped();
          final List<int> batch = <int>[
            for (int pg = start; pg < start + 4 && pg <= to; pg++) pg,
          ];
          final List<QuestionPageResult> results =
              await Future.wait<QuestionPageResult>(batch.map(page));
          for (final QuestionPageResult r in results) {
            await writeBatch(r.questions);
          }
          reportProgress(nextPage: start + batch.length);
        }
      }

      sink?.throwIfStopped();
      await writeBatch(first.questions);
      reportProgress(nextPage: startPage + 1);
      await fetchPages(startPage + 1, pages);
      // ed: resume-এ বাদ পড়া অংশের যাচাই — সব page শেষেও
      // মোটের কম থাকলে আর resume করে থাকলে, cursor-এর
      // আগের page-গুলো একবার আবার টেনে ফাঁক ভরো (dedupe-এ
      // থাকা প্রশ্ন আবার লেখা হয় না)। Fresh download-এ এই
      // repair নয়: server total-এ duplicate id থাকলে
      // unique কম হতেই পারে, প্রতি download দ্বিগুণ হবে না।
      if (startPage > 1 && seenIds.length < first.total) {
        await fetchPages(1, startPage - 1);
        reportProgress(nextPage: pages + 1);
      }
      // ef: fresh download-এও unique কম হলে একবার পুরো
      // sweep (dedupe-এ থাকা আবার লেখা হয় না) — আগে
      // expectedTotal ছিল seenIds নিজেই, কম প্রশ্নেই
      // success marker বসত। Sweep-এর পরেও কম থাকলে
      // নিচে partial failure, marker নয়। Server total-এ
      // duplicate id থাকলে sweep-এও unique কম থাকতে
      // পারে — তখন সৎ partial-ই ঠিক (ভুয়া complete নয়)।
      if (startPage <= 1 && seenIds.length < first.total) {
        await fetchPages(1, pages);
        reportProgress(nextPage: pages + 1);
      }
      if (first.total > 0 && seenIds.length < first.total) {
        throw PackDownloadException(
            'partial', '${seenIds.length}/${first.total}');
      }
    } catch (e) {
      // .part file মোছা হয় না: net/pause/kill-এ হয়ে যাওয়া
      // অংশ থাকে, resume ওখান থেকে (akter, ২০২৬-১২-২৫)।
      if (e is StateError) {
        return (seenIds.length, first.total, false, e.message);
      }
      rethrow;
    }
    final (bool persisted, String saveCode, int stored) =
        await Store.instance.finishChapterPackStream(
      tmp,
      classNo,
      subject,
      chapter,
      // সব page সফলভাবে এসেছে; server total-এ duplicate id
      // থাকলে unique সংখ্যাই আসল মাপ — stored তার সঙ্গে
      // মিললেই সফল (akter, 2026-12-25)।
      expectedTotal: seenIds.length,
    );
    if (persisted) {
      // File থেকে lazy load (isolate decode) — তালিকা সঙ্গে
      // সঙ্গে offline local-first চলবে, marker-এর আগেই
      // memory count যাচাই হবে।
      await Store.instance.ensureChapterPackLoaded(classNo, subject, chapter);
    }
    notifyListeners();
    _reportPackProgress('$classNo|$division|$subject|$chapter',
        stored > 0 ? stored : seenIds.length, first.total);
    packDownloaded.value = stored > 0 ? stored : seenIds.length;
    final int present = persisted
        ? Store.instance.chapterQuestionCount(classNo, subject, chapter)
        : seenIds.length;
    return (present, first.total, persisted, saveCode);
  }

  /// Engine ছাড়া সরাসরি chapter download (executor-এর ভেতরের
  /// কাজ)। বাইরের সবাই [downloadChapter] ডাকে — সেটা engine
  /// queue দিয়ে যায়, তাই screen ছাড়লেও চলতে থাকে।
  Future<int> _downloadChapterDirect(
    int classNo,
    String subject,
    String chapter, {
    String division = '',
    DownloadProgressSink? sink,
  }) async {
    int fetched;
    int serverTotal;
    bool persisted;
    String saveCode = '';
    bool fetchedIdsVerified = false;
    try {
      (fetched, serverTotal, persisted, saveCode) =
          await _downloadChapterViaPages(classNo, subject, chapter,
              division: division, sink: sink);
      fetchedIdsVerified = true;
    } catch (e) {
      if (e is DownloadPausedException) rethrow;
      if (e is PackDownloadException && e.kind == 'session') rethrow;
      if (_isNetworkError(e)) {
        throw const DownloadNetworkException('DL-NET');
      }
      try {
        fetched = await downloadPack(classNo, subject,
            division: division, chapter: chapter);
      } catch (e2) {
        throw PackDownloadException(
            e2 is PackDownloadException ? e2.kind : 'network',
            'D1:${e.runtimeType} D2:${e2.runtimeType}');
      }
      // Fallback pack-এ server মোট জানা নেই: পেজ query-র
      // total দিয়ে যাচাই; সেটাও fail হলে fetched-ই মাপ।
      serverTotal = fetched;
      try {
        final QuestionPageResult first = await fetchQuestionPage(
          classNo: classNo,
          division: division,
          subject: subject,
          chapter: chapter,
          sources: _defaultPageSources(classNo, subject),
          type: '',
          boards: const <String>{},
          year: '',
          search: '',
          page: 1,
        );
        if (first.total > 0) serverTotal = first.total;
      } catch (_) {}
      // Pack disk-এ লেখা সফল কিনা নিশ্চিত করে আবার লিখে
      // যাচাই (fallback পথে আগের লেখার ফল জানা ছিল না)।
      final List<Question> localChapter = Store.instance
          .questionsForSubject(classNo, subject)
          .where((Question q) =>
              questionMatchesSubject(q, classNo, subject) &&
              chapterMatches(q.chapter, chapter))
          .toList();
      if (localChapter.isEmpty) {
        persisted = false;
        saveCode = 'DL-SAVE-PARTIAL';
      } else {
        final (bool ok, String code, int _) =
            await Store.instance.persistChapterPack(
          classNo,
          subject,
          chapter,
          localChapter,
          expectedTotal: serverTotal,
        );
        persisted = ok;
        saveCode = code;
      }
    }
    // Marker-এর আগে যাচাই (akter, ২০২৬-১২-২৫): local recount
    // server মোটের কম হলে আংশিক — সফল marker নয়, x/y সহ
    // সৎ বার্তা। Disk-এ লেখা ব্যর্থ হলেও সফল নয়।
    final int localCount =
        Store.instance.chapterQuestionCount(classNo, subject, chapter);
    // Page পথে সব page এসেছে বলে unique fetched-ই মাপ;
    // server total duplicate-সহ হলে তার সঙ্গে মেলানো যাবে না।
    final int expected = fetchedIdsVerified
        ? fetched
        : (serverTotal > 0 ? serverTotal : fetched);
    // Page পথে fetched id-গুলোই যাচাই করা; fallback-এ local
    // recount-ই মাপ (আগের download-এর প্রশ্নও তাতে থাকে)।
    final int have = fetchedIdsVerified && persisted
        ? fetched
        : (fetchedIdsVerified && fetched < localCount ? fetched : localCount);
    if (expected <= 0 || have < expected) {
      throw PackDownloadException('partial', '$have/$expected');
    }
    if (!persisted) {
      throw PackDownloadException('save',
          '$have/$expected|${saveCode.isEmpty ? 'DL-SAVE-FileSystem' : saveCode}');
    }
    final (bool marked, String markerCode) =
        await Store.instance.markChapterDownloaded(classNo, subject, chapter);
    if (!marked) {
      throw PackDownloadException('save',
          '$have/$expected|${markerCode.isEmpty ? 'DL-SAVE-MARKER' : markerCode}');
    }
    return localCount;
  }

  // ---- DownloadEngine (akter, ২০২৬-১২-২৫) ----
  // সব download একই durable queue দিয়ে: author পুরো-class,
  // সাধারণ অধ্যায়, সূত্র/grammar/passage pack। Screen ছেড়ে
  // app-এর অন্য জায়গায় গেলেও চলতে থাকে; app বন্ধ হলে থামে,
  // খুললে queue file থেকে নিজে resume। Login/auth ছোঁয়া হয়নি।

  bool _isNetworkError(Object e) {
    final String t = '${e.runtimeType} $e'.toLowerCase();
    return e is TimeoutException ||
        t.contains('socket') ||
        t.contains('clientexception') ||
        t.contains('connection') ||
        t.contains('network') ||
        t.contains('failed host lookup');
  }

  /// Engine চালু করো (startup-এ একবার; বারবার ডাকলে একই)।
  Future<void> ensureDownloadEngine() async {
    final DownloadEngine engine = DownloadEngine.instance;
    engine.executor ??= _executeDownloadUnit;
    engine.probe ??= () async {
      try {
        final http.Response res = await http.get(
          Uri.parse(
              '$kSupabaseUrl/storage/v1/object/public/$formulasBucket/$questionPackManifestPath'),
          headers: <String, String>{'apikey': kSupabaseAnonKey},
        ).timeout(const Duration(seconds: 5));
        return res.statusCode == 200 || res.statusCode == 404;
      } catch (_) {
        return false;
      }
    };
    await engine.ensureLoaded();
  }

  static String chapterJobId(int classNo, String subject, String chapter) =>
      'chapter-${Store.chapterCacheKey(classNo, subject, chapter)}';
  static String classJobId(int classNo) => 'class-${normalizeClassNo(classNo)}';

  /// অধ্যায় download — engine queue দিয়ে (সাধারণ login-ও)।
  /// Net গেলে waitingNetwork-এ থাকে, net এলে নিজে resume;
  /// Future শেষ হয় download সত্যিই শেষ/ব্যর্থ হলে।
  Future<int> downloadChapter(
    int classNo,
    String subject,
    String chapter, {
    String division = '',
  }) async {
    await ensureDownloadEngine();
    final String key = Store.chapterCacheKey(classNo, subject, chapter);
    final DownloadJob job = await DownloadEngine.instance.enqueue(
      DownloadJob(
        id: chapterJobId(classNo, subject, chapter),
        kind: 'chapter',
        label: chapter,
        classNo: normalizeClassNo(classNo),
        units: <DownloadUnit>[
          DownloadUnit(
            id: key,
            kind: 'chapter',
            label: chapter,
            classNo: normalizeClassNo(classNo),
            subject: subject,
            chapter: chapter,
            division: division,
          ),
        ],
      ),
    );
    if (job.state == DownloadJobState.done) {
      return Store.instance.chapterQuestionCount(classNo, subject, chapter);
    }
    final String code = job.units.isEmpty ? '' : job.units.first.lastError;
    if (job.state == DownloadJobState.cancelled ||
        job.state == DownloadJobState.paused) {
      throw const PackDownloadException('partial', '0/0');
    }
    // eg: executor session/empty-কে DL-SESSION/DL-EMPTY
    // code-এ বদলে দেয় — caller-এ আসল kind ফেরত দাও,
    // নাহলে সবই 'network' হয়ে যেত।
    if (code == 'DL-SESSION') {
      throw PackDownloadException('session', code);
    }
    if (code == 'DL-EMPTY') {
      throw PackDownloadException('empty', code);
    }
    // Executor-এর আসল code (partial/save/session) ফেরত দাও।
    final List<String> parts = code.split(':');
    if (parts.length >= 2 &&
        <String>['partial', 'save', 'session', 'empty', 'network']
            .contains(parts.first)) {
      throw PackDownloadException(parts.first, parts.sublist(1).join(':'));
    }
    throw PackDownloadException('network', code);
  }

  Future<void> _executeDownloadUnit(
      DownloadJob job, DownloadUnit unit, DownloadProgressSink sink) async {
    try {
      switch (unit.kind) {
        case 'chapter':
          await _downloadChapterDirect(
            unit.classNo,
            unit.subject,
            unit.chapter,
            division: unit.division,
            sink: sink,
          );
          break;
        case 'subjectPack':
          await _downloadSubjectPackUnit(unit, sink);
          break;
        case 'subjectDb':
          await _downloadSubjectDbUnit(unit, sink);
          break;
        case 'packFile':
          await _downloadPackFileUnit(unit, sink);
          break;
        default:
          throw StateError('DL-UNKNOWN-${unit.kind}');
      }
    } on DownloadNetworkException {
      rethrow;
    } on DownloadPausedException {
      rethrow;
    } on PlatformException catch (e) {
      // শুধু 'PlatformException' নয় — code+messageসহ,
      // screenshot দেখেই কারণ বোঝা যাবে।
      final String msg = (e.message ?? '').trim();
      throw StateError('DL-PLATFORM-${e.code}${msg.isEmpty ? '' : ': $msg'}');
    } on PackDownloadException catch (e) {
      if (e.kind == 'network' || _isNetworkError(e)) {
        throw const DownloadNetworkException('DL-NET');
      }
      // Screenshot-এ পড়া যায় এমন স্পষ্ট code: session মানে
      // login session মেয়াদ শেষ (আবার login লাগতে পারে),
      // empty মানে server-এ ওই বিষয়ে প্রশ্ন মেলেনি।
      if (e.kind == 'session') throw StateError('DL-SESSION');
      if (e.kind == 'empty') throw StateError('DL-EMPTY');
      // Code সংরক্ষণ: caller/UI আসল কারণ দেখবে, raw error নয়।
      throw StateError('${e.kind}:${e.detail}');
    } catch (e) {
      if (_isNetworkError(e)) {
        throw const DownloadNetworkException('DL-NET');
      }
      rethrow;
    }
  }

  /// ed: .part file-এর নামে manifest version — নতুন version-এর
  /// download পুরনো version-এর .part-এ resume হবে না (আগে
  /// একই নাম ছিল: server file বদলালে পুরনো head + নতুন
  /// tail জোড়া লেগে ভাঙা/মিশ্র JSON হতো, retry-তেও একই
  /// .part থেকে আবার ভাঙত)। Version না থাকলে আগের নামই,
  /// তখন If-Range validator-ই ভরসা।
  String _versionedPartName(String base, String version) {
    if (version.trim().isEmpty) return base;
    int h = 5381;
    for (final int c in version.codeUnits) {
      h = ((h * 33) ^ c) & 0x7fffffff;
    }
    final String stem =
        base.endsWith('.part') ? base.substring(0, base.length - 5) : base;
    return '$stem.v${h.toRadixString(16)}.part';
  }

  /// Range request-এ If-Range validator বসাও (থাকলে)।
  /// Server file বদলে গেলে সে 200 পুরোটা পাঠাবে — caller
  /// তখন .part ফেলে শুরু থেকে নেয়, মিশ্র file হয় না।
  void _addRangeHeaders(
      http.Request request, DownloadUnit unit, int have) {
    if (have <= 0) return;
    request.headers['Range'] = 'bytes=$have-';
    if (unit.etag.isNotEmpty) request.headers['If-Range'] = unit.etag;
  }

  /// Response-এর validator unit-এ রাখো + queue-তে সেভ করো,
  /// যাতে kill-এর পরের resume-ও একই file যাচাই করতে পারে।
  Future<void> _captureValidator(
      http.StreamedResponse response, DownloadUnit unit,
      DownloadProgressSink sink) async {
    final String v = response.headers['etag'] ??
        response.headers['last-modified'] ??
        '';
    if (v.isNotEmpty && v != unit.etag) {
      unit.etag = v;
      await sink.persistNow();
    }
  }

  /// 206 উত্তরের Content-Range যাচাই: শুরু ঠিক have থেকে
  /// কিনা, আর মোট আকার জানা থাকলে manifest-এর সঙ্গে মেলে
  /// কিনা। না মিললে false — caller .part ফেলে আবার চেষ্টা
  /// করবে (ভুল জায়গা থেকে append হলে file নষ্ট হতো)।
  bool _rangeMatches(http.StreamedResponse response, int have,
      int expectedTotal) {
    final String cr = response.headers['content-range'] ?? '';
    final RegExpMatch? m =
        RegExp(r'bytes\s+(\d+)-(\d+)/(\d+|\*)').firstMatch(cr);
    if (m == null) return false;
    if (int.tryParse(m.group(1) ?? '') != have) return false;
    final int? total = int.tryParse(m.group(3) ?? '');
    if (expectedTotal > 0 && total != null && total != expectedTotal) {
      return false;
    }
    return true;
  }

  /// 416 (Range Not Satisfiable) মানেই .part পুরোটা — শুধু
  /// তখনই, যখন আকার জানা মোটের সঙ্গে মেলে। File ছোট হয়ে
  /// গেলে have মোটের বেশি হয়; আগে তবু verify-তে গিয়ে
  /// পুরনো/বড় .part-ই সফল ধরা হতো।
  bool _partIsComplete(
      http.StreamedResponse response, int have, int expectedTotal) {
    if (have <= 0) return false;
    if (expectedTotal > 0 && have != expectedTotal) return false;
    final String cr = response.headers['content-range'] ?? '';
    final RegExpMatch? m = RegExp(r'bytes\s+\*/(\d+)').firstMatch(cr);
    final int? total = m == null ? null : int.tryParse(m.group(1) ?? '');
    if (total != null && total != have) return false;
    return true;
  }

  /// Subject pack file Range-resume করে .part-এ নামিয়ে,
  /// অধ্যায় ধরে ভাগ করে chapter file + marker বসায়।
  /// Pack file না থাকলে (404) database পথে যায়।
  Future<void> _downloadSubjectPackUnit(
      DownloadUnit unit, DownloadProgressSink sink) async {
    if (!packFilesSupported) {
      await _downloadSubjectDbUnit(unit, sink);
      return;
    }
    final String legacyPart =
        '${unit.path.replaceAll('/', '_').replaceAll('.json', '')}.part';
    final String partName = _versionedPartName(legacyPart, unit.version);
    if (partName != legacyPart) {
      // পুরনো নামের .part অন্য version-এর হতে পারে — resume
      // নয়, জায়গা ছাড়তে মুছে ফেলো।
      await deletePackFile(legacyPart);
    }
    int have = await packFileLength(partName);
    if (unit.bytes > 0 && have > unit.bytes) {
      await deletePackFile(partName);
      have = 0;
    }
    sink.report(partBytes: have);
    final http.Client client = http.Client();
    try {
      final http.Request request = http.Request(
        'GET',
        Uri.parse(
            '$kSupabaseUrl/storage/v1/object/public/$formulasBucket/${unit.path}'),
      )..headers['apikey'] = kSupabaseAnonKey;
      _addRangeHeaders(request, unit, have);
      final http.StreamedResponse response =
          await client.send(request).timeout(const Duration(seconds: 30));
      if (response.statusCode == 404) {
        await _downloadSubjectDbUnit(unit, sink);
        return;
      }
      await _captureValidator(response, unit, sink);
      if (response.statusCode == 416) {
        if (!_partIsComplete(response, have, unit.bytes)) {
          // .part পুরোটা নয়/আকার মেলে না: ফেলে পরের চেষ্টায়
          // শুরু থেকে (waitingNetwork পথে নিজে resume হবে)।
          await deletePackFile(partName);
          throw const DownloadNetworkException('DL-NET');
        }
        // .part ইতিমধ্যে পুরোটা — verify-তে যাও।
      } else if (response.statusCode == 200) {
        // Server Range মানেনি / file বদলেছে (If-Range মেলেনি):
        // শুধু এই subject আবার শুরু, বাকি class-এর progress থাকে।
        if (have > 0) {
          await deletePackFile(partName);
          have = 0;
        }
        await _streamToPart(response, partName, unit, sink, have);
      } else if (response.statusCode == 206) {
        if (!_rangeMatches(response, have, unit.bytes)) {
          await deletePackFile(partName);
          throw const DownloadNetworkException('DL-NET');
        }
        await _streamToPart(response, partName, unit, sink, have);
      } else if (response.statusCode >= 500 ||
          response.statusCode == 408 ||
          response.statusCode == 429) {
        throw const DownloadNetworkException('DL-NET');
      } else {
        throw StateError('DL-HTTP-${response.statusCode}');
      }
    } on DownloadNetworkException {
      rethrow;
    } on DownloadPausedException {
      rethrow;
    } catch (e) {
      if (_isNetworkError(e)) {
        throw const DownloadNetworkException('DL-NET');
      }
      rethrow;
    } finally {
      client.close();
    }
    // Verify + split: count মিললেই unit সফল।
    final List<int>? bytes = await readPackBytes(partName);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('DL-VERIFY-EMPTY');
    }
    final List<Map<String, dynamic>> rows;
    try {
      rows = await compute(decodeQuestionPackRows, utf8.decode(bytes));
    } catch (_) {
      // ed: ভাঙা/মিশ্র .part রেখে দিলে প্রতি retry একই
      // জায়গায় ভাঙত — ফেলে দাও, পরের চেষ্টা শুরু থেকে।
      await deletePackFile(partName);
      throw StateError('DL-VERIFY-JSON');
    }
    if (rows.isEmpty) {
      await deletePackFile(partName);
      throw StateError('DL-VERIFY-EMPTY');
    }
    if (unit.count > 0) {
      final int unique =
          rows.map((Map<String, dynamic> r) => '${r['id'] ?? ''}').toSet().length;
      if (unique < unit.count) {
        // Manifest-এর চেয়ে কম প্রশ্ন: আংশিক/পুরনো file —
        // .part রেখে 416-verify loop নয়, শুরু থেকে আবার।
        await deletePackFile(partName);
        throw StateError('partial:$unique/${unit.count}');
      }
    }
    await _splitSubjectQuestions(
      unit,
      rows.map(_questionFromRow).toList(),
      sink,
    );
    await deletePackFile(partName);
    sink.report(doneQuestions: unit.count, partBytes: unit.bytes);
  }

  Future<void> _streamToPart(
    http.StreamedResponse response,
    String partName,
    DownloadUnit unit,
    DownloadProgressSink sink,
    int startBytes,
  ) async {
    int have = startBytes;
    await for (final List<int> chunk
        in response.stream.timeout(const Duration(seconds: 45))) {
      sink.throwIfStopped();
      final (bool ok, String code) = await appendPackBytes(partName, chunk);
      if (!ok) throw StateError(code);
      have += chunk.length;
      final int estQ = unit.bytes > 0 && unit.count > 0
          ? (have * unit.count ~/ unit.bytes).clamp(0, unit.count)
          : unit.doneQuestions;
      sink.report(partBytes: have, doneQuestions: estQ);
    }
  }

  /// Database পথে পুরো বিষয় (pack file না থাকলে): আগের
  /// keyset-cursor subject download, তারপর অধ্যায় ধরে ভাগ।
  Future<void> _downloadSubjectDbUnit(
      DownloadUnit unit, DownloadProgressSink sink) async {
    sink.throwIfStopped();
    // Database পথের আসল progress engine-এ: percent 0%-এ
    // আটকে থেকে হঠাৎ শেষ নয়, প্রশ্ন আসার সঙ্গে সঙ্গে বাড়বে।
    final String ownKey =
        '${unit.classNo}|${unit.division}|${unit.subject}|';
    void forward() {
      // শুধু নিজের unit-এর progress forward — অন্য subject/
      // chapter download-এর সংখ্যা এই unit-এর বলে যাবে না।
      // Pack-file পথে owner-এ division থাকে না
      // (class||subject|), সেটাও নিজেরই।
      final String owner = _packProgressOwner;
      if (owner != ownKey &&
          owner != '${unit.classNo}||${unit.subject}|') {
        return;
      }
      final (int done, int total) = packProgress.value;
      if (total > 0) {
        sink.report(doneQuestions: done, totalQuestions: total);
      } else if (done > 0) {
        sink.report(doneQuestions: done);
      }
    }

    packProgress.addListener(forward);
    final int n;
    try {
      n = await downloadPack(unit.classNo, unit.subject,
          division: unit.division);
    } finally {
      packProgress.removeListener(forward);
    }
    sink.throwIfStopped();
    if (n <= 0) throw StateError('DL-EMPTY');
    final List<Question> questions =
        Store.instance.questionsForSubject(unit.classNo, unit.subject);
    if (unit.count <= 0) unit.count = questions.length;
    await _splitSubjectQuestions(unit, questions, sink);
    sink.report(doneQuestions: unit.count);
  }

  /// বিষয়ের প্রশ্ন অধ্যায় ধরে chapter file-এ ভাগ + marker
  /// + version। CQ/Short উত্তরও সঙ্গে (offline উত্তরসহ)।
  Future<void> _splitSubjectQuestions(
    DownloadUnit unit,
    List<Question> questions,
    DownloadProgressSink sink,
  ) async {
    final Map<String, List<Question>> byChapter = <String, List<Question>>{};
    final Set<String> seen = <String>{};
    for (final Question q in questions) {
      if (!seen.add(q.id)) continue;
      final String chapter = q.chapter.trim().isEmpty ? 'সাধারণ' : q.chapter;
      byChapter.putIfAbsent(chapter, () => <Question>[]).add(q);
    }
    int done = 0;
    for (final MapEntry<String, List<Question>> e in byChapter.entries) {
      sink.throwIfStopped();
      final List<Question> chapterQuestions = e.value;
      try {
        await fillCqAnswersFromPack(chapterQuestions);
      } catch (_) {
        unit.warning = 'উত্তর pack নেই';
      }
      final (bool ok, String code, int stored) =
          await Store.instance.persistChapterPack(
        unit.classNo,
        unit.subject,
        e.key,
        chapterQuestions,
        expectedTotal: chapterQuestions.length,
      );
      if (!ok) throw StateError(code.isEmpty ? 'DL-SAVE' : code);
      final (bool marked, String markerCode) = await Store.instance
          .markChapterDownloaded(unit.classNo, unit.subject, e.key,
              version: unit.version);
      if (!marked) throw StateError(markerCode);
      done += stored;
      sink.report(
          doneQuestions: unit.count > 0 ? done.clamp(0, unit.count) : done);
    }
    if (unit.count > 0 && done < unit.count) {
      // Manifest count-এর কম হলে সফল নয় — সৎ partial।
      throw StateError('partial:$done/${unit.count}');
    }
    if (unit.count <= 0) unit.count = done;
    await Store.instance.recordPackVersion(unit.id, unit.version);
    notifyListeners();
  }

  /// ছোট pack file (সূত্র/grammar/passage): Range-resume
  /// .part -> dest file atomic rename। Reader dest file পড়ে।
  Future<void> _downloadPackFileUnit(
      DownloadUnit unit, DownloadProgressSink sink) async {
    if (!packFilesSupported) {
      // Web: আগের streaming পথই (online-only)। Byte progress
      // sink-এও যাবে — আগে onProgress না দেওয়ায় web-এ
      // percent 0%-এ আটকে থেকে হঠাৎ শেষ হতো।
      final String? json = await _downloadPackStreaming(unit.path,
          onProgress: (int received, int? total) {
        if (total != null && total > 0) unit.bytes = total;
        sink.report(partBytes: received);
      });
      if (json == null || json.isEmpty) throw StateError('DL-EMPTY');
      _packFileMemoryCache[unit.destName] = json;
      return;
    }
    // fc: Firestore-এ থাকলে সেখান থেকে সরাসরি dest file-এ,
    // file storage download লাগে না। না থাকলে আগের পথই।
    final String? fsJson = await fetchPackFirestoreFirst(unit.path);
    if (fsJson != null && fsJson.isNotEmpty) {
      final (bool ok, String _) =
          await writePackFileAtomic(unit.destName, fsJson);
      if (ok) {
        sink.report(
            partBytes: fsJson.length, doneQuestions: 1, totalQuestions: 1);
        return;
      }
    }
    final String partName =
        _versionedPartName('${unit.destName}.part', unit.version);
    int have = await packFileLength(partName);
    if (unit.bytes > 0 && have > unit.bytes) {
      await deletePackFile(partName);
      have = 0;
    }
    sink.report(partBytes: have);
    final http.Client client = http.Client();
    try {
      final http.Request request = http.Request(
        'GET',
        Uri.parse(
            '$kSupabaseUrl/storage/v1/object/public/examelia-formulas/${unit.path}'),
      )..headers['apikey'] = kSupabaseAnonKey;
      _addRangeHeaders(request, unit, have);
      final http.StreamedResponse response =
          await client.send(request).timeout(const Duration(seconds: 30));
      await _captureValidator(response, unit, sink);
      if (response.statusCode == 200 && have > 0) {
        // Range মানেনি/file বদলেছে: পুরনো অংশ ফেলে শুরু থেকে।
        await deletePackFile(partName);
        have = 0;
      }
      if (response.statusCode == 206 &&
          !_rangeMatches(response, have, unit.bytes)) {
        await deletePackFile(partName);
        throw const DownloadNetworkException('DL-NET');
      }
      if (response.statusCode == 200 || response.statusCode == 206) {
        if (response.contentLength != null) {
          unit.bytes = have + response.contentLength!;
        }
        await _streamToPart(response, partName, unit, sink, have);
      } else if (response.statusCode == 416) {
        if (!_partIsComplete(response, have, unit.bytes)) {
          await deletePackFile(partName);
          throw const DownloadNetworkException('DL-NET');
        }
        // পুরোটা আগেই আছে।
      } else if (response.statusCode >= 500 ||
          response.statusCode == 408 ||
          response.statusCode == 429) {
        throw const DownloadNetworkException('DL-NET');
      } else {
        throw StateError('DL-HTTP-${response.statusCode}');
      }
    } on DownloadNetworkException {
      rethrow;
    } on DownloadPausedException {
      rethrow;
    } catch (e) {
      if (_isNetworkError(e)) {
        throw const DownloadNetworkException('DL-NET');
      }
      rethrow;
    } finally {
      client.close();
    }
    final int len = await packFileLength(partName);
    if (len <= 0) throw StateError('DL-VERIFY-EMPTY');
    if (unit.bytes > 0 && len != unit.bytes) {
      // আকার মেলে না মানেই আংশিক/মিশ্র file — dest-এ rename
      // করে ভালো pack নষ্ট করা নয়; .part ফেলে আবার চেষ্টা।
      await deletePackFile(partName);
      throw const DownloadNetworkException('DL-NET');
    }
    // ed: rename-এর আগে JSON যাচাই (সূত্র/grammar/passage
    // সবই JSON pack)। আগে যাচাই ছাড়াই rename হতো — মিশ্র/
    // অর্ধেক file ভালো pack-এর জায়গা নিত, reader চুপচাপ
    // ফাঁকা দেখাত। ভাঙা হলে .part ফেলে error, পুরনো dest
    // অক্ষত থাকে।
    final String? raw = await readPackFile(partName);
    bool jsonOk = false;
    if (raw != null && raw.isNotEmpty) {
      try {
        jsonOk = await compute(_isValidJson, raw);
      } catch (_) {
        jsonOk = false;
      }
    }
    if (!jsonOk) {
      await deletePackFile(partName);
      throw StateError('DL-VERIFY-JSON');
    }
    final (bool ok, String code) =
        await renamePackFile(partName, unit.destName);
    if (!ok) throw StateError(code);
    sink.report(partBytes: len, doneQuestions: 1, totalQuestions: 1);
  }

  final Map<String, String> _packFileMemoryCache = <String, String>{};

  /// Engine দিয়ে নামানো ছোট pack-এর content (offline)।
  Future<String?> readDownloadedPackFile(String destName) async {
    final String? mem = _packFileMemoryCache[destName];
    if (mem != null && mem.isNotEmpty) return mem;
    if (!packFilesSupported) return null;
    return readPackFile(destName);
  }

  /// সূত্র/grammar/passage pack engine queue দিয়ে নামাও।
  Future<String?> downloadPackFileViaEngine({
    required String kind,
    required String path,
    required String destName,
    required String label,
    PackDownloadProgress? onProgress,
  }) async {
    await ensureDownloadEngine();
    final DownloadEngine engine = DownloadEngine.instance;
    void listener() {
      final DownloadJob? j = engine.jobById('pack-$destName');
      if (j != null && onProgress != null) {
        onProgress(j.doneBytes, j.totalBytes > 0 ? j.totalBytes : null);
      }
    }

    engine.addListener(listener);
    try {
      final DownloadJob job = await engine.enqueue(
        DownloadJob(
          id: 'pack-$destName',
          kind: kind,
          label: label,
          units: <DownloadUnit>[
            DownloadUnit(
              id: 'pack-$destName',
              kind: 'packFile',
              label: label,
              path: path,
              destName: destName,
              count: 1,
            ),
          ],
        ),
      );
      if (job.state != DownloadJobState.done) {
        throw StateError(
            job.units.isEmpty ? 'DL-FAILED' : job.units.first.lastError);
      }
      return readDownloadedPackFile(destName);
    } finally {
      engine.removeListener(listener);
    }
  }

  /// Manifest থেকে class-এর subject unit তালিকা।
  Future<List<DownloadUnit>> _classUnitsFromManifest(int classNo) async {
    final Map<String, dynamic>? manifest = await _questionPackManifest();
    if (manifest == null || manifest['packs'] is! List) {
      return <DownloadUnit>[];
    }
    final int want = normalizeClassNo(classNo);
    final List<DownloadUnit> units = <DownloadUnit>[];
    // ef: একই unit id/path দুইবার (Bangla/English একই pack
    // path) থাকলে parallel দুটো worker একই .part-এ append
    // করে file নষ্ট করত — প্রথমটাই থাকে।
    final Set<String> seenUnitIds = <String>{};
    final Set<String> seenUnitPaths = <String>{};
    for (final Object? e in manifest['packs'] as List) {
      if (e is! Map) continue;
      final Map<String, dynamic> entry = Map<String, dynamic>.from(e);
      if (normalizeClassNo((entry['classNo'] as num?)?.toInt() ?? 0) != want) {
        continue;
      }
      final String subject = '${entry['subject'] ?? ''}';
      if (subject.isEmpty) continue;
      final String unitId = '$want|$subject';
      final String unitPath =
          '${entry['path'] ?? questionPackPath(want, subject)}';
      if (!seenUnitIds.add(unitId)) continue;
      if (unitPath.isNotEmpty && !seenUnitPaths.add(unitPath)) continue;
      units.add(DownloadUnit(
        id: unitId,
        kind: 'subjectPack',
        label: subject,
        classNo: want,
        subject: subject,
        path: unitPath,
        count: (entry['count'] as num?)?.toInt() ?? 0,
        bytes: (entry['bytes'] as num?)?.toInt() ?? 0,
        version: '${entry['version'] ?? ''}',
      ));
    }
    return units;
  }

  List<DownloadUnit> _classUnitsFromSubjects(int classNo) {
    final int want = normalizeClassNo(classNo);
    final Set<String> seen = <String>{};
    final List<DownloadUnit> units = <DownloadUnit>[];
    // ee: download centre-এ কারিগরিসহ সব বিভাগের বই।
    for (final String division in divisionsFor(want)) {
      for (final String subject in subjectsFor(want, division)) {
        final String canonical = questionPackSubject(want, subject);
        if (!seen.add(canonical)) continue;
        units.add(DownloadUnit(
          id: '$want|$canonical',
          kind: 'subjectDb',
          label: canonical,
          classNo: want,
          subject: subject,
          division: division,
        ));
      }
    }
    return units;
  }

  /// Download centre-এর জন্য class-এর হিসাব: মোট প্রশ্ন/MB
  /// (manifest), ফোনে নামানো কত, update আছে কিনা।
  Future<
      ({
        int totalQuestions,
        int totalBytes,
        int downloadedQuestions,
        int storageBytes,
        DownloadUpdatePlan plan,
        bool hasManifest,
      })> classDownloadInfo(int classNo) async {
    await Store.instance.load();
    final List<DownloadUnit> units = await _classUnitsFromManifest(classNo);
    final Map<String, int> counts = <String, int>{
      for (final DownloadUnit u in units)
        u.id: Store.instance.downloadedCountForSubject(classNo, u.subject),
    };
    final DownloadUpdatePlan plan = planDownloadUpdate(
      manifestUnits: units,
      downloadedVersions: Store.instance.packVersions,
      downloadedCounts: counts,
    );
    return (
      totalQuestions:
          units.fold<int>(0, (int a, DownloadUnit u) => a + u.count),
      totalBytes: units.fold<int>(0, (int a, DownloadUnit u) => a + u.bytes),
      downloadedQuestions:
          Store.instance.downloadedQuestionCountForClass(classNo),
      storageBytes: await Store.instance.packStorageBytesForClass(classNo),
      plan: plan,
      hasManifest: units.isNotEmpty,
    );
  }

  /// পুরো class download (author Download centre)।
  /// Update হলে: অল্প বদল = শুধু বদলানো subject (delta),
  /// বেশি বদল = পুরো re-download (full) — app নিজে ঠিক করে।
  Future<DownloadJob> enqueueClassDownload(int classNo) async {
    await ensureDownloadEngine();
    await Store.instance.load();
    List<DownloadUnit> units = await _classUnitsFromManifest(classNo);
    String mode = '';
    int newQuestions = 0;
    if (units.isNotEmpty) {
      final Map<String, int> counts = <String, int>{
        for (final DownloadUnit u in units)
          u.id: Store.instance.downloadedCountForSubject(classNo, u.subject),
      };
      final DownloadUpdatePlan plan = planDownloadUpdate(
        manifestUnits: units,
        downloadedVersions: Store.instance.packVersions,
        downloadedCounts: counts,
      );
      mode = plan.mode;
      newQuestions = plan.newQuestions;
      if (mode.isEmpty) {
        // ef: mode '' মানে সব up-to-date — কোনো unit
        // enqueue নয়, সঙ্গে সঙ্গে done। আগে সব unit
        // enqueue হয়ে পুরো class আবার নামত।
        units = <DownloadUnit>[];
      } else if (mode == 'delta') {
        units = units
            .where((DownloadUnit u) => plan.changedUnitIds.contains(u.id))
            .toList();
      }
    } else {
      units = _classUnitsFromSubjects(classNo);
    }
    final DownloadJob job = DownloadJob(
      id: classJobId(classNo),
      kind: 'class',
      label: className(classNo),
      classNo: normalizeClassNo(classNo),
      units: units,
      updateMode: mode,
      newQuestions: newQuestions,
    );
    if (units.isEmpty) {
      job.state = DownloadJobState.done;
      job.highWaterPercent = 100;
      return job;
    }
    return DownloadEngine.instance.enqueue(job);
  }

  /// Auto pool-এর জন্য কোন কোন পেজ আনা হবে: প্রথম পেজ + এলোমেলো
  /// আলাদা পেজ, মোট পেজের বেশি নয়, সর্বোচ্চ ৬ পেজ (১৫০ প্রশ্ন)।
  /// want বড় হলেও pool সীমিত থাকে — পুরো বিষয় কখনোই নয়।
  static int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

  static List<int> autoPoolPages(int total, int want, int seed) {
    final int pages = questionPageCount(total);
    if (pages <= 1 || want <= 0) return const <int>[1];
    int take = (want * 3 + kQuestionsPerPage - 1) ~/ kQuestionsPerPage;
    if (take < 2) take = 2;
    if (take > 4) take = 4;
    if (take > pages) take = pages;
    final List<int> out = <int>[1];
    // ef: step pages-এর সঙ্গে coprime না হলে (pages=2/7-তে
    // +7) একই page-এ ঘুরে চাওয়া সংখ্যা পাওয়া যেত না।
    // Coprime step-এ সব page-ই একবার করে আসে।
    int step = 7 % pages;
    if (step == 0) step = 1;
    while (_gcd(step, pages) != 1) {
      step++;
      if (step >= pages) step = 1;
    }
    int cursor = seed.abs() % pages;
    int guard = 0;
    while (out.length < take && guard++ < pages * 2) {
      cursor = (cursor + step) % pages;
      final int pg = cursor + 1;
      if (!out.contains(pg)) out.add(pg);
    }
    return out;
  }

  /// Auto প্রশ্নের pool: পুরো বিষয় download না করে database
  /// থেকে type ধরে কয়েক পেজ এনে সরাসরি ফেরত দেওয়া হয়।
  ///
  /// আগে pool cache-এ merge হতো: প্রতিবার Auto চাপলেই পুরো
  /// in-memory তালিকা rebuild + পুরো বিষয় SharedPreferences-এ
  /// encode হয়ে লেখা হতো — বড় বিষয়ে (HM2 ~৯ হাজার) সেটাই
  /// hang/OOM crash-এর কারণ ছিল (akter, ২০২৬-১২-২২)। এখন
  /// merge/persist নেই, type আর পেজ parallel আসে, আর পুরো
  /// কাজটার একটা timeout আছে — server ধীর হলেও spinner
  /// অনন্তকাল ঘুরবে না, cache-এর প্রশ্ন দিয়ে Auto চলবে।
  Future<List<Question>> fetchAutoPool({
    required int classNo,
    required String division,
    required String subject,
    required String chapter,
    required Set<String> sources,
    required Map<String, int> counts,
    String subChapter = '',
    bool Function()? cancelled,
  }) async {
    final Set<String> pageSources =
        sources.contains('') ? _defaultPageSources(classNo, subject) : sources;
    try {
      if (!await _ensurePackSession()) return const <Question>[];
    } catch (_) {
      return const <Question>[];
    }

    bool usable(Question q) {
      // Screens-এর accept-এর server-side প্রতিরূপ: pool যথেষ্ট
      // কিনা এই হিসাবেই ঠিক হবে, শুধু raw row গুনে নয়।
      // gb: চিত্র-ত্রুটিপূর্ণ প্রশ্ন Auto/Self Test pool-এ নয়
      // (SQL চালানোর আগেও, cache/pack copy থাকলেও নয়)।
      if (questionHasDefectiveFigure(q)) return false;
      if (!questionMatchesSubject(q, classNo, subject)) return false;
      if (!chapterMatches(q.chapter, chapter)) return false;
      if (!subChapterMatches(q.subChapter, subChapter)) return false;
      if (classNo > 8 &&
          !subjectVisibleInDivision(classNo, q.subject, q.division, division)) {
        return false;
      }
      return true;
    }

    Future<List<Question>> forType(String type, int want) async {
      final DateTime deadline =
          DateTime.now().add(const Duration(seconds: 50));
      final List<Question> out = <Question>[];
      final Set<String> seenIds = <String>{};
      final Set<String> seenStems = <String>{};
      void addAll(Iterable<Question> qs) {
        for (final Question q in qs) {
          if (!seenIds.add(q.id)) continue;
          out.add(q);
          if (usable(q)) {
            seenStems.add(q.stem.trim().toLowerCase());
          }
        }
      }

      Future<QuestionPageResult?> page(int pg) async {
        try {
          return await fetchQuestionPage(
            classNo: classNo,
            division: division,
            subject: subject,
            chapter: chapter,
            sources: pageSources,
            type: type,
            boards: const <String>{},
            year: '',
            search: '',
            page: pg,
            subChapter: subChapter,
            // en: page 2+ থেকে total লাগে না — exact-count
            // query বাদ, pool দ্রুত।
            needTotal: pg == 1,
          ).timeout(const Duration(seconds: 25));
        } catch (_) {
          return null;
        }
      }

      final QuestionPageResult? first = await page(1);
      if (first == null) return out;
      addAll(first.questions);
      final int totalPages = questionPageCount(first.total);
      if (totalPages <= 1) return out;

      // যথেষ্ট usable unique প্রশ্নের লক্ষ্য: চাওয়ার দ্বিগুণ
      // (duplicate/reject বাদ গেলেও পূর্ণ হবে), কমপক্ষে want+10।
      final int target = want * 2 > want + 10 ? want * 2 : want + 10;
      final Set<int> fetchedPages = <int>{1};

      Future<void> fetchBatch(List<int> pages) async {
        final List<int> todo =
            pages.where((int pg) => fetchedPages.add(pg)).toList();
        if (todo.isEmpty) return;
        if (cancelled?.call() ?? false) return;
        try {
          final Duration left = deadline.difference(DateTime.now());
          final List<QuestionPageResult?> results =
              await Future.wait<QuestionPageResult?>(
            todo.map(page),
          ).timeout(left < const Duration(seconds: 25)
              ? (left.isNegative ? const Duration(seconds: 1) : left)
              : const Duration(seconds: 25));
          for (final QuestionPageResult? r in results) {
            if (r != null) addAll(r.questions);
          }
        } catch (_) {
          // এক batch ধীর হলেও আগে আসা প্রশ্ন ফেলে দেওয়া নয়।
        }
      }

      // প্রথমে এলোমেলো কয়েক page (বৈচিত্র্য), তারপর ঘাটতি
      // থাকলে বাকি page ধরে ধরে — fixed 4-page cap-এ
      // 'চেয়েছিলে 40, পাওয়া 26' আর নয়। সব page শেষ বা
      // target পূর্ণ হলেই থামবে; পুরো বিষয় আগেভাগে নয়।
      final List<int> initial = autoPoolPages(
          first.total, want, DateTime.now().microsecondsSinceEpoch);
      await fetchBatch(initial);
      if (seenStems.length >= target) return out;

      // বাকি page এলোমেলো-ছড়ানো ক্রমে (coprime step), batch-এ।
      int step = 7 % totalPages;
      if (step == 0) step = 1;
      while (_gcd(step, totalPages) != 1) {
        step++;
        if (step >= totalPages) step = 1;
      }
      final List<int> remaining = <int>[];
      int cursor = DateTime.now().microsecondsSinceEpoch.abs() % totalPages;
      for (int i = 0; i < totalPages; i++) {
        cursor = (cursor + step) % totalPages;
        final int pg = cursor + 1;
        if (!fetchedPages.contains(pg)) remaining.add(pg);
      }
      // নিরাপত্তা cap: এক type-এ সর্বোচ্চ 80 page (2000 row) —
      // এর বেশি লাগলে data-তেই duplicate/reject অস্বাভাবিক।
      int batches = 0;
      for (int i = 0;
          i < remaining.length &&
              seenStems.length < target &&
              batches < 10 &&
              DateTime.now().isBefore(deadline);
          i += 8, batches++) {
        // en: batch 8 — sequential round অর্ধেক, cap একই 80 page।
        await fetchBatch(remaining.sublist(
            i, i + 8 > remaining.length ? remaining.length : i + 8));
      }
      return out;
    }

    // Typeগুলো parallel; এক type ধীর/fail হলেও অন্য type-এর
    // আসা প্রশ্ন timeout-এ ফেলে দেওয়া নয় (আগের root bug)।
    final List<List<Question>> parts = await Future.wait<List<Question>>(
      <Future<List<Question>>>[
        for (final MapEntry<String, int> e in counts.entries)
          if (e.value > 0)
            forType(e.key, e.value)
                .catchError((Object _) => const <Question>[]),
      ],
    );
    final Set<String> seenIds = <String>{};
    return <Question>[
      for (final List<Question> part in parts)
        for (final Question q in part)
          // gb: pool ফেরতের আগেই চিত্র-ত্রুটিপূর্ণ বাদ — Auto
          // আর Self Test দুটোই এই pool ব্যবহার করে।
          if (!questionHasDefectiveFigure(q) && seenIds.add(q.id)) q,
    ];
  }

  Set<String> _defaultPageSources(int classNo, String subject) {
    final Set<String> out = Set<String>.of(sourcesForSubject(classNo, subject));
    if (normalizeClassNo(classNo) == 11) out.add('admission');
    if (isEnglishVersionSubject(subject)) out.add('english_version');
    return out;
  }

  Future<int> downloadPack(int classNo, String subject,
      {String division = '', String chapter = ''}) {
    classNo = normalizeClassNo(classNo);
    final String key = '$classNo|$division|$subject|$chapter';
    final Future<int>? running = _packJobs[key];
    if (running != null) return running;
    packDownloaded.value = 0;
    _reportPackProgress(key, 0, 0);
    final Future<int> job =
        _downloadPack(classNo, subject, division: division, chapter: chapter);
    _packJobs[key] = job;
    notifyListeners();
    return job.whenComplete(() {
      _packJobs.remove(key);
      notifyListeners();
    });
  }

  /// আংশিক download-এর resume cursor (বিষয়প্রতি শেষ id + কত এসেছে)।
  /// Server timeout-এ download ভাঙলে পরেরবার শুরু থেকে নয়,
  /// যেখানে থেমেছিল সেখান থেকে বাকিটা আসে।
  static const String _packCursorKey = 'examelia_pack_cursor_v1';
  final Map<String, int> _packFailAt = <String, int>{};

  /// এই বিষয়ের download একটু আগেই fail করেছে কিনা — তাহলে
  /// অধ্যায়ে tap করলেই আবার blocking popup নয়, cache-এর প্রশ্ন
  /// খুলবে আর বাকিটা background-এ আসবে।
  bool packRecentlyFailed(int classNo, String subject) {
    final int at = _packFailAt['${normalizeClassNo(classNo)}|$subject'] ?? 0;
    return DateTime.now().millisecondsSinceEpoch - at <
        const Duration(minutes: 2).inMilliseconds;
  }

  Future<Map<String, dynamic>> _packCursors(SharedPreferences prefs) async {
    try {
      final String? raw = prefs.getString(_packCursorKey);
      if (raw != null && raw.isNotEmpty) {
        return jsonDecode(raw) as Map<String, dynamic>;
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> _savePackCursor(SharedPreferences prefs, String key,
      String lastId, int fetchedTotal) async {
    try {
      final Map<String, dynamic> cursors = await _packCursors(prefs);
      if (lastId.isEmpty) {
        cursors.remove(key);
      } else {
        cursors[key] = <String, dynamic>{'id': lastId, 'n': fetchedTotal};
      }
      await prefs.setString(_packCursorKey, jsonEncode(cursors));
    } catch (_) {}
  }

  /// Download-এর আগে আসল Supabase session আছে কিনা নিশ্চিত
  /// করা। Cached Home session ছাড়াও খোলে (login flash fix),
  /// কিন্তু questions table-এর RLS শুধু authenticated-কে row
  /// দেয় — session না থাকলে query error নয়, চুপচাপ 0 row
  /// ফেরত আসে, আর সেটাই 'download হলো কিন্তু ভেতরে ফাঁকা'
  /// loop বানাত। তাই আগে recover/refresh, না হলে failure।
  Future<bool>? _packSessionInFlight;

  /// Single-flight (akter, build 173 Matching total 0):
  /// shelf taxonomy আর list একসঙ্গে refresh চাইলে একই
  /// refresh token নিয়ে দুটো refresh চলত, token rotation-এ
  /// session বাতিল হয়ে 'login session problem' আসত।
  /// এখন একটাই in-flight Future সবাই share করে।
  Future<bool> _ensurePackSession({bool forceRefresh = false}) async {
    final Future<bool>? running = _packSessionInFlight;
    if (running != null) {
      final bool ok = await running;
      // Force caller পুরনো non-force ফল নেবে না (bv):
      // session error-এর পর সত্যিই refresh করে আবার দেখবে।
      if (!forceRefresh) return ok;
      return _ensurePackSession(forceRefresh: true);
    }
    final Future<bool> future =
        _ensurePackSessionInner(forceRefresh: forceRefresh);
    _packSessionInFlight = future;
    return future.whenComplete(() {
      if (identical(_packSessionInFlight, future)) {
        _packSessionInFlight = null;
      }
    });
  }

  Future<bool> _ensurePackSessionInner({bool forceRefresh = false}) async {
    if (!supabaseConfigured) return false;
    // fk guest root fix: আগে session না থাকলেই সব data load
    // (shelf/taxonomy/question page/pack) বন্ধ হয়ে যেত —
    // guest-এর session থাকেই না, তাই বইয়ে কিছুই আসত না।
    // Guest-এ anon key দিয়ে published প্রশ্ন পড়া চলবে
    // (SQL: examelia-guest-read-run-once.sql)।
    if (guestRead) return true; // fl: stale/expired session থাকলেও guest anon read আটকাবে না
    try {
      Session? session = _db.auth.currentSession;
      if (session == null) {
        await _recoverSession();
        for (int i = 0; i < 20 && _recovering; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        session = _db.auth.currentSession;
      }
      // মেয়াদ-শেষ session object থাকলেও query-তে RLS 0 row
      // দেয় — আগে শুধু object আছে কিনা দেখা হতো, তাই
      // refresh-ই হতো না আর generic 'সার্ভার ধীর' বার্তা আসত।
      final bool usable = packSessionUsable(
        hasSession: session != null,
        isExpired: session?.isExpired ?? true,
        expiresAtSec: session?.expiresAt,
        nowSec: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
      if (!usable || forceRefresh) {
        try {
          await _db.auth.refreshSession().timeout(const Duration(seconds: 10));
        } catch (_) {}
        session = _db.auth.currentSession;
        if (!packSessionUsable(
          hasSession: session != null,
          isExpired: session?.isExpired ?? true,
          expiresAtSec: session?.expiresAt,
          nowSec: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        )) {
          // Refresh ব্যর্থ হলে stored backup session থেকে
          // recover করে আবার refresh (author login-এ cached
          // Home খুললেও মেয়াদ-শেষ session-এ download-এর সব
          // subject failed হতো; সাধারণ login-এর টাটকা
          // session-এ অধ্যায় download চলত)।
          await _recoverSession();
          for (int i = 0; i < 20 && _recovering; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 250));
          }
          try {
            await _db.auth
                .refreshSession()
                .timeout(const Duration(seconds: 10));
          } catch (_) {}
          session = _db.auth.currentSession;
        }
      }
      return packSessionUsable(
        hasSession: session != null,
        isExpired: session?.isExpired ?? true,
        expiresAtSec: session?.expiresAt,
        nowSec: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
    } catch (_) {
      final Session? session = _db.auth.currentSession;
      return packSessionUsable(
        hasSession: session != null,
        isExpired: session?.isExpired ?? true,
        expiresAtSec: session?.expiresAt,
        nowSec: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
    }
  }

  // ef: একবার transient error-এ session জুড়ে RPC বন্ধ নয়
  // — ৯০ সেকেন্ড negative-cache, তারপর আবার চেষ্টা
  // (question-page RPC-র একই নিয়ম)। সফল হলেই চালু।
  DateTime? _packRpcRetryAt;
  bool get _packRpcUsable =>
      _packRpcRetryAt == null || DateTime.now().isAfter(_packRpcRetryAt!);
  void _disablePackRpcBriefly() {
    _packRpcRetryAt = DateTime.now().add(const Duration(seconds: 90));
  }

  bool _packRpcSubMissing = false;

  /// এক page pack প্রশ্ন: আগে server RPC (examelia_pack_page,
  /// statement_timeout ৬০s + index, supabase/
  /// examelia-pack-rpc-run-once.sql), RPC না থাকলে/fail হলে
  /// সরাসরি table query — SQL না চালালেও app চলবে, অধ্যায়
  /// ধরে সরু query-তেই download হবে।
  Future<List<dynamic>> _fetchPackPage({
    required List<int> classNos,
    required List<String> subjects,
    required List<String>? divisions,
    required String chapterFilter,
    required String afterId,
    required int limit,
    // '' = সব উপ-অধ্যায় (অধ্যায় download পুরোটাই নামে, যাতে
    // offline-এ উপ-অধ্যায় filter চলে); নির্দিষ্ট মান দিলে
    // শুধু ওই tag / kSubChapterGeneral হলে শুধু untagged।
    String subChapter = '',
  }) async {
    // অধ্যায় download (akter, ২০২৬-১২-২৫: 755KB ZIP-এর পরেও
    // network failure): RPC-তে class[11,12,13] x subject-variant
    // x সব division x chapter দিয়ে order-by-id query ভারী হয়ে
    // client 25s timeout-এ ভাঙত, তারপর regex direct query-ও
    // index ছাড়া scan করে আবার timeout — downloading দেখিয়ে
    // failed। এখন অধ্যায় থাকলে সবার আগে সরু exact query:
    // class+subject+chapter eq (subchapter index ধরে), division
    // filter ছাড়া (অধ্যায়ের সব row-ই নামবে, দেখানোর filter
    // client-এ)। ০ এলে সাধারণ নাম eq, তারপর prefix regex,
    // সবশেষে RPC। এক পথ ভাঙলে অন্য পথে নামবেই।
    if (chapterFilter.isNotEmpty) {
      Future<List<dynamic>> directChapter(String mode) {
        return _fetchPage(() {
          dynamic q = _db
              .from('questions')
              .select(_qCols)
              .eq('is_published', true)
              .eq('is_deleted', false)
              .inFilter('class_no', classNos)
              .inFilter('subject', subjects);
          if (mode == 'exact') {
            // পূর্ণ নাম + সাধারণ নাম ('অধ্যায় ১') দুটোই এক
            // query-তে, index ধরে — কোনোটাই বাদ নয়।
            final String? generic = genericChapterPrefix(chapterFilter);
            q = q.inFilter(
                'chapter',
                <String>{
                  chapterFilter,
                  if (generic != null) generic,
                }.toList());
          } else if (mode == 'generic') {
            q = q.eq('chapter', genericChapterPrefix(chapterFilter) ?? '');
          } else {
            final String? generic = genericChapterPrefix(chapterFilter);
            q = q.or(
                'chapter.match."${chapterFilterRegex(chapterFilter)}"${generic == null ? '' : ',chapter.eq."$generic"'}');
          }
          if (subChapter.isNotEmpty) {
            q = q.eq('sub_chapter',
                subChapter == kSubChapterGeneral ? '' : subChapter);
          }
          if (afterId.isNotEmpty) q = q.gt('id', afterId);
          return q.order('id').limit(limit);
        }, attempts: 2);
      }

      // ef: exact/generic কিছু পেলেই return নয় — boundary-
      // prefix row (যেমন filter 'অধ্যায় ১', row
      // 'অধ্যায় ১: গুণ ও ভাগ') বাদ পড়ত। Exact + regex
      // দুটোই চালিয়ে id ধরে union, keyset ক্রমে limit —
      // পরের page afterId থেকে বাকিটা আনবে। একটা পথ
      // fail হলে অন্যটার ফলই চলবে।
      Object? lastErr;
      final Map<String, dynamic> unionById = <String, dynamic>{};
      bool anyOk = false;
      for (final String mode in <String>['exact', 'regex']) {
        try {
          final List<dynamic> rows = await directChapter(mode);
          anyOk = true;
          for (final dynamic r in rows) {
            unionById[(r as Map)['id'].toString()] = r;
          }
        } catch (e) {
          lastErr = e;
        }
      }
      if (anyOk && (unionById.isNotEmpty || afterId.isNotEmpty)) {
        final List<dynamic> union = unionById.values.toList()
          ..sort((dynamic a, dynamic b) =>
              (a as Map)['id'].toString().compareTo((b as Map)['id'].toString()));
        return union.length > limit ? union.sublist(0, limit) : union;
      }
      // Direct সব পথে ০/error: RPC শেষ চেষ্টা (নিচের পথ)।
      if (lastErr != null && !_packRpcUsable) throw lastErr;
    }
    if (_packRpcUsable) {
      Future<dynamic> callPackRpc({required bool withSubChapter}) {
        return _readDb.rpc<dynamic>(
          'examelia_pack_page',
          params: <String, dynamic>{
            'p_classes': classNos,
            'p_subjects': subjects,
            'p_divisions': divisions,
            'p_chapter': chapterFilter,
            'p_after_id': afterId,
            'p_limit': limit,
            if (withSubChapter) 'p_sub_chapter': subChapter,
          },
        ).timeout(const Duration(seconds: 12));
      }

      try {
        dynamic res;
        try {
          res = await callPackRpc(withSubChapter: !_packRpcSubMissing);
        } catch (e) {
          if (!_packRpcSubMissing && isSubChapterRpcMissingError(e)) {
            _packRpcSubMissing = true;
            if (subChapter.isNotEmpty) rethrow;
            // SQL চালানো হয়নি, filter-ও ফাঁকা: পুরনো
            // signature-এ হুবহু একই download চলবে।
            res = await callPackRpc(withSubChapter: false);
          } else {
            rethrow;
          }
        }
        if (res is List<dynamic> &&
            !packRpcEmptyNeedsDirectFallback(res, afterId)) {
          _packRpcRetryAt = null;
          return res;
        }
        // RPC প্রথম page-এ ০ দিলে direct query-তে যাচাই
        // (অধ্যায়/পুরো-বিষয় দুটোতেই): RPC-র ০ মানেই বিষয়
        // ফাঁকা নয় — এটাই পুরো-class download সব subject-এ
        // 0%-এ failed হওয়ার পথ ছিল, direct চেষ্টাই হতো না।
        if (res is! List<dynamic>) _disablePackRpcBriefly();
      } catch (e) {
        // শুধু নতুন param নেই + filter আছে: direct query-তে
        // eq হবে, RPC বাকি কাজে চালু থাকবে।
        if (!(subChapter.isNotEmpty && isSubChapterRpcMissingError(e))) {
          _disablePackRpcBriefly();
        }
      }
    }
    return _fetchPage(() {
      dynamic q = _db
          .from('questions')
          .select(_qCols)
          .eq('is_published', true)
          .eq('is_deleted', false)
          .inFilter('class_no', classNos)
          .inFilter('subject', subjects);
      if (divisions != null) q = q.inFilter('division', divisions);
      if (chapterFilter.isNotEmpty) {
        final String? generic = genericChapterPrefix(chapterFilter);
        q = q.or(
            'chapter.match."${chapterFilterRegex(chapterFilter)}"${generic == null ? '' : ',chapter.eq."$generic"'}');
      }
      if (subChapter.isNotEmpty) {
        q = q.eq(
            'sub_chapter', subChapter == kSubChapterGeneral ? '' : subChapter);
      }
      if (afterId.isNotEmpty) q = q.gt('id', afterId);
      return q.order('id').limit(limit);
    }, attempts: 2);
  }

  Map<String, dynamic>? _packManifestCache;
  int _packManifestAt = 0;

  /// Pack manifest (ছোট file, public): কোন বিষয়ের pack আছে,
  /// কত প্রশ্ন, কত byte, কোন version। ১০ মিনিট cache।
  Future<Map<String, dynamic>?> _questionPackManifest() async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (_packManifestCache != null && now - _packManifestAt < 600000) {
      return _packManifestCache;
    }
    try {
      final http.Response res = await http.get(
        Uri.parse(
            '$kSupabaseUrl/storage/v1/object/public/$formulasBucket/$questionPackManifestPath'),
        headers: <String, String>{'apikey': kSupabaseAnonKey},
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final Object? decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map) return null;
      _packManifestCache = Map<String, dynamic>.from(decoded);
      _packManifestAt = now;
      return _packManifestCache;
    } catch (_) {
      return null;
    }
  }

  /// তৈরি pack file থেকে বিষয় download — একটা file, আসল
  /// percent, database query নয়, session-ও লাগে না (public
  /// bucket)। Pack না থাকলে/ভাঙা হলে null: caller database
  /// পথে যাবে। সফল হলে প্রশ্নের সংখ্যা।
  Future<int?> _tryQuestionPackFile(int classNo, String subject) async {
    if (!supabaseConfigured) return null;
    final Map<String, dynamic>? manifest = await _questionPackManifest();
    final Map<String, dynamic>? entry =
        questionPackManifestEntry(manifest, classNo, subject);
    if (entry == null) return null;
    final int totalCount = (entry['count'] as num?)?.toInt() ?? 0;
    if (totalCount <= 0) return null;
    try {
      final String path = questionPackPath(classNo, subject);
      final http.Client client = http.Client();
      final List<int> bytes = <int>[];
      try {
        final http.Request request = http.Request(
          'GET',
          Uri.parse(
              '$kSupabaseUrl/storage/v1/object/public/$formulasBucket/$path'),
        )..headers['apikey'] = kSupabaseAnonKey;
        final http.StreamedResponse response =
            await client.send(request).timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) return null;
        final int? totalBytes =
            response.contentLength ?? (entry['bytes'] as num?)?.toInt();
        _reportPackProgress('$classNo||$subject|', 0, totalCount);
        await for (final List<int> chunk
            in response.stream.timeout(const Duration(seconds: 60))) {
          bytes.addAll(chunk);
          if (totalBytes != null && totalBytes > 0) {
            final int est =
                (bytes.length * totalCount ~/ totalBytes).clamp(0, totalCount);
            _reportPackProgress('$classNo||$subject|', est, totalCount);
            packDownloaded.value = est;
          }
        }
      } finally {
        client.close();
      }
      if (bytes.isEmpty) return null;
      final List<Map<String, dynamic>> rows =
          decodeQuestionPackRows(utf8.decode(bytes));
      if (rows.isEmpty) return null;
      final List<Question> pack = rows.map(_questionFromRow).toList();
      // ef: manifest count-এর সঙ্গে unique row মিলিয়ে
      // দেখো — কম হলে আংশিক/পুরনো file, success stamp
      // নয়; caller database পথে যাবে।
      final int uniqueCount = pack.map((Question q) => q.id).toSet().length;
      if (uniqueCount < totalCount) return null;
      final bool persisted = await Store.instance.mergeRemotePack(
        pack,
        const <String>{},
        subjectPack: true,
        packComplete: true,
      );
      // ef: disk-এ লেখা ব্যর্থ হলেও আগে success stamp
      // বসত — এখন failure, database পথে চেষ্টা হবে।
      if (!persisted) return null;
      notifyListeners();
      _reportPackProgress('$classNo||$subject|', pack.length, pack.length);
      packDownloaded.value = pack.length;
      // Stamp: কোন pack version নামানো হলো — নতুন pack এলে
      // আবার download চাপলেই নতুনটা নামবে।
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final Map<String, dynamic> stamps = <String, dynamic>{};
        final String? raw = prefs.getString(_packStampKey);
        if (raw != null && raw.isNotEmpty) {
          stamps.addAll(jsonDecode(raw) as Map<String, dynamic>);
        }
        stamps['$classNo|$subject'] = DateTime.now().millisecondsSinceEpoch;
        stamps['packv|$classNo|$subject'] = (entry['version'] ?? '').toString();
        await prefs.setString(_packStampKey, jsonEncode(stamps));
      } catch (_) {}
      return pack.length;
    } catch (_) {
      return null;
    }
  }

  /// পরিচালনা (author): সব বিষয়ের প্রশ্ন pack বানিয়ে file
  /// storage-এ তোলা — বড় প্রকল্পের পদ্ধতি। Database-এর ভারী
  /// query শুধু এই একবার, author-এর ফোনে; এরপর সব user
  /// একটা করে তৈরি file নামাবে, database-এ চাপ পড়বে না।
  /// নতুন প্রশ্ন import-এর পর আবার চালালেই pack নতুন হবে
  /// (manifest version বদলাবে)। ফেরত: সারসংক্ষেপ লাইন।
  Future<List<String>> generateQuestionPacks({
    void Function(int done, int total, String label)? onProgress,
  }) async {
    // fl: pack generation শুধু author — guest bypass-এ চলবে না।
    if (!isAuthor) {
      throw StateError('শুধু পরিচালনা (author) pack বানাতে পারবে।');
    }
    if (!await _ensurePackSession(forceRefresh: true)) {
      throw StateError(
          'Login session ঠিক নেই — Logout করে আবার Login করে চেষ্টা করো।');
    }
    final Set<String> seen = <String>{};
    final List<(int, String)> jobs = <(int, String)>[];
    for (final int classNo in <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 13]) {
      // ee: pack generation-এও কারিগরি বই বাদ নয়।
      for (final String division in divisionsFor(classNo)) {
        for (final String subject in subjectsFor(classNo, division)) {
          final String key =
              '$classNo|${questionPackSubject(classNo, subject)}';
          if (seen.add(key)) jobs.add((classNo, subject));
        }
      }
    }
    final int version = DateTime.now().millisecondsSinceEpoch;
    final List<Map<String, dynamic>> manifestPacks = <Map<String, dynamic>>[];
    final List<String> failed = <String>[];
    // ef: আগের manifest-এর entry — কোনো subject fail/খালি
    // হলে তার আগের ভালো pack entry ধরে রাখা হবে, নাহলে
    // নতুন manifest publish হলেই ওই pack unreachable হতো।
    final Map<String, Map<String, dynamic>> oldEntries =
        <String, Map<String, dynamic>>{};
    try {
      final Map<String, dynamic>? oldManifest =
          await _questionPackManifest();
      final Object? oldPacks = oldManifest?['packs'];
      if (oldPacks is List) {
        for (final Object? e in oldPacks) {
          if (e is! Map) continue;
          final Map<String, dynamic> entry = Map<String, dynamic>.from(e);
          oldEntries[
                  '${normalizeClassNo((entry['classNo'] as num?)?.toInt() ?? 0)}|${entry['subject'] ?? ''}'] =
              entry;
        }
      }
    } catch (_) {}
    void retainOldEntry(int classNo, String subject) {
      final Map<String, dynamic>? old = oldEntries[
          '${normalizeClassNo(classNo)}|${questionPackSubject(classNo, subject)}'];
      if (old != null &&
          !manifestPacks.any((Map<String, dynamic> e) =>
              e['classNo'] == old['classNo'] &&
              e['subject'] == old['subject'])) {
        manifestPacks.add(old);
      }
    }
    int done = 0;
    int totalQuestions = 0;
    int totalBytes = 0;
    for (final (int classNo, String subject) in jobs) {
      done++;
      onProgress?.call(
          done, jobs.length, '${classShortName(classNo)} · $subject');
      try {
        final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
        String afterId = '';
        while (true) {
          final List<dynamic> page = await _fetchPackPage(
            classNos: visibleClassNos(classNo),
            subjects: _subjectVariants(subject),
            divisions: packDivisionsFor(classNo, subject, 'বিজ্ঞান'),
            chapterFilter: '',
            afterId: afterId,
            limit: 500,
          );
          if (page.isEmpty) break;
          for (final dynamic r in page) {
            rows.add(Map<String, dynamic>.from(r as Map));
          }
          afterId = (page.last as Map)['id'].toString();
          if (page.length < 500) break;
        }
        if (rows.isEmpty) {
          // খালি ফলেও আগের entry থাকে (transient ০-তে
          // ভালো pack হারাবে না)।
          retainOldEntry(classNo, subject);
          continue;
        }
        final String path = questionPackPath(classNo, subject);
        final List<int> bytes = utf8.encode(jsonEncode(<String, dynamic>{
          'version': version,
          'classNo': classNo,
          'subject': questionPackSubject(classNo, subject),
          'count': rows.length,
          'questions': rows,
        }));
        await _db.storage.from(formulasBucket).uploadBinary(
              path,
              Uint8List.fromList(bytes),
              fileOptions: const FileOptions(
                  upsert: true, contentType: 'application/json'),
            );
        // Manifest v2: অধ্যায় ধরে count-ও থাকে (Download
        // centre/update হিসাবের জন্য)।
        final Map<String, int> chapterCounts = <String, int>{};
        for (final Map<String, dynamic> r in rows) {
          final String ch = '${r['chapter'] ?? ''}'.trim();
          chapterCounts[ch] = (chapterCounts[ch] ?? 0) + 1;
        }
        manifestPacks.add(<String, dynamic>{
          'classNo': classNo,
          'subject': questionPackSubject(classNo, subject),
          'path': path,
          'count': rows.length,
          'bytes': bytes.length,
          'version': version,
          'chapters': <Map<String, dynamic>>[
            for (final MapEntry<String, int> e in chapterCounts.entries)
              <String, dynamic>{'name': e.key, 'count': e.value},
          ],
        });
        totalQuestions += rows.length;
        totalBytes += bytes.length;
      } catch (_) {
        failed.add('${classShortName(classNo)} · $subject');
        retainOldEntry(classNo, subject);
      }
    }
    if (manifestPacks.isEmpty) {
      throw StateError(
          'একটা pack-ও বানানো যায়নি — session/internet দেখে আবার চেষ্টা করো।');
    }
    // Manifest সবার শেষে: অর্ধেক অবস্থায় user পুরনো manifest-ই
    // দেখবে, ভাঙা pack নামবে না।
    await _db.storage.from(formulasBucket).uploadBinary(
          questionPackManifestPath,
          Uint8List.fromList(utf8.encode(jsonEncode(<String, dynamic>{
            'version': version,
            'generatedAt': DateTime.now().toIso8601String(),
            'packs': manifestPacks,
          }))),
          fileOptions:
              const FileOptions(upsert: true, contentType: 'application/json'),
        );
    _packManifestCache = null;
    return <String>[
      '${manifestPacks.length}টা বিষয়ের pack তৈরি ✓',
      'মোট $totalQuestionsটি প্রশ্ন, '
          '${(totalBytes / 1048576).toStringAsFixed(1)} MB file storage-এ',
      if (failed.isNotEmpty)
        'হয়নি (${failed.length}টা): ${failed.take(8).join(', ')}'
            '${failed.length > 8 ? '…' : ''} — আবার চালালে বাকিগুলো হবে',
      'এখন থেকে user download মানে তৈরি file নামানো, database query নয়।',
    ];
  }

  Future<int> _downloadPack(int classNo, String subject,
      {String division = '', String chapter = ''}) async {
    await Store.instance.load();
    // অধ্যায় download-এ পুরো বিষয়ের pack file নয় — শুধু ওই
    // অধ্যায় database থেকে (akter, ২০২৬-১২-২২: download
    // অধ্যায় ধরে ধরে, বিষয় ধরে কখনোই নয়)। Pack file শুধু
    // পুরনো internal পথে থাকে, user-facing download নয়।
    if (chapter.isEmpty) {
      final int? fromPack = await _tryQuestionPackFile(classNo, subject);
      if (fromPack != null && fromPack > 0) return fromPack;
    }
    if (!await _ensurePackSession()) {
      _packFailAt['$classNo|$subject'] = DateTime.now().millisecondsSinceEpoch;
      throw const PackDownloadException('session');
    }
    // পুরনো class_no 10/12 row থাকলেও SSC/HSC pack-এ আসবে;
    // HSC pack-এ Admission (13) আর Admission pack-এ HSC (11/12)-ও আসবে।
    final List<int> classNos = visibleClassNos(classNo);
    final List<String> subjects = _subjectVariants(subject);
    final List<String>? divisions =
        packDivisionsFor(classNo, subject, division);
    // Legacy prefs platform channel ব্যর্থ হলেও (author
    // ফোনে PlatformException, ২০২৬-১২-২৫: পুরো-class-এর
    // সব subject failed, অধ্যায় download চলছিল) download
    // আটকাবে না — cursor/stamp শুধু সুবিধা, আসল data
    // pack file-এ। এই getInstance-ই class পথে একমাত্র
    // uncaught platform call ছিল।
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      prefs = null;
    }
    final String cursorKey = '$classNo|$division|$subject';
    // আংশিক download থাকলে সেখান থেকে resume (পুরো বিষয়ের
    // download-এই; chapter-only download-এ cursor নয়)।
    // আগে প্রতি page memory-তে জমিয়ে শেষে একবার merge হতো:
    // server timeout-এ এক page fail হলেই জমানো সব প্রশ্ন ফেলে
    // দেওয়া হতো, percent দেখিয়েও ভেতরে ফাঁকা থাকত, আবার
    // শুরু থেকে download চাইত (akter, উচ্চতর গণিত)।
    String lastId = '';
    int alreadyFetched = 0;
    if (chapter.isEmpty &&
        !Store.instance.isSubjectDownloaded(classNo, subject)) {
      final Map<String, dynamic> cursors =
          prefs == null ? <String, dynamic>{} : await _packCursors(prefs);
      final dynamic saved = cursors[cursorKey];
      if (saved is Map) {
        lastId = (saved['id'] ?? '').toString();
        alreadyFetched = (saved['n'] as num?)?.toInt() ?? 0;
        // ef: cursor বিশ্বাসের আগে stored unique count যাচাই
        // — আগে যেকোনো একটা প্রশ্ন memory-তে থাকলেই cursor
        // চলত; evict হয়ে আগের অংশ হারালে শেষ অংশ দিয়েই
        // complete marker বসত। Disk pack থেকে reload করে
        // গুনে, কম হলে cursor বাতিল (শুরু থেকে, dedupe
        // merge-এ থাকা প্রশ্ন আবার লেখা হয় না)।
        if (lastId.isNotEmpty && alreadyFetched > 0) {
          await Store.instance.ensureSubjectPackLoaded(classNo, subject);
          final int storedUnique = Store.instance
              .questionsForSubject(classNo, subject)
              .map((Question q) => q.id)
              .toSet()
              .length;
          if (storedUnique < alreadyFetched) {
            lastId = '';
            alreadyFetched = 0;
          }
        } else if (lastId.isNotEmpty &&
            !Store.instance.hasSubjectQuestions(classNo, subject)) {
          lastId = '';
          alreadyFetched = 0;
        }
      }
    }
    // মোট কয়টা আসবে আগে জেনে percent দেখানো হয়। Count query
    // ভারী হলে বেশিক্ষণ আটকে থাকা নয় — percent ছাড়াই চলবে।
    int packTotal = 0;
    bool countKnown = false;
    // Count fail/0 হলেও download থামবে না; percent-এর জন্য
    // পরে (fallback stage-এ) আবার count চেষ্টা হবে। Count 0
    // মানেই বিষয় ফাঁকা নয় — session/RLS/filter-এও 0 আসে।
    Future<void> recount({required bool useDivisions}) async {
      try {
        dynamic cq = _db
            .from('questions')
            .count(CountOption.exact)
            .eq('is_published', true)
            .eq('is_deleted', false)
            .inFilter('class_no', classNos)
            .inFilter('subject', subjects);
        if (useDivisions && divisions != null) {
          cq = cq.inFilter('division', divisions);
        }
        if (chapter.isNotEmpty) {
          // ef: download query-র হুবহু একই filter
          // (boundary-prefix regex + generic eq) — আগে শুধু
          // eq ছিল বলে prefix row-তে packTotal কম/০ হতো।
          final String? generic = genericChapterPrefix(chapter);
          cq = cq.or(
              'chapter.match."${chapterFilterRegex(chapter)}"${generic == null ? '' : ',chapter.eq."$generic"'}');
        }
        final int n =
            await (cq as Future<int>).timeout(const Duration(seconds: 6));
        countKnown = true;
        if (n > packTotal) packTotal = n;
        _reportPackProgress(
            '$classNo|$division|$subject|$chapter', alreadyFetched, packTotal);
      } catch (_) {}
    }

    await recount(useDivisions: true);
    final Set<String> tombs = await _tombstonesSafe();
    // ছোট page: বড় page-এ server statement timeout (57014)
    // হয়। Fail হলে page আরও ছোট করে একই জায়গা থেকে retry।
    int pageSize = chapter.isNotEmpty ? 200 : 600;
    int fetched = 0;
    // ef: fetched unique id ধরে — duplicateসহ গুনলে
    // chapter-stage packTotal পূর্ণ দেখিয়ে sweep বাদ দিত।
    final Set<String> fetchedIds = <String>{};
    bool complete = false;
    bool failed = false;
    bool zeroFailure = false;
    bool capped = false;
    // Fallback stage: 0 = স্বাভাবিক filter, 1 = division filter
    // ছাড়া, 2 = অধ্যায় ধরে ধরে (সরু query, index ছাড়াও
    // statement timeout কম)। প্রথম page-এ 0 row/error এলে
    // সফল ধরে ফাঁকা খোলা নয় — পরের stage চেষ্টা হবে।
    // Structural fix (akter, ২০২৬-১২-২২: সব Intermediate
    // বিষয়ে loop): বড় বিষয়ে পুরো-subject query server-এ
    // ভারী (index না থাকলে statement timeout)। তাই fresh
    // download অধ্যায় ধরে ধরে — প্রতি অধ্যায় সরু query, শেষ
    // হলেই save, percent মোট count ধরে। অধ্যায়ের নাম না
    // মিললে/কিছু না এলে পুরো-subject, তারপর division ছাড়া
    // fallback। Resume cursor থাকলে পুরো-subject ordering-ই।
    // অধ্যায়-stage শুধু আসল বইয়ের অধ্যায় তালিকা থাকলেই।
    // chaptersWithRemote-এর generic fallback ('অধ্যায় ১..১২')
    // Class 1-এর মতো lesson-নামের বিষয়ে প্রতিটা generic
    // নামে exact+regex+RPC query চালিয়ে সব ০ আনত — পুরো
    // class download-এ প্রতি subject-এ এই অকেজো ঘূর্ণি
    // (akter, ২০২৬-১২-২৫)। আসল তালিকা না থাকলে সরাসরি
    // পুরো-বিষয় keyset পথ।
    final bool hasRealChapterList =
        Store.instance.hasChapterTaxonomy(classNo, subject) ||
            subjectChapters['$subject|${normalizeClassNo(classNo)}'] != null ||
            (normalizeClassNo(classNo) == 13 &&
                subjectChapters['$subject|11'] != null) ||
            (normalizeClassNo(classNo) == 11 &&
                subjectChapters['$subject|13'] != null);
    final List<String> stageChapterList = chapter.isEmpty && hasRealChapterList
        ? Store.instance.chaptersWithRemote(subject, classNo)
        : <String>[];
    final List<int> stageSeq =
        (chapter.isEmpty && alreadyFetched == 0 && stageChapterList.isNotEmpty)
            ? <int>[2, 0, 1]
            : <int>[0, 1, 2];
    int stagePos = 0;
    int stage = stageSeq.first;
    String chapterFilter = chapter;
    List<String> stageChapters = <String>[];
    int stageChapterIdx = 0;
    bool sessionRefreshed = false;
    if (stage == 2) {
      stageChapters = stageChapterList;
      chapterFilter = stageChapters.first;
      pageSize = 400;
    }
    Future<bool> advanceStage() async {
      if (chapter.isNotEmpty) return false;
      stagePos++;
      if (stagePos >= stageSeq.length) return false;
      stage = stageSeq[stagePos];
      lastId = '';
      pageSize = 200;
      if (stage == 2) {
        stageChapters = stageChapterList;
        stageChapterIdx = 0;
        if (stageChapters.isEmpty) return advanceStage();
        chapterFilter = stageChapters.first;
      } else {
        chapterFilter = '';
        if (stage == 1 && packTotal == 0) {
          await recount(useDivisions: false);
        }
      }
      return true;
    }

    // অধ্যায়-stage শেষ: প্রশ্ন এসে থাকলে count মিললেই complete;
    // count-এর চেয়ে কম এলে অজানা অধ্যায়ের জন্য একবার পুরো
    // sweep (merge-এ duplicate হয় না)। কিছুই না এলে পরের stage।
    Future<bool> chapterStageDone() async {
      if (fetched + alreadyFetched == 0) {
        if (await advanceStage()) return true;
        zeroFailure = true;
        return false;
      }
      if (packTotal > 0 && alreadyFetched + fetched < packTotal) {
        stage = 3;
        chapterFilter = '';
        lastId = '';
        pageSize = 200;
        return true;
      }
      complete = true;
      return false;
    }

    final List<Question> collected = <Question>[];
    int sincePersist = 0;

    // যা এসেছে তা merge + disk-এ save: মাঝপথে ভাঙলেও ভেতরে
    // ঢুকলে সেই প্রশ্নগুলো দেখাবে, exit/re-enter-এও থাকবে।
    // Complete marker শুধু সত্যিই শেষ হলেই।
    Future<void> flushCollected({required bool markComplete}) async {
      final List<Question> batch = List<Question>.of(collected);
      collected.clear();
      sincePersist = 0;
      if (markComplete) {
        // Complete marker বিষয়ের সব নাম-variant-এর key-তেই
        // বসবে (বাংলা/EV/Admission/পুরনো বানান): আগের flush-এ
        // merge হওয়া প্রশ্নের key বাদ পড়লে download শেষ হলেও
        // আবার download চাইত। প্রতি key থেকে একটা করে যোগ।
        final Set<String> seenKeys = <String>{
          for (final Question q in batch)
            Store.subjectCacheKey(q.classNo, q.subject),
        };
        for (final Question q
            in Store.instance.questionsForSubject(classNo, subject)) {
          if (seenKeys.add(Store.subjectCacheKey(q.classNo, q.subject))) {
            batch.add(q);
          }
        }
      }
      if (batch.isNotEmpty) {
        if (chapter.isNotEmpty) {
          // অধ্যায় download: শুধু memory-তে; শেষে অধ্যায় pack
          // file-এ লেখা হবে (downloadChapter)। মাঝপথে পুরো
          // বিষয় prefs-এ লিখতে গিয়েই বড় অধ্যায় ব্যর্থ হতো।
          await Store.instance.mergeRemotePack(batch, tombs,
              persist: false, tombstonesAuthoritative: true);
        } else {
          await Store.instance.mergeRemotePack(batch, tombs,
              subjectPack: true,
              packComplete: markComplete,
              tombstonesAuthoritative: true);
        }
        notifyListeners();
      }
      if (chapter.isEmpty && stage != 2 && prefs != null) {
        await _savePackCursor(prefs, cursorKey, markComplete ? '' : lastId,
            alreadyFetched + fetched);
      }
    }

    while (true) {
      final int want = pageSize;
      List<dynamic> rows;
      try {
        rows = await _fetchPackPage(
          classNos: classNos,
          subjects: subjects,
          divisions: stage == 1 ? null : divisions,
          chapterFilter: chapterFilter,
          afterId: lastId,
          limit: want,
        );
      } catch (e) {
        if (pageSize > 50) {
          // Server ধীর/timeout: ছোট page-এ একই cursor থেকে আবার।
          pageSize = pageSize ~/ 2 < 50 ? 50 : pageSize ~/ 2;
          await Future<void>.delayed(const Duration(seconds: 1));
          continue;
        }
        // প্রথম page-ই fail (কিছুই আসেনি): session refresh +
        // সরু fallback stage চেষ্টা, তারপরই failure।
        if (fetched == 0 && alreadyFetched == 0) {
          if (!sessionRefreshed) {
            sessionRefreshed = true;
            await _ensurePackSession(forceRefresh: true);
          }
          if (await advanceStage()) continue;
        }
        failed = true;
        break;
      }
      if (rows.isEmpty) {
        if (stage == 2) {
          // এই অধ্যায়ে কিছু নেই/শেষ: save করে পরের অধ্যায়।
          await flushCollected(markComplete: false);
          stageChapterIdx++;
          if (stageChapterIdx < stageChapters.length) {
            chapterFilter = stageChapters[stageChapterIdx];
            lastId = '';
            continue;
          }
          if (await chapterStageDone()) continue;
          break;
        }
        if (fetched == 0 && alreadyFetched == 0) {
          // 0 row সফল নয় (count জানা থাকুক বা না থাকুক):
          // division ছাড়া, তারপর অধ্যায় ধরে চেষ্টা।
          if (!sessionRefreshed) {
            sessionRefreshed = true;
            await _ensurePackSession(forceRefresh: true);
          }
          if (await advanceStage()) continue;
          zeroFailure = true;
          break;
        }
        complete = true;
        break;
      }
      final List<Question> pack = rows
          .map((dynamic r) =>
              _questionFromRow(Map<String, dynamic>.from(r as Map)))
          .toList();
      for (final Question q in pack) {
        if (!tombs.contains(q.id)) fetchedIds.add(q.id);
      }
      fetched = fetchedIds.length;
      sincePersist += pack.length;
      lastId = (rows.last as Map)['id'].toString();
      collected.addAll(pack);
      packDownloaded.value = alreadyFetched + fetched;
      _reportPackProgress('$classNo|$division|$subject|$chapter',
          alreadyFetched + fetched, packTotal);
      final bool lastPage = rows.length < want;
      // প্রতি ~১৬০০ প্রশ্নে disk-এ save (প্রতি page-এ পুরো
      // cache আবার লিখলে ফোন আটকে যাবে); শেষ page-এও save।
      if (sincePersist >= 1600 || lastPage) {
        await flushCollected(markComplete: false);
      }
      if (lastPage) {
        if (stage == 2) {
          // অধ্যায় শেষ হলেই save — মাঝপথে ভাঙলেও ওই অধ্যায় থাকে।
          await flushCollected(markComplete: false);
          stageChapterIdx++;
          if (stageChapterIdx < stageChapters.length) {
            chapterFilter = stageChapters[stageChapterIdx];
            lastId = '';
            continue;
          }
          if (await chapterStageDone()) continue;
          break;
        }
        complete = true;
        break;
      }
      if (alreadyFetched + fetched > 120000) {
        // ef: cap-এ থামা complete নয় — নিচে partial।
        capped = true;
        break;
      }
    }
    if (failed || zeroFailure) {
      // আংশিক হলেও যা এসেছে save থাকে — ভেতরে ঢুকলে সেই
      // প্রশ্ন দেখাবে, বাকিটা পরেরবার resume হবে। কিন্তু
      // একটাও প্রশ্ন না এলে চুপচাপ ফাঁকা খোলা নয়: plain
      // বার্তা + retry (UI PackDownloadException ধরবে)।
      await flushCollected(markComplete: false);
      _packFailAt['$classNo|$subject'] = DateTime.now().millisecondsSinceEpoch;
      _reportPackProgress('$classNo|$division|$subject|$chapter',
          alreadyFetched + fetched, packTotal);
      if (packZeroIsFailure(
        fetched: fetched,
        alreadyFetched: alreadyFetched,
        hasCache: Store.instance.hasSubjectQuestions(classNo, subject),
      )) {
        throw PackDownloadException(_db.auth.currentSession == null
            ? 'session'
            : (zeroFailure && countKnown && packTotal == 0
                ? 'empty'
                : 'network'));
      }
      return fetched;
    }
    if (capped &&
        !(packTotal > 0 && alreadyFetched + fetched >= packTotal)) {
      await flushCollected(markComplete: false);
      _packFailAt['$classNo|$subject'] =
          DateTime.now().millisecondsSinceEpoch;
      throw PackDownloadException(
          'partial', '${alreadyFetched + fetched}/$packTotal');
    }
    // ef (13): complete marker-এর আগে fetched id-গুলো
    // সত্যিই memory-তে আছে কিনা — evict হয়ে থাকলে disk
    // pack থেকে reload, তবু কম হলে partial (subset দিয়ে
    // pack overwrite + complete marker নয়; পরেরবার
    // resume যাচাই cursor বাতিল করে repair করবে)।
    if (chapter.isEmpty && complete && fetchedIds.isNotEmpty) {
      // এখনো flush হয়নি এমন collected প্রশ্ন missing নয়।
      final Set<String> collectedIds =
          collected.map((Question q) => q.id).toSet();
      int countMissing() => fetchedIds
          .where((String id) =>
              !collectedIds.contains(id) &&
              Store.instance.questionById(id) == null)
          .length;
      int missing = countMissing();
      if (missing > 0) {
        await Store.instance.ensureSubjectPackLoaded(classNo, subject);
        missing = countMissing();
      }
      if (missing > 0) {
        if (collected.isNotEmpty) {
          await Store.instance.mergeRemotePack(
              List<Question>.of(collected), tombs,
              persist: false, tombstonesAuthoritative: true);
          collected.clear();
        }
        if (prefs != null && stage != 2) {
          await _savePackCursor(
              prefs, cursorKey, lastId, alreadyFetched + fetched);
        }
        throw PackDownloadException('partial',
            '${alreadyFetched + fetched - missing}/${alreadyFetched + fetched}');
      }
    }
    final bool markComplete = chapter.isEmpty && complete;
    await flushCollected(markComplete: markComplete);
    _reportPackProgress(
      '$classNo|$division|$subject|$chapter',
      alreadyFetched + fetched,
      packTotal > 0 ? packTotal : alreadyFetched + fetched
    );
    // Chapter-only/অসম্পূর্ণ/খালি pack পুরো subject-কে fresh
    // mark করবে না।
    if (!markComplete || alreadyFetched + fetched == 0) return fetched;
    try {
      if (prefs == null) return fetched;
      final Map<String, dynamic> stamps = <String, dynamic>{};
      final String? raw = prefs.getString(_packStampKey);
      if (raw != null && raw.isNotEmpty) {
        stamps.addAll(jsonDecode(raw) as Map<String, dynamic>);
      }
      stamps['$classNo|$subject'] = DateTime.now().millisecondsSinceEpoch;
      await prefs.setString(_packStampKey, jsonEncode(stamps));
    } catch (_) {}
    return fetched;
  }

  final Map<String, Future<int>> _ensureByIdsJobs = <String, Future<int>>{};

  /// Saved set-এর প্রশ্ন আগে ফোনের local cache থেকে, তারপরও
  /// না থাকলে id ধরে server থেকে টেনে আনে। ফেরত: শেষে
  /// কয়টা প্রশ্ন তবু পাওয়া গেল না।
  /// আগে এটা fire-and-forget ছিল আর session তৈরি না হলে
  /// (user == null) চুপচাপ ফিরে যেত — সেট খুললে ০/কম প্রশ্ন
  /// দেখাত, count মিলত না (akter, ২০২৬-১২-২৬)। এখন caller
  /// await করে: local cache শেষ হওয়ার আগে missing হিসাবই
  /// হয় না, আর একই সেট বারবার খুললে একই কাজ একবারই চলে।
  /// eq: id ধরে Firestore থেকে প্রশ্ন (saved set/Live-এর
  /// Firestore প্রশ্ন) — Supabase-এ না পাওয়া id গুলোর জন্য।
  /// ব্যর্থ হলে ০, cache-এর প্রশ্ন দিয়েই চলবে।
  Future<int> _ensureFirestoreByIds(List<String> missing) async {
    if (missing.isEmpty || !FirestoreService.isConfigured) return 0;
    try {
      final List<Map<String, dynamic>> docs =
          await _firestoreRead.fetchQuestionsByIds(missing);
      final List<Question> found = <Question>[
        for (final Map<String, dynamic> doc in docs)
          if (_questionFromFirestoreDoc(doc) case final Question q) q,
      ];
      if (found.isEmpty) return 0;
      await Store.instance.mergeRemotePack(
          found, Store.instance.tombstoneIds);
      notifyListeners();
      return found.length;
    } catch (_) {
      return 0;
    }
  }

  Future<int> ensureQuestionsByIds(List<String> ids) {
    final List<String> want = ids.map(remapQuestionId).toSet().toList()..sort();
    final String key = want.join(',');
    final Future<int>? running = _ensureByIdsJobs[key];
    if (running != null) return running;
    final Future<int> job = _ensureQuestionsByIdsInner(want);
    _ensureByIdsJobs[key] = job;
    return job.whenComplete(() {
      if (identical(_ensureByIdsJobs[key], job)) {
        _ensureByIdsJobs.remove(key);
      }
    });
  }

  Future<int> _ensureQuestionsByIdsInner(List<String> want) async {
    // ১) ফোনের storage আগে: সেট + সেটের প্রশ্নের local
    // cache load শেষ না হলে "missing" ভুল হতো।
    await Store.instance.loadSetsFast();
    await Store.instance.ensureSavedSetQuestionsLoaded();
    List<String> missing = want
        .where((String id) => Store.instance.questionById(id) == null)
        .toList();
    if (missing.isEmpty) return 0;
    // ২) Session তৈরি হতে একটু সময় লাগতে পারে (app সবে
    // খুলেছে): সঙ্গে সঙ্গে হাল না ছেড়ে সর্বোচ্চ ৫ সেকেন্ড
    // অপেক্ষা — local-এ সব থাকলে এখানে আসেই না, তাই
    // offline সেট খোলা আটকায় না।
    for (int i = 0; user == null && !guestRead && i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (user == null && !guestRead) {
      // eq: session না থাকলেও Firestore প্রশ্ন আসতে পারে।
      await _ensureFirestoreByIds(missing);
      return want
          .where((String id) => Store.instance.questionById(id) == null)
          .length;
    }
    try {
      final List<Question> collected = <Question>[];
      for (int i = 0; i < missing.length; i += 200) {
        final List<String> chunk = missing.sublist(
            i, i + 200 > missing.length ? missing.length : i + 200);
        final List<dynamic> rows = await _fetchPage(
          () => _db
              .from('questions')
              .select(_qCols)
              .eq('is_published', true)
              .eq('is_deleted', false)
              .inFilter('id', chunk),
          attempts: 2,
        );
        collected.addAll(rows.map((dynamic r) =>
            _questionFromRow(Map<String, dynamic>.from(r as Map))));
      }
      if (collected.isNotEmpty) {
        await Store.instance.mergeRemotePack(
            collected, await _tombstonesSafe(),
            tombstonesAuthoritative: true);
        notifyListeners();
      }
    } catch (_) {
      // Offline হলে cache-এর প্রশ্ন দিয়েই চলবে।
    }
    // eq: Supabase-এ না-থাকা id Firestore-এ খোঁজা হয়।
    missing = want
        .where((String id) => Store.instance.questionById(id) == null)
        .toList();
    if (missing.isNotEmpty) await _ensureFirestoreByIds(missing);
    missing = want
        .where((String id) => Store.instance.questionById(id) == null)
        .toList();
    return missing.length;
  }

  /// বিষয় খুললে background-এ pack টাটকা করে (UI আটকায় না)।
  /// Cache-এ প্রশ্ন থাকলে সঙ্গে সঙ্গে দেখায়, নতুনগুলো এলে মিশে যায়।
  /// ৩০ মিনিটের মধ্যে টানা থাকলে আবার টানে না।
  /// আগের background পুরো-বিষয় refresh বন্ধ (akter,
  /// ২০২৬-১২-২২): প্রশ্ন database থেকে পেজ ধরে আসে,
  /// download শুধু অধ্যায় ধরে user চাইলে। পুরনো call site
  /// থাকলেও এটা আর কিছু টানে না।
  void maybeRefreshPack(int classNo, String subject, {String division = ''}) {}

  /// আগের class prefetch (সব বিষয় background download) বন্ধ:
  /// বিষয় খুললেই পেজ ধরে প্রশ্ন আসে, আগাম download নয়।
  void prefetchClass(int classNo, String division) {}

  bool isPrefetchingClass(int classNo, String division) => false;

  /// সার্ভারে প্রশ্ন খোঁজা (cache-এ সব প্রশ্ন না থাকলেও পাওয়া যায়):
  /// stem-এ ilike, সর্বোচ্চ ২০০টা, cache-এ merge হয়ে তালিকায় আসে।
  Future<int> searchServer(String query) async {
    final String q = query.trim();
    if ((user == null && !guestRead) || q.length < 2) return 0;
    final String safe = q.replaceAll('%', '').replaceAll('_', '');
    if (safe.length < 2) return 0;
    final List<dynamic> rows = await _fetchPage(
      () => _db
          .from('questions')
          .select(_qCols)
          .eq('is_published', true)
          .eq('is_deleted', false)
          .ilike('stem', '%$safe%')
          .order('id')
          .limit(200),
      attempts: 2,
    );
    final List<Question> found = rows
        .map((dynamic r) =>
            _questionFromRow(Map<String, dynamic>.from(r as Map)))
        .toList();
    // eq: Firestore-এ substring search-এর server পথ নেই
    // (পুরো collection scan quota খেত) — এই session-এ
    // আনা scope cache থেকে মিলিয়ে দেওয়া হয়; বিষয় খুললে
    // ওই বিষয়ের Firestore প্রশ্ন search-এও আসবে।
    try {
      final String needle = safe.toLowerCase();
      final Set<String> have = <String>{
        for (final Question q in found) q.id,
      };
      for (final (List<Question>, Set<String>, int, bool) scope
          in _fsScopeCache.values) {
        for (final Question q in scope.$1) {
          if (have.add(q.id) &&
              q.stem.toLowerCase().contains(needle)) {
            found.add(q);
          }
        }
      }
    } catch (_) {}
    if (found.isNotEmpty) {
      await Store.instance
          .mergeRemotePack(found, Store.instance.tombstoneIds, persist: false);
      notifyListeners();
    }
    return found.length;
  }

  // ---------- Author ----------

  /// Exact count (সার্ভার COUNT করে; 1000 row-এর সীমায় আটকায় না)।
  Future<int> _exactCount(
    String table, {
    Map<String, Object> equals = const <String, Object>{},
  }) async {
    // Head count: কোনো row ফেরত আসে না, শুধু সংখ্যা (হালকা)।
    dynamic q = _db.from(table).count(CountOption.exact);
    equals.forEach((String col, Object val) {
      q = q.eq(col, val);
    });
    final int res = await q as int;
    return res;
  }

  /// Supabase-এ এখন মোট কত প্রশ্ন আছে (মুছে ফেলা বাদে)।
  Future<int> authorQuestionCount() =>
      _exactCount('questions', equals: <String, Object>{'is_deleted': false});

  static const String _authorCountsCacheKey = 'examelia_author_counts_v1';

  Future<Map<String, int>> authorCounts() async {
    try {
      return await _authorCountsFresh();
    } catch (_) {
      // Server timeout: আগের সেভ করা হিসাবই দেখাও, error নয়।
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final String? raw = prefs.getString(_authorCountsCacheKey);
        if (raw != null && raw.isNotEmpty) {
          return (jsonDecode(raw) as Map<String, dynamic>).map(
              (String k, dynamic v) =>
                  MapEntry<String, int>(k, (v as num).toInt()));
        }
      } catch (_) {}
      rethrow;
    }
  }

  Future<Map<String, int>> _authorCountsFresh() async {
    // সব head-count একসাথে (আগে একটার পর একটা, dashboard দেরি হতো)।
    final List<int> r = await Future.wait(<Future<int>>[
      _exactCountRetry('questions', equals: const <String, Object>{
        'is_published': true,
        'is_deleted': false,
      }),
      _exactCountRetry('questions', equals: const <String, Object>{
        'is_published': false,
        'is_deleted': false,
      }),
      _exactCountRetry('questions',
          equals: const <String, Object>{'is_deleted': true}),
      _exactCountRetry('profiles'),
    ]);
    final Map<String, int> counts = <String, int>{
      'questions': r[0] + r[1] + r[2],
      'published': r[0],
      'draft': r[1],
      'deleted': r[2],
      'users': r[3],
    };
    unawaited(SharedPreferences.getInstance().then((SharedPreferences prefs) =>
        prefs.setString(_authorCountsCacheKey, jsonEncode(counts))));
    return counts;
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
        // _upsertPart দিয়েই: passage_id mixed batch ভাগ,
        // column-missing retry, স্থায়ী error-এ সঙ্গে সঙ্গে
        // ফেরত, লেখা যাচাই — সরাসরি upsert-এ এসব ছিল না।
        final (int up, List<Question> fail, Object? err) =
            await _upsertPart(questions.sublist(start, end));
        if (fail.isNotEmpty) {
          throw err ?? StateError('migrate: ${fail.length} not written');
        }
        if (up != end - start) {
          throw StateError('migrate: $up/${end - start} written');
        }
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
    unawaited(refreshQuestions(force: true));
    return done;
  }

  /// ড্যাশবোর্ডের সংখ্যা (speed fix): সার্ভারেই group করে RPC
  /// (examelia_dashboard_counts, supabase/speed_indexes.sql) —
  /// কয়েকশো সারি আসে, ৭৫ হাজার row নয়। RPC এখনো তৈরি না হলে
  /// (SQL চালানো হয়নি) cache-এর প্রশ্ন থেকে হিসাব, তারপর আগের
  /// সেভ করা dashboard; কোনোটাই না থাকলে পরিষ্কার বার্তা —
  /// ভুল করে সব 'আপলোড হয়নি' দেখানো হয় না।
  static const String _dashCacheKey = 'examelia_dashboard_cache_v1';

  /// আগের সেভ করা dashboard (থাকলে) — screen খুললেই দেখানোর জন্য।
  Future<List<DashboardRow>?> cachedDashboardRows() => _loadDashboardCache();

  Future<List<DashboardRow>> _dashboardRpcOnce() async {
    final dynamic res = await _db
        .rpc<dynamic>('examelia_dashboard_counts')
        .timeout(const Duration(seconds: 25));
    return _dashboardRowsFromRpc(res);
  }

  /// পুরো dashboard এক query-তে timeout হলে class ধরে ছোট
  /// ছোট query (নতুন SQL-এর examelia_dashboard_counts_class)।
  Future<List<DashboardRow>> _dashboardRpcByClass() async {
    const List<int> classes = <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 13];
    final List<DashboardRow> out = <DashboardRow>[];
    // একটা একটা করে, লম্বা timeout, একবার retry: আগে ৩টা
    // ভারী query একসাথে + ২০s timeout-এ SSC/HSC (সবচেয়ে
    // বড় class) fail হয়ে চুপচাপ [] ফিরত, dashboard-এ
    // SSC/Intermediate ০টি দেখাত — প্রশ্ন database-এই ছিল,
    // Home total-এও ছিল (akter, ২০২৬-১২-২২)। SQL RPC-র
    // নিজের timeout ৬০s, app তার আগেই কেটে দেবে না।
    Future<List<DashboardRow>> oneClass(int c) async {
      List<DashboardRow> rows = <DashboardRow>[];
      for (int attempt = 0; attempt < 2 && rows.isEmpty; attempt++) {
        try {
          final dynamic res = await _db.rpc<dynamic>(
              'examelia_dashboard_counts_class',
              params: <String, dynamic>{
                'p_class': c
              }).timeout(const Duration(seconds: 55));
          rows = _dashboardRowsFromRpc(res);
        } catch (_) {
          if (attempt == 0) {
            await Future<void>.delayed(const Duration(seconds: 2));
          }
        }
      }
      return rows;
    }

    // ৩টা করে parallel batch: ১১ class ধারাবাহিকভাবে নয়,
    // আবার সব একসঙ্গে ভারী query-ও নয়।
    for (int i = 0; i < classes.length; i += 3) {
      final List<int> batch =
          classes.sublist(i, i + 3 > classes.length ? classes.length : i + 3);
      final List<List<DashboardRow>> done =
          await Future.wait(batch.map(oneClass));
      for (final List<DashboardRow> rows in done) {
        out.addAll(rows);
      }
    }
    return out;
  }

  Future<List<DashboardRow>> authorDashboardRows() async {
    List<DashboardRow> rpcRows = <DashboardRow>[];
    try {
      rpcRows = await _dashboardRpcOnce();
    } catch (_) {
      // Server ধীর/timeout: একবার নিজে থেকে আবার, তারপর
      // class ধরে ছোট query। কোনোটাতেই পুরো dashboard
      // error হয়ে যাবে না।
      try {
        await Future<void>.delayed(const Duration(seconds: 2));
        rpcRows = await _dashboardRpcOnce();
      } catch (_) {
        rpcRows = await _dashboardRpcByClass();
      }
    }
    final List<DashboardRow> cacheRows = Store.instance.questions.isEmpty
        ? <DashboardRow>[]
        : _dashboardRowsFromCache();
    final List<DashboardRow> savedRows =
        await _loadDashboardCache() ?? <DashboardRow>[];
    if (rpcRows.isNotEmpty || cacheRows.isNotEmpty || savedRows.isNotEmpty) {
      // প্রতি সারিতে সবচেয়ে বড় সংখ্যাটাই আসল: RPC, cache আর
      // আগের সেভ করা হিসাবের মধ্যে কমটা কখনো দেখাবে না।
      final Map<String, DashboardRow> byKey = <String, DashboardRow>{};
      String keyOf(DashboardRow r) =>
          '${r.classNo}|${r.division}|${canonicalSubject(r.subject)}|${r.source}';
      for (final List<DashboardRow> rows in <List<DashboardRow>>[
        savedRows,
        rpcRows,
        cacheRows,
      ]) {
        for (final DashboardRow r in rows) {
          final DashboardRow? prev = byKey[keyOf(r)];
          if (prev == null || r.total > prev.total) {
            if (prev != null && r.hidden < prev.hidden) {
              r.hidden = prev.hidden;
            }
            byKey[keyOf(r)] = r;
          }
        }
      }
      final List<DashboardRow> rows = byKey.values.toList();
      if (rpcRows.isNotEmpty) unawaited(_saveDashboardCache(rows));
      return rows;
    }
    throw StateError(Store.instance.language == 'en'
        ? 'Server is slow right now — pull to refresh in a moment.'
        : 'সার্ভার এখন ধীর — একটু পরে আবার চেষ্টা করো।');
  }

  /// লেখক-বইয়ের প্রশ্ন কোন source-এ থাকলেও চেনা:
  /// HM অক্ষরপত্র বইয়ের প্রশ্ন database-এ source='book' বা
  /// 'akkharpatra' বা textbook+source_label='অক্ষরপত্র' — সবই
  /// একই বই। ICT-তে মাহবুবুর রহমান একইভাবে।
  (String, String) _normalizeDashboardSource(
      String subject, String source, String sourceLabel) {
    final bool hm =
        subject == 'উচ্চতর গণিত ১ম পত্র' || subject == 'উচ্চতর গণিত ২য় পত্র';
    final bool ict = subject == 'তথ্য ও যোগাযোগ প্রযুক্তি';
    if (source == 'akkharpatra' ||
        (hm &&
            (source == 'book' ||
                ((source == 'textbook' || source == 'general') &&
                    sourceLabel.contains('অক্ষরপত্র'))))) {
      return ('akkharpatra', 'অক্ষরপত্র');
    }
    if (source == 'mahbub' ||
        (ict &&
            (source == 'book' ||
                ((source == 'textbook' || source == 'general') &&
                    sourceLabel.contains('মাহবুবুর রহমান'))))) {
      return ('mahbub', 'মাহবুবুর রহমান');
    }
    if (source == 'book') return ('textbook', sourceLabel.trim());
    return (source, '');
  }

  String _normDivision(int classNo, String division) {
    final String d = canonicalDivision(division);
    if (classNo <= 8) return '';
    if (d.isEmpty) return 'সাধারণ';
    return d;
  }

  String _normSource(String source) {
    final String s = source.trim().toLowerCase();
    return s.isEmpty ? 'general' : s;
  }

  List<DashboardRow> _dashboardRowsFromRpc(dynamic res) {
    if (res is! List<dynamic>) return <DashboardRow>[];
    final Map<String, DashboardRow> byKey = <String, DashboardRow>{};
    for (final dynamic r in res) {
      final Map<String, dynamic> row = Map<String, dynamic>.from(r as Map);
      final int classNo =
          normalizeClassNo((row['class_no'] as num?)?.toInt() ?? 0);
      final String division =
          _normDivision(classNo, (row['division'] ?? '').toString());
      final String subject =
          canonicalSubject((row['subject'] ?? '').toString());
      final (String source, String bookLabel) = _normalizeDashboardSource(
        subject,
        _normSource((row['source'] ?? 'general').toString()),
        (row['source_label'] ?? '').toString(),
      );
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
      if (d.bookLabel.isEmpty && bookLabel.isNotEmpty) {
        d.bookLabel = bookLabel;
      }
      final int n = (row['n'] as num?)?.toInt() ?? 0;
      if (row['is_published'] != true) {
        d.hidden += n;
        continue;
      }
      switch ((row['type'] ?? '').toString().trim().toLowerCase()) {
        case 'mcq':
          d.mcq += n;
        case 'cq':
          d.cq += n;
        case 'short':
          d.short += n;
        default:
          d.other += n;
      }
    }
    return byKey.values.toList();
  }

  List<DashboardRow> _dashboardRowsFromCache() {
    final Map<String, DashboardRow> byKey = <String, DashboardRow>{};
    for (final Question q in Store.instance.questions) {
      final String division = _normDivision(q.classNo, q.division);
      final String subject = canonicalSubject(q.subject);
      final (String source, String bookLabel) = _normalizeDashboardSource(
          subject, _normSource(q.source), q.sourceLabel);
      final String key = '${q.classNo}|$division|$subject|$source';
      final DashboardRow d = byKey.putIfAbsent(
        key,
        () => DashboardRow(
          classNo: q.classNo,
          division: division,
          subject: subject,
          source: source,
        ),
      );
      if (d.bookLabel.isEmpty && bookLabel.isNotEmpty) {
        d.bookLabel = bookLabel;
      }
      switch (q.type.trim().toLowerCase()) {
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

  Future<void> _saveDashboardCache(List<DashboardRow> rows) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _dashCacheKey,
        jsonEncode(rows
            .map((DashboardRow d) => <String, dynamic>{
                  'classNo': d.classNo,
                  'division': d.division,
                  'subject': d.subject,
                  'source': d.source,
                  'mcq': d.mcq,
                  'cq': d.cq,
                  'short': d.short,
                  'other': d.other,
                  'hidden': d.hidden,
                  'bookLabel': d.bookLabel,
                })
            .toList()),
      );
    } catch (_) {}
  }

  Future<List<DashboardRow>?> _loadDashboardCache() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_dashCacheKey);
      if (raw == null || raw.isEmpty) return null;
      return (jsonDecode(raw) as List<dynamic>).map((dynamic e) {
        final Map<String, dynamic> j = Map<String, dynamic>.from(e as Map);
        final DashboardRow d = DashboardRow(
          classNo: (j['classNo'] as num?)?.toInt() ?? 0,
          division: (j['division'] ?? '').toString(),
          subject: (j['subject'] ?? '').toString(),
          source: (j['source'] ?? 'general').toString(),
        );
        d.mcq = (j['mcq'] as num?)?.toInt() ?? 0;
        d.cq = (j['cq'] as num?)?.toInt() ?? 0;
        d.short = (j['short'] as num?)?.toInt() ?? 0;
        d.other = (j['other'] as num?)?.toInt() ?? 0;
        d.hidden = (j['hidden'] as num?)?.toInt() ?? 0;
        d.bookLabel = (j['bookLabel'] ?? '').toString();
        return d;
      }).toList();
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> authorQuestions(String search) async {
    // শুধু দরকারি কলাম + timeout/retry (আগে select() সব কলাম,
    // timeout ছাড়া — অনন্ত loading হতো)।
    // dz: explanation/sub_chapterসহ — না হলে পরিচালনা
    // edit-save-এ ব্যাখ্যা/tag মুছে যেত (questionToRow এখন
    // সবসময় পাঠায়)। Column না থাকলে _fetchPage flag বসায়।
    String cols() =>
        'id,class_no,division,subject,chapter,source,source_label,type,stem,options,board,year,institution,answer${_explColMissing ? '' : ',explanation'}${_subColMissing ? '' : ',sub_chapter'}${_passageColMissing ? '' : ',passage_id'},is_published,is_deleted${_hideReasonColMissing ? '' : ',hide_reason'}';
    final List<dynamic> rows = await _fetchPage(() {
      dynamic q = _db.from('questions').select(cols());
      if (search.trim().isNotEmpty) {
        q = q.ilike('stem', '%${search.trim()}%');
      }
      return q.order('updated_at', ascending: false).limit(100);
    });
    return rows
        .map((dynamic r) => Map<String, dynamic>.from(r as Map))
        .toList();
  }

  /// View/Edit (সব প্রশ্ন) filter-এর category + সংখ্যা।
  /// RPC (supabase/hidden_filter_storage_setup.sql-এর
  /// examelia_all_facets) থাকলে সার্ভারেই group; SQL এখনো
  /// চালানো না হলে ফাঁকা — UI তখন জানা তালিকা থেকে option
  /// দেখায় (সংখ্যা ছাড়া), filter query তবু ঠিকমতো চলে।
  /// সব প্রশ্ন page ধরে গোনা হয় না (Disk IO বাঁচাতে)।
  Future<List<Map<String, dynamic>>> authorAllFacets() async {
    try {
      final dynamic res = await _db
          .rpc<dynamic>('examelia_all_facets')
          .timeout(const Duration(seconds: 20));
      if (res is List && res.isNotEmpty) {
        return res
            .map((dynamic r) => Map<String, dynamic>.from(r as Map))
            .toList();
      }
    } catch (_) {
      // SQL চালানো হয়নি: UI-র static option fallback।
    }
    return <Map<String, dynamic>>[];
  }

  /// View/Edit: Home/Practice-এর মতো full filter দিয়ে সব প্রশ্ন
  /// (publish + খসড়া + লুকানো) — class → division → subject →
  /// chapter → source → board → year → type, সঙ্গে search।
  /// খালি filter = সব; page ধরে (offset/limit) আসে।
  Future<List<Map<String, dynamic>>> authorQuestionsFiltered({
    String search = '',
    int? classNo,
    String division = '',
    String subject = '',
    String chapter = '',
    String source = '',
    String board = '',
    String year = '',
    String type = '',
    int offset = 0,
    int limit = 100,
  }) async {
    // dz: explanation/sub_chapterসহ — না হলে পরিচালনা
    // edit-save-এ ব্যাখ্যা/tag মুছে যেত (questionToRow এখন
    // সবসময় পাঠায়)। Column না থাকলে _fetchPage flag বসায়।
    String cols() =>
        'id,class_no,division,subject,chapter,source,source_label,type,stem,options,board,year,institution,answer${_explColMissing ? '' : ',explanation'}${_subColMissing ? '' : ',sub_chapter'}${_passageColMissing ? '' : ',passage_id'},is_published,is_deleted${_hideReasonColMissing ? '' : ',hide_reason'}';
    final List<dynamic> rows = await _fetchPage(() {
      dynamic q = _db.from('questions').select(cols());
      if (classNo != null) {
        // Dashboard-এ নিজ class-ই: HSC filter-এ Admission
        // মেশানো হবে না (hidden filter-এর মতোই); SSC=9/10,
        // HSC=11/12 পুরনো row-ও আসবে।
        q = q.inFilter(
            'class_no',
            classNo == 9
                ? const <int>[9, 10]
                : classNo == 11
                    ? const <int>[11, 12]
                    : <int>[classNo]);
      }
      if (division.isNotEmpty) q = q.eq('division', division);
      if (subject.isNotEmpty) q = q.eq('subject', subject);
      if (chapter.isNotEmpty) q = q.eq('chapter', chapter);
      if (source.isNotEmpty) q = q.eq('source', source);
      if (board.isNotEmpty) q = q.eq('board', board);
      if (year.isNotEmpty) q = q.inFilter('year', yearVariants(year));
      if (type.isNotEmpty) q = q.eq('type', type);
      if (search.trim().isNotEmpty) {
        q = q.ilike('stem', '%${search.trim()}%');
      }
      return q.order('id').range(offset, offset + limit - 1);
    });
    return rows
        .map((dynamic r) => Map<String, dynamic>.from(r as Map))
        .toList();
  }

  /// ভুল/লুকানো (is_deleted অথবা publish নয়) প্রশ্নের class→subject সংখ্যা।
  Future<Map<int, Map<String, int>>> authorHiddenSummary() async {
    final Map<int, Map<String, int>> out = <int, Map<String, int>>{};
    String lastId = '';
    while (true) {
      final List<dynamic> rows = await _fetchPage(() {
        dynamic q = _db
            .from('questions')
            .select('id,class_no,subject')
            .or('is_deleted.eq.true,is_published.eq.false');
        if (lastId.isNotEmpty) q = q.gt('id', lastId);
        return q.order('id').limit(1000);
      });
      if (rows.isEmpty) break;
      for (final dynamic r in rows) {
        final Map<String, dynamic> row = Map<String, dynamic>.from(r as Map);
        lastId = row['id'].toString();
        final int c = normalizeClassNo((row['class_no'] as num?)?.toInt() ?? 1);
        final String sub = (row['subject'] ?? '').toString();
        final Map<String, int> m = out.putIfAbsent(c, () => <String, int>{});
        m[sub] = (m[sub] ?? 0) + 1;
      }
      if (rows.length < 1000) break;
    }
    return out;
  }

  /// ft: subject-এ ঢুকলেই red alert-এর সংখ্যা — শুধু
  /// author mode-এ ডাকা হয়, সাধারণ user কখনো নয়।
  /// Count query, প্রশ্ন load নয় (স্লো হবে না)।
  Future<int> authorHiddenCountForSubject(
      int classNo, String subject) async {
    if (!isAuthor) return 0;
    try {
      final int n = await _db
          .from('questions')
          .count(CountOption.exact)
          .eq('class_no', classNo)
          .eq('subject', subject)
          .or('is_deleted.eq.true,is_published.eq.false')
          .timeout(const Duration(seconds: 15));
      return n;
    } catch (_) {
      return 0;
    }
  }

  /// এক class+subject-এর লুকানো প্রশ্ন (page ধরে, download-এ সব)।
  Future<List<Map<String, dynamic>>> authorHiddenQuestions(
      int classNo, String subject,
      {int offset = 0, int limit = 100, bool all = false}) async {
    // dz: explanation/sub_chapterসহ — না হলে পরিচালনা
    // edit-save-এ ব্যাখ্যা/tag মুছে যেত (questionToRow এখন
    // সবসময় পাঠায়)। Column না থাকলে _fetchPage flag বসায়।
    String cols() =>
        'id,class_no,division,subject,chapter,source,source_label,type,stem,options,board,year,institution,answer${_explColMissing ? '' : ',explanation'}${_subColMissing ? '' : ',sub_chapter'}${_passageColMissing ? '' : ',passage_id'},is_published,is_deleted${_hideReasonColMissing ? '' : ',hide_reason'}';
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    int from = offset;
    while (true) {
      final int take = all ? 1000 : limit;
      final List<dynamic> rows = await _fetchPage(() => _db
          .from('questions')
          .select(cols())
          .eq('class_no', classNo)
          .eq('subject', subject)
          .or('is_deleted.eq.true,is_published.eq.false')
          .order('id')
          .range(from, from + take - 1));
      out.addAll(rows.map((dynamic r) => Map<String, dynamic>.from(r as Map)));
      if (!all || rows.length < take) break;
      from += take;
    }
    return out;
  }

  /// ভুল/লুকানো filter-এর সব category + সংখ্যা (class, division,
  /// subject, chapter, source, board, year, type)। RPC থাকলে
  /// সার্ভারেই group; না থাকলে ছোট column page ধরে হিসাব (fallback)।
  Future<List<Map<String, dynamic>>> authorHiddenFacets() async {
    final List<Map<String, dynamic>> db = await _authorHiddenFacetsDb();
    final List<Map<String, dynamic>> file = await authorUncertainFacets();
    final Map<String, Map<String, dynamic>> agg =
        <String, Map<String, dynamic>>{};
    for (final Map<String, dynamic> f in <Map<String, dynamic>>[
      ...db,
      ...file
    ]) {
      final String key = <String>[
        '${f['class_no']}',
        '${f['division'] ?? ''}',
        '${f['subject'] ?? ''}',
        '${f['chapter'] ?? ''}',
        '${f['source'] ?? ''}',
        '${f['board'] ?? ''}',
        '${f['year'] ?? ''}',
        '${f['type'] ?? ''}',
      ].join('|');
      final Map<String, dynamic> m = agg.putIfAbsent(key, () {
        final Map<String, dynamic> c = Map<String, dynamic>.from(f);
        c['n'] = 0;
        return c;
      });
      m['n'] = (m['n'] as int) + ((f['n'] as num?)?.toInt() ?? 0);
    }
    return agg.values.toList();
  }

  Future<List<Map<String, dynamic>>> _authorHiddenFacetsDb() async {
    try {
      final dynamic res = await _db
          .rpc<dynamic>('examelia_hidden_facets')
          .timeout(const Duration(seconds: 20));
      if (res is List && res.isNotEmpty) {
        return res
            .map((dynamic r) => Map<String, dynamic>.from(r as Map))
            .toList();
      }
    } catch (_) {
      // SQL চালানো হয়নি: নিচের fallback।
    }
    final Map<String, Map<String, dynamic>> agg =
        <String, Map<String, dynamic>>{};
    String lastId = '';
    while (true) {
      final List<dynamic> rows = await _fetchPage(() {
        dynamic q = _db
            .from('questions')
            .select(
                'id,class_no,division,subject,chapter,source,board,year,type')
            .or('is_deleted.eq.true,is_published.eq.false');
        if (lastId.isNotEmpty) q = q.gt('id', lastId);
        return q.order('id').limit(1000);
      });
      if (rows.isEmpty) break;
      for (final dynamic r in rows) {
        final Map<String, dynamic> row = Map<String, dynamic>.from(r as Map);
        lastId = row['id'].toString();
        row['class_no'] =
            normalizeClassNo((row['class_no'] as num?)?.toInt() ?? 1);
        final String key = <String>[
          '${row['class_no']}',
          '${row['division'] ?? ''}',
          '${row['subject'] ?? ''}',
          '${row['chapter'] ?? ''}',
          '${row['source'] ?? ''}',
          '${row['board'] ?? ''}',
          '${row['year'] ?? ''}',
          '${row['type'] ?? ''}',
        ].join('|');
        final Map<String, dynamic> m = agg.putIfAbsent(key, () {
          final Map<String, dynamic> copy = Map<String, dynamic>.from(row)
            ..remove('id');
          copy['n'] = 0;
          return copy;
        });
        m['n'] = (m['n'] as int) + 1;
      }
      if (rows.length < 1000) break;
    }
    return agg.values.toList();
  }

  /// Full filter দিয়ে লুকানো প্রশ্ন (খালি filter = সব)।
  Future<List<Map<String, dynamic>>> authorHiddenFiltered({
    int? classNo,
    String division = '',
    String subject = '',
    String chapter = '',
    String source = '',
    String board = '',
    String year = '',
    String type = '',
    int offset = 0,
    int limit = 100,
    bool all = false,
  }) async {
    final List<Map<String, dynamic>> file = await authorUncertainFiltered(
        classNo: classNo,
        division: division,
        subject: subject,
        chapter: chapter,
        source: source,
        board: board,
        year: year,
        type: type,
        all: all);
    if (all) {
      final List<Map<String, dynamic>> db = await _authorHiddenFilteredDb(
          classNo: classNo,
          division: division,
          subject: subject,
          chapter: chapter,
          source: source,
          board: board,
          year: year,
          type: type,
          all: true);
      final Set<String> seen =
          file.map((Map<String, dynamic> r) => r['id'].toString()).toSet();
      return <Map<String, dynamic>>[
        ...file,
        ...db.where(
            (Map<String, dynamic> r) => !seen.contains(r['id'].toString())),
      ];
    }
    final List<Map<String, dynamic>> filePage =
        file.skip(offset).take(limit).toList();
    if (filePage.length >= limit) return filePage;
    // Overfetch: file-এর সঙ্গে duplicate id DB page থেকে বাদ
    // গেলে page limit-এর কম হয়ে UI ভাবত আর নেই (_more
    // false) — অথচ DB-তে আরও ছিল। ভরা না পর্যন্ত পরের
    // DB অংশ টেনে আনা হয়।
    final Set<String> seen =
        file.map((Map<String, dynamic> r) => r['id'].toString()).toSet();
    final List<Map<String, dynamic>> out =
        List<Map<String, dynamic>>.of(filePage);
    int dbOffset = offset > file.length ? offset - file.length : 0;
    while (out.length < limit) {
      final int want = limit - out.length + 16;
      final List<Map<String, dynamic>> db = await _authorHiddenFilteredDb(
          classNo: classNo,
          division: division,
          subject: subject,
          chapter: chapter,
          source: source,
          board: board,
          year: year,
          type: type,
          offset: dbOffset,
          limit: want);
      if (db.isEmpty) break;
      dbOffset += db.length;
      for (final Map<String, dynamic> r in db) {
        if (out.length >= limit) break;
        if (seen.add(r['id'].toString())) out.add(r);
      }
      if (db.length < want) break;
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> _authorHiddenFilteredDb({
    int? classNo,
    String division = '',
    String subject = '',
    String chapter = '',
    String source = '',
    String board = '',
    String year = '',
    String type = '',
    int offset = 0,
    int limit = 100,
    bool all = false,
  }) async {
    // dz: explanation/sub_chapterসহ — না হলে পরিচালনা
    // edit-save-এ ব্যাখ্যা/tag মুছে যেত (questionToRow এখন
    // সবসময় পাঠায়)। Column না থাকলে _fetchPage flag বসায়।
    String cols() =>
        'id,class_no,division,subject,chapter,source,source_label,type,stem,options,board,year,institution,answer${_explColMissing ? '' : ',explanation'}${_subColMissing ? '' : ',sub_chapter'}${_passageColMissing ? '' : ',passage_id'},is_published,is_deleted${_hideReasonColMissing ? '' : ',hide_reason'}';
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    int from = offset;
    while (true) {
      final int take = all ? 1000 : limit;
      final List<dynamic> rows = await _fetchPage(() {
        dynamic q = _db
            .from('questions')
            .select(cols())
            .or('is_deleted.eq.true,is_published.eq.false');
        if (classNo != null) {
          // HSC filter-এ Admission লুকানো মেশানো হবে না: শুধু নিজ class।
          q = _db
              .from('questions')
              .select(cols())
              .or('is_deleted.eq.true,is_published.eq.false')
              .inFilter(
                  'class_no',
                  classNo == 9
                      ? const <int>[9, 10]
                      : classNo == 11
                          ? const <int>[11, 12]
                          : <int>[classNo]);
        }
        if (division.isNotEmpty) q = q.eq('division', division);
        if (subject.isNotEmpty) q = q.eq('subject', subject);
        if (chapter.isNotEmpty) q = q.eq('chapter', chapter);
        if (source.isNotEmpty) q = q.eq('source', source);
        if (board.isNotEmpty) q = q.eq('board', board);
        if (year.isNotEmpty) q = q.inFilter('year', yearVariants(year));
        if (type.isNotEmpty) q = q.eq('type', type);
        return q.order('id').range(from, from + take - 1);
      });
      out.addAll(rows.map((dynamic r) => Map<String, dynamic>.from(r as Map)));
      if (!all || rows.length < take) break;
      from += take;
    }
    return out;
  }

  // ── অনিশ্চিত/ভুল প্রশ্ন: file storage (bucket examelia-uncertain) ──
  // নিশ্চিত প্রশ্ন database-এ, অনিশ্চিত file-এ। manifest.json-এ
  // chunk (class+division+subject) তালিকা + facet সংখ্যা থাকে;
  // dashboard খুললে শুধু manifest, class+subject বাছলে ওই chunk।
  static const String uncertainBucket = 'examelia-uncertain';
  Map<String, dynamic>? _uncertainManifest;
  final Map<String, List<Map<String, dynamic>>> _uncertainChunks =
      <String, List<Map<String, dynamic>>>{};

  /// Uncertain file-storage লেখা একটার পর একটা (serialize):
  /// দুটো import/remove একসঙ্গে চললে দুজনেই পুরনো manifest/
  /// chunk পড়ে একজনের লেখা আরেকজন overwrite করে দিত।
  Future<void> _uncertainWriteChain = Future<void>.value();

  Future<T> _serializeUncertainWrite<T>(Future<T> Function() op) {
    final Future<T> result = _uncertainWriteChain.then((_) => op());
    _uncertainWriteChain =
        result.then((_) {}, onError: (Object _) {});
    return result;
  }

  /// Import JSON-এর একটা entry অনিশ্চিত/ভুল কিনা (auto split)।
  static bool isUncertainRaw(Map<String, dynamic> j) {
    if (j['_uncertain'] != null || j['uncertain'] == true) return true;
    final String st =
        (j['status'] ?? j['state'] ?? '').toString().toLowerCase();
    if (st.contains('uncertain') ||
        st.contains('wrong') ||
        st.contains('hidden') ||
        st.contains('draft')) return true;
    if ((j['reason'] ?? '').toString().trim().isNotEmpty &&
        j['stem_ocr'] != null) return true;
    if (j['is_published'] == false || j['is_deleted'] == true) return true;
    // gb: চিত্র-ত্রুটিপূর্ণ import সরাসরি publish নয় —
    // অনিশ্চিত file-এ যাবে, author red-alert/dashboard-এ
    // দেখে ঠিক করে publish করবে (akter: ঠিক না হলে
    // publish নয়)।
    final dynamic rawOpts = j['options'];
    final List<String> opts = rawOpts is List
        ? rawOpts.map((dynamic e) => e.toString()).toList()
        : <String>[(rawOpts ?? '').toString()];
    // আলাদা figure/image field থাকলে সেটাই আসল চিত্র
    // (Question.fromJson stem-এ [figure:…] হয়ে ঢোকে)।
    final String figureField =
        (j['figure'] ?? j['image'] ?? j['imageUrl'] ?? j['image_url'] ?? '')
            .toString()
            .trim();
    if (figureField.isEmpty &&
        defectiveFigureInText((j['stem'] ?? '').toString(), opts)) {
      return true;
    }
    return false;
  }

  String _uncertainHash(String t) {
    int h = 2166136261;
    for (final int c in t.codeUnits) {
      h = ((h ^ c) * 16777619) & 0xffffffff;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  /// কাঁচা import entry → row-আকারের map (dashboard/form একইভাবে পড়ে)।
  Map<String, dynamic> normalizeUncertainRaw(Map<String, dynamic> j,
      {String origin = ''}) {
    String v(List<String> ks) {
      for (final String k in ks) {
        final String t = (j[k] ?? '').toString().trim();
        if (t.isNotEmpty) return t;
      }
      return '';
    }

    final dynamic rawOpts = j['options'] ?? j['options_ocr'];
    final List<String> options = rawOpts is List
        ? rawOpts.map((dynamic e) => e.toString()).toList()
        : rawOpts == null || rawOpts.toString().trim().isEmpty
            ? <String>[]
            : rawOpts
                .toString()
                .split(RegExp(r'\n|\|'))
                .where((String e) => e.trim().isNotEmpty)
                .toList();
    int classNo = 0;
    final dynamic cn = j['classNo'] ?? j['class_no'] ?? j['class'];
    if (cn is num) classNo = cn.toInt();
    if (classNo == 0) classNo = int.tryParse(cn.toString()) ?? 0;
    final String stem = v(<String>['stem', 'stem_ocr', 'question']);
    final String subject = v(<String>['subject']).isEmpty
        ? 'অজানা বিষয়'
        : canonicalSubject(v(<String>['subject']));
    final String board = v(<String>['board']);
    final String year = v(<String>['year']);
    String id = v(<String>['id']);
    // খালি id: শুধু stem hash নয় — একই stem অন্য subject/
    // board/year-এ থাকলে আলাদা প্রশ্ন, একটা আরেকটাকে
    // replace করবে না।
    if (id.isEmpty) {
      id = 'uncertain-${_uncertainHash('$stem|$subject|$board|$year')}';
    }
    final dynamic unc = j['_uncertain'];
    final Map<String, dynamic> meta =
        unc is Map ? Map<String, dynamic>.from(unc) : <String, dynamic>{};
    meta['reason'] = (meta['reason'] ?? j['reason'] ?? '').toString();
    meta['origin'] = (meta['origin'] ?? origin).toString();
    meta['status'] = (meta['status'] ?? 'uncertain').toString();
    meta['updatedAt'] = DateTime.now().toIso8601String();
    return <String, dynamic>{
      'id': id,
      'class_no': classNo == 0 ? 0 : normalizeClassNo(classNo),
      'division': v(<String>['division']),
      'subject': subject,
      'chapter': v(<String>['chapter']),
      'sub_chapter':
          normalizeSubChapter(v(<String>['subChapter', 'sub_chapter'])),
      'source':
          v(<String>['source']).isEmpty ? 'general' : v(<String>['source']),
      'source_label': v(<String>['sourceLabel', 'source_label']),
      'type': v(<String>['type']).isEmpty ? 'mcq' : v(<String>['type']),
      'stem': stem,
      'options': options,
      'board': board,
      'year': year,
      'institution': v(<String>['institution']),
      'answer': v(<String>['answer', 'ans_ocr']),
      'explanation': v(<String>['explanation']),
      'is_published': false,
      'is_deleted': false,
      // Passage linkage preserve: raw-তে key থাকলেই (খালি
      // মানসহ) রাখা হয়; key না থাকলে বসানো হয় না, যাতে
      // পরে publish-এ unknown linkage '' দিয়ে মুছে না যায়।
      if ((j.containsKey('passage_id') || j.containsKey('passageId')) &&
          v(<String>['passage_id', 'passageId']) != kUnknownPassageId)
        'passage_id': v(<String>['passage_id', 'passageId']),
      '_file': true,
      '_uncertain': meta,
    };
  }

  // ASCII slug key (সূত্র pack-এর একই mapping) + division/subject
  // hash, যাতে একই subject-এর আলাদা division আলাদা chunk হয়।
  String _chunkPath(Map<String, dynamic> r) =>
      'chunks/c${r['class_no']}-${storageSlugForSubject('${r['subject']}')}'
      '-${_uncertainHash('${r['division']}|${r['subject']}')}.json';

  /// আগের (শুধু hash) chunk path — থাকলে নতুন path-এ migrate হয়।
  String _legacyChunkPath(Map<String, dynamic> r) =>
      'chunks/c${r['class_no']}-${_uncertainHash('${r['division']}|${r['subject']}')}.json';

  /// ef: শুধু নিশ্চিত 404-এই null (খালি)। Network/server
  /// error throw হবে — আগে সব error-ই খালি ধরা হতো, তারপর
  /// save-এ manifest/chunk খালি দিয়ে overwrite হয়ে
  /// আগের data হারাত।
  Future<dynamic> _uncertainDownloadJson(String path) async {
    try {
      final List<int> bytes =
          await _db.storage.from(uncertainBucket).download(path);
      return jsonDecode(utf8.decode(bytes));
    } catch (e) {
      final String m = e.toString().toLowerCase();
      if (m.contains('404') ||
          m.contains('not found') ||
          m.contains('not_found')) {
        return null;
      }
      rethrow;
    }
  }

  Future<void> _uncertainUploadJson(String path, Object data) async {
    await _db.storage.from(uncertainBucket).uploadBinary(
          path,
          Uint8List.fromList(utf8.encode(jsonEncode(data))),
          fileOptions:
              const FileOptions(upsert: true, contentType: 'application/json'),
        );
  }

  Future<Map<String, dynamic>> _loadUncertainManifest(
      {bool force = false}) async {
    if (!force && _uncertainManifest != null) return _uncertainManifest!;
    final dynamic m = await _uncertainDownloadJson('manifest.json');
    if (m != null && m is! Map) {
      // ভাঙা manifest খালি ধরে overwrite নয়।
      throw StateError('DL-UNCERTAIN-MANIFEST');
    }
    _uncertainManifest = m is Map
        ? Map<String, dynamic>.from(m)
        : <String, dynamic>{'version': 1, 'total': 0, 'chunks': <dynamic>[]};
    return _uncertainManifest!;
  }

  List<Map<String, dynamic>> _manifestChunks(Map<String, dynamic> m) =>
      ((m['chunks'] as List<dynamic>?) ?? <dynamic>[])
          .whereType<Map>()
          .map((Map e) => Map<String, dynamic>.from(e))
          .toList();

  List<Map<String, dynamic>> _chunkFacets(List<Map<String, dynamic>> rows) {
    final Map<String, Map<String, dynamic>> agg =
        <String, Map<String, dynamic>>{};
    for (final Map<String, dynamic> r in rows) {
      final String key = <String>[
        '${r['class_no']}',
        '${r['division']}',
        '${r['subject']}',
        '${r['chapter']}',
        '${r['source']}',
        '${r['board']}',
        '${r['year']}',
        '${r['type']}',
      ].join('|');
      final Map<String, dynamic> f = agg.putIfAbsent(
          key,
          () => <String, dynamic>{
                'class_no': r['class_no'],
                'division': r['division'],
                'subject': r['subject'],
                'chapter': r['chapter'],
                'source': r['source'],
                'board': r['board'],
                'year': r['year'],
                'type': r['type'],
                'n': 0,
              });
      f['n'] = (f['n'] as int) + 1;
    }
    return agg.values.toList();
  }

  Future<List<Map<String, dynamic>>> _loadUncertainChunk(String path) async {
    final List<Map<String, dynamic>>? cached = _uncertainChunks[path];
    if (cached != null) return cached;
    final dynamic d = await _uncertainDownloadJson(path);
    if (d != null && d is! List) {
      throw StateError('DL-UNCERTAIN-CHUNK');
    }
    final List<Map<String, dynamic>> rows = d is List
        ? d
            .whereType<Map>()
            .map((Map e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    _uncertainChunks[path] = rows;
    return rows;
  }

  /// Chunk লিখে manifest update (আগের manifest backup সহ)।
  Future<void> _saveUncertainChunk(
      String path, List<Map<String, dynamic>> rows) async {
    final Map<String, dynamic> manifest =
        await _loadUncertainManifest(force: true);
    try {
      await _uncertainUploadJson('manifest-backup.json', manifest);
    } catch (_) {}
    await _uncertainUploadJson(path, rows);
    _uncertainChunks[path] = rows;
    final List<Map<String, dynamic>> chunks = _manifestChunks(manifest)
      ..removeWhere((Map<String, dynamic> c) => c['file'] == path);
    if (rows.isNotEmpty) {
      chunks.add(<String, dynamic>{
        'file': path,
        'classNo': rows.first['class_no'],
        'division': rows.first['division'],
        'subject': rows.first['subject'],
        'count': rows.length,
        'facets': _chunkFacets(rows),
      });
    }
    manifest['chunks'] = chunks;
    manifest['total'] = chunks.fold<int>(
        0,
        (int a, Map<String, dynamic> c) =>
            a + ((c['count'] as num?)?.toInt() ?? 0));
    manifest['version'] = ((manifest['version'] as num?)?.toInt() ?? 1) + 1;
    manifest['updatedAt'] = DateTime.now().toIso8601String();
    await _uncertainUploadJson('manifest.json', manifest);
    _uncertainManifest = manifest;
  }

  /// অনিশ্চিত entry গুলো file storage-এ (একই id replace, duplicate নয়)।
  Future<int> authorImportUncertainRaw(List<Map<String, dynamic>> raw,
          {String origin = ''}) =>
      _serializeUncertainWrite(
          () => _authorImportUncertainRawInner(raw, origin: origin));

  Future<int> _authorImportUncertainRawInner(
      List<Map<String, dynamic>> raw,
      {String origin = ''}) async {
    final Map<String, List<Map<String, dynamic>>> byChunk =
        <String, List<Map<String, dynamic>>>{};
    int n = 0;
    for (final Map<String, dynamic> j in raw) {
      final Map<String, dynamic> r = normalizeUncertainRaw(j, origin: origin);
      if ((r['stem'] ?? '').toString().isEmpty) continue;
      byChunk.putIfAbsent(_chunkPath(r), () => <Map<String, dynamic>>[]).add(r);
      n++;
    }
    for (final MapEntry<String, List<Map<String, dynamic>>> e
        in byChunk.entries) {
      final String legacy = _legacyChunkPath(e.value.first);
      // Legacy আগে, নতুন chunk পরে: একই id দুই জায়গায়
      // থাকলে নতুনটাই জিতবে — আগে legacy (পুরনো) নতুনকে
      // overwrite করে দিত।
      final Map<String, Map<String, dynamic>> merged =
          <String, Map<String, dynamic>>{
        if (legacy != e.key)
          for (final Map<String, dynamic> r
              in await _loadUncertainChunk(legacy))
            r['id'].toString(): r,
        for (final Map<String, dynamic> r in await _loadUncertainChunk(e.key))
          r['id'].toString(): r,
      };
      for (final Map<String, dynamic> r in e.value) {
        merged[r['id'].toString()] = r;
      }
      await _saveUncertainChunk(e.key, merged.values.toList());
      if (legacy != e.key && (await _loadUncertainChunk(legacy)).isNotEmpty) {
        // পুরনো hash-only chunk নতুন slug path-এ উঠে গেছে —
        // manifest থেকে পুরনোটা সরিয়ে দেওয়া (duplicate নয়)।
        await _saveUncertainChunk(legacy, <Map<String, dynamic>>[]);
      }
    }
    return n;
  }

  Future<List<Map<String, dynamic>>> authorUncertainFacets() async {
    try {
      final Map<String, dynamic> m = await _loadUncertainManifest();
      final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
      for (final Map<String, dynamic> c in _manifestChunks(m)) {
        for (final dynamic f
            in (c['facets'] as List<dynamic>? ?? <dynamic>[])) {
          if (f is Map) out.add(Map<String, dynamic>.from(f));
        }
      }
      return out;
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  /// File-এর অনিশ্চিত প্রশ্ন filter করে। class/subject না বাছলে
  /// সব chunk নামানো হয় না (বড় হতে পারে) — তখন খালি, সংখ্যা
  /// facet-এ দেখা যাবে। all=true হলে সব chunk (download-এর জন্য)।
  Future<List<Map<String, dynamic>>> authorUncertainFiltered({
    int? classNo,
    String division = '',
    String subject = '',
    String chapter = '',
    String source = '',
    String board = '',
    String year = '',
    String type = '',
    bool all = false,
  }) async {
    if (!all && classNo == null && subject.isEmpty) {
      return <Map<String, dynamic>>[];
    }
    try {
      final Map<String, dynamic> m = await _loadUncertainManifest();
      final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
      for (final Map<String, dynamic> c in _manifestChunks(m)) {
        if (classNo != null &&
            normalizeClassNo((c['classNo'] as num?)?.toInt() ?? -1) != classNo)
          continue;
        if (division.isNotEmpty && c['division'] != division) continue;
        if (subject.isNotEmpty && c['subject'] != subject) continue;
        for (final Map<String, dynamic> r
            in await _loadUncertainChunk(c['file'].toString())) {
          if (chapter.isNotEmpty && r['chapter'] != chapter) continue;
          if (source.isNotEmpty && r['source'] != source) continue;
          if (board.isNotEmpty && r['board'] != board) continue;
          if (year.isNotEmpty && r['year'] != year) continue;
          if (type.isNotEmpty && r['type'] != type) continue;
          out.add(r);
        }
      }
      return out;
    } catch (_) {
      // Export (all=true)-এ error চাপা নয়: চুপচাপ খালি
      // ফিরলে download অসম্পূর্ণ হয়েও সফল দেখাত। তালিকার
      // জন্য আগের মতোই খালি (screen আটকাবে না)।
      if (all) rethrow;
      return <Map<String, dynamic>>[];
    }
  }

  Future<bool> authorRemoveUncertain(String id,
          {Map<String, dynamic>? hint}) =>
      _serializeUncertainWrite(
          () => _authorRemoveUncertainInner(id, hint: hint));

  Future<bool> _authorRemoveUncertainInner(String id,
      {Map<String, dynamic>? hint}) async {
    final Map<String, dynamic> m = await _loadUncertainManifest();
    final List<Map<String, dynamic>> chunks = _manifestChunks(m);
    chunks.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
      bool hit(Map<String, dynamic> c) =>
          hint != null &&
          c['subject'] == hint['subject'] &&
          normalizeClassNo((c['classNo'] as num?)?.toInt() ?? -1) ==
              normalizeClassNo((hint['class_no'] as num?)?.toInt() ?? -2);
      return (hit(b) ? 1 : 0) - (hit(a) ? 1 : 0);
    });
    for (final Map<String, dynamic> c in chunks) {
      final String path = c['file'].toString();
      final List<Map<String, dynamic>> rows = await _loadUncertainChunk(path);
      if (rows.any((Map<String, dynamic> r) => r['id'].toString() == id)) {
        await _saveUncertainChunk(
            path,
            rows
                .where((Map<String, dynamic> r) => r['id'].toString() != id)
                .toList());
        return true;
      }
    }
    return false;
  }

  /// Draft: edit করা প্রশ্ন file-এই সেভ (publish নয়)।
  Future<void> authorSaveUncertainDraft(Question q,
          {Map<String, dynamic>? original}) =>
      _serializeUncertainWrite(() async {
        if (original != null &&
            (original['subject'] != q.subject ||
                normalizeClassNo(
                        (original['class_no'] as num?)?.toInt() ?? -1) !=
                    normalizeClassNo(q.classNo))) {
          await _authorRemoveUncertainInner(q.id, hint: original);
        }
        final Map<String, dynamic> raw = q.toJson();
        // Passage linkage draft-এও preserve (toJson খালি/
        // unknown বাদ দেয়; জানা মান থাকলে স্পষ্ট করে রাখা)।
        if (q.passageId != kUnknownPassageId) {
          raw['passage_id'] = q.passageId;
        }
        raw['_uncertain'] = <String, dynamic>{
          'reason':
              ((original?['_uncertain'] as Map?)?['reason'] ?? '').toString(),
          'status': 'draft',
        };
        await _authorImportUncertainRawInner(<Map<String, dynamic>>[raw],
            origin: 'dashboard-draft');
      });

  /// Publish: আগে database main bank, সফল হলে file থেকে সরানো।
  Future<void> authorPublishUncertain(Question q,
      {Map<String, dynamic>? original}) async {
    await authorUpsertQuestion(q, true);
    await authorRemoveUncertain(q.id, hint: original);
  }

  // ── পরিচালনা থেকে file storage আপলোড (সূত্র + অনিশ্চিত) ──
  // supabase.com-এ যাওয়া লাগবে না: app থেকেই JSON বেছে দিলে
  // সূত্র class+subject অনুযায়ী ভাগ হয়ে examelia-formulas
  // bucket-এ pack হিসেবে উঠবে; অনিশ্চিত প্রশ্নের JSON হলে
  // examelia-uncertain bucket-এ যাবে। লেখার অনুমতি শুধু
  // author-এর (formulas_storage_setup.sql-এর policy)।
  static const String formulasBucket = 'examelia-formulas';

  // ── পর্যায় সারণী পরিচালনা edit (akter, ২০২৬-১২-২৫) ──
  // Standing rule: যেখানে content আছে সেখানে পরিচালনা edit।
  // Edit সবার কাছে পৌঁছায় server override pack দিয়ে:
  // examelia-formulas bucket-এ periodic/overrides.json
  // (সূত্র pack-এর একই public bucket + author write policy)।
  // সব user পড়ে cache করে offline-ও দেখে; override না
  // থাকলে/offline হলে built-in মৌল data-ই fallback।
  static const String periodicOverridesPath = 'periodic/overrides.json';
  static const String _periodicOverridesCacheKey =
      'examelia_periodic_overrides_v1';

  Map<int, Map<String, dynamic>> _parsePeriodicOverrides(Object? decoded) {
    final Map<int, Map<String, dynamic>> out = <int, Map<String, dynamic>>{};
    if (decoded is Map && decoded['elements'] is Map) {
      (decoded['elements'] as Map).forEach((dynamic k, dynamic v) {
        final int? z = int.tryParse('$k');
        if (z != null && v is Map) {
          out[z] = Map<String, dynamic>.from(v);
        }
      });
    }
    return out;
  }

  /// Override pack: আগে cache (offline সঙ্গে সঙ্গে), পেছনে
  /// server থেকে fresh এনে cache হালনাগাদ। ফেরত সবসময়
  /// জানা সেরা map; কিছুই না থাকলে খালি (built-in চলবে)।
  Future<Map<int, Map<String, dynamic>>> loadPeriodicOverrides() async {
    Map<int, Map<String, dynamic>> cached = <int, Map<String, dynamic>>{};
    // প্রথমবার খুললেই override ফোনে স্থায়ী file-এ cache
    // (akter, ২০২৬-১২-২৫): পরে airplane mode-এও table+
    // list+edit চলবে, আলাদা offline download লাগবে না।
    // Legacy prefs শুধু fallback — বড় prefs-এ platform
    // ব্যর্থ হলেও file cache থাকবে।
    try {
      final String? fileRaw = await readPackFile('periodic_overrides.json');
      if (fileRaw != null && fileRaw.isNotEmpty) {
        cached = _parsePeriodicOverrides(jsonDecode(fileRaw));
      }
    } catch (_) {}
    if (cached.isEmpty) {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final String? raw = prefs.getString(_periodicOverridesCacheKey);
        if (raw != null && raw.isNotEmpty) {
          cached = _parsePeriodicOverrides(jsonDecode(raw));
        }
      } catch (_) {}
    }
    try {
      final http.Response res = await http.get(
        Uri.parse(
            '$kSupabaseUrl/storage/v1/object/public/$formulasBucket/$periodicOverridesPath'),
        headers: <String, String>{'apikey': kSupabaseAnonKey},
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final Object? decoded = jsonDecode(utf8.decode(res.bodyBytes));
        final Map<int, Map<String, dynamic>> fresh =
            _parsePeriodicOverrides(decoded);
        // ef: 200 কিন্তু body invalid/খালি হলে ভালো cache
        // মোছা নয় — valid non-empty হলেই replace।
        if (fresh.isEmpty) return cached;
        try {
          await writePackFileAtomic(
              'periodic_overrides.json', utf8.decode(res.bodyBytes));
        } catch (_) {}
        try {
          final SharedPreferences prefs = await SharedPreferences.getInstance();
          await prefs.setString(
              _periodicOverridesCacheKey, utf8.decode(res.bodyBytes));
        } catch (_) {}
        return fresh;
      }
    } catch (_) {
      // Offline/server নেই: cache-ই চলবে।
    }
    return cached;
  }

  /// Author edit server-এ তোলা: আগের override-এর সঙ্গে
  /// merge করে একই file upsert — সব user পরের load-এ পাবে।
  /// ব্যর্থ হলে StateError codeসহ; local-এ ভুয়া সফল নয়।
  Future<void> savePeriodicOverride(int z, Map<String, dynamic> fields) async {
    if (!isAuthor) {
      throw StateError('DL-PERIODIC-NOTAUTHOR');
    }
    if (!await _ensurePackSession(forceRefresh: true)) {
      throw StateError('DL-PERIODIC-SESSION');
    }
    // Fresh server copy ছাড়া save নয়: cache (পুরনো হতে
    // পারে) merge করে upload করলে server-এর নতুন override
    // গুলো পুরনো দিয়ে overwrite হয়ে যেত। Server থেকে
    // এখনই পড়া না গেলে abort — কিছুই লেখা হবে না।
    // 404 = server-এ file-ই নেই, খালি থেকে শুরু ঠিক আছে।
    Map<int, Map<String, dynamic>>? fresh;
    try {
      final http.Response res = await http.get(
        Uri.parse(
            '$kSupabaseUrl/storage/v1/object/public/$formulasBucket/$periodicOverridesPath?v=${DateTime.now().millisecondsSinceEpoch}'),
        headers: <String, String>{'apikey': kSupabaseAnonKey},
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode == 404) {
        fresh = <int, Map<String, dynamic>>{};
      } else if (res.statusCode == 200) {
        final Object? decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map && decoded['elements'] is Map) {
          fresh = _parsePeriodicOverrides(decoded);
        }
      }
    } catch (_) {
      fresh = null;
    }
    if (fresh == null) {
      throw StateError('DL-PERIODIC-NOFRESH');
    }
    final Map<int, Map<String, dynamic>> all = fresh;
    all[z] = <String, dynamic>{...?all[z], ...fields};
    final String raw = jsonEncode(<String, dynamic>{
      'type': 'periodic_overrides',
      'version': DateTime.now().millisecondsSinceEpoch,
      'elements': <String, dynamic>{
        for (final MapEntry<int, Map<String, dynamic>> e in all.entries)
          '${e.key}': e.value,
      },
    });
    try {
      await _db.storage.from(formulasBucket).uploadBinary(
            periodicOverridesPath,
            Uint8List.fromList(utf8.encode(raw)),
            fileOptions: const FileOptions(
                upsert: true, contentType: 'application/json'),
          );
    } catch (e) {
      throw StateError('DL-PERIODIC-UPLOAD-${e.runtimeType}');
    }
    try {
      await writePackFileAtomic('periodic_overrides.json', raw);
    } catch (_) {}
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_periodicOverridesCacheKey, raw);
    } catch (_) {}
  }

  Map<String, dynamic> _normalizeFormula(Map<dynamic, dynamic> f) {
    final List<Map<String, dynamic>> symbols = <Map<String, dynamic>>[];
    final dynamic rawSym = f['symbols'];
    if (rawSym is List) {
      for (final dynamic e in rawSym) {
        if (e is Map) {
          final String sym = (e['symbol'] ?? '').toString().trim();
          final String mean = (e['meaning'] ?? '').toString().trim();
          if (sym.isNotEmpty && mean.isNotEmpty) {
            symbols.add(<String, dynamic>{
              'symbol': sym,
              'meaning': mean,
            });
          }
        }
      }
    } else if (rawSym is Map) {
      rawSym.forEach((dynamic k, dynamic v) {
        if (k.toString().trim().isNotEmpty && v.toString().trim().isNotEmpty) {
          symbols.add(<String, dynamic>{
            'symbol': k.toString().trim(),
            'meaning': v.toString().trim(),
          });
        }
      });
    }
    final String subChapter =
        normalizeSubChapter(f['subChapter'] ?? f['sub_chapter'] ?? '');
    final String kind =
        (f['kind'] ?? f['type'] ?? '').toString().trim().toLowerCase();
    final String note = (f['note'] ?? '').toString().trim();
    final String example = (f['example'] ?? '').toString().trim();
    return <String, dynamic>{
      'title': (f['title'] ?? '').toString().trim(),
      // শর্টকাট/ট্রিকস: formula ঘরেই ট্রিকসের লেখা, kind দিয়ে
      // সূত্র থেকে আলাদা (Admission)। note/example হারাবে না।
      'formula':
          (f['formula'] ?? f['trick'] ?? f['shortcut'] ?? '').toString().trim(),
      if (kind == 'shortcut' || kind == 'trick' || kind == 'corollary')
        'kind': kind,
      if (note.isNotEmpty) 'note': note,
      if (example.isNotEmpty) 'example': example,
      // সূত্র pack-এ উপ-অধ্যায় tag থাকলে হারাবে না (গণিত/
      // উচ্চতর গণিতের সূত্র অধ্যায়ের ভেতরে ভাগ করা যাবে)।
      if (subChapter.isNotEmpty) 'subChapter': subChapter,
      // Topic/category (akter, ২০২৬-১২-২৮): অধ্যায়ের ভেতরে
      // topic অনুযায়ী serial + এক topic এক রঙ — import-এ
      // হারালে grouping হবে না, তাই preserve।
      if ('${f['topic'] ?? f['category'] ?? ''}'.trim().isNotEmpty)
        'topic': '${f['topic'] ?? f['category'] ?? ''}'.trim(),
      if (symbols.isNotEmpty) 'symbols': symbols,
    };
  }

  Map<String, dynamic> _normalizePassage(Map<dynamic, dynamic> f) {
    String str(List<String> keys) {
      for (final String k in keys) {
        final String v = (f[k] ?? '').toString().trim();
        if (v.isNotEmpty) return v;
      }
      return '';
    }

    final List<Map<String, dynamic>> words = <Map<String, dynamic>>[];
    final dynamic rawWords = f['wordMeanings'] ??
        f['word_meanings'] ??
        f['words'] ??
        f['vocabulary'];
    if (rawWords is List) {
      for (final dynamic e in rawWords) {
        if (e is Map) {
          final String w = (e['word'] ?? e['term'] ?? '').toString().trim();
          final String m =
              (e['meaning'] ?? e['bangla'] ?? '').toString().trim();
          if (w.isNotEmpty && m.isNotEmpty) {
            words.add(<String, dynamic>{'word': w, 'meaning': m});
          }
        }
      }
    } else if (rawWords is Map) {
      rawWords.forEach((dynamic k, dynamic v) {
        if (k.toString().trim().isNotEmpty && v.toString().trim().isNotEmpty) {
          words.add(<String, dynamic>{
            'word': k.toString().trim(),
            'meaning': v.toString().trim(),
          });
        }
      });
    }
    final List<Map<String, dynamic>> questions = <Map<String, dynamic>>[];
    final dynamic rawQ = f['questions'];
    if (rawQ is List) {
      for (final dynamic e in rawQ) {
        if (e is Map) questions.add(Map<String, dynamic>.from(e));
      }
    }
    return <String, dynamic>{
      'id': str(<String>['id']),
      'unit': str(<String>['unit']),
      // chapter আলাদা রাখা হয় ("Unit 3: Lesson 1" হলেও) —
      // app chapter > lesson ভাগ করে দেখায়, তথ্য হারায় না।
      'chapter': str(<String>['chapter']),
      'lesson': str(<String>['lesson']),
      'title': str(<String>['title', 'name']),
      'kind': str(<String>['kind', 'passageType', 'passage_type']),
      'section': str(<String>['section', 'questionNo', 'question_no']),
      'passage': str(<String>['passage', 'text', 'content']),
      'meaning':
          str(<String>['meaning', 'banglaMeaning', 'translation', 'অর্থ']),
      if (words.isNotEmpty) 'wordMeanings': words,
      if (questions.isNotEmpty) 'questions': questions,
      if ((f['source'] ?? '').toString().trim().isNotEmpty)
        'source': (f['source']).toString().trim(),
      if ((f['board'] ?? '').toString().trim().isNotEmpty)
        'board': (f['board']).toString().trim(),
      if ((f['year'] ?? '').toString().trim().isNotEmpty)
        'year': (f['year']).toString().trim(),
      if (str(<String>['sourceLabel', 'source_label']).isNotEmpty)
        'sourceLabel': str(<String>['sourceLabel', 'source_label']),
      if (str(<String>['school', 'institution', 'college']).isNotEmpty)
        'school': str(<String>['school', 'institution', 'college']),
    };
  }

  bool _looksPassageJson(dynamic decoded) {
    if (decoded is Map) {
      if (decoded['type'] == 'passages' ||
          decoded['type'] == 'passage' ||
          decoded['passages'] is List) {
        return true;
      }
    }
    if (decoded is List) {
      return decoded
          .whereType<Map>()
          .any((Map e) => e['passage'] != null || e['passages'] is List);
    }
    return false;
  }

  /// Multi-pack upload মাঝপথে fail হলে আগের pack গুলো
  /// উঠে গেছে — error-এ সেগুলোর লাইনসহ জানানো হয়, যাতে
  /// কোনটা হয়েছে/হয়নি পরিষ্কার থাকে (আবার দিলে একই pack
  /// replace হবে, duplicate নয়)।
  StateError _multiPackError(Object e, List<String> completed) {
    final String reason = e is StateError ? e.message.toString() : '$e';
    if (completed.isEmpty) return StateError(reason);
    return StateError(
        '$reason\nআগে উঠে গেছে (${completed.length}টা pack):\n'
        '${completed.join('\n')}');
  }

  /// Grammar rules pack upload: packs[]-এর প্রতিটা class+subject
  /// আলাদা grammar/ path-এ; merge=true হলে topic title ধরে
  /// পুরনো topic থাকে, নতুনটা বদলে/যোগ হয়; merge=false হলে
  /// পুরো pack replace।
  Future<List<String>> _authorUploadGrammarRulesJson(
    dynamic decoded, {
    required bool merge,
    void Function(int done, int total, String label)? onProgress,
  }) async {
    final List<Map<dynamic, dynamic>> packs = <Map<dynamic, dynamic>>[];
    if (decoded is Map && decoded['packs'] is List) {
      for (final dynamic e in decoded['packs'] as List<dynamic>) {
        if (e is Map) packs.add(e);
      }
    } else if (decoded is Map && decoded['topics'] is List) {
      packs.add(decoded);
    }
    if (packs.isEmpty) {
      throw StateError('কোনো grammar topic পাওয়া যায়নি '
          '(packs[]-এ topics[] লাগবে)।');
    }
    final List<String> lines = <String>[];
    int totalTopics = 0;
    int done = 0;
    try {
    for (final Map<dynamic, dynamic> pack in packs) {
      final int c = normalizeClassNo((pack['classNo'] as num?)?.toInt() ??
          int.tryParse('${pack['classNo']}') ??
          0);
      final String sub = canonicalSubject('${pack['subject'] ?? ''}').trim();
      final List<dynamic> topics =
          (pack['topics'] as List<dynamic>? ?? <dynamic>[])
              .where((dynamic e) => e is Map)
              .toList();
      if (c == 0 || sub.isEmpty || topics.isEmpty) continue;
      final String path = grammarRulesPackPath(c, sub);
      onProgress?.call(done, packs.length, path);
      List<dynamic> outTopics = topics;
      if (merge) {
        try {
          final List<int> bytes =
              await _db.storage.from(formulasBucket).download(path);
          final dynamic old = jsonDecode(utf8.decode(bytes));
          if (old is Map && old['topics'] is List) {
            // Merge key: title + body hash। শুধু title হলে
            // একই নামের আলাদা topic মুছে যেত; খালি title/
            // body কখনো match নয় (খালি-খালি মিলে সব
            // untitled topic একটা হয়ে যেত)।
            String? keyOf(dynamic e) {
              if (e is! Map) return null;
              final String title =
                  '${e['title'] ?? ''}'.trim().toLowerCase();
              final dynamic body =
                  e['rules'] ?? e['body'] ?? e['content'] ?? e['text'];
              final String bodyText =
                  body == null ? '' : jsonEncode(body).trim();
              if (title.isEmpty ||
                  bodyText.isEmpty ||
                  bodyText == '[]' ||
                  bodyText == '""') {
                return null;
              }
              return '$title|${_uncertainHash(bodyText)}';
            }

            final List<dynamic> merged = <dynamic>[
              for (final dynamic e in old['topics'] as List<dynamic>)
                if (e is Map) e,
            ];
            for (final dynamic e in topics) {
              final String? k = keyOf(e);
              if (k != null) {
                merged.removeWhere((dynamic x) => keyOf(x) == k);
              }
              merged.add(e);
            }
            outTopics = merged;
          }
        } catch (e) {
          final String msg = e.toString().toLowerCase();
          if (!msg.contains('not found') &&
              !msg.contains('404') &&
              !msg.contains('no such')) {
            throw StateError('আগের grammar pack পড়া যায়নি — merge '
                'বন্ধ রাখা হয়েছে, পুরনো pack অক্ষত আছে।');
          }
        }
      }
      await _db.storage.from(formulasBucket).uploadBinary(
            path,
            Uint8List.fromList(utf8.encode(jsonEncode(<String, dynamic>{
              'type': 'grammar_rules',
              'classNo': c,
              'subject': sub,
              'version': 1,
              'topics': outTopics,
            }))),
            fileOptions: const FileOptions(
                upsert: true, contentType: 'application/json'),
          );
      done++;
      totalTopics += outTopics.length;
      lines.add('$path — ${outTopics.length}টি topic ✓');
      onProgress?.call(done, packs.length, path);
    }
    } catch (e) {
      throw _multiPackError(e, lines);
    }
    if (lines.isEmpty) {
      throw StateError('কোনো grammar topic পাওয়া যায়নি '
          '(classNo/subject/topics লাগবে)।');
    }
    lines.insert(
        0, 'Grammar নিয়ম মোট $totalTopicsটি topic, file storage-এ উঠেছে ✓');
    return lines;
  }

  /// Passage pack upload: class+subject অনুযায়ী ভাগ, merge=false
  /// হলে পুরো pack replace (পরিচালনার merge switch OFF)।
  Future<List<String>> _authorUploadPassageJson(
    dynamic decoded, {
    required bool merge,
    void Function(int done, int total, String label)? onProgress,
  }) async {
    final Map<String, Map<String, dynamic>> packs =
        <String, Map<String, dynamic>>{};
    int total = 0;
    int skipped = 0;
    void addPassage(int classNo, String subject, Map<dynamic, dynamic> raw) {
      int c = normalizeClassNo(classNo);
      String sub = canonicalSubject(subject).trim();
      // class/subject না থাকলে SSC English 1st Paper ধরা হবে —
      // passage pack এখন এই বিষয়ের জন্যই।
      if (c == 0 || sub.isEmpty) {
        c = 9;
        sub = 'English 1st Paper';
      }
      final Map<String, dynamic> entry = _normalizePassage(raw);
      if ((entry['passage'] as String).isEmpty &&
          (entry['questions'] as List<dynamic>? ?? <dynamic>[]).isEmpty) {
        skipped++;
        return;
      }
      final Map<String, dynamic> pack = packs.putIfAbsent(
          '$c|$sub',
          () => <String, dynamic>{
                'type': 'passages',
                'classNo': c,
                'subject': sub,
                'version': 1,
                'passages': <Map<String, dynamic>>[],
              });
      (pack['passages'] as List<Map<String, dynamic>>).add(entry);
      total++;
    }

    void addPack(Map<dynamic, dynamic> pack) {
      final int c = (pack['classNo'] as num?)?.toInt() ??
          int.tryParse('${pack['classNo']}') ??
          0;
      final String sub = (pack['subject'] ?? '').toString();
      for (final dynamic e
          in (pack['passages'] as List<dynamic>? ?? <dynamic>[])) {
        if (e is Map) addPassage(c, sub, e);
      }
    }

    if (decoded is Map && decoded['passages'] is List) {
      addPack(decoded);
    } else if (decoded is Map && decoded['packs'] is List) {
      for (final dynamic e in decoded['packs'] as List<dynamic>) {
        if (e is Map) addPack(e);
      }
    } else if (decoded is List) {
      for (final dynamic e in decoded) {
        if (e is Map && e['passages'] is List) {
          addPack(e);
        } else if (e is Map) {
          addPassage(
            (e['classNo'] as num?)?.toInt() ??
                int.tryParse('${e['classNo']}') ??
                0,
            (e['subject'] ?? '').toString(),
            e,
          );
        }
      }
    }
    if (packs.isEmpty) {
      throw StateError('কোনো passage পাওয়া গেল না (passages[]-এ '
          'passage লেখা লাগবে)।');
    }
    final List<String> lines = <String>[];
    int done = 0;
    String keyOf(Map<String, dynamic> e) =>
        (e['id'] as String? ?? '').isNotEmpty
            ? 'id:${e['id']}'
            : '${e['unit']}|${e['chapter']}|${e['lesson']}|${e['title']}|'
                '${(e['passage'] as String).hashCode}';
    try {
    for (final Map<String, dynamic> pack in packs.values) {
      final int c = pack['classNo'] as int;
      final String sub = pack['subject'] as String;
      final String path = passagePackPath(c, sub);
      onProgress?.call(done, packs.length, path);
      Map<String, dynamic> out = pack;
      if (merge) {
        try {
          final List<int> bytes =
              await _db.storage.from(formulasBucket).download(path);
          final dynamic old = jsonDecode(utf8.decode(bytes));
          if (old is Map && old['passages'] is List) {
            final List<Map<String, dynamic>> merged = <Map<String, dynamic>>[];
            for (final dynamic e in old['passages'] as List<dynamic>) {
              if (e is Map) merged.add(_normalizePassage(e));
            }
            for (final Map<String, dynamic> e
                in pack['passages'] as List<Map<String, dynamic>>) {
              merged.removeWhere(
                  (Map<String, dynamic> x) => keyOf(x) == keyOf(e));
              merged.add(e);
            }
            out = <String, dynamic>{
              'type': 'passages',
              'classNo': c,
              'subject': sub,
              'version': (((old['version'] as num?)?.toInt() ?? 1) + 1),
              'passages': merged,
            };
          }
        } catch (e) {
          // শুধু সত্যিই আগের pack না থাকলেই নতুন করে উঠবে;
          // network/permission/corrupt হলে merge থামবে, পুরনো
          // pack মুছে যাবে না।
          final String msg = e.toString().toLowerCase();
          if (!msg.contains('not found') &&
              !msg.contains('404') &&
              !msg.contains('no such')) {
            throw StateError('আগের pack পড়া যায়নি — merge বন্ধ রাখা হয়েছে, '
                'পুরনো pack অক্ষত আছে। আবার চেষ্টা করো।');
          }
        }
      }
      await _db.storage.from(formulasBucket).uploadBinary(
            path,
            Uint8List.fromList(utf8.encode(jsonEncode(out))),
            fileOptions: const FileOptions(
                upsert: true, contentType: 'application/json'),
          );
      done++;
      final int n = (out['passages'] as List<dynamic>).length;
      lines.add('$path — $nটি passage ✓');
      onProgress?.call(done, packs.length, path);
    }
    } catch (e) {
      throw _multiPackError(e, lines);
    }
    lines.insert(
        0,
        'Passage মোট $totalটি, ${packs.length}টা pack-এ file '
        'storage-এ উঠেছে ✓'
        '${skipped > 0 ? ' ($skippedটি বাদ: passage লেখা নেই)' : ''}');
    return lines;
  }

  /// যেকোনো সূত্র/অনিশ্চিত JSON → file storage। ফেরত: ফলাফলের
  /// লাইনগুলো (কোন pack কোথায় উঠল, কয়টা সূত্র/প্রশ্ন)।
  /// merge=true হলে আগের pack-এর সাথে মিলিয়ে যোগ (একই
  /// অধ্যায়+নাম+সূত্র duplicate নয়); false হলে পুরোপুরি replace।
  Future<List<String>> authorUploadFileStorageJson(
    dynamic decoded, {
    String origin = '',
    bool merge = false,
    void Function(int done, int total, String label)? onProgress,
  }) async {
    // Web-এ session মেয়াদ শেষ থাকলে storage 403 দেয় —
    // আগে refresh করে নেওয়া, না হলে পরিষ্কার বার্তা।
    if (_db.auth.currentSession == null) {
      try {
        await _db.auth.refreshSession();
      } catch (_) {}
    }
    if (_db.auth.currentSession == null) {
      throw StateError('লগইন session নেই/মেয়াদ শেষ — আবার লগইন করে '
          'পরিচালনা থেকে আপলোড করো।');
    }
    final List<String> lines = <String>[];
    // ── hj guide pack: type guide_questions / guide_pack_manifest
    // পরিচালনা → File storage থেকে pack + manifest উঠবে
    // packs/<class>/guide-*.json + packs/guide-manifest.json-এ
    // (Merge OFF = একই path replace)। এই screen শুধু
    // author/manager-ই পায়; guest/ordinary নয়। Pack-এর
    // প্রশ্ন Practice-এ file storage থেকেই দেখাবে, পরে
    // PackMigration budget-এর মধ্যে Firestore questions_new-এ
    // serially তুলবে (pack মোছা নয়, fallback থাকবে)।
    // hj combined: এক ফাইলে manifest + সব pack
    // {type:guide_questions_multi, manifest:{...}, packs:[...]}
    if (decoded is Map &&
        '${decoded['type'] ?? ''}'.trim().toLowerCase() ==
            'guide_questions_multi') {
      final List<dynamic> packs = decoded['packs'] is List
          ? decoded['packs'] as List<dynamic>
          : <dynamic>[];
      if (packs.isEmpty) {
        throw StateError('Guide combined ফাইলে packs[] নেই।');
      }
      final List<String> out = <String>[];
      int done = 0;
      for (final dynamic pack in packs) {
        out.addAll(await authorUploadFileStorageJson(pack,
            origin: origin, merge: merge));
        done++;
        onProgress?.call(done, packs.length + 1, 'guide pack');
      }
      if (decoded['manifest'] is Map) {
        out.addAll(await authorUploadFileStorageJson(decoded['manifest'],
            origin: origin, merge: merge));
      }
      onProgress?.call(packs.length + 1, packs.length + 1, 'guide');
      return <String>[
        'Guide combined: ${packs.length}টা pack file storage-এ উঠেছে ✓',
        ...out,
      ];
    }
    if (decoded is Map &&
        const <String>['guide_questions', 'guide_pack_manifest']
            .contains('${decoded['type'] ?? ''}'.trim().toLowerCase())) {
      final bool isManifest =
          '${decoded['type']}'.trim().toLowerCase() ==
              'guide_pack_manifest';
      String path;
      int count = 0;
      if (isManifest) {
        if (decoded['packs'] is! List ||
            (decoded['packs'] as List<dynamic>).isEmpty) {
          throw StateError(
              'Guide manifest চেনা গেল না (packs[] তালিকা লাগবে)।');
        }
        path = 'packs/guide-manifest.json';
        count = (decoded['packs'] as List<dynamic>).length;
      } else {
        final int c = normalizeClassNo(
            (decoded['classNo'] as num?)?.toInt() ??
                int.tryParse('${decoded['classNo']}') ??
                0);
        final String sub = canonicalSubject('${decoded['subject'] ?? ''}');
        final List<dynamic> qs = decoded['questions'] is List
            ? decoded['questions'] as List<dynamic>
            : <dynamic>[];
        if (c == 0 || sub.isEmpty || qs.isEmpty) {
          throw StateError('Guide pack চেনা গেল না '
              '(classNo + subject + questions[] লাগবে)।');
        }
        // সব প্রশ্নে id+question থাকতেই হবে — অর্ধেক pack নয়।
        for (final dynamic q in qs) {
          if (q is! Map ||
              '${q['id'] ?? ''}'.trim().isEmpty ||
              '${q['question'] ?? q['stem'] ?? ''}'.trim().isEmpty) {
            throw StateError(
                'Guide pack-এর কোনো প্রশ্নে id/question নেই — '
                'পুরো pack বাদ, আগে ঠিক করো।');
          }
        }
        count = qs.length;
        String file = '${decoded['sourceFile'] ?? ''}'.trim();
        if (!file.endsWith('.json') || file.contains('/')) {
          file =
              'guide-$c-${sub.hashCode.abs()}-${'${decoded['chapter'] ?? ''}'.hashCode.abs()}.json';
        }
        if (!file.startsWith('guide-')) file = 'guide-$file';
        path = 'packs/$c/$file';
      }
      onProgress?.call(0, 1, path);
      await _db.storage.from(formulasBucket).uploadBinary(
            path,
            Uint8List.fromList(utf8.encode(jsonEncode(decoded))),
            fileOptions: const FileOptions(
                upsert: true, contentType: 'application/json'),
          );
      _guideManifestCache = null;
      _guideManifestCacheAt = null;
      _fsScopeCache.clear();
      onProgress?.call(1, 1, path);
      return <String>[
        isManifest
            ? 'Guide manifest ($countটা pack) → file storage $path ✓'
            : 'Guide pack $countটা প্রশ্ন → file storage $path ✓ '
                '(Practice-এ দেখাবে; Firestore-এ পরে নিজে উঠবে)',
      ];
    }
    // ── CQ উত্তর pack: শুধু সৃজনশীলের পূর্ণ উত্তর file storage-এ
    // (akter, ২০২৬-১২-২২)। MCQ উত্তর database-এই থাকে।
    // এক ফাইলে অনেক বিষয়ও চলবে (akter, ২০২৬-১২-২৩): ছোট ছোট
    // ১১টা ফাইলের বদলে একটা বড় combined JSON —
    // {type:"cq_answers_multi", packs:[pack, pack, ...]} অথবা
    // সরাসরি [pack, pack, ...] array। প্রতি বিষয়ে আলাদা
    // path-এ ওঠে, merge প্রতি বিষয়ে আলাদাভাবে প্রযোজ্য। ──
    final List<dynamic> cqPacks = cqPacksFromDecoded(decoded);
    if (cqPacks.isNotEmpty) {
      // আগে সব pack যাচাই: একটা ভুল থাকলে কোনোটাই উঠবে না,
      // অর্ধেক উঠে অর্ধেক বাকি থাকবে না।
      final List<({int classNo, String subject, Map<String, String> answers})>
          parsed =
          <({int classNo, String subject, Map<String, String> answers})>[];
      for (final dynamic raw in cqPacks) {
        if (raw is! Map ||
            raw['type'] != 'cq_answers' ||
            raw['answers'] is! Map) {
          throw StateError('CQ উত্তর pack চেনা গেল না (প্রতি pack-এ '
              'type:cq_answers + classNo + subject + answers লাগবে)।');
        }
        final int c = (raw['classNo'] as num?)?.toInt() ??
            int.tryParse('${raw['classNo']}') ??
            0;
        final String sub = canonicalSubject('${raw['subject'] ?? ''}');
        final Map<String, String> answers = parseCqAnswerPack(raw);
        if (!classOptions.contains(normalizeClassNo(c)) ||
            sub.isEmpty ||
            answers.isEmpty) {
          throw StateError('CQ উত্তর pack চেনা গেল না (classNo + subject + '
              'answers লাগবে): $sub');
        }
        parsed.add((
          classNo: normalizeClassNo(c),
          subject: sub,
          answers: answers,
        ));
      }
      final List<String> cqLines = <String>[];
      int totalAnswers = 0;
      try {
      for (int pi = 0; pi < parsed.length; pi++) {
        final ({
          int classNo,
          String subject,
          Map<String, String> answers
        }) pack = parsed[pi];
        final String path = cqAnswerPackPath(pack.classNo, pack.subject);
        onProgress?.call(pi, parsed.length, path);
        Map<String, String> outAnswers = pack.answers;
        if (merge) {
          try {
            final List<int> bytes =
                await _db.storage.from(formulasBucket).download(path);
            final Map<String, String> old =
                parseCqAnswerPack(jsonDecode(utf8.decode(bytes)));
            outAnswers = <String, String>{...old, ...pack.answers};
          } catch (e) {
            final String msg = e.toString().toLowerCase();
            if (!msg.contains('not found') &&
                !msg.contains('404') &&
                !msg.contains('no such')) {
              throw StateError('আগের CQ উত্তর pack পড়া যায়নি — merge বন্ধ, '
                  'পুরনো pack অক্ষত আছে। আবার চেষ্টা করো। ($path)');
            }
          }
        }
        await _db.storage.from(formulasBucket).uploadBinary(
              path,
              Uint8List.fromList(utf8.encode(jsonEncode(<String, dynamic>{
                'type': 'cq_answers',
                'classNo': pack.classNo,
                'subject': pack.subject,
                'version': 1,
                'answers': outAnswers,
              }))),
              fileOptions: const FileOptions(
                  upsert: true, contentType: 'application/json'),
            );
        _cqAnswerCache.remove(path);
        _cqAnswerCacheAt.remove(path);
        // ea: ৬ ঘণ্টা TTL থাকলেও author-এর নিজের upload-এর
        // পর নতুন উত্তর সঙ্গে সঙ্গে আসবে — cache+timestamp মুছো।
        try {
          final SharedPreferences prefs =
              await SharedPreferences.getInstance();
          await removePackCache('cq_answers_$path');
          await prefs.remove('cq_answers_at_$path');
        } catch (_) {}
        totalAnswers += outAnswers.length;
        cqLines
            .add('${pack.subject}: CQ উত্তর ${outAnswers.length}টি → $path ✓');
        onProgress?.call(pi + 1, parsed.length, path);
      }
      } catch (e) {
        throw _multiPackError(e, cqLines);
      }
      if (parsed.length == 1) {
        return <String>[
          'CQ উত্তর $totalAnswersটি → file storage '
              '${cqAnswerPackPath(parsed.single.classNo, parsed.single.subject)} ✓'
        ];
      }
      return <String>[
        'CQ উত্তর মোট $totalAnswersটি, ${parsed.length}টা বিষয়ের pack '
            'file storage-এ উঠেছে ✓',
        ...cqLines,
      ];
    }
    // ── Sample pack (Marks + Sample Question): type
    // english_samples / bangla_samples, packs[] প্রতি
    // class+paper আলাদা samples/ path-এ। Pack-এ
    // subject: 'bangla' থাকলে বাংলা path-এ যাবে, না
    // থাকলে আগের মতোই English (backward compatible)।
    // Merge OFF = replace। Login-এর সঙ্গে সম্পর্ক নেই,
    // শুধু এই file-storage routing। ──
    if (decoded is Map &&
        const <String>['english_samples', 'bangla_samples']
            .contains('${decoded['type'] ?? ''}'.trim().toLowerCase())) {
      final bool banglaPack =
          '${decoded['type'] ?? ''}'.trim().toLowerCase() == 'bangla_samples';
      final List<dynamic> packs = decoded['packs'] is List
          ? decoded['packs'] as List<dynamic>
          : <dynamic>[decoded];
      final List<String> sampleLines = <String>[];
      int sampleSkipped = 0;
      try {
      for (final dynamic raw in packs) {
        if (raw is! Map) {
          sampleSkipped++;
          continue;
        }
        final int c = normalizeClassNo((raw['classNo'] as num?)?.toInt() ??
            int.tryParse('${raw['classNo']}') ??
            0);
        final String paper = '${raw['paper'] ?? ''}'.trim().toLowerCase();
        final String rawSubject =
            '${raw['subject'] ?? ''}'.trim().toLowerCase();
        final String kind =
            (banglaPack || rawSubject == 'bangla' || rawSubject == 'বাংলা')
                ? 'bangla'
                : 'english';
        final String sampleText = '${raw['sampleText'] ?? ''}'.trim();
        if (c == 0 ||
            !const <String>['1st', '2nd', 'admission'].contains(paper) ||
            sampleText.isEmpty) {
          sampleSkipped++;
          continue;
        }
        final String path = samplePackPathFor(kind, c, paper);
        await _db.storage.from(formulasBucket).uploadBinary(
              path,
              Uint8List.fromList(utf8.encode(jsonEncode(<String, dynamic>{
                'type': '${kind}_sample',
                'classNo': c,
                'subject': kind,
                'paper': paper,
                'title': '${raw['title'] ?? ''}',
                'source': '${raw['source'] ?? ''}',
                'sampleText': sampleText,
              }))),
              fileOptions: const FileOptions(
                  upsert: true, contentType: 'application/json'),
            );
        sampleLines.add('$path ✓');
      }
      } catch (e) {
        throw _multiPackError(e, sampleLines);
      }
      if (sampleLines.isEmpty) {
        throw StateError('Sample pack চেনা গেল না '
            '(packs[]-এ classNo + paper + sampleText লাগবে; '
            '$sampleSkippedটা বাদ গেছে)।');
      }
      return <String>[
        'Sample ${sampleLines.length}টা pack file storage-এ উঠেছে'
            '${sampleSkipped > 0 ? ' ($sampleSkippedটা বাদ: classNo/paper/sampleText নেই)' : ' ✓'}',
        ...sampleLines,
      ];
    }
    // ── Grammar rules pack: type দেখেই চেনা, প্রশ্ন import নয়। ──
    if (decoded is Map &&
        '${decoded['type'] ?? ''}'.trim().toLowerCase() == 'grammar_rules') {
      return _authorUploadGrammarRulesJson(decoded,
          merge: merge, onProgress: onProgress);
    }
    // ── Passage pack আগে: ভেতরে questions থাকলেও এটা প্রশ্ন
    // import নয়, file storage-এর passage pack। ──
    if (_looksPassageJson(decoded)) {
      return _authorUploadPassageJson(decoded,
          merge: merge, onProgress: onProgress);
    }
    // ── অনিশ্চিত প্রশ্ন কিনা আগে দেখা ──
    List<Map<String, dynamic>> questionEntries = <Map<String, dynamic>>[];
    bool looksFormula = false;
    if (decoded is Map) {
      if (decoded['chapters'] is List ||
          decoded['formulas'] is List ||
          decoded['packs'] is List ||
          decoded['type'] == 'formulas') {
        looksFormula = true;
      } else if (decoded['questions'] is List) {
        questionEntries = (decoded['questions'] as List<dynamic>)
            .whereType<Map>()
            .map((Map e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } else if (decoded is List) {
      final List<Map<String, dynamic>> maps = decoded
          .whereType<Map>()
          .map((Map e) => Map<String, dynamic>.from(e))
          .toList();
      if (maps.any((Map<String, dynamic> e) =>
          e['chapters'] is List || e['formula'] != null)) {
        looksFormula = true;
      } else {
        questionEntries = maps;
      }
    }
    if (!looksFormula && questionEntries.isNotEmpty) {
      final bool fileUncertain = origin.toLowerCase().contains('uncertain');
      final List<Map<String, dynamic>> uncertain = questionEntries
          .where((Map<String, dynamic> e) => fileUncertain || isUncertainRaw(e))
          .toList();
      final int certain = questionEntries.length - uncertain.length;
      if (uncertain.isEmpty) {
        throw StateError(
            'এগুলো নিশ্চিত প্রশ্ন — প্রশ্ন import (JSON) দিয়ে দাও, '
            'file storage-এ নয়।');
      }
      final int n = await authorImportUncertainRaw(uncertain, origin: origin);
      lines.add('অনিশ্চিত প্রশ্ন $nটি → examelia-uncertain '
          'bucket (class+subject chunk) ✓');
      if (certain > 0) {
        lines.add('নিশ্চিত প্রশ্ন $certainটি এখানে ওঠেনি — '
            'সেগুলো প্রশ্ন import দিয়ে দাও।');
      }
      return lines;
    }
    if (!looksFormula) {
      throw StateError('সূত্র বা অনিশ্চিত প্রশ্নের JSON চেনা গেল না। সূত্রের '
          'JSON-এ formulas/chapters থাকতে হবে।');
    }

    // ── সূত্র: class+subject pack-এ ভাগ ──
    // key: classNo|subject → pack map (chapters তালিকা সহ)
    final Map<String, Map<String, dynamic>> packs =
        <String, Map<String, dynamic>>{};
    int totalFormulas = 0;
    int skipped = 0;

    void addFormula(int classNo, String subject, String chapter,
        Map<dynamic, dynamic> raw) {
      final int c = normalizeClassNo(classNo);
      final String sub = formulaSubjectFor(c, subject);
      final Map<String, dynamic> f = _normalizeFormula(raw);
      if (!const <int>[6, 7, 8, 9, 11, 13].contains(c) ||
          sub.isEmpty ||
          (f['formula'] as String).isEmpty) {
        skipped++;
        return;
      }
      final Map<String, dynamic> pack = packs.putIfAbsent(
          '$c|$sub',
          () => <String, dynamic>{
                'classNo': c,
                'subject': sub,
                'version': 2,
                'chapters': <Map<String, dynamic>>[],
              });
      final List<Map<String, dynamic>> chapters =
          pack['chapters'] as List<Map<String, dynamic>>;
      final String chName = chapter.trim().isEmpty ? 'সাধারণ' : chapter.trim();
      Map<String, dynamic>? ch;
      for (final Map<String, dynamic> e in chapters) {
        if (e['chapter'] == chName) ch = e;
      }
      ch ??= <String, dynamic>{
        'chapter': chName,
        'formulas': <Map<String, dynamic>>[],
      };
      if (!chapters.contains(ch)) chapters.add(ch);
      (ch['formulas'] as List<Map<String, dynamic>>).add(f);
      totalFormulas++;
    }

    void addPack(Map<dynamic, dynamic> pack) {
      final int c = (pack['classNo'] as num?)?.toInt() ??
          int.tryParse('${pack['classNo']}') ??
          0;
      final String sub = (pack['subject'] ?? '').toString();
      for (final dynamic ch
          in (pack['chapters'] as List<dynamic>? ?? <dynamic>[])) {
        if (ch is! Map) continue;
        for (final dynamic f
            in (ch['formulas'] as List<dynamic>? ?? <dynamic>[])) {
          if (f is Map) {
            addFormula(c, sub, (ch['chapter'] ?? '').toString(), f);
          }
        }
      }
    }

    void addEntries(List<dynamic> entries) {
      for (final dynamic e in entries) {
        if (e is! Map) continue;
        if (e['chapters'] is List) {
          addPack(e);
        } else {
          addFormula(
            (e['classNo'] as num?)?.toInt() ??
                int.tryParse('${e['classNo']}') ??
                0,
            (e['subject'] ?? '').toString(),
            (e['chapter'] ?? '').toString(),
            e,
          );
        }
      }
    }

    if (decoded is Map && decoded['chapters'] is List) {
      addPack(decoded);
    } else if (decoded is Map && decoded['packs'] is List) {
      addEntries(decoded['packs'] as List<dynamic>);
    } else if (decoded is Map && decoded['formulas'] is List) {
      addEntries(decoded['formulas'] as List<dynamic>);
    } else if (decoded is List) {
      addEntries(decoded);
    }
    if (packs.isEmpty) {
      throw StateError(
          'কোনো সূত্র পাওয়া গেল না (class 6/7/8/SSC/HSC/Admission '
          '+ subject + formula লাগবে)।');
    }

    int done = 0;
    try {
    for (final Map<String, dynamic> pack in packs.values) {
      final int c = pack['classNo'] as int;
      final String sub = pack['subject'] as String;
      // ASCII slug key — বাংলা subject নামে InvalidKey হতো।
      final String path = formulaPackPath(c, sub);
      onProgress?.call(done, packs.length, path);
      Map<String, dynamic> out = pack;
      if (merge) {
        // আগের pack থাকলে মিলিয়ে যোগ — পুরনো সূত্র হারাবে না।
        try {
          final List<int> bytes =
              await _db.storage.from(formulasBucket).download(path);
          final dynamic old = jsonDecode(utf8.decode(bytes));
          if (old is Map && old['chapters'] is List) {
            final Map<String, Map<String, dynamic>> mergedPacks =
                <String, Map<String, dynamic>>{};
            // পুরনোটা আগে বসিয়ে নতুনটা মেলানো: একই
            // অধ্যায়+নাম+সূত্র থাকলে নতুনটাই থাকবে।
            final List<Map<String, dynamic>> chapters =
                <Map<String, dynamic>>[];
            void mergeChapter(
                String name, List<Map<String, dynamic>> formulas) {
              Map<String, dynamic>? ch;
              for (final Map<String, dynamic> e in chapters) {
                if (e['chapter'] == name) ch = e;
              }
              ch ??= <String, dynamic>{
                'chapter': name,
                'formulas': <Map<String, dynamic>>[],
              };
              if (!chapters.contains(ch)) chapters.add(ch);
              final List<Map<String, dynamic>> list =
                  ch['formulas'] as List<Map<String, dynamic>>;
              for (final Map<String, dynamic> f in formulas) {
                // Merge key: chapter + title — একই অধ্যায়ে
                // একই নামের সূত্র নতুনটা দিয়ে replace (আগে
                // formula-ও মিলতে হতো বলে বদলানো সূত্রের
                // পুরনোটা থেকে duplicate হতো)। খালি title
                // কখনো match নয়।
                final String t = '${f['title'] ?? ''}'.trim();
                if (t.isNotEmpty) {
                  list.removeWhere((Map<String, dynamic> e) =>
                      '${e['title'] ?? ''}'.trim() == t);
                }
                list.add(f);
              }
            }

            for (final dynamic ch in old['chapters'] as List<dynamic>) {
              if (ch is Map) {
                mergeChapter(
                  (ch['chapter'] ?? '').toString(),
                  (ch['formulas'] as List<dynamic>? ?? <dynamic>[])
                      .whereType<Map>()
                      .map((Map e) => _normalizeFormula(e))
                      .where((Map<String, dynamic> e) =>
                          (e['formula'] as String).isNotEmpty)
                      .toList(),
                );
              }
            }
            for (final Map<String, dynamic> ch
                in pack['chapters'] as List<Map<String, dynamic>>) {
              mergeChapter(ch['chapter'] as String,
                  ch['formulas'] as List<Map<String, dynamic>>);
            }
            mergedPacks[path] = <String, dynamic>{
              'classNo': c,
              'subject': sub,
              'version': (((old['version'] as num?)?.toInt() ?? 1) + 1),
              'chapters': chapters,
            };
            out = mergedPacks[path]!;
          }
        } catch (e) {
          // শুধু সত্যিই আগের pack না থাকলেই নতুন করে উঠবে;
          // network/permission/corrupt হলে merge থামবে, পুরনো
          // pack মুছে যাবে না।
          final String msg = e.toString().toLowerCase();
          if (!msg.contains('not found') &&
              !msg.contains('404') &&
              !msg.contains('no such')) {
            throw StateError('আগের pack পড়া যায়নি — merge বন্ধ রাখা হয়েছে, '
                'পুরনো pack অক্ষত আছে। আবার চেষ্টা করো।');
          }
        }
      }
      await _db.storage.from(formulasBucket).uploadBinary(
            path,
            Uint8List.fromList(utf8.encode(jsonEncode(out))),
            fileOptions: const FileOptions(
                upsert: true, contentType: 'application/json'),
          );
      done++;
      final int n = (out['chapters'] as List<dynamic>).fold<int>(
          0,
          (int a, dynamic ch) =>
              a + ((ch as Map)['formulas'] as List<dynamic>).length);
      lines.add('$path — $nটি সূত্র ✓');
      onProgress?.call(done, packs.length, path);
    }
    } catch (e) {
      throw _multiPackError(e, lines);
    }
    lines.insert(
        0,
        'সূত্র মোট $totalFormulasটি, ${packs.length}টা pack-এ ভাগ হয়ে '
        'examelia-formulas bucket-এ উঠেছে ✓'
        '${skipped > 0 ? ' ($skippedটি বাদ: class/subject/formula নেই)' : ''}');
    return lines;
  }

  /// পরিচালনা থেকে একটা সূত্র edit করে পুরো pack file storage-এ
  /// আবার তোলে (upsert)। শুধু author policy-তে চলবে।
  Future<void> authorSaveFormulaPack(
      int classNo, String subject, Map<String, dynamic> pack) async {
    // Edit/Delete/Restore save (akter, ২০২৬-১২-২৯): আগে
    // session refresh না করে সরাসরি upload হতো — access
    // token-এর মেয়াদ শেষ থাকলে storage JWT expired দিয়ে
    // reject করত, আর friendlyAuthError সেটাকে ভুল করে
    // "Wrong or expired code" দেখাত, save হতো না। এখন
    // periodic edit-এর মতোই আগে session নিশ্চিত/refresh,
    // auth error হলে একবার force-refresh করে আবার চেষ্টা।
    // Author-এর কোনো code লাগে না; server policy-ই যাচাই।
    try {
      await _authorSaveFormulaPackInner(classNo, subject, pack);
    } catch (e) {
      // DL code থাকলে সেটাই; নাহলে type-সহ UNEXPECTED —
      // pre-upload ধাপ (session/encode/path) থেকেও generic
      // error বেরোবে না (cn, ২০২৬-১২-২৯)।
      if ('$e'.contains('DL-FORMULA-')) rethrow;
      String snippet = '$e'.contains('OutOfMemoryError')
          ? 'OutOfMemoryError'
          : '${e.runtimeType}: $e'.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (snippet.length > 140) snippet = '${snippet.substring(0, 140)}…';
      throw StateError('DL-FORMULA-UNEXPECTED: $snippet');
    }
  }

  Future<void> _authorSaveFormulaPackInner(
      int classNo, String subject, Map<String, dynamic> pack) async {
    if (!isAuthor) {
      throw StateError('DL-FORMULA-NOTAUTHOR');
    }
    if (!await _ensurePackSession()) {
      throw StateError('DL-FORMULA-SESSION');
    }
    final Uint8List bytes = Uint8List.fromList(utf8.encode(jsonEncode(pack)));
    Future<void> upload() => _db.storage
        .from(formulasBucket)
        .uploadBinary(
          formulaPackPath(classNo, subject),
          bytes,
          fileOptions:
              const FileOptions(upsert: true, contentType: 'application/json'),
        )
        .timeout(const Duration(seconds: 30));
    try {
      await upload();
    } catch (e) {
      final String msg = e.toString().toLowerCase();
      final bool authish = msg.contains('jwt') ||
          msg.contains('token') ||
          msg.contains('unauthorized') ||
          msg.contains('401') ||
          msg.contains('403');
      if (!authish) {
        throw StateError('DL-FORMULA-SAVE: $e');
      }
      if (!await _ensurePackSession(forceRefresh: true)) {
        throw StateError('DL-FORMULA-SESSION');
      }
      try {
        await upload();
      } catch (e2) {
        // দ্বিতীয় চেষ্টার raw StorageException সরাসরি UI-তে
        // গেলে friendlyAuthError ভুল শাখায় পড়তে পারে
        // (akter, ২০২৬-১২-২৯: ck-তেও "Wrong or expired
        // code") — সবসময় DL-FORMULA-SAVE মোড়কে, আসল
        // status-সহ, যাতে screenshot-এই কারণ বোঝা যায়।
        throw StateError('DL-FORMULA-SAVE: $e2');
      }
    }
  }

  /// Supabase storage ব্যবহার (database + file storage)।
  /// RPC না থাকলে null — UI তখন SQL setup-এর কথা বলবে,
  /// ভুয়া সংখ্যা দেখাবে না।
  Future<Map<String, dynamic>?> authorStorageUsage() async {
    try {
      final dynamic res = await _db
          .rpc<dynamic>('examelia_storage_usage')
          .timeout(const Duration(seconds: 20));
      if (res is List && res.isNotEmpty) {
        return Map<String, dynamic>.from(res.first as Map);
      }
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (_) {
      return null;
    }
    return null;
  }

  Question questionFromRowPublic(Map<String, dynamic> r) => _questionFromRow(r);

  Future<void> authorUpsertQuestion(Question q, bool published) async {
    // gb: চিত্র-ত্রুটিপূর্ণ প্রশ্ন publish করা যাবে না — আগে
    // আসল [figure:…] বসিয়ে ঠিক করতে হবে। Draft/unpublished
    // সেভ আগের মতোই চলবে।
    if (published && questionHasDefectiveFigure(q)) {
      throw StateError(
          'চিত্র-ত্রুটিপূর্ণ প্রশ্ন publish হবে না — আগে আসল চিত্র বসাও');
    }
    // Unpublish = is_deleted-ও true: শুধু unpublished থাকলে
    // কিছু query-তে (pack/sync) খসড়া হিসেবে থেকে যেত।
    // লুকানো তালিকা (is_deleted OR unpublished) তবু দেখায়,
    // republish-এ is_deleted=false হয়ে ফিরে আসে।
    while (true) {
      try {
        final List<dynamic> written = await _db
            .from('questions')
            .upsert(questionToRow(q,
                published: published, deleted: !published))
            .select('id')
            .timeout(const Duration(seconds: 20));
        final bool ok = written.any((dynamic r) =>
            (r as Map)['id'].toString() == remapQuestionId(q.id));
        if (!ok) {
          throw StateError(
              'authorUpsertQuestion: server did not write ${q.id}');
        }
        break;
      } catch (e) {
        // SQL চালানোর আগে column নেই: flag বসিয়ে column
        // ছাড়া আবার — প্রশ্নটা উঠবে। অন্য error হলে throw।
        if (!_subColMissing && isSubChapterColumnMissingError(e)) {
          _subColMissing = true;
        } else if (!_explColMissing && _isExplColMissingError(e)) {
          _explColMissing = true;
        } else if (!_passageColMissing && _isPassageColMissingError(e)) {
          _passageColMissing = true;
        } else {
          rethrow;
        }
      }
    }
    if (published) {
      // eg: republish — local tombstone সরাও (server-এ
      // questionToRow is_deleted=false পাঠিয়েছে, tombstone
      // view থেকেও সরে যাবে), নাহলে merge-এই মুছত।
      await Store.instance.clearTombstoneIds(<String>{q.id});
      await Store.instance
          .mergeRemotePack(<Question>[q], Store.instance.tombstoneIds);
    } else {
      await Store.instance.removeRemoteQuestions(<String>{q.id});
    }
  }

  Future<void> authorSetPublished(String id, bool published) async {
    // gb: চিত্র-ত্রুটিপূর্ণ প্রশ্ন কোনো পথেই publish নয়
    // (red alert, পরিচালনা toggle — সব caller-এর জন্য
    // root guard; publish বিরল, একটা ছোট query চলবে)।
    if (published) {
      final dynamic row = await _db
          .from('questions')
          .select('stem,options,type')
          .eq('id', id)
          .maybeSingle()
          .timeout(const Duration(seconds: 20));
      if (row is Map) {
        final dynamic rawOpts = row['options'];
        final List<String> opts = rawOpts is List
            ? rawOpts.map((dynamic e) => e.toString()).toList()
            : const <String>[];
        if ((row['type'] ?? '').toString() != 'passage' &&
            defectiveFigureInText((row['stem'] ?? '').toString(), opts)) {
          throw StateError(
              'চিত্র-ত্রুটিপূর্ণ প্রশ্ন publish হবে না — আগে আসল চিত্র বসাও');
        }
      }
    }
    // eg: republish-এ is_deleted=false-ও (tombstone view
    // is_deleted=true থেকে — শুধু publish করলে tombstone
    // থেকে গিয়ে প্রশ্ন আবার মুছে যেত)। Row সত্যিই বদলেছে
    // কিনা select id দিয়ে যাচাই, না হলে throw (ভুয়া সফল নয়)।
    final List<dynamic> updated = await _db
        .from('questions')
        .update(<String, dynamic>{
          'is_published': published,
          // Unpublish-এ is_deleted=true-ও (লুকানো তালিকায়
          // তবু থাকবে: is_deleted OR unpublished query);
          // republish-এ দুটোই ফিরে আসে।
          'is_deleted': !published,
        })
        .eq('id', id)
        .select('id')
        .timeout(const Duration(seconds: 20));
    if (updated.isEmpty) {
      throw StateError('authorSetPublished: no row updated for $id');
    }
    if (published) {
      await Store.instance.clearTombstoneIds(<String>{id});
    }
    if (!published) {
      await Store.instance.removeRemoteQuestions(<String>{id});
    } else {
      unawaited(refreshQuestions(force: true));
    }
  }

  Future<void> authorDeleteQuestion(String id) async {
    // পরিচালনা delete (akter, ২০২৬-১২-২৪): server-এ
    // is_deleted + unpublished — সব user-এর তালিকা থেকেই
    // সরবে। আগে শুধু partial upsert ছিল: not-null column
    // থাকলে সেটা fail করতে পারত। এখন আগে update, row
    // সত্যিই বদলেছে কিনা select দিয়ে যাচাই; row না থাকলে
    // (built-in প্রশ্ন) tombstone upsert।
    final List<dynamic> updated = await _db
        .from('questions')
        .update(<String, dynamic>{
          'is_published': false,
          'is_deleted': true,
        })
        .eq('id', id)
        .select('id')
        .timeout(const Duration(seconds: 20));
    if (updated.isEmpty) {
      await _db.from('questions').upsert(<String, dynamic>{
        'id': id,
        'is_published': false,
        'is_deleted': true,
      }).timeout(const Duration(seconds: 20));
    }
    await Store.instance.removeRemoteQuestions(<String>{id});
    await Store.instance.deleteQuestion(id);
  }

  /// পরিচালনা multi-select delete (akter, ২০২৬-১২-২৯):
  /// বাছাই করা সব প্রশ্ন একসঙ্গে server-এ is_deleted +
  /// unpublished; built-in (row নেই) হলে tombstone upsert।
  Future<void> authorDeleteQuestions(List<String> ids) async {
    final List<String> all = ids.toSet().toList();
    for (int i = 0; i < all.length; i += 100) {
      final List<String> chunk =
          all.sublist(i, i + 100 > all.length ? all.length : i + 100);
      final List<dynamic> updated = await _db
          .from('questions')
          .update(<String, dynamic>{
            'is_published': false,
            'is_deleted': true,
          })
          .inFilter('id', chunk)
          .select('id')
          .timeout(const Duration(seconds: 30));
      final Set<String> done = updated
          .map((dynamic r) => (r as Map)['id'].toString())
          .toSet();
      final List<String> missing =
          chunk.where((String id) => !done.contains(id)).toList();
      if (missing.isNotEmpty) {
        await _db.from('questions').upsert(<Map<String, dynamic>>[
          for (final String id in missing)
            <String, dynamic>{
              'id': id,
              'is_published': false,
              'is_deleted': true,
            },
        ]).timeout(const Duration(seconds: 30));
      }
    }
    await Store.instance.removeRemoteQuestions(all.toSet());
    for (final String id in all) {
      await Store.instance.deleteQuestion(id);
    }
  }

  /// একটা chunk upsert: ৩বার retry; তবু ব্যর্থ হলে অর্ধেক অর্ধেক
  /// ভেঙে চেষ্টা — একটা খারাপ row থাকলে শুধু সেটাই বাদ যাবে,
  /// বাকি সব উঠবে। ফেরত: (উঠেছে, বাদ যাওয়া প্রশ্ন, শেষ error)।
  Future<(int, List<Question>, Object?)> _upsertPart(
    List<Question> part, {
    void Function(int uploadedInPart)? onUploaded,
  }) async {
    // passage_id mixed batch: জানা linkage-ওয়ালা row-তে key
    // থাকে, unknown-এ থাকে না। এক batch-এ মিশলে PostgREST
    // key-ছাড়া row-তে NULL বসায় (linkage মুছে যাওয়া /
    // NOT NULL fail)। তাই key-থাকা/না-থাকা আলাদা batch —
    // unknown-এর linkage server-এ যেমন আছে তেমনই থাকে।
    if (!_passageColMissing && part.length > 1) {
      final List<Question> known = part
          .where((Question q) => q.passageId != kUnknownPassageId)
          .toList();
      if (known.isNotEmpty && known.length < part.length) {
        final List<Question> unknown = part
            .where((Question q) => q.passageId == kUnknownPassageId)
            .toList();
        final (int upA, List<Question> failA, Object? errA) =
            await _upsertPart(known, onUploaded: onUploaded);
        final (int upB, List<Question> failB, Object? errB) =
            await _upsertPart(unknown, onUploaded: onUploaded);
        return (upA + upB, <Question>[...failA, ...failB], errB ?? errA);
      }
    }
    Object? err;
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final List<dynamic> written = await _db
            .from('questions')
            .upsert(part.map((Question q) => questionToRow(q)).toList())
            .select('id')
            .timeout(const Duration(seconds: 30));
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
        // উপ-অধ্যায় SQL চালানোর আগে column নেই: flag বসিয়ে
        // একই part tag ছাড়া আবার — import আটকাবে না।
        // Column-missing retry আসল attempt খায় না (attempt--):
        // তিনটা column-ই missing থাকলে আগের code-এ retry
        // budget শেষ হয়ে আসল চেষ্টাই হতো না। Flag একবারই
        // বসে, তাই loop অসীম নয়।
        if (!_subColMissing && isSubChapterColumnMissingError(e)) {
          _subColMissing = true;
          attempt--;
          continue;
        }
        if (!_explColMissing && _isExplColMissingError(e)) {
          _explColMissing = true;
          attempt--;
          continue;
        }
        if (!_passageColMissing && _isPassageColMissingError(e)) {
          _passageColMissing = true;
          attempt--;
          continue;
        }
        final String low = e.toString().toLowerCase();
        // স্থায়ী error (RLS/অজানা column): সব row-তেই একই
        // হবে — অর্ধেক ভেঙে recursive retry করে শুধু সময়
        // নষ্ট, সঙ্গে সঙ্গে ফেরত।
        if (low.contains('42501') ||
            low.contains('row-level security') ||
            low.contains('pgrst204') ||
            low.contains('42703')) {
          return (0, part, err);
        }
        // Timeout/network হলে একই part-ই আবার চেষ্টা; অর্ধেক ভেঙে
        // গেলে ধীর network-এ সময় বহুগুণ বেড়ে percent আটকে থাকে।
        final bool transient = e is TimeoutException ||
            low.contains('timeout') ||
            low.contains('socket') ||
            low.contains('network') ||
            low.contains('502') ||
            low.contains('503') ||
            low.contains('504') ||
            low.contains('429');
        if (!transient) break;
        if (attempt < 2) {
          await Future<void>.delayed(
              Duration(milliseconds: 800 * (attempt + 1)));
        } else {
          // শুধু এই batch-টাই বাদ; retry বাটনে এগুলোই আবার উঠবে।
          return (0, part, err);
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
    bool mergeLocal = true,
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
    final List<Question> okAll = <Question>[];
    Object? lastError;
    const int chunk = 100; // ব্যর্থ হলে _upsertPart নিজেই অর্ধেক করে retry করে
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
      if (mergeLocal) {
        final Set<String> failIds =
            fail.map((Question q) => remapQuestionId(q.id)).toSet();
        okAll.addAll(unique
            .sublist(start, end)
            .where((Question q) => !failIds.contains(remapQuestionId(q.id))));
      }
      // UI যেন জমে না যায়।
      await Future<void>.delayed(Duration.zero);
    }
    if (mergeLocal && okAll.isNotEmpty) {
      // প্রতি chunk-এ নয়, batch শেষে একবার; import আটকায় না।
      // eg: re-import/republish-এ local tombstone আগে সরাও।
      unawaited(Store.instance
          .clearTombstoneIds(okAll.map((Question q) => q.id).toSet())
          .then((_) => Store.instance.mergeRemotePack(
              okAll, Store.instance.tombstoneIds,
              persist: false))
          .then((_) {}, onError: (Object _) {}));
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

  /// Notice (akter 2026-12-29): পরিচালনা থেকে লেখা, সময়ের
  /// মধ্যে Home-এ সবার বড় করে। আসল অধিকার server RLS:
  /// লেখা/বদল/মোছা শুধু is_author(), পড়া সময়ের মধ্যে সবাই।
  /// Table/SQL না থাকলে খালি — Home আটকাবে না।
  Future<List<Map<String, dynamic>>> activeNotices() async {
    try {
      final String now = DateTime.now().toUtc().toIso8601String();
      final List<dynamic> rows = await _db
          .from('app_notices')
          .select('id,body,starts_at,ends_at')
          .lte('starts_at', now)
          .gte('ends_at', now)
          .order('starts_at', ascending: false)
          .limit(5)
          .timeout(const Duration(seconds: 10));
      return rows
          .map((dynamic r) => Map<String, dynamic>.from(r as Map))
          .toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  Future<List<Map<String, dynamic>>> authorNotices() async {
    final List<dynamic> rows = await _db
        .from('app_notices')
        .select('id,body,starts_at,ends_at,created_at')
        .order('starts_at', ascending: false)
        .limit(50)
        .timeout(const Duration(seconds: 20));
    return rows
        .map((dynamic r) => Map<String, dynamic>.from(r as Map))
        .toList();
  }

  Future<void> authorSaveNotice(
      {String? id,
      required String body,
      required DateTime startsAt,
      required DateTime endsAt}) async {
    final Map<String, dynamic> row = <String, dynamic>{
      'body': body.trim(),
      'starts_at': startsAt.toUtc().toIso8601String(),
      'ends_at': endsAt.toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    // Select দিয়ে যাচাই + timeout: RLS-এ চুপচাপ 0 row
    // বদলালে ভুয়া সফল দেখাত।
    if (id == null || id.isEmpty) {
      final List<dynamic> inserted = await _db
          .from('app_notices')
          .insert(row)
          .select('id')
          .timeout(const Duration(seconds: 20));
      if (inserted.isEmpty) {
        throw StateError('authorSaveNotice: insert wrote no row');
      }
    } else {
      final List<dynamic> updated = await _db
          .from('app_notices')
          .update(row)
          .eq('id', id)
          .select('id')
          .timeout(const Duration(seconds: 20));
      if (updated.isEmpty) {
        throw StateError('authorSaveNotice: no row updated for $id');
      }
    }
  }

  Future<void> authorDeleteNotice(String id) async {
    final List<dynamic> deleted = await _db
        .from('app_notices')
        .delete()
        .eq('id', id)
        .select('id')
        .timeout(const Duration(seconds: 20));
    if (deleted.isEmpty) {
      throw StateError('authorDeleteNotice: no row deleted for $id');
    }
  }

  Future<List<Map<String, dynamic>>> authorUsers() async {
    // Pagination: 500-র বেশি user থাকলে বাকিরা তালিকাতেই
    // আসত না। created_at tie-তে page সীমানায় duplicate/
    // missing এড়াতে id-ও order-এ।
    final List<dynamic> rows = <dynamic>[];
    for (int from = 0;; from += 500) {
      final List<dynamic> page = await _db
          .from('profiles')
          .select('id,email,name,username,created_at')
          .order('created_at', ascending: false)
          .order('id')
          .range(from, from + 499)
          .timeout(const Duration(seconds: 20));
      rows.addAll(page);
      if (page.length < 500) break;
    }
    final List<dynamic> authorRows = <dynamic>[];
    // hd: is_owner column hd.sql-এর পর আসে; তার আগে select
    // ব্যর্থ হলে পুরনো select-এই ফিরে যাওয়া (তালিকা ভাঙবে না)।
    bool ownerReady = true;
    try {
      for (int from = 0;; from += 500) {
        final List<dynamic> page = await _db
            .from('authors')
            .select('user_id,is_owner')
            .order('user_id')
            .range(from, from + 499)
            .timeout(const Duration(seconds: 20));
        authorRows.addAll(page);
        if (page.length < 500) break;
      }
    } catch (_) {
      ownerReady = false;
      authorRows.clear();
      for (int from = 0;; from += 500) {
        final List<dynamic> page = await _db
            .from('authors')
            .select('user_id')
            .order('user_id')
            .range(from, from + 499)
            .timeout(const Duration(seconds: 20));
        authorRows.addAll(page);
        if (page.length < 500) break;
      }
    }
    final Set<String> authorIds =
        authorRows.map((dynamic r) => (r as Map)['user_id'].toString()).toSet();
    final Set<String> ownerIds = <String>{
      for (final dynamic r in authorRows)
        if ((r as Map)['is_owner'] == true) r['user_id'].toString(),
    };
    // er: Premium অবস্থা (পরিচালনার user তালিকার toggle)।
    // Premium SQL চালানো না থাকলে তালিকা ভাঙবে না — premium
    // সবাই false + premium_ready false, UI তখন SQL-এর কথা বলবে।
    final Set<String> premiumFormulaIds = <String>{};
    final Set<String> premiumGrammarIds = <String>{};
    final Set<String> premiumScreenshotIds = <String>{};
    bool premiumReady = true;
    try {
      for (int from = 0;; from += 500) {
        final List<dynamic> page = await _db
            .from('examelia_premium_users')
            .select('user_id,is_premium,premium_formula,premium_grammar,premium_screenshot')
            .order('user_id')
            .range(from, from + 499)
            .timeout(const Duration(seconds: 20));
        for (final dynamic r in page) {
          final Map<dynamic, dynamic> m = r as Map<dynamic, dynamic>;
          // feature-wise toggle (akter): সূত্র আর Grammar Note
          // আলাদা আলাদা; পুরনো is_premium থাকলে দুটোই ধরা হয়।
          if (m['is_premium'] == true || m['premium_formula'] == true) {
            premiumFormulaIds.add(m['user_id'].toString());
          }
          if (m['is_premium'] == true || m['premium_grammar'] == true) {
            premiumGrammarIds.add(m['user_id'].toString());
          }
          if (m['premium_screenshot'] == true) {
            premiumScreenshotIds.add(m['user_id'].toString());
          }
        }
        if (page.length < 500) break;
      }
    } catch (_) {
      premiumReady = false;
    }
    return rows.map((dynamic r) {
      final Map<String, dynamic> m = Map<String, dynamic>.from(r as Map);
      final bool isAuthorRow = authorIds.contains(m['id'].toString());
      m['is_author'] = isAuthorRow;
      m['is_owner'] = ownerIds.contains(m['id'].toString());
      m['owner_ready'] = ownerReady;
      // hd: পরিচালক/মালিকের Premium auto-ON — তালিকায় সব
      // toggle ON দেখাবে, server-এও hd.sql একই নিয়ম রাখে।
      m['premium_formula'] = isAuthorRow ||
          premiumFormulaIds.contains(m['id'].toString());
      m['premium_grammar'] = isAuthorRow ||
          premiumGrammarIds.contains(m['id'].toString());
      m['premium_screenshot'] = isAuthorRow ||
          premiumScreenshotIds.contains(m['id'].toString());
      m['is_premium'] =
          m['premium_formula'] == true || m['premium_grammar'] == true;
      m['premium_ready'] = premiumReady;
      return m;
    }).toList();
  }

  /// er: পরিচালনা থেকে user-wise Premium toggle। আসল যাচাই
  /// server-এ (RPC-তে is_author) — সাধারণ user এই RPC ডাকলেও
  /// নিজেকে premium করতে পারবে না, টেবিলেও সরাসরি লেখা বন্ধ।
  /// feature: 'formula' (পুরো-বিষয় সূত্র) বা 'grammar'
  /// (সব-অধ্যায় Grammar Note) — আলাদা আলাদা toggle।
  Future<void> authorSetPremium(
      String userId, String feature, bool premium) async {
    await _db
        .rpc<dynamic>('examelia_author_set_premium',
            params: <String, dynamic>{
              'p_user_id': userId,
              'p_premium': premium,
              'p_feature': feature,
            })
        .timeout(const Duration(seconds: 20));
  }

  Future<void> authorSetAuthor(String userId, bool makeAuthor) async {
    await _db
        .rpc<dynamic>('set_author', params: <String, dynamic>{
          'target_user': userId,
          'make_author': makeAuthor,
        })
        .timeout(const Duration(seconds: 20));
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

  /// লেখক-বইয়ের নাম (অক্ষরপত্র / মাহবুবুর রহমান) থাকলে textbook
  /// সারির পাশে দেখায় — ওই বই-ই এই বিষয়ের textbook।
  String bookLabel = '';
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
  return hint.isEmpty
      ? 'কিছু একটা সমস্যা হয়েছে — আবার চেষ্টা করো।'
      : hint.trim();
}

/// নতুন password-এর নিয়ম submit-এর আগেই যাচাই: server
/// (Supabase) সহজ password নেয় না — UI ৬ অক্ষর বললে user
/// ঠিকমতো দিয়েও fail হতো (login audit, ২০২৬-১২-২৩)।
/// নিয়ম না মিললে Bengali কারণ, মিললে null।
/// eg: email/code এক জায়গায় normalize — paste-এ space/case
/// থাকলেও login/signup/reset একইভাবে চলবে।
String normalizeAuthEmail(String email) => email.trim().toLowerCase();
String normalizeAuthCode(String code) =>
    code.replaceAll(RegExp(r'\s'), '');

/// eg: username-এর একটাই নিয়ম সব জায়গায় (signup/Google/
/// profile বদল) — service-এই যাচাই, UI বাদ দিলেও চলবে না।
String? usernamePolicyError(String username) {
  final String name = username.trim();
  final bool en = Store.instance.language == 'en';
  if (name.length < 3) {
    return en
        ? 'Username must be at least 3 characters'
        : 'Username কমপক্ষে ৩ অক্ষরের দাও';
  }
  if (name.contains(RegExp(r'\s')) || name.contains('@')) {
    return en
        ? 'No spaces or @ in username'
        : 'Username-এ space বা @ থাকবে না';
  }
  return null;
}

String? passwordPolicyError(String password) {
  final bool ok = password.length >= 8 &&
      password.length <= 72 &&
      password.trim() == password &&
      password.contains(RegExp(r'[A-Z]')) &&
      password.contains(RegExp(r'[a-z]')) &&
      password.contains(RegExp(r'[0-9]')) &&
      password.contains(RegExp(r'[^A-Za-z0-9\s]'));
  if (ok) return null;
  final bool en = Store.instance.language == 'en';
  return en
      ? 'Use a stronger password: uppercase + lowercase letters, numbers and symbols (!@#), at least 8 characters'
      : 'Password-টা সহজ হয়ে গেছে — শক্ত password দাও: বড় হাতের + ছোট হাতের অক্ষর, সংখ্যা আর চিহ্ন (!@#) মিশিয়ে, কমপক্ষে ৮ অক্ষর';
}

String friendlyAuthError(Object e) {
  final bool en = Store.instance.language == 'en';
  String t(String bn, String english) => en ? english : bn;
  final String msg = e.toString().toLowerCase();
  // সূত্র DL code সবার আগে (cn): embedded server message-এ
  // timeout/duplicate/jwt জাতীয় শব্দ থাকলেও DL branch-ই
  // জিতবে, generic বা ভুল বার্তা নয়।
  if (msg.contains('dl-formula-session')) {
    return t(
        'লগইন session-এর মেয়াদ শেষ — একবার লগআউট করে '
            'আবার লগইন করে Publish চাপো (DL-FORMULA-SESSION)',
        'Login session expired — log out, log in again, then '
            'tap Publish (DL-FORMULA-SESSION)');
  }
  if (msg.contains('dl-formula-notauthor')) {
    return t(
        'সূত্র save হয়নি — এই account-এ পরিচালনা permission নেই '
            '(DL-FORMULA-NOTAUTHOR)',
        'Formula not saved — this account has no management '
            'permission (DL-FORMULA-NOTAUTHOR)');
  }
  // সূত্র mutate-এর প্রতিটা ব্যর্থতার নিজের DL code —
  // generic "Something went wrong" নয় (akter, ২০২৬-১২-২৯
  // ০১:৩৩: cache/chapter mismatch-এ generic আসত, কারণ
  // বোঝা যেত না)।
  if (msg.contains('dl-formula-download')) {
    return t(
        'সূত্র save হয়নি — server থেকে নতুন pack আনা যায়নি, '
            'ইন্টারনেট দেখে আবার Publish চাপো (DL-FORMULA-DOWNLOAD)',
        'Formula not saved — could not fetch the latest pack '
            'from the server, check internet and tap Publish again '
            '(DL-FORMULA-DOWNLOAD)');
  }
  if (msg.contains('dl-formula-nopack')) {
    return t(
        'সূত্র save হয়নি — এই বিষয়ের pack পাওয়া যায়নি '
            '(DL-FORMULA-NOPACK)',
        'Formula not saved — no pack found for this subject '
            '(DL-FORMULA-NOPACK)');
  }
  if (msg.contains('dl-formula-notfound')) {
    return t(
        'সূত্র save হয়নি — সূত্রটা pack-এ খুঁজে পাওয়া যায়নি, '
            'অধ্যায় থেকে বেরিয়ে আবার ঢুকে চেষ্টা করো '
            '(DL-FORMULA-NOTFOUND)',
        'Formula not saved — this formula was not found in the '
            'pack, reopen the chapter and try again '
            '(DL-FORMULA-NOTFOUND)');
  }
  if (msg.contains('dl-formula-ambiguous')) {
    return t(
        'সূত্র save হয়নি — একই সূত্র pack-এ একাধিক জায়গায় '
            'আছে (DL-FORMULA-AMBIGUOUS)',
        'Formula not saved — the same formula exists in more '
            'than one place in the pack (DL-FORMULA-AMBIGUOUS)');
  }
  if (msg.contains('dl-formula-unexpected')) {
    final int at = '$e'.indexOf(': ');
    final String rest = at >= 0 ? '$e'.substring(at + 2).trim() : '$e';
    return t('সূত্র save হয়নি — অজানা সমস্যা (DL-FORMULA-UNEXPECTED: $rest)',
        'Formula not saved — unexpected problem (DL-FORMULA-UNEXPECTED: $rest)');
  }
  if (msg.contains('dl-formula-save') ||
      msg.contains('storageexception') ||
      msg.contains('row-level security') ||
      msg.contains('storage') && msg.contains('403') ||
      msg.contains('unauthorized')) {
    return t(
        'সূত্র save হয়নি — পরিচালনা permission/server সমস্যা, '
            'আবার Publish চাপো (DL-FORMULA-SAVE)',
        'Formula not saved — permission/server problem, '
            'tap Publish again (DL-FORMULA-SAVE)');
  }
  if (msg.contains('google-cancelled')) {
    return t('Google login বাতিল করা হয়েছে', 'Google sign-in was cancelled');
  }
  if (msg.contains('google-already-open')) {
    return t('Google login আগেই খোলা আছে — browser-এ account বেছে নাও',
        'Google login is already open — pick your account in the browser');
  }
  if (msg.contains('otp_expired') ||
      msg.contains('flow_state') ||
      msg.contains('code verifier')) {
    final String code = e is AuthException ? (e.code ?? '') : '';
    return t('Google login শেষ হয়নি — আবার Continue with Google চাপো',
        'Google login did not finish — tap Continue with Google again');
  }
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
  if (msg.contains('error sending') ||
      msg.contains('confirmation email') ||
      msg.contains('unexpected_failure') ||
      msg.contains('smtp')) {
    return t(
        'Verification code-এর email পাঠানো যাচ্ছে না — একটু পরে আবার চেষ্টা করো, অথবা Continue with Google দিয়ে ঢোকো',
        'The verification email could not be sent — try again later, or continue with Google');
  }
  if (msg.contains('rate limit') || msg.contains('too many')) {
    return t('অনেকবার চেষ্টা হয়েছে — একটু পরে আবার চেষ্টা করো',
        'Too many attempts — try again in a bit');
  }
  if (msg.contains('weak_password') ||
      msg.contains('weak password') ||
      msg.contains('known to be weak') ||
      msg.contains('leaked') ||
      msg.contains('pwned') ||
      msg.contains('password should contain') ||
      msg.contains('password must contain') ||
      msg.contains('character requirement') ||
      msg.contains('same_password') ||
      msg.contains('same as the old password') ||
      (msg.contains('password') &&
          (msg.contains('uppercase') ||
              msg.contains('lowercase') ||
              msg.contains('digit') ||
              msg.contains('symbol')))) {
    // Server সহজ/ফাঁস হওয়া password নেয় না — আসল কারণটাই
    // বলতে হবে, generic "কিছু একটা সমস্যা" নয় (akter,
    // ২০২৬-১২-২৩: সহজ password-এ দুইবার generic এসেছিল)।
    return t(
        'Password-টা সহজ হয়ে গেছে — শক্ত password দাও: বড় হাতের + ছোট হাতের অক্ষর, সংখ্যা আর চিহ্ন (!@#) মিশিয়ে, কমপক্ষে ৮ অক্ষর',
        'That password is too weak — use a stronger one: uppercase + lowercase letters, numbers and symbols (!@#), at least 8 characters');
  }
  if (msg.contains('password') && msg.contains('least')) {
    return t(
        'Password আরেকটু বড় দাও — বড়-ছোট হাতের অক্ষর, সংখ্যা আর চিহ্ন মিশিয়ে কমপক্ষে ৮ অক্ষর',
        'Use a longer password — uppercase + lowercase, numbers and symbols, at least 8 characters');
  }
  if (msg.contains('timeoutexception') || msg.contains('timed out')) {
    return t('ইন্টারনেট ধীর — একটু পরে আবার চেষ্টা করো',
        'Slow internet — please try again in a bit');
  }
  if (msg.contains('socket') ||
      msg.contains('network') ||
      msg.contains('failed host') ||
      msg.contains('clientexception')) {
    return t('ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না', 'No internet connection');
  }
  // JWT/session token-এর মেয়াদ শেষ আর verification code
  // এক নয় (akter, ২০২৬-১২-২৯: সূত্র edit save-এ "Wrong
  // or expired code" আসত) — session-এর বার্তা আলাদা।
  if (msg.contains('jwt') ||
      msg.contains('token has expired') ||
      msg.contains('exp claim')) {
    return t(
        'লগইন session-এর মেয়াদ শেষ — আবার চেষ্টা করো, '
            'না হলে একবার লগআউট করে লগইন করো',
        'Login session expired — try again, or log out and back in');
  }
  // 'otp' শুধু আলাদা শব্দ/code হিসেবে — অন্য error-এর
  // ভেতরের অক্ষর মিলে সূত্র save-এ এই বার্তা আসবে না।
  if (RegExp(r'(^|[^a-z])otp([^a-z]|$)').hasMatch(msg) &&
      !msg.contains('oauth') &&
      !msg.contains('pkce') &&
      !msg.contains('code verifier')) {
    return t('Code ভুল বা মেয়াদ শেষ — নতুন code নাও',
        'Wrong or expired code — get a new one');
  }
  return t('কিছু একটা সমস্যা হয়েছে — আবার চেষ্টা করো',
      'Something went wrong — please try again');
}

/// সূত্র pack: Supabase file storage (bucket examelia-formulas) থেকে
/// একবার ডাউনলোড; app ফোন storage-এ cache করে অফলাইনে পড়ে।
/// Path: <classNo>/<ASCII slug>.json — upload-এর একই mapping
/// (storageSlugForSubject), বাংলা নামে InvalidKey হয় বলে।
/// Pack download অগ্রগতি: কত byte এসেছে, মোট কত byte
/// (server content-length না দিলে total null — তখন ভুয়া
/// percent নয়, শুধু KB দেখানো হয়)।
typedef PackDownloadProgress = void Function(int received, int? total);

/// ef: pack file server-এ নেই (404) — retry/fallback নয়।
class _PackNotFoundException implements Exception {
  const _PackNotFoundException();
}

/// আসল percent; total জানা না থাকলে null।
int? packDownloadPercent(int received, int? total) {
  if (total == null || total <= 0) return null;
  return (received * 100 ~/ total).clamp(0, 100);
}

/// File storage থেকে streaming download — byte আসার সঙ্গে
/// সঙ্গে onProgress ডাকা হয়, তাই popup-এ আসল percent
/// দেখানো যায় (akter, ২০২৬-১২-২১: subject-এ click করলে
/// downloading কত percent দেখাবে, শেষ হলে ভিতরে ঢুকবে)।
/// Streaming ব্যর্থ হলে আগের supabase download-ই fallback,
/// যাতে percent-এর জন্য download ভেঙে না যায়।
/// fc: Firestore-first pack read — migrate হওয়া pack
/// Firestore database থেকে, না পেলে null (caller file
/// storage fallback-এ যাবে)। কখনো throw নয়।
Future<String?> fetchPackFirestoreFirst(String path) async {
  if (!FirestoreService.isConfigured) return null;
  try {
    return await PackMigration(
            supabaseUrl: kSupabaseUrl, anonKey: kSupabaseAnonKey)
        .fetchPack(path)
        .timeout(const Duration(seconds: 20));
  } catch (_) {
    return null;
  }
}

Future<String?> _downloadPackStreaming(
  String path, {
  PackDownloadProgress? onProgress,
}) async {
  if (!supabaseConfigured) return null;
  // fc: আগে Firestore, না পেলে আগের file storage পথই।
  final String? fromFirestore = await fetchPackFirestoreFirst(path);
  if (fromFirestore != null && fromFirestore.isNotEmpty) {
    onProgress?.call(fromFirestore.length, fromFirestore.length);
    return fromFirestore;
  }
  // একবার network/CDN-এ আটকালেই সূত্র ফাঁকা নয়: মোট
  // ৩ বার চেষ্টা, পরেরবার cache-bust দিয়ে যাতে পুরনো
  // ফাঁকা CDN copy না আসে (akter, ২০২৬-১২-২৪: কোনো
  // class-এই সূত্র আসছিল না)।
  Object? lastError;
  for (int attempt = 0; attempt < 3; attempt++) {
    try {
      return await _downloadPackOnce(path,
          onProgress: onProgress, cacheBust: attempt > 0);
    } catch (e) {
      lastError = e;
      // ef: 404 মানে pack-ই নেই — retry করে লাভ নেই
      // (আগে ভেতরের fallbackসহ মোট ৬টা request যেত)।
      if (e.toString().contains('pack download 404')) break;
      if (attempt < 2) {
        await Future<void>.delayed(Duration(milliseconds: 600 * (attempt + 1)));
      }
    }
  }
  throw lastError ?? Exception('pack download failed');
}

Future<String?> _downloadPackOnce(
  String path, {
  PackDownloadProgress? onProgress,
  bool cacheBust = false,
}) async {
  final String bust =
      cacheBust ? '?v=${DateTime.now().millisecondsSinceEpoch}' : '';
  try {
    // Public bucket: session token নয়, সবসময় anon key।
    // মেয়াদ-শেষ session token পাঠালে server 401 দেয় আর
    // সূত্র/Passage কোনোটাই নামে না (akter, ২০২৬-১২-২২)।
    final Uri uri = Uri.parse(
        '$kSupabaseUrl/storage/v1/object/public/examelia-formulas/$path$bust');
    final http.Client client = http.Client();
    try {
      final http.Request request = http.Request('GET', uri)
        ..headers['apikey'] = kSupabaseAnonKey;
      final http.StreamedResponse response =
          await client.send(request).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        // ef: 404-এ fallback request-ও নয় — সরাসরি throw।
        if (response.statusCode == 404) {
          throw const _PackNotFoundException();
        }
        throw Exception('pack download ${response.statusCode}');
      }
      final int? total = response.contentLength;
      final List<int> bytes = <int>[];
      onProgress?.call(0, total);
      await for (final List<int> chunk
          in response.stream.timeout(const Duration(seconds: 45))) {
        bytes.addAll(chunk);
        onProgress?.call(bytes.length, total);
      }
      if (bytes.isEmpty) throw Exception('empty pack');
      onProgress?.call(bytes.length, total ?? bytes.length);
      return utf8.decode(bytes);
    } finally {
      client.close();
    }
  } on _PackNotFoundException {
    throw Exception('pack download 404');
  } catch (_) {
    // Fallback: সরাসরি HTTP, anon key-তেই (percent ছাড়া,
    // কিন্তু download হবে)। Supabase client দিয়ে গেলে
    // মেয়াদ-শেষ session আবার 401 দিতে পারে।
    final http.Response res = await http.get(
      Uri.parse(
          '$kSupabaseUrl/storage/v1/object/public/examelia-formulas/$path$bust'),
      headers: <String, String>{
        'apikey': kSupabaseAnonKey,
      },
    ).timeout(const Duration(seconds: 40));
    if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
      throw Exception('pack download ${res.statusCode}');
    }
    onProgress?.call(res.bodyBytes.length, res.bodyBytes.length);
    return utf8.decode(res.bodyBytes);
  }
}

Future<String?> downloadFormulaPack(
  int classNo,
  String subject, {
  PackDownloadProgress? onProgress,
}) async {
  // সূত্র download এখন shared DownloadEngine দিয়ে
  // (akter, ২০২৬-১২-২৫): net গেলে waitingNetwork, net
  // এলে Range-resume; screen ছাড়লেও চলতে থাকে।
  final String path = formulaPackPath(classNo, subject);
  return AuthController.instance.downloadPackFileViaEngine(
    kind: 'formula',
    path: path,
    destName: 'formula_${path.replaceAll('/', '_')}',
    label: subject,
    onProgress: onProgress,
  );
}

/// Passage pack download (সূত্রের মতোই file storage থেকে একবার,
/// তারপর ফোনে cache করে অফলাইন)।
Future<String?> downloadPassagePack(
  int classNo,
  String subject, {
  PackDownloadProgress? onProgress,
}) {
  final String path = passagePackPath(classNo, subject);
  return AuthController.instance.downloadPackFileViaEngine(
    kind: 'passage',
    path: path,
    destName: 'passage_${path.replaceAll('/', '_')}',
    label: subject,
    onProgress: onProgress,
  );
}

/// Grammar rules pack download (passage-এর মতোই file storage
/// থেকে একবার, তারপর ফোনে cache করে অফলাইন)।
Future<String?> downloadGrammarRulesPack(
  int classNo,
  String subject, {
  PackDownloadProgress? onProgress,
}) {
  final String path = grammarRulesPackPath(classNo, subject);
  return AuthController.instance.downloadPackFileViaEngine(
    kind: 'grammar',
    path: path,
    destName: 'grammar_${path.replaceAll('/', '_')}',
    label: subject,
    onProgress: onProgress,
  );
}

/// ed: JSON যাচাই isolate-এ (pack rename-এর আগে)।
bool _isValidJson(String raw) {
  try {
    jsonDecode(raw);
    return true;
  } catch (_) {
    return false;
  }
}

/// ed: বড় pack JSON-এর cache — SharedPreferences নয়, pack
/// file-এ। Grammar/CQ pack আগে পুরোটা prefs string-এ থাকত:
/// prefs-এর পুরো XML প্রতি লেখায় rewrite + startup-এ memory,
/// বড় pack-এ লেখা ব্যর্থও হতো (chapter pack-এ একই কারণে
/// file-এ যাওয়া হয়েছিল)। এখন: mobile-এ atomic pack file,
/// web-এ আগের prefs-ই (file নেই)। পুরনো prefs cache থাকলে
/// প্রথম পড়াতেই file-এ migration + prefs থেকে মোছা — data
/// হারায় না, offline cache আগেরটাই থাকে। File লেখা ব্যর্থ
/// হলে prefs fallback, কোনো অবস্থাতেই cache হারানো নয়।
String _packCacheFileName(String prefsKey) {
  int h = 5381;
  for (final int c in prefsKey.codeUnits) {
    h = ((h * 33) ^ c) & 0x7fffffff;
  }
  final String safe =
      prefsKey.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
  return 'cache_${safe}_${h.toRadixString(16)}.json';
}

Future<String?> readPackCache(String prefsKey) async {
  try {
    if (packFilesSupported) {
      final String? fromFile = await readPackFile(_packCacheFileName(prefsKey));
      if (fromFile != null && fromFile.isNotEmpty) return fromFile;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? old = prefs.getString(prefsKey);
    if (old != null && old.isNotEmpty && packFilesSupported) {
      final (bool ok, String _) =
          await writePackFileAtomic(_packCacheFileName(prefsKey), old);
      if (ok) await prefs.remove(prefsKey);
    }
    return old;
  } catch (_) {
    return null;
  }
}

Future<void> writePackCache(String prefsKey, String json) async {
  try {
    if (packFilesSupported) {
      final (bool ok, String _) =
          await writePackFileAtomic(_packCacheFileName(prefsKey), json);
      if (ok) {
        final SharedPreferences prefs =
            await SharedPreferences.getInstance();
        await prefs.remove(prefsKey);
        return;
      }
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, json);
  } catch (_) {}
}

Future<void> removePackCache(String prefsKey) async {
  try {
    if (packFilesSupported) {
      await deletePackFile(_packCacheFileName(prefsKey));
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefsKey);
  } catch (_) {}
}

/// CQ উত্তর pack: file storage থেকে একবার, ফোনে cache, অফলাইনেও
/// চলবে। Pack না থাকলে/ভাঙা হলে খালি map — উত্তর আগের মতোই।
final Map<String, Map<String, String>> _cqAnswerCache =
    <String, Map<String, String>>{};
// ef: memory cache-এর timestamp — আগে TTL যাচাই ছাড়াই hit
// হতো, restart ছাড়া নতুন উত্তর আসত না।
final Map<String, int> _cqAnswerCacheAt = <String, int>{};

final Map<String, Future<Map<String, String>>> _cqAnswerInFlight =
    <String, Future<Map<String, String>>>{};

Map<String, String> _parseCqAnswerJson(String json) =>
    parseCqAnswerPack(jsonDecode(json));

Future<Map<String, String>> loadCqAnswers(int classNo, String subject) {
  final String path = cqAnswerPackPath(classNo, subject);
  final Map<String, String>? hit = _cqAnswerCache[path];
  if (hit != null) {
    final int at = _cqAnswerCacheAt[path] ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - at <
        const Duration(hours: 6).inMilliseconds) {
      return Future<Map<String, String>>.value(hit);
    }
    // মেয়াদ শেষ: পুরনোটা সঙ্গে সঙ্গে, নতুনটা পেছনে।
    if (!_cqAnswerInFlight.containsKey(path)) {
      final Future<Map<String, String>> refresh = _refreshCqAnswers(path);
      _cqAnswerInFlight[path] = refresh;
      unawaited(refresh.whenComplete(() {
        if (identical(_cqAnswerInFlight[path], refresh)) {
          _cqAnswerInFlight.remove(path);
        }
      }));
    }
    return Future<Map<String, String>>.value(hit);
  }
  final Future<Map<String, String>>? flying = _cqAnswerInFlight[path];
  if (flying != null) return flying;
  final Future<Map<String, String>> future = _loadCqAnswersInner(path);
  _cqAnswerInFlight[path] = future;
  return future.whenComplete(() => _cqAnswerInFlight.remove(path));
}

Future<Map<String, String>> _loadCqAnswersInner(String path) async {
  // Cache-first (akter, 2026-12-26: উত্তর load slow): আগে
  // network থেকে পুরো pack নামিয়ে তারপর cache দেখা হতো —
  // cache থাকলেও প্রতি প্রথম tap-এ অপেক্ষা। এখন ফোনের
  // cache সঙ্গে সঙ্গে, নতুন pack পেছনে refresh হয়।
  // ea: ৬ ঘণ্টা TTL — cache তাজা থাকলে পেছনে পুরো pack
  // আবার download নয় (আগে প্রতি session-এই নামত)।
  // Author CQ pack upload করলে ওই path-এর cache+timestamp
  // মুছে যায় (upload পথে), তাই নতুন উত্তর সঙ্গে সঙ্গে আসবে।
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? cached = await readPackCache('cq_answers_$path');
    if (cached != null && cached.isNotEmpty) {
      final Map<String, String> answers =
          await compute(_parseCqAnswerJson, cached);
      if (answers.isNotEmpty) {
        _cqAnswerCache[path] = answers;
        final int at = prefs.getInt('cq_answers_at_$path') ?? 0;
        _cqAnswerCacheAt[path] = at;
        if (DateTime.now().millisecondsSinceEpoch - at >=
            const Duration(hours: 6).inMilliseconds) {
          unawaited(_refreshCqAnswers(path));
        }
        return answers;
      }
    }
  } catch (_) {}
  return _refreshCqAnswers(path);
}

Future<Map<String, String>> _refreshCqAnswers(String path) async {
  try {
    final String? json =
        await _downloadPackStreaming(path).timeout(const Duration(seconds: 25));
    if (json != null && json.isNotEmpty) {
      final Map<String, String> answers =
          await compute(_parseCqAnswerJson, json);
      if (answers.isNotEmpty) {
        _cqAnswerCache[path] = answers;
        _cqAnswerCacheAt[path] = DateTime.now().millisecondsSinceEpoch;
        await writePackCache('cq_answers_$path', json);
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setInt(
            'cq_answers_at_$path', DateTime.now().millisecondsSinceEpoch);
        return answers;
      }
    }
  } catch (_) {}
  // Refresh ব্যর্থ হলেও timestamp এগিয়ে রাখো — নাহলে প্রতি
  // tap-এ আবার download চেষ্টা হতো (negative cache)।
  if (_cqAnswerCache.containsKey(path)) {
    _cqAnswerCacheAt[path] = DateTime.now().millisecondsSinceEpoch;
  }
  return _cqAnswerCache[path] ?? <String, String>{};
}

/// যেসব CQ/short-এর উত্তর database-এ নেই, file storage pack
/// থেকে বসাও (akter: সব উত্তর file storage-এ)। ফেরত: কয়টার
/// উত্তর বসল। MCQ উত্তর database-এই থাকে (checking-এর জন্য),
/// MCQ ছোঁয়া হয় না।
Future<int> fillCqAnswersFromPack(List<Question> questions) async {
  final Set<String> keys = <String>{};
  for (final Question q in questions) {
    if ((q.type == 'cq' || q.type == 'short') && q.answer.trim().isEmpty) {
      keys.add('${q.classNo}|${q.subject}');
    }
  }
  int filled = 0;
  for (final String key in keys) {
    final List<String> parts = key.split('|');
    final Map<String, String> answers =
        await loadCqAnswers(int.tryParse(parts[0]) ?? 0, parts[1]);
    if (answers.isEmpty) continue;
    for (final Question q in questions) {
      if ((q.type == 'cq' || q.type == 'short') && q.answer.trim().isEmpty) {
        final String? ans = answers[q.id];
        if (ans != null && ans.isNotEmpty) {
          q.answer = rearrangeOrderOnly(q.chapter, q.stem, ans);
          filled++;
        }
      }
    }
  }
  return filled;
}

/// ওই class-এ bucket-এ upload থাকা সূত্র pack file-এর নামের set।
/// সূত্র তালিকায় শুধু upload করা বিষয় দেখাতে লাগে — upload হয়নি
/// এমন বিষয় লুকানো থাকবে। List ব্যর্থ হলে (অফলাইন) null —
/// তখন app আগের জানা তালিকা / ডাউনলোড করা বিষয়ই দেখাবে।
Future<Set<String>?> uploadedFormulaPackNames(int classNo) async {
  if (!supabaseConfigured) return null;
  // Public bucket list সরাসরি REST + anon key: session-এর
  // মেয়াদ শেষ থাকলেও list চলবে। ধীর হলে একবার retry,
  // তারপর null — তখন আগের জানা তালিকা/built-in সূত্রের
  // বিষয়ই দেখাবে, সব বিষয় নয়।
  for (int attempt = 0; attempt < 2; attempt++) {
    try {
      final http.Response res = await http
          .post(
            Uri.parse('$kSupabaseUrl/storage/v1/object/list/examelia-formulas'),
            headers: <String, String>{
              'apikey': kSupabaseAnonKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode(<String, dynamic>{
              'prefix': '$classNo',
              'limit': 200,
              'offset': 0,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) continue;
      final Object? decoded = jsonDecode(res.body);
      if (decoded is! List) continue;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map((Map<dynamic, dynamic> f) => '${f['name'] ?? ''}')
          .where((String n) => n.endsWith('.json'))
          .toSet();
    } catch (_) {
      // retry / null
    }
  }
  return null;
}
