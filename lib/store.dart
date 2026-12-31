// Examelia local storage (offline, phone-er vitorei thake).
// shared_preferences diye JSON hisebe question ar set save hoy.

import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';
import 'pack_file_stub.dart' if (dart.library.io) 'pack_file_io.dart';
import 'theme.dart';

// eo slow: RegExp compile একবারই (প্রতি build/card/PDF-এ নয়)।
final RegExp _eoRe1 = RegExp(r'"count"\s*:\s*(\d+)');
final RegExp _eoRe2 = RegExp(r'"key"\s*:\s*"((?:[^"\\]|\\.)*)"');
final RegExp _eoRe3 = RegExp(r'[0-9]{1,2}');
final RegExp _eoRe4 = RegExp(r'[\n।]');
final RegExp _eoRe5 = RegExp(r'\n|\|');
final RegExp _eoRe6 = RegExp(r'\s+');
final RegExp _eoRe7 = RegExp(r'^[০-৯0-9]{1,3}\s*[।.)]\s*');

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

List<int> visibleClassNos(int wantClassNo) {
  final int want = normalizeClassNo(wantClassNo);
  if (want == 9) return const <int>[9, 10];
  if (want == 11) return const <int>[11, 12, 13];
  if (want == 13) return const <int>[13]; // Admission: শুধু Admission
  return <int>[want];
}

List<String>? knownChapters(String subject, int classNo) {
  final int c = normalizeClassNo(classNo);
  return subjectChapters['$subject|$c'] ??
      (c == 13 ? subjectChapters['$subject|11'] : null) ??
      (c == 11 ? subjectChapters['$subject|13'] : null);
}

/// প্রশ্নটা [wantSubject]-এর ভেতরে দেখাবে কিনা — Admission
/// (HSC ভেতরে) আর English Version (আলাদা tile) নিয়মসহ।
/// English Version tile-এ শুধু English Version প্রশ্ন; বাংলা
/// tile-এ English Version প্রশ্ন নয় (filter-এ আলাদা করে
/// চালু করলে QuestionScreen-এ দেখা যাবে)।
bool questionMatchesSubject(Question q, int wantClassNo, String wantSubject) {
  final bool evQ =
      questionIsEnglishVersion(q.subject, q.sourceLabel, q.division);
  final String? banglaOfEv = banglaSubjectForEnglishVersion(wantSubject);
  if (banglaOfEv != null) {
    if (!evQ) return false;
    return q.subject == wantSubject ||
        subjectMatchesInClass(q.classNo, q.subject, wantClassNo, banglaOfEv);
  }
  if (evQ) return false;
  return subjectMatchesInClass(q.classNo, q.subject, wantClassNo, wantSubject);
}

/// Rearrange (sentence order) answer: শুধু order line
/// (c-a-... / iv-vii-...), নিচে পুরো সাজানো passage নয়
/// (akter, 2026-12-26)। Data-তে order-এর পর passage
/// জোড়া থাকলেও app/PDF-এ শুধু order দেখাবে।
String rearrangeOrderOnly(String chapter, String stem, String answer) {
  final String c = chapter.toLowerCase();
  final String st = stem.toLowerCase();
  // Chapter ভুল থাকলেও (যেমন 'Letter'-এ rearrange প্রশ্ন)
  // stem দেখে ধরা হবে; 'rearranging words' grammar নয়।
  final bool stemSaysRearrange = (st.contains('rearrange the following') ||
          st.contains('re-arrange the following') ||
          st.contains('put the following parts') ||
          st.contains('sentences are jumbled')) &&
      !st.contains('following words');
  final bool isRearrange =
      ((c.contains('rearrang') || c.contains('re-arrang')) ||
              stemSaysRearrange) &&
          !c.contains('words');
  if (!isRearrange || answer.trim().isEmpty) return answer;
  // Board/guide-এর আসল রূপ 'Correct order: d-h-c-…' +
  // নিচে সাজানো passage (akter, 2026-12-27-ax Q7) — আগে
  // শুধু 'Answer:' prefix চিনত বলে পুরো passage-ই উত্তর
  // হিসেবে দেখাত। সব prefix রূপ বাদ দিয়ে শুধু order।
  final String body = answer.trim().replaceFirst(
      RegExp(
          r'^(?:the\s+)?(?:correct\s+)?(?:answer|order|ans)\s*(?:is\s*)?[:\-]?\s*|^(?:সঠিক\s+)?(?:উত্তর|ক্রম)\s*[:ঃ\-]?\s*',
          caseSensitive: false),
      '');
  const String token = r'(?:[a-l]|i{1,3}|iv|v|vi{1,3}|ix|x)';
  final RegExp re = RegExp(
      '^\\s*\\(?$token\\)?(?:\\s*(?:→|->|-|–|,|>)\\s*\\(?$token\\s*\\)?){2,}',
      caseSensitive: false);
  final Match? m = re.firstMatch(body);
  if (m == null) return answer;
  final List<String> parts = RegExp(
          r'\((iv|vi{1,3}|v|ix|i{1,3}|x|[a-l])\)|(iv|vi{1,3}|v|ix|i{1,3}|x|[a-l])',
          caseSensitive: false)
      .allMatches(m.group(0)!)
      .map((Match e) => (e.group(1) ?? e.group(2))!.toLowerCase())
      .toList();
  if (parts.length < 3) return answer;
  return parts.join('-');
}

/// MCQ option-এর গায়ে লেগে থাকা label prefix বাদ (akter,
/// 2026-12-29 screenshot: circle-এ ক, লেখাতেও "ক. bit per
/// second" — duplicate)। Render-এ circle/Roman label app-ই
/// দেয়, তাই option text-এ "ক."/"খ)"/"(গ)"/"a."/"(b)"/"i."/
/// "ii)" জাতীয় শুরু থাকলে সেটা label-ই, content নয়।
/// Root: Question constructor-এই পরিষ্কার হয় — server, cache,
/// download, bundled, form, shuffle (copyWith) সব পথে একবার,
/// Practice/Self/Live/প্রশ্ন বানানো/Sample/Board/PDF সব জায়গায়
/// duplicate label আর আসবে না। Punctuation ছাড়া শুরু
/// (বহুপদী "i, ii ও iii", "a cat") ছোঁয়া হয় না; prefix বাদে
/// কিছু না থাকলে আসল লেখাই থাকে।
// fj audit P07: regex একবারই compile, প্রতি option-এ নয়।
final RegExp _mcqLabelRe = RegExp(
    r'^(?:\*\*)?\(?\s*([কখগঘঙ]|[a-eA-E]|i{1,3}|iv|v)\s*(?:[.)।:;]|\s[-–—])\s*(?:\*\*)?\s+',
    caseSensitive: false);

String cleanMcqOptionText(String raw,
    {int index = -1, bool englishSubject = false}) {
  // fj data audit: option-এ ● চিহ্ন সঠিক উত্তর ফাঁস করে
  // (8টা পাওয়া গেছে) — root-এই বাদ, সব surface-এ।
  String s = raw.replaceAll('●', '').trim();
  const List<String> bn = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
  const List<String> en = <String>['a', 'b', 'c', 'd', 'e'];
  const List<String> roman = <String>['i', 'ii', 'iii', 'iv', 'v'];
  for (int pass = 0; pass < 2; pass++) {
    final RegExpMatch? m = _mcqLabelRe.firstMatch(s);
    if (m == null) break;
    final String letter = m.group(1)!.toLowerCase();
    final bool isBn = bn.contains(letter);
    // Roman label শুধু English বিষয়ে; অন্য বিষয়ে "ii. রেঞ্জ…"
    // বহুপদী option-এর content, label নয়।
    final bool isLabel = isBn ||
        en.contains(letter) ||
        (englishSubject && roman.contains(letter));
    if (!isLabel) break;
    // 'e.' শুধু ৫ম option-এ label ('E. coli' content বাঁচে)।
    if (letter == 'e' && index != 4) break;
    final String rest = s.substring(m.end).trim();
    if (rest.isEmpty) break;
    s = rest;
  }
  return s;
}

List<String> cleanMcqOptions(List<String> options, {String subject = ''}) {
  final String sub = subject.toLowerCase();
  final bool english = sub.contains('english') || subject.contains('ইংরেজি');
  return <String>[
    for (int i = 0; i < options.length; i++)
      cleanMcqOptionText(options[i], index: i, englishSubject: english),
  ];
}

/// ef: row-তে passage_id key-ই ছিল না (পুরনো RPC/pack) —
/// linkage অজানা, ফাঁকা নয়। Merge-এ আগের linkage থাকে;
/// cache/pack-এ এই sentinel কখনো লেখা হয় না।
const String kUnknownPassageId = '\u0000unknown-passage-id';

class Question {
  Question({
    required this.id,
    required int classNo,
    required String division,
    required String subject,
    required String chapter,
    required String source,
    required String type,
    required this.stem,
    required List<String> options,
    this.board = '',
    this.year = '',
    this.institution = '',
    this.answer = '',
    this.explanation = '',
    this.sourceLabel = '',
    this.subChapter = '',
    this.passageId = '',
  })  : classNo = normalizeClassNo(classNo),
        // eh: identity canonical এক জায়গায় — server/cache/
        // pack/form সব পথে division/source/type/subject এক
        // রূপে, exact filter/index-এ প্রশ্ন হারাবে না।
        division = canonicalDivision(division),
        subject = canonicalSubject(subject),
        chapter = chapter.trim(),
        source = canonicalSource(source),
        type = canonicalQuestionType(type),
        options = cleanMcqOptions(options, subject: subject);

  final String id;
  int classNo;
  String division; // ক্লাস ১-৮ হলে ফাঁকা
  String subject;
  String chapter;
  String source; // general / textbook / board / school / college
  String type; // mcq / cq / short
  String stem;
  List<String> options; // MCQ হলে ৪টি, নাহলে ফাঁকা
  String board; // source == board হলে বোর্ডের নাম
  String year;
  String institution; // স্কুল/কলেজের নাম
  String answer; // উত্তর (বইয়ের উত্তরমালা থেকে বা নিজে দেওয়া); না থাকলে ফাঁকা
  String
      explanation; // MCQ ব্যাখ্যা (Practice/উত্তর দেখায়; paper/PDF-তে কখনো নয়)
  String sourceLabel; // লেখক/প্রকাশনীর নাম (Supabase থেকে এলে); না থাকলে ফাঁকা
  // উপ-অধ্যায় tag (canonical '8.1'; ফাঁকা = সাধারণ/untagged)।
  // শুধু গণিত + উচ্চতর গণিত scope-এ ব্যবহৃত (data.dart)।
  String subChapter;
  // English passage প্রশ্ন কোন passage-এর (passage block-এর id)।
  // Passage নিজে type='passage' আলাদা item: select করলেই কেবল
  // প্রশ্নপত্রে যাবে, প্রশ্ন select করলেই passage যাবে না
  // (akter, 2026-12-26)। প্রশ্নের stem-এ passage আর ঢোকে না —
  // প্রতি প্রশ্নে পুরো passage copy থাকায় save/select স্লো হতো।
  String passageId;

  /// Copy — সব field অক্ষত থাকে (subChapterসহ), শুধু দেওয়া
  /// field বদলায়। Option shuffle/passage dedupe/set copy-তে
  /// হাতে field সাজাতে গিয়ে tag হারানোর পথ বন্ধ।
  Question copyWith({
    String? stem,
    List<String>? options,
    String? answer,
    String? subChapter,
    String? passageId,
    String? chapter,
  }) {
    return Question(
      id: id,
      classNo: classNo,
      division: division,
      subject: subject,
      chapter: chapter ?? this.chapter,
      source: source,
      type: type,
      stem: stem ?? this.stem,
      options: options ?? this.options,
      board: board,
      year: year,
      institution: institution,
      answer: answer ?? this.answer,
      explanation: explanation,
      sourceLabel: sourceLabel,
      subChapter: subChapter ?? this.subChapter,
      passageId: passageId ?? this.passageId,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'classNo': classNo,
      'division': division,
      'subject': subject,
      'chapter': chapter,
      'source': source,
      'type': type,
      'stem': stem,
      'options': options,
      'board': board,
      'year': year,
      'institution': institution,
      'answer': answer,
      'explanation': explanation,
      'sourceLabel': sourceLabel,
      // Tag থাকলেই cache/pack-এ যায় (ফাঁকা হলে আকার বাড়ে না)।
      if (subChapter.isNotEmpty) 'subChapter': subChapter,
      if (passageId.isNotEmpty && passageId != kUnknownPassageId)
        'passageId': passageId,
    };
  }

  factory Question.fromJson(Map<String, dynamic> j) {
    // Import JSON-এ classNo সংখ্যা বা লেখা ("9"/"৯") দুইভাবেই আসতে পারে,
    // options-ও list বা লেখা হতে পারে — কোনোটাতেই crash নয়।
    final dynamic rawOptions = j['options'];
    // eo: options JSON-array লেখা ('["a","b"]') আকারে এলে
    // split-এ '["a"' জাতীয় ভাঙা option হতো — আগে JSON
    // হিসেবে পড়ার চেষ্টা।
    List<dynamic>? jsonOptions;
    if (rawOptions is String && rawOptions.trim().startsWith('[')) {
      try {
        final dynamic decoded = jsonDecode(rawOptions);
        if (decoded is List) jsonOptions = decoded;
      } catch (_) {}
    }
    final List<dynamic> optionList = rawOptions is List
        ? rawOptions
        : jsonOptions ??
            ((rawOptions == null || rawOptions.toString().trim().isEmpty)
                ? <dynamic>[]
                : rawOptions.toString().trim() == '[]'
                    ? <dynamic>[]
                    : rawOptions
                        .toString()
                        .split(_eoRe5)
                        .where((String e) =>
                            e.trim().isNotEmpty && e.trim() != '[]')
                        .toList());
    int parseClass(dynamic v) {
      if (v is num) return v.toInt();
      const Map<String, String> bn = <String, String>{
        '০': '0',
        '১': '1',
        '২': '2',
        '৩': '3',
        '৪': '4',
        '৫': '5',
        '৬': '6',
        '৭': '7',
        '৮': '8',
        '৯': '9',
      };
      String t = (v ?? '').toString();
      bn.forEach((String k, String val) => t = t.replaceAll(k, val));
      // eo: '9.5'→95, '2026'→2026 জাতীয় ভুল class নয় —
      // লেখার ভেতরে প্রথম ১-২ অঙ্কের সংখ্যাটাই class।
      final RegExpMatch? m = _eoRe3.firstMatch(t);
      return m == null ? 1 : int.parse(m.group(0)!);
    }

    // JSON-এ figure/image field থাকলে stem-এ [figure:...] হয়ে
    // ঢোকে — আলাদা DB column ছাড়াই sync/PDF-এ চিত্র থাকে।
    String stemText = (j['stem'] ?? '').toString();
    final String figure =
        (j['figure'] ?? j['image'] ?? j['imageUrl'] ?? j['image_url'] ?? '')
            .toString()
            .trim();
    if (figure.isNotEmpty && !stemText.contains('[figure:')) {
      stemText = '$stemText\n[figure:$figure]';
    }
    // Root পরিষ্কার (akter, build 173): Paragraph-এর নিচের
    // প্রশ্ন বাদ, Rearranging (a)–(i) প্রতিটা লাইনে — import,
    // cache, server সব পথেই একই stem, সব screen-এ automatic।
    stemText = normalizeEnglishStem(stemText,
        subject: (j['subject'] ?? '').toString(),
        chapter: (j['chapter'] ?? '').toString());
    return Question(
      id: remapQuestionId((j['id'] ?? '').toString().trim()),
      classNo: normalizeClassNo(parseClass(j['classNo'] ?? j['class_no'])),
      division: (j['division'] ?? '').toString(),
      subject: canonicalSubject((j['subject'] ?? '').toString()),
      chapter: englishWritingChapterForStem(
          (j['chapter'] ?? '').toString(), stemText),
      source: (j['source'] ?? 'general').toString(),
      type: (j['type'] ?? 'mcq').toString(),
      stem: stemText,
      options: optionList.map((dynamic e) => e.toString()).toList(),
      // eo: দুই পাশের ফাঁকা জায়গাসহ board/year filter-এ
      // মিলত না।
      board: (j['board'] ?? '').toString().trim(),
      year: (j['year'] ?? '').toString().trim(),
      institution: (j['institution'] ?? '').toString().trim(),
      answer: rearrangeOrderOnly((j['chapter'] ?? '').toString(), stemText,
          (j['answer'] ?? '').toString()),
      explanation: (j['explanation'] ?? '').toString(),
      sourceLabel: (j['sourceLabel'] ?? j['source_label'] ?? '').toString(),
      // Import JSON-এ subChapter বা sub_chapter দুটোই চলবে;
      // '৮.১'/'অনুশীলনী 8.1'/'8B' canonical '8.1' হয়ে ঢোকে।
      subChapter:
          normalizeSubChapter(j['subChapter'] ?? j['sub_chapter'] ?? ''),
      // eo: 'null' লেখা আসল passage id নয়।
      passageId: () {
        final String p =
            (j['passageId'] ?? j['passage_id'] ?? '').toString().trim();
        return p == 'null' ? '' : p;
      }(),
    );
  }
}

// ---- চিত্র-ত্রুটিপূর্ণ প্রশ্ন (gb, akter ২০২৬-১২-৩১) ----
// "যেগুলো ঠিক না, publish নয়": stem/option-এ [চিত্র: …] /
// [চিত্রের বর্ণনা …] জাতীয় placeholder আছে কিন্তু আসল
// [figure:…] নেই, অথবা figure-missing marker আছে — এমন
// প্রশ্ন ত্রুটিপূর্ণ। একটাই helper: Live/Auto/Self Test
// বাছাই, import split, publish guard, author red-alert
// category — সব জায়গায় একই criteria। Supabase SQL
// (examelia-hide-defective-figure-gb-run-once.sql) হুবহু
// একই নিয়মে পুরনো published গুলো unpublished করে।
// শুধু "চিত্র" শব্দ বা "চিত্র আঁকো/সম্পাদ্য" নির্দেশ থাকলেই
// ত্রুটিপূর্ণ নয়: self-contained আঁকার প্রশ্নে placeholder
// থাকে না, তাই সেগুলো কখনো বাদ পড়ে না। সম্পাদ্য/চিত্র
// আঁকো প্রশ্নে placeholder থাকলেও, দেওয়া চিত্রের দিকে
// ইঙ্গিত (চিত্রে/নিচের চিত্র…) না থাকলে বাদ নয়।
final RegExp _figureMissingRe = RegExp(
    r'figure missing|missing figure|চিত্র[^\]\n]{0,40}পাওয়া যায়নি|\[[^\]]*(পাওয়া যায়নি|missing[,\]]|—\s*missing)|চিত্র নেই|চিত্রটি নেই',
    caseSensitive: false);
final RegExp _givenFigureRefRe = RegExp(
    r'চিত্রে|চিত্রটি|চিত্র হতে|চিত্র থেকে|চিত্র অনুযায়ী|চিত্র অনুসারে|নিচের চিত্র|উপরের চিত্র|পাশের চিত্র|চিত্রের আলোকে|in the figure|figure shows|given figure',
    caseSensitive: false);

bool _defectiveFigureField(String text, {bool isStem = false}) {
  if (text.isEmpty) return false;
  // আসল figure থাকলে placeholder লেখা থাকলেও চিত্র দেখায়।
  if (text.contains('[figure:')) return false;
  if (_figureMissingRe.hasMatch(text)) return true;
  if (!text.contains('[চিত্র')) return false;
  // সম্পাদ্য/চিত্র আঁকো: নিজে আঁকতে বলা, দেওয়া চিত্রের
  // দিকে ইঙ্গিত নেই — self-contained, hide নয়।
  if (isStem &&
      (text.contains('সম্পাদ্য') || text.contains('চিত্র আঁকো')) &&
      !_givenFigureRefRe.hasMatch(text)) {
    return false;
  }
  return true;
}

/// Stem/options লেখা দেখে চিত্র-ত্রুটিপূর্ণ কিনা (raw import
/// entry-র জন্যও একই নিয়ম)।
bool defectiveFigureInText(String stem, List<String> options) {
  if (_defectiveFigureField(stem, isStem: true)) return true;
  for (final String o in options) {
    if (_defectiveFigureField(o)) return true;
  }
  return false;
}

bool questionHasDefectiveFigure(Question q) =>
    q.type != 'passage' && defectiveFigureInText(q.stem, q.options);

/// পরীক্ষার (Live/Auto/Self Test) জন্য ব্যবহারযোগ্য প্রশ্ন:
/// চিত্র-ত্রুটিপূর্ণ বাদ, বাকি ক্রম অক্ষত।
List<Question> examUsableQuestions(Iterable<Question> qs) => <Question>[
      for (final Question q in qs)
        if (!questionHasDefectiveFigure(q)) q,
    ];

// ---- উদ্দীপকভিত্তিক MCQ grouping (akter, ২০২৬-১২-২৫) ----
// Data-তে আলাদা stimulus field নেই: প্রতিটা linked MCQ-র
// stem-এই heading + উদ্দীপক + নিজের প্রশ্ন থাকে। একই
// board/year/source/chapter-এর MCQ গুলো লম্বা common prefix
// (heading+উদ্দীপক) ভাগ করলে সেগুলো এক group: উদ্দীপক একবার,
// সব linked প্রশ্ন একসঙ্গে, কখনো আলাদা পেজে/তালিকায় নয়।

class StimulusMcqGroup {
  const StimulusMcqGroup({
    required this.stimulus,
    required this.questions,
    required this.questionTexts,
  });
  final String stimulus;
  final List<Question> questions;
  final List<String> questionTexts;
}

// Heading-এর নানা রূপ (akter, ২০২৬-১২-২৮): "উদ্দীপকটি পড়ে
// ৫ ও ৬ নম্বর প্রশ্নের উত্তর দাও", "নিচের উদ্দীপক/অনুচ্ছেদ/চিত্র/
// তথ্যের আলোকে … উত্তর দাও", serial-সহ, English stimulus-ও।
final RegExp _stimulusHeadingRe = RegExp(
    r'^\s*(?:[০-৯0-9]{1,3}\s*[।.)]\s*)?[^।:\n]{0,110}?(?:উদ্দীপক|অনুচ্ছেদ|চিত্র|গ্রাফ|সারণি|তথ্য|stimulus|passage)[^।:\n]{0,90}?(?:উত্তর\s*দাও|answer)[^।:\n]{0,40}?[।:]\s*',
    caseSensitive: false);

bool isStimulusMcq(Question q) =>
    q.type == 'mcq' && _stimulusHeadingRe.hasMatch(q.stem.trim());

String _normStem(String s) => s.replaceAll(_eoRe6, ' ').trim();

int _commonPrefixLen(String a, String b) {
  final int n = a.length < b.length ? a.length : b.length;
  int i = 0;
  while (i < n && a.codeUnitAt(i) == b.codeUnitAt(i)) {
    i++;
  }
  return i;
}

/// তালিকাকে display item-এ ভাগ করে: সাধারণ প্রশ্ন যেমন আছে,
/// উদ্দীপক group এক item হিসেবে প্রথম সদস্যের জায়গায় (বাকি
/// সদস্য যেখানেই থাকুক টেনে একসঙ্গে আনা হয়)।
List<Object> groupStimulusItems(List<Question> questions) {
  final Map<String, List<int>> buckets = <String, List<int>>{};
  // eo: একই প্রশ্ন (একই id) তালিকায় দুবার থাকলে group-এ
  // দুবারই ঢুকে paper-এ duplicate হতো।
  final Set<String> seenIds = <String>{};
  for (int i = 0; i < questions.length; i++) {
    final Question q = questions[i];
    if (!isStimulusMcq(q)) continue;
    if (q.id.isNotEmpty && !seenIds.add(q.id)) continue;
    // eh: scope-এ canonical division/board/year-ও — একই
    // উদ্দীপক অন্য board/year-এর paper-এ থাকলে দুই paper-এর
    // প্রশ্ন এক group-এ মিশবে না।
    final String scope = '${normalizeClassNo(q.classNo)}|'
        '${canonicalSubject(q.subject)}|${q.chapter}|'
        '${canonicalDivision(q.division)}|${canonicalSource(q.source)}|'
        '${canonicalBoard(q.board)}|${canonicalYear(q.year)}';
    final String norm = _normStem(q.stem);
    final String head = norm.length > 60 ? norm.substring(0, 60) : norm;
    buckets.putIfAbsent('$scope#$head', () => <int>[]).add(i);
  }
  final Map<int, StimulusMcqGroup> groupAt = <int, StimulusMcqGroup>{};
  final Set<int> consumed = <int>{};
  for (final List<int> idxs in buckets.values) {
    if (idxs.length < 2) continue;
    // Bucket-এর ভেতরে greedy cluster: প্রথম সদস্যের সঙ্গে
    // লম্বা common prefix থাকলেই এক group।
    final List<int> rest = List<int>.of(idxs);
    while (rest.length >= 2) {
      final int first = rest.first;
      final String firstStem = questions[first].stem.trim();
      final List<int> members = <int>[first];
      int prefixLen = firstStem.length;
      for (final int i in rest.skip(1)) {
        final int c = _commonPrefixLen(firstStem, questions[i].stem.trim());
        if (c >= 50) {
          members.add(i);
          if (c < prefixLen) prefixLen = c;
        }
      }
      if (members.length < 2) {
        rest.removeAt(0);
        continue;
      }
      // Prefix-টা বাক্য/লাইনের সীমানায় কাটো, যাতে উদ্দীপক
      // অর্ধেক শব্দে না থামে আর প্রশ্নের অংশ উদ্দীপকে না ঢোকে।
      String prefix = firstStem.substring(0, prefixLen);
      final int cut = prefix.lastIndexOf(_eoRe4);
      if (cut >= 40) prefix = prefix.substring(0, cut + 1);
      final String stimulus =
          prefix.replaceFirst(_stimulusHeadingRe, '').trim();
      final List<String> texts = <String>[];
      bool ok = stimulus.length >= 30;
      for (final int i in members) {
        String tail = questions[i].stem.trim().substring(prefix.length).trim();
        tail = tail.replaceFirst(_eoRe7, '');
        if (tail.isEmpty) ok = false;
        texts.add(tail);
      }
      if (!ok) {
        rest.removeAt(0);
        continue;
      }
      groupAt[first] = StimulusMcqGroup(
        stimulus: stimulus,
        questions: <Question>[for (final int i in members) questions[i]],
        questionTexts: texts,
      );
      consumed.addAll(members);
      rest.removeWhere(members.toSet().contains);
    }
  }
  if (groupAt.isEmpty) return List<Object>.of(questions);
  final List<Object> out = <Object>[];
  for (int i = 0; i < questions.length; i++) {
    final StimulusMcqGroup? g = groupAt[i];
    if (g != null) {
      out.add(g);
    } else if (!consumed.contains(i)) {
      out.add(questions[i]);
    }
  }
  return out;
}

/// Group-এর সব প্রশ্নসহ সমতল তালিকা (paper/Auto-র জন্য):
/// সদস্যরা একসঙ্গে, প্রথম সদস্যের জায়গায়।
List<Question> stimulusGroupedQuestions(List<Question> questions) => <Question>[
      for (final Object item in groupStimulusItems(questions))
        if (item is StimulusMcqGroup) ...item.questions else item as Question,
    ];

/// "উদ্দীপকটি পড়ে ৫ ও ৬ নম্বর প্রশ্নের উত্তর দাও" /
/// "উদ্দীপকটি পড়ে ১০, ১১ ও ১২ নম্বর প্রশ্নের উত্তর দাও"।
String stimulusHeading(List<int> numbers, {bool english = false}) {
  // eo: ফাঁকা তালিকায় 'questions ' ঝুলন্ত heading নয়;
  // একটা প্রশ্নে 'questions 5' ব্যাকরণও ঠিক।
  final List<int> nums = numbers.where((int n) => n > 0).toList();
  if (nums.isEmpty) {
    return english
        ? 'Read the stimulus and answer the questions'
        : 'উদ্দীপকটি পড়ে প্রশ্নগুলোর উত্তর দাও';
  }
  if (english) {
    if (nums.length == 1) {
      return 'Read the stimulus and answer question ${nums.first}';
    }
    final String list = nums.length == 2
        ? nums.join(' and ')
        : '${nums.sublist(0, nums.length - 1).join(', ')} and ${nums.last}';
    return 'Read the stimulus and answer questions $list';
  }
  final List<String> bn = nums.map(bnNum).toList();
  final String list = bn.length <= 2
      ? bn.join(' ও ')
      : '${bn.sublist(0, bn.length - 1).join(', ')} ও ${bn.last}';
  return 'উদ্দীপকটি পড়ে $list নম্বর প্রশ্নের উত্তর দাও';
}

class QuestionSet {
  QuestionSet({
    required this.id,
    required this.name,
    required List<String> questionIds,
    required this.createdAt,
    Map<String, List<int>> optionOrder = const <String, List<int>>{},
  })  : questionIds = _dedupeIds(questionIds),
        optionOrder = <String, List<int>>{
          for (final MapEntry<String, List<int>> e in optionOrder.entries)
            e.key: List<int>.of(e.value),
        };

  // ei: defensive copy + dedupe — caller-এর list পরে
  // বদলালে সেট বদলাবে না, একই প্রশ্ন সেটে দুবার নয়।
  static List<String> _dedupeIds(List<String> ids) {
    final Set<String> seen = <String>{};
    return <String>[
      for (final String id in ids)
        if (id.isNotEmpty && seen.add(id)) id,
    ];
  }

  final String id;
  String name;
  List<String> questionIds;
  final int createdAt; // millisecondsSinceEpoch

  /// Set ক/খ/গ/ঘ-র অপশন ক্রম: questionId -> মূল অপশনের index ক্রম।
  /// সেভ থাকে বলে পরে খুললেও ছাপানো paper-এর সঙ্গে উত্তরমালা মেলে।
  final Map<String, List<int>> optionOrder;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'questionIds': questionIds,
      'createdAt': createdAt,
      if (optionOrder.isNotEmpty) 'optionOrder': optionOrder,
    };
  }

  factory QuestionSet.fromJson(Map<String, dynamic> j) {
    // em: ভাঙা/পুরনো save-এ type মিল না হলেও crash নয় —
    // যতটুকু পড়া যায় ততটুকুই সেট ফিরবে।
    final Object? rawIdsRaw = j['questionIds'];
    final List<dynamic> rawIds =
        rawIdsRaw is List ? rawIdsRaw : const <dynamic>[];
    final Object? createdRaw = j['createdAt'];
    final Object? orderRaw = j['optionOrder'];
    return QuestionSet(
      id: (j['id'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      // পুরনো c10/c12 id SSC/HSC মূল id-তে, duplicate বাদ।
      questionIds: rawIds
          .map((dynamic e) => remapQuestionId(e.toString()))
          .toSet()
          .toList(),
      createdAt: createdRaw is num
          ? createdRaw.toInt()
          : int.tryParse('${createdRaw ?? ''}') ?? 0,
      optionOrder: <String, List<int>>{
        if (orderRaw is Map)
          for (final MapEntry<dynamic, dynamic> e in orderRaw.entries)
            if (e.value is List)
              remapQuestionId('${e.key}'): () {
                // eo: duplicate/ঋণাত্মক/বিশাল index থাকলে
                // উত্তরমালা paper-এর সঙ্গে মিলত না বা crash
                // করত — বৈধ, একবার করে থাকা index-ই।
                final Set<int> seen = <int>{};
                return <int>[
                  for (final dynamic v in e.value as List)
                    if (v is num &&
                        v.toInt() >= 0 &&
                        v.toInt() < 20 &&
                        seen.add(v.toInt()))
                      v.toInt(),
                ];
              }(),
      },
    );
  }
}

/// আগে বইয়ের প্রশ্ন app-এর ভিতরে built-in ছিল; migration-এর পর
/// সব প্রশ্ন Supabase database-এ, app হালকা। পুরনো code যাতে না
/// ভাঙে সেজন্য ফাঁকা তালিকা ফেরত দেয়।
List<Question> allBuiltInQuestions() => const <Question>[];

/// সেট মার্জের প্রশ্ন ক্রম: আগেরগুলো আগে, নতুনগুলো শেষে,
/// একই id একবারই (পুরনো c10/c12 id-ও remap হয়ে মিলবে)।
List<String> mergedSetQuestionIds(
    Iterable<String> existing, Iterable<String> incoming) {
  final List<String> out = <String>[];
  final Set<String> seen = <String>{};
  for (final String id in <String>[...existing, ...incoming]) {
    // eo: ফাঁকা জায়গাসহ id আলাদা প্রশ্ন ধরা হতো।
    final String mapped = remapQuestionId(id.trim());
    if (mapped.isNotEmpty && seen.add(mapped)) out.add(mapped);
  }
  return out;
}

class Store extends ChangeNotifier {
  Store._();
  static final Store instance = Store._();

  static const String _questionsKey = 'examelia_questions_v1';
  static const String _setsKey = 'examelia_sets_v1';
  static const String _settingsKey = 'examelia_settings_v1';
  static const String _marksKey = 'examelia_marks_v1';
  static const String _remoteCacheKey = 'examelia_remote_cache_v1';

  /// Download করা বিষয়ের pack আলাদা key-তে (বিষয়প্রতি): পুরো
  /// bank-এর এক cache-এ cap/8MB halving-এ আগের download করা
  /// বিষয় বাদ পড়ে exit/re-enter-এ হারিয়ে যেত (akter,
  /// ২০২৬-১২-২১)। এখন download করা বিষয় offline-এ থেকেই যাবে,
  /// আবার download লাগবে না।
  static const String _packIndexKey = 'examelia_pack_cache_index_v2';
  static String _packCacheKey(String subjectKey) =>
      'examelia_pack_cache_v2_$subjectKey';
  final Set<String> _downloadedSubjects = <String>{};

  /// পুরো বিষয় download শেষ হওয়া বিষয় (অর্ধেক/chapter-only নয়)।
  final Set<String> _completeSubjects = <String>{};
  static const String _packCompleteKey = 'examelia_pack_complete_v1';

  /// অধ্যায় ধরে download করা অধ্যায় (akter, ২০২৬-১২-২২):
  /// download শুধু অধ্যায় ধরে, বিষয় ধরে নয়। Download করা
  /// অধ্যায় offline-এ সব জায়গায় চলবে।
  static const String _chapterDownloadKey = 'examelia_downloaded_chapters_v1';
  final Set<String> _downloadedChapters = <String>{};
  static String chapterCacheKey(int classNo, String subject, String chapter) =>
      '${normalizeClassNo(classNo)}|${canonicalSubject(subject)}|${chapter.trim()}';

  bool isChapterDownloaded(int classNo, String subject, String chapter) {
    if (chapter.isEmpty) return false;
    if (_downloadedChapters
        .contains(chapterCacheKey(classNo, subject, chapter))) {
      return true;
    }
    // আগের পুরো-বিষয় download থাকলেও অধ্যায় offline আছে।
    return isSubjectDownloaded(classNo, subject);
  }

  /// Test hook: marker-এর prefs লেখা ব্যর্থ করানো।
  @visibleForTesting
  bool debugFailMarkerPrefs = false;

  // Marker/index-এর আসল ঘর pack folder-এর ছোট index file
  // (akter, ২০২৬-১২-২৫: ১৩৪৭/১৩৪৭ এসেও DL-SAVE-MARKER —
  // pack file সেভ হলেও marker শুধু SharedPreferences-এ
  // লিখতে গিয়ে ব্যর্থ হচ্ছিল; পুরনো বিশাল cache string-এ
  // ভরা prefs XML-এ ছোট লেখাও আটকে যায়)। এখন index file-ই
  // প্রমাণ, prefs শুধু cache — prefs ব্যর্থ হলেও file+index
  // ঠিক থাকলে download সফল।
  static const String _packIndexFileName = 'pack_index.json';
  bool _packIndexFileLoaded = false;
  // ef: load ব্যর্থ (file আছে কিন্তু পড়া/parse যায়নি) হলে
  // subset দিয়ে index overwrite বন্ধ — পরের call-এ retry।
  bool _packIndexLoadFailed = false;
  Future<void>? _packIndexLoadJob;

  /// Download করা pack-এর version (unit id -> version):
  /// নতুন প্রশ্ন এলে update/delta সিদ্ধান্ত এর ওপর দাঁড়ায়।
  final Map<String, String> _packVersions = <String, String>{};

  String? packVersionFor(String unitId) => _packVersions[unitId];
  Map<String, String> get packVersions =>
      Map<String, String>.unmodifiable(_packVersions);

  Future<void> recordPackVersion(String unitId, String version) async {
    if (unitId.isEmpty || version.isEmpty) return;
    // eg: mutate-এর আগে index load — নাহলে subset overwrite।
    await _loadPackIndexFile();
    _packVersions[unitId] = version;
    await _writePackIndexFile();
  }

  String _packIndexJson() => jsonEncode(<String, dynamic>{
        'v': 2,
        'downloadedChapters': _downloadedChapters.toList(),
        'chapterPackCounts': _chapterPackCounts,
        'packVersions': _packVersions,
      });

  Future<(bool, String)> _writePackIndexFile() {
    if (!packFilesSupported) {
      return Future<(bool, String)>.value(
          (false, 'DL-SAVE-MARKER-Unsupported'));
    }
    // ef: serial + snapshot chain-এর ভেতরে (সর্বশেষ অবস্থা),
    // আর লেখার আগে index load নিশ্চিত — নাহলে memory-র
    // subset দিয়ে পুরো index overwrite হতো।
    return _serializedWrite<(bool, String)>('pack-index', () async {
      await _loadPackIndexFile();
      if (_packIndexLoadFailed) {
        return (false, 'DL-SAVE-MARKER-IndexLoad');
      }
      final (bool ok, String code) =
          await _writePack(_packIndexFileName, _packIndexJson());
      if (ok) _packIndexFileLoaded = true;
      return (ok, ok ? '' : 'DL-SAVE-MARKER-$code');
    });
  }

  /// Index file থেকে marker/count memory-তে মেশায় (prefs-এর
  /// সঙ্গে union — কোনোটাই অন্যটাকে মুছবে না)।
  Future<void> _loadPackIndexFile() {
    if (!packFilesSupported || _packIndexFileLoaded) {
      return Future<void>.value();
    }
    return _packIndexLoadJob ??= _loadPackIndexFileInner().whenComplete(() {
      _packIndexLoadJob = null;
    });
  }

  Future<void> _loadPackIndexFileInner() async {
    try {
      final String? raw = await readPackFile(_packIndexFileName);
      if (raw == null || raw.isEmpty) {
        // ei: file আছে (বা আছে কিনা জানা যায়নি) অথচ পড়া
        // যাচ্ছে না — missing নয়। Loaded ধরা যাবে না আর
        // subset দিয়ে overwrite-ও বন্ধ (_writePackIndexFile
        // guard); সত্যিই না থাকলেই খালি index সফল।
        final bool? exists = await packFileExists(_packIndexFileName);
        if (exists != false) {
          _packIndexLoadFailed = true;
          return;
        }
        _packIndexLoadFailed = false;
        _packIndexFileLoaded = true;
        return;
      }
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map ||
          (decoded['downloadedChapters'] != null &&
              decoded['downloadedChapters'] is! List) ||
          (decoded['chapterPackCounts'] != null &&
              decoded['chapterPackCounts'] is! Map) ||
          (decoded['packVersions'] != null &&
              decoded['packVersions'] is! Map) ||
          (decoded['downloadedChapters'] == null &&
              decoded['chapterPackCounts'] == null &&
              decoded['packVersions'] == null)) {
        _packIndexLoadFailed = true;
        return;
      }
      int addedMarkers = 0;
      final Object? chapters = decoded['downloadedChapters'];
      if (chapters is List) {
        for (final dynamic k in chapters) {
          if (_downloadedChapters.add(k.toString())) addedMarkers++;
        }
      }
      final Object? counts = decoded['chapterPackCounts'];
      if (counts is Map) {
        counts.forEach((dynamic k, dynamic v) {
          // eg: load-এর আগেই memory-তে বসা নতুন count
          // পুরনো file-এর মান দিয়ে overwrite নয়।
          if (v is num) {
            _chapterPackCounts.putIfAbsent(k.toString(), () => v.toInt());
          }
        });
      }
      final Object? versions = decoded['packVersions'];
      if (versions is Map) {
        versions.forEach((dynamic k, dynamic v) {
          if (!_packVersions.containsKey(k.toString())) {
            _packVersions[k.toString()] = v.toString();
          }
        });
      }
      // ef: সফল load-এর পরেই flag।
      _packIndexLoadFailed = false;
      _packIndexFileLoaded = true;
      // ff #29: index load-এ marker যোগ হলে cache বাতিল +
      // notify — নাহলে offline বিষয় তালিকায় আসত না।
      if (addedMarkers > 0) {
        _subjectsCache.clear();
        _chaptersCache.clear();
        dataVersion.value++;
        notifyListeners();
      }
    } catch (_) {
      _packIndexLoadFailed = true;
    }
  }

  @visibleForTesting
  Future<void> reloadPackIndexForTest() async {
    _downloadedChapters.clear();
    _chapterPackCounts.clear();
    _packIndexFileLoaded = false;
    _packIndexLoadFailed = false;
    await _loadPackIndexFile();
  }

  /// পুরনো বিশাল prefs cache string (আবার তৈরি করা যায় এমন
  /// cache-ই শুধু; set/প্রশ্ন/marks নয়) মুছে prefs হালকা
  /// করা — নাহলে ছোট marker লেখাও পুরো বিশাল XML আবার
  /// লিখতে গিয়ে ব্যর্থ/ধীর হয়।
  static const String _cleanupVersionKey =
      'examelia_huge_prefs_cleanup_version';
  // ey: v4 — আগে flag '3' বসে গেলে cleanup আর কখনো চলত না,
  // অথচ passage/formula/cq/chunk-এর বড় copy prefs-এই থেকে
  // যেত (eo report-এও prefs read failed)। এখন flag শুধু
  // তথ্য: প্রতি startup-এ in-memory key তালিকা দেখা হয়
  // (সস্তা), বড় copy থাকলেই migrate/backup+remove হয়।
  static const String _cleanupVersion = '4';

  /// Speed report-এর জন্য prefs স্বাস্থ্য (ey): rescue/cleanup
  /// কী করেছে, শেষ error কী — মান/secret কখনো নয়।
  static String prefsHealthReport = 'prefs rescue/cleanup: not run yet';

  /// নিজের প্রশ্ন/marks-এর আসল ঘর এখন file (mobile, ey):
  /// prefs-এ বড় string থাকলেই পুরো prefs read ব্যর্থ হতো।
  static const String _localQuestionsFile = 'local_questions_v1.json';
  static const String _marksFile = 'marks_v1.json';
  Future<void>? _cleanupJob;
  bool _cleanupAttempted = false;

  /// ei: cleanup once-per-version — প্রতি markChapter-এ
  /// পুরো prefs scan + file যাচাই নয় (Home/download slow)।
  /// এই session-এ একবার চেষ্টা; version flag শুধু সব
  /// যাচাই শেষ হলেই বসে, নাহলে পরের startup-এ আবার।
  @visibleForTesting
  Future<void> cleanupHugePrefsForTest(SharedPreferences prefs) =>
      _cleanupHugePrefsCacheInner(prefs);

  @visibleForTesting
  void resetPrefsRescueForTest() {
    _rescueAttempted = false;
    _cleanupAttempted = false;
  }

  Future<void> _cleanupHugePrefsCache(SharedPreferences prefs) {
    if (_cleanupAttempted) return Future<void>.value();
    return _cleanupJob ??= _cleanupHugePrefsCacheInner(prefs).whenComplete(() {
      _cleanupAttempted = true;
      _cleanupJob = null;
    });
  }

  /// ey: prefs copy সরানোর আগে file-এ হুবহু backup +
  /// readback মিল (দৈর্ঘ্য+hash) — decode না হলেও byte
  /// হারাবে না, অথচ prefs হালকা হবে। সফল হলেই true।
  Future<bool> _backupRawToFile(String fileName, String raw) async {
    try {
      final (bool wrote, String _) = await _writePack(fileName, raw);
      if (!wrote) return false;
      final String? back = await readPackFile(fileName);
      return back != null &&
          back.length == raw.length &&
          _packHash(back) == _packHash(raw);
    } catch (_) {
      return false;
    }
  }

  /// ey: auth_service-এর readPackCache যে file নামে খোঁজে
  /// হুবহু সেই নাম (cache_<safe>_<hash>.json) — passage/
  /// grammar/cq cache migrate হলেও offline-এই পাওয়া যাবে।
  /// ওই function বদলালে এটাও বদলাতে হবে।
  static String _packCacheFileNameFor(String prefsKey) {
    int h = 5381;
    for (final int c in prefsKey.codeUnits) {
      h = ((h * 33) ^ c) & 0x7fffffff;
    }
    final String safe = prefsKey.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    return 'cache_${safe}_${h.toRadixString(16)}.json';
  }

  static String _prefsBackupFileName(String key) =>
      'prefs_backup_${key.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}_${_packHash(key).substring(0, 8)}.json';

  /// ey: বড় prefs copy-র file গন্তব্য; null হলে এই key
  /// cleanup-এর আওতায় নয় (set/settings/session কখনো নয়)।
  String? _hugePrefsFileTarget(String key) {
    if (key == _remoteCacheKey) return 'remote_cache_v1.json';
    if (key == _savedSetQuestionsKey) return _savedSetQuestionsFile;
    if (key == _questionsKey) return _localQuestionsFile;
    if (key == _marksKey) return _marksFile;
    if (key.startsWith('examelia_pack_cache_v2_')) {
      return _subjectPackFileName(
          key.substring('examelia_pack_cache_v2_'.length));
    }
    if (key.startsWith('examelia_chapter_pack_v1_')) {
      return 'ch_${key.substring('examelia_chapter_pack_v1_'.length)}.json';
    }
    if (key.startsWith('passage_pack_') ||
        key.startsWith('grammar_rules_') ||
        key.startsWith('cq_answers_')) {
      return _packCacheFileNameFor(key);
    }
    if (key.startsWith('formula_chapter_') ||
        key.startsWith('formula_pack_') ||
        key.startsWith('examelia_download_queue_v1_corrupt_') ||
        key == 'examelia_dashboard_cache_v1' ||
        key == 'examelia_chapter_taxonomy' ||
        key == 'examelia_chapter_taxonomy_v1' ||
        key == 'examelia_shelf_counts' ||
        key == 'examelia_shelf_counts_v1' ||
        key == 'examelia_home_counts_v1' ||
        key == 'examelia_author_counts_v1' ||
        key == 'examelia_periodic_overrides_v1') {
      return _prefsBackupFileName(key);
    }
    return null;
  }

  static bool _isChunkKey(String key) =>
      key.startsWith('examelia_chapter_pack_chunk_v1_') ||
      key.startsWith('examelia_chapter_pack_chunks_v1_');

  Future<void> _cleanupHugePrefsCacheInner(SharedPreferences prefs) async {
    bool unverifiedRemain = false;
    int removedKeys = 0;
    int removedChars = 0;
    try {
      // ey: flag মিললেও বড় copy আবার জমতে পারে (file fail-এ
      // fallback লেখা) — তাই flag দিয়ে return নয়। বড়
      // candidate-ই না থাকলে নিচের loop সস্তায় শেষ হয়।
      if (!packFilesSupported) return;
      final List<String> keys = prefs.getKeys().toList();

      // ey: chunk pack আগে — meta ধরে অংশ জোড়া দিয়ে আসল
      // ch_<hash>.json file-এ, readback decode মিললেই chunk
      // সরবে। আগে chunk migrate হতোই না (fileName null),
      // file না থাকলে চিরকাল prefs-এ থেকে read ভাঙত।
      final Set<String> chunkHashes = <String>{
        for (final String k in keys)
          if (k.startsWith('examelia_chapter_pack_chunks_v1_'))
            k.substring('examelia_chapter_pack_chunks_v1_'.length),
      };
      // ff #26: chunk key এক pass-এ hash ধরে group —
      // প্রতি hash-এ পুরো key list আবার scan নয়।
      final Map<String, List<String>> partKeysByHash =
          <String, List<String>>{};
      for (final String k in keys) {
        const String chunkPrefix = 'examelia_chapter_pack_chunk_v1_';
        if (!k.startsWith(chunkPrefix)) continue;
        final String rest = k.substring(chunkPrefix.length);
        final int us = rest.indexOf('_');
        if (us <= 0) continue;
        partKeysByHash
            .putIfAbsent(rest.substring(0, us), () => <String>[])
            .add(k);
      }
      for (final String hash in chunkHashes) {
        if (hash.isEmpty) continue;
        final String metaKey = 'examelia_chapter_pack_chunks_v1_$hash';
        final List<String> partKeys =
            partKeysByHash[hash] ?? const <String>[];
        int totalChars = 0;
        for (final String k in partKeys) {
          final Object? v = prefs.get(k);
          if (v is String) totalChars += v.length;
        }
        if (totalChars == 0) continue;
        bool done = false;
        // Meta-র generation/সংখ্যা ধরে সঠিক ক্রমে জোড়া।
        String gen = '';
        int n = 0;
        try {
          final Object? meta = prefs.get(metaKey);
          if (meta is String && meta.isNotEmpty) {
            final Object? d = jsonDecode(meta);
            if (d is Map) {
              gen = '${d['g'] ?? ''}';
              n = (d['n'] as num?)?.toInt() ?? 0;
            }
          } else if (meta is int) {
            n = meta;
          }
        } catch (_) {}
        if (n > 0) {
          final StringBuffer buf = StringBuffer();
          bool complete = true;
          for (int i = 0; i < n; i++) {
            final Object? part = prefs.get(gen.isEmpty
                ? 'examelia_chapter_pack_chunk_v1_${hash}_$i'
                : 'examelia_chapter_pack_chunk_v1_${hash}_g${gen}_$i');
            if (part is! String) {
              complete = false;
              break;
            }
            buf.writeln(part);
          }
          if (complete) {
            final String raw = buf.toString();
            final String fileName = 'ch_$hash.json';
            final String? existing = await readPackFile(fileName);
            if (existing != null &&
                existing.isNotEmpty &&
                await _packRawDecodes(existing, expectedHash: hash)) {
              done = true; // file-ই আসল, chunk বাড়তি copy
            } else if (await _backupRawToFile(fileName, raw)) {
              final String? back = await readPackFile(fileName);
              done = back != null &&
                  await _packRawDecodes(back, expectedHash: hash);
              if (!done) {
                // Decode হয় না এমন raw file-এ রেখে আসল pack
                // নাম দখল করা নয় — backup নামে সরিয়ে রাখো।
                done = await _backupRawToFile(
                    _prefsBackupFileName('chunk_$hash'), raw);
              }
            }
          }
        }
        if (!done && totalChars > 256 * 1024) {
          // অসম্পূর্ণ/ভাঙা chunk: byte backup-এ রেখে তবেই সরবে।
          final StringBuffer buf = StringBuffer();
          final List<String> sorted = List<String>.of(partKeys)..sort();
          for (final String k in sorted) {
            final Object? v = prefs.get(k);
            if (v is String) buf.writeln(v);
          }
          done = await _backupRawToFile(
              _prefsBackupFileName('chunk_$hash'), buf.toString());
        }
        if (done) {
          for (final String k in <String>[...partKeys, metaKey]) {
            await prefs.remove(k);
            removedKeys++;
          }
          removedChars += totalChars;
        } else if (totalChars > 64 * 1024) {
          unverifiedRemain = true;
        }
      }

      for (final String key in keys) {
        if (_isChunkKey(key)) continue;
        final String? fileName = _hugePrefsFileTarget(key);
        if (fileName == null) continue;
        final Object? rawObj = prefs.get(key);
        if (rawObj is! String || rawObj.isEmpty) continue;
        // ছোট copy prefs-এই থাক (settings/marker-এর মতোই
        // হালকা) — শুধু বড় string-ই read ভাঙে। নিজের
        // প্রশ্ন/marks-এর ঘর file, তাই সেগুলো আকার যাই হোক
        // file-এ গেলেই prefs copy সরবে (load file-first)।
        final bool userData = key == _questionsKey || key == _marksKey;
        if (!userData && rawObj.length <= 64 * 1024) continue;
        bool done = false;
        final String? existing = await readPackFile(fileName);
        if (existing != null && existing.isNotEmpty) {
          // File-এ একই/ভালো copy থাকলে prefs-টা বাড়তি।
          // প্রশ্ন pack হলে decode যাচাই, নাহলে হুবহু মিল।
          done = existing == rawObj ||
              (fileName.startsWith('ch_') ||
                      fileName.startsWith('sub_') ||
                      fileName == 'remote_cache_v1.json' ||
                      fileName == _savedSetQuestionsFile
                  ? await _packRawDecodes(existing)
                  : false);
        }
        if (!done) {
          // Prefs copy-টাই file-এ: readback হুবহু মিললেই
          // সরবে। Decode যাচাই বাড়তি সুরক্ষা, কিন্তু decode
          // না হলেও byte backup থাকায় data হারায় না।
          done = await _backupRawToFile(fileName, rawObj);
        }
        if (done) {
          await prefs.remove(key);
          removedKeys++;
          removedChars += rawObj.length;
        } else {
          unverifiedRemain = true;
        }
      }

      // ey: সেটের prefs copy — file envelope-এ সব id+deleted
      // থাকলেই বাড়তি copy সরবে, নাহলে backup file-এ রেখে।
      final Object? setsObj = prefs.get(_setsKey);
      if (setsObj is String && setsObj.length > 64 * 1024) {
        bool done = false;
        try {
          final List<QuestionSet>? prefsSets = _parseSetsRaw(setsObj);
          final String? fileRaw = await readPackFile(_setsFileName);
          if (prefsSets != null && fileRaw != null && fileRaw.isNotEmpty) {
            final Object? decoded = jsonDecode(fileRaw);
            if (decoded is Map && decoded['sets'] is List) {
              final Set<String> fileIds = <String>{
                for (final dynamic e in decoded['sets'] as List<dynamic>)
                  if (e is Map) '${e['id'] ?? ''}',
              };
              done = prefsSets.every((QuestionSet s) =>
                  fileIds.contains(s.id) || deletedSetIds.contains(s.id));
            }
          }
        } catch (_) {}
        // ey: file-এ সব set প্রমাণ না হলে prefs copy সরবে না
        // (backup file load পড়ে না — set অদৃশ্য হতো)। পরের
        // save-এ envelope file-এ গেলে পরের startup-এ সরবে।
        if (done) {
          await prefs.remove(_setsKey);
          removedKeys++;
          removedChars += setsObj.length;
        } else {
          unverifiedRemain = true;
        }
      }

      if (!unverifiedRemain) {
        await prefs.setString(_cleanupVersionKey, _cleanupVersion);
      }
      prefsHealthReport =
          'prefs cleanup v4: removed $removedKeys keys, '
          '${(removedChars / 1024).toStringAsFixed(0)} K chars'
          '${unverifiedRemain ? ', unverified large copy remains' : ''}';
    } catch (e) {
      prefsHealthReport =
          'prefs cleanup v4: failed (${e.runtimeType}), removed $removedKeys keys';
    }
  }

  // ---- ey: prefs rescue (getInstance-ই ব্যর্থ হলে) ----
  // Root: prefs XML-এ MB-র string জমলে Android-এ getAll-এর
  // উত্তর binder সীমা পেরিয়ে PlatformException দেয়; তখন
  // getInstance কখনোই সফল হয় না, cleanup চলার সুযোগও পায়
  // না — প্রতি startup-এ একই ব্যর্থতা (em→eo report)। Rescue
  // getInstance ছাড়াই legacy channel-এ শুধু নির্দিষ্ট বড়
  // candidate key চায় (native allowList filter, উত্তর ছোট),
  // file-এ backup+readback মিললেই ওই key remove করে। তারপর
  // getInstance আবার চেষ্টা হয়। Session/login key candidate-এ
  // নেই — login ছোঁয়া হয় না। Web-এ channel নেই, rescue নয়।
  static const MethodChannel _legacyPrefsChannel =
      MethodChannel('plugins.flutter.io/shared_preferences');
  bool _rescueAttempted = false;

  Future<Map<String, Object?>> _legacyReadKeys(List<String> keys) async {
    final Map<String, Object?>? raw =
        await _legacyPrefsChannel.invokeMapMethod<String, Object?>(
      'getAllWithParameters',
      <String, dynamic>{
        'prefix': 'flutter.',
        'allowList': <String>[for (final String k in keys) 'flutter.$k'],
      },
    );
    final Map<String, Object?> out = <String, Object?>{};
    raw?.forEach((String k, Object? v) {
      out[k.startsWith('flutter.') ? k.substring(8) : k] = v;
    });
    return out;
  }

  Future<bool> _legacyRemoveKey(String key) async {
    final bool? ok = await _legacyPrefsChannel.invokeMethod<bool>(
        'remove', <String, dynamic>{'key': 'flutter.$key'});
    return ok ?? false;
  }

  List<String> _rescueCandidateKeys() {
    final Set<String> out = <String>{
      _remoteCacheKey,
      _savedSetQuestionsKey,
      _setsKey,
      _questionsKey,
      _marksKey,
      'examelia_dashboard_cache_v1',
      'examelia_chapter_taxonomy',
      'examelia_chapter_taxonomy_v1',
      'examelia_shelf_counts',
      'examelia_shelf_counts_v1',
      'examelia_home_counts_v1',
      'examelia_author_counts_v1',
      'examelia_periodic_overrides_v1',
      'examelia_pack_cache_index_v2',
      'examelia_pack_complete_v1',
      'examelia_pack_cursor_v1',
      'examelia_pack_stamp_v1',
      'examelia_chapter_pack_index_v1',
      'examelia_downloaded_chapters_v1',
      'examelia_download_queue_v1',
    };
    for (final int c in classOptions) {
      for (final String subject in allSubjectsFor(c)) {
        out.add(_packCacheKey(subjectCacheKey(c, subject)));
        out.add('passage_pack_${normalizeClassNo(c)}_$subject');
        out.add('grammar_rules_${normalizeClassNo(c)}_$subject');
      }
    }
    for (final String chapterKey in _downloadedChapters) {
      out.add(_chapterPackPrefsKey(chapterKey));
      out.add(_chapterPackChunkMetaKey(chapterKey));
    }
    // ff #26: target-null key (sets/session জাতীয়) candidate
    // নয় — বিশাল value channel দিয়ে পড়ে ফেলে দেওয়া হতো,
    // binder সমস্যাটাই ডেকে আনত। Chunk meta আলাদা পথে
    // পড়া হয় বলে সেটা থাকে।
    out.removeWhere((String k) =>
        _hugePrefsFileTarget(k) == null &&
        !k.startsWith('examelia_chapter_pack_chunks_v1_'));
    return out.toList();
  }

  /// getInstance ব্যর্থ হলে একবার rescue; startup আটকায় না
  /// (load background-এই চলে, সময়-বাজেট 25s)। ফেরত report।
  Future<void> rescueHugePrefs() async {
    if (_rescueAttempted || !packFilesSupported) return;
    _rescueAttempted = true;
    final Stopwatch sw = Stopwatch()..start();
    int found = 0;
    int removed = 0;
    int removedChars = 0;
    int failed = 0;
    try {
      await _loadPackIndexFile();
      final List<String> candidates = _rescueCandidateKeys();
      // Batch-এ চাওয়া: বেশিরভাগ key নেই, উত্তর ছোট। একটা
      // বিশাল value batch ভাঙলে ওই batch একটা একটা করে।
      const int batchSize = 40;
      for (int i = 0; i < candidates.length; i += batchSize) {
        if (sw.elapsed > const Duration(seconds: 25)) break;
        final List<String> batch = candidates.sublist(
            i, i + batchSize > candidates.length ? candidates.length : i + batchSize);
        Map<String, Object?> values;
        try {
          values = await _legacyReadKeys(batch)
              .timeout(const Duration(seconds: 6));
        } catch (_) {
          values = <String, Object?>{};
          for (final String k in batch) {
            // ff #26: ভেতরের loop-এও deadline — 25s বাজেট
            // অনেক পেরিয়ে load আটকে থাকত।
            if (sw.elapsed > const Duration(seconds: 25)) break;
            try {
              values.addAll(await _legacyReadKeys(<String>[k])
                  .timeout(const Duration(seconds: 6)));
            } catch (_) {
              // একটা value-ই binder সীমার বেশি — পড়া যাচ্ছে
              // না বলে মুছাও নয় (data loss), বাকিগুলো চলবে;
              // মোট আকার কমলে getInstance দিয়ে cleanup হবে।
              failed++;
            }
          }
        }
        for (final MapEntry<String, Object?> e in values.entries) {
          if (sw.elapsed > const Duration(seconds: 25)) break;
          final Object? v = e.value;
          if (v is! String || v.length <= 32 * 1024) continue;
          found++;
          final String? target = _hugePrefsFileTarget(e.key);
          // ey: সেটের prefs copy rescue-তে সরবে না — sets
          // file-এ সব আছে কিনা এখানে প্রমাণ হয় না, set
          // অদৃশ্য হওয়ার ঝুঁকি। বাকি বড় key সরলেই
          // getInstance চলবে, তখন cleanup যাচাই করে সরাবে।
          if (target == null) continue;
          if (await _backupRawToFile(target, v)) {
            if (await _legacyRemoveKey(e.key)) {
              removed++;
              removedChars += v.length;
            } else {
              failed++;
            }
          } else {
            failed++;
          }
        }
      }
      // Chunk অংশ: meta পাওয়া chapter-গুলোর অংশ একটা একটা
      // করে (প্রতি অংশ <128KB, channel-এ আসবে), জোড়া দিয়ে
      // file-এ backup+readback হলেই অংশ+meta সরবে।
      for (final String chapterKey in _downloadedChapters.toList()) {
        if (sw.elapsed > const Duration(seconds: 25)) break;
        try {
          final Map<String, Object?> metaMap = await _legacyReadKeys(
                  <String>[_chapterPackChunkMetaKey(chapterKey)])
              .timeout(const Duration(seconds: 6));
          final Object? meta = metaMap[_chapterPackChunkMetaKey(chapterKey)];
          String gen = '';
          int n = 0;
          if (meta is String && meta.isNotEmpty) {
            final Object? d = jsonDecode(meta);
            if (d is Map) {
              gen = '${d['g'] ?? ''}';
              n = (d['n'] as num?)?.toInt() ?? 0;
            }
          } else if (meta is int) {
            n = meta;
          }
          if (n <= 0) continue;
          final StringBuffer buf = StringBuffer();
          bool complete = true;
          for (int i = 0; i < n; i++) {
            final String partKey = gen.isEmpty
                ? _chapterPackChunkKey(chapterKey, i)
                : _chapterPackChunkGenKey(chapterKey, gen, i);
            final Map<String, Object?> partMap =
                await _legacyReadKeys(<String>[partKey])
                    .timeout(const Duration(seconds: 6));
            final Object? part = partMap[partKey];
            if (part is! String) {
              complete = false;
              break;
            }
            buf.writeln(part);
          }
          if (!complete) continue;
          final String raw = buf.toString();
          if (raw.length <= 32 * 1024) continue;
          found++;
          // ey: ভালো pack file আগেই থাকলে chunk raw দিয়ে
          // overwrite নয় (পুরনো copy rollback হতো)।
          final String? existingPack =
              await readPackFile(_chapterPackFileName(chapterKey));
          final bool packAlreadyGood = existingPack != null &&
              existingPack.isNotEmpty &&
              await _packRawDecodes(existingPack,
                  expectedHash: _packHash(chapterKey));
          if (packAlreadyGood ||
              await _backupRawToFile(_chapterPackFileName(chapterKey), raw)) {
            for (int i = 0; i < n; i++) {
              await _legacyRemoveKey(gen.isEmpty
                  ? _chapterPackChunkKey(chapterKey, i)
                  : _chapterPackChunkGenKey(chapterKey, gen, i));
            }
            await _legacyRemoveKey(_chapterPackChunkMetaKey(chapterKey));
            removed++;
            removedChars += raw.length;
          } else {
            failed++;
          }
        } catch (_) {
          failed++;
        }
      }
      prefsHealthReport =
          'prefs rescue: $found large keys, removed $removed, '
          '${(removedChars / 1024).toStringAsFixed(0)} K chars, '
          'failed $failed, ${sw.elapsed.inSeconds}s';
    } catch (e) {
      prefsHealthReport =
          'prefs rescue: failed (${e.runtimeType}'
          '${e is PlatformException ? ' code=${e.code}' : ''}), '
          'removed $removed keys before failure';
    }
  }

  /// Pack raw-এর meta/count যাচাই + decode: declared count
  /// থাকলে unique প্রশ্নসংখ্যার সঙ্গে মিলতে হবে, meta key
  /// থাকলে প্রত্যাশিত key/hash-এর সঙ্গে। ফেরত valid কিনা।
  Future<bool> _packRawDecodes(String raw,
      {String? expectedKey, String? expectedHash}) async {
    try {
      final (bool metaOk, int declared) = _packRawMeta(raw,
          expectedKey: expectedKey, expectedHash: expectedHash);
      if (!metaOk) return false;
      final (List<Question>, Set<String>) decoded =
          await compute(_decodeRemoteCache, raw);
      final Set<String> ids = decoded.$1.map((Question q) => q.id).toSet();
      if (ids.isEmpty || ids.length != decoded.$1.length) return false;
      if (declared > 0 && declared != ids.length) return false;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// (meta ঠিক কিনা, declared count — অজানা হলে -1)।
  (bool, int) _packRawMeta(String raw,
      {String? expectedKey, String? expectedHash}) {
    try {
      final String trimmed = raw.trimLeft();
      Map<dynamic, dynamic>? meta;
      if (trimmed.startsWith('{"_meta"')) {
        final String firstLine = trimmed.split('\n').first;
        final Object? d = jsonDecode(firstLine);
        if (d is Map) meta = d;
      } else if (trimmed.startsWith('{')) {
        // ei: পুরো বিশাল JSON main thread-এ decode নয় —
        // top-level key/count শুধু 'questions'-এর আগের
        // অংশ থেকে (encode-এর ক্রমেই থাকে)।
        final int qAt = trimmed.indexOf('"questions"');
        final String head = qAt >= 0
            ? trimmed.substring(0, qAt)
            : trimmed.substring(0, trimmed.length > 500 ? 500 : trimmed.length);
        String metaKey = '';
        final RegExpMatch? keyMatch = _eoRe2.firstMatch(head);
        if (keyMatch != null) {
          try {
            metaKey = jsonDecode('"${keyMatch.group(1)}"').toString();
          } catch (_) {
            metaKey = keyMatch.group(1) ?? '';
          }
        }
        final RegExpMatch? countMatch = _eoRe1.firstMatch(head);
        final int declared =
            countMatch == null ? -1 : int.parse(countMatch.group(1)!);
        if (expectedKey != null &&
            metaKey.isNotEmpty &&
            metaKey != expectedKey) {
          return (false, -1);
        }
        if (expectedHash != null &&
            metaKey.isNotEmpty &&
            _packHash(metaKey) != expectedHash) {
          return (false, -1);
        }
        return (true, declared);
      } else {
        return (false, -1);
      }
      if (meta == null) return (false, -1);
      final String metaKey = '${meta['key'] ?? ''}';
      if (expectedKey != null && metaKey.isNotEmpty && metaKey != expectedKey) {
        return (false, -1);
      }
      if (expectedKey != null && metaKey.isEmpty && meta['_meta'] != null) {
        return (false, -1);
      }
      if (expectedHash != null &&
          metaKey.isNotEmpty &&
          _packHash(metaKey) != expectedHash) {
        return (false, -1);
      }
      final int declared = (meta['count'] as num?)?.toInt() ?? -1;
      return (true, declared);
    } catch (_) {
      return (false, -1);
    }
  }

  /// Marker বসানো সত্যিই disk-এ লেখা হয়েছে কিনা ফেরত দেয় —
  /// লেখা ব্যর্থ হলে download সফল বলা যাবে না (akter,
  /// ২০২৬-১২-২৫: marker আগেই বসত, যাচাই হতো না)।
  /// ফেরত: (সফল কিনা, ব্যর্থ হলে DL-SAVE-MARKER-<কারণ>)।
  Future<(bool, String)> markChapterDownloaded(
      int classNo, String subject, String chapter,
      {String version = ''}) async {
    if (chapter.isEmpty) return (false, 'DL-SAVE-MARKER-EmptyChapter');
    await _loadPackIndexFile();
    final String key = chapterCacheKey(classNo, subject, chapter);
    final bool wasMarked = _downloadedChapters.contains(key);
    final String? prevVersion = _packVersions[key];
    _downloadedChapters.add(key);
    if (version.isNotEmpty) _packVersions[key] = version;
    String prefsCode = '';
    bool prefsOk = false;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (debugFailMarkerPrefs) {
        throw StateError('debug marker prefs failure');
      }
      prefsOk = await prefs.setString(
          _chapterDownloadKey, jsonEncode(_downloadedChapters.toList()));
      if (prefsOk) {
        await prefs.setString(
            _chapterPackIndexKey, jsonEncode(_chapterPackCounts));
      } else {
        prefsCode = 'DL-SAVE-MARKER-PrefsFalse';
      }
    } catch (e) {
      prefsCode = 'DL-SAVE-MARKER-${e.runtimeType}';
    }
    // Index file-ই আসল প্রমাণ; prefs cache ব্যর্থ হলেও চলবে।
    final (bool fileOk, String fileCode) = await _writePackIndexFile();
    final bool ok = fileOk || prefsOk;
    if (!ok && !wasMarked) {
      // Disk-এ না থাকলে memory-তেও সফল marker নয় (আগের
      // marker থাকলে সেটা আগের সফল download-এরই, থাকে)।
      _downloadedChapters.remove(key);
    }
    if (!ok) {
      // ff #38: marker fail হলে version-ও rollback — নাহলে
      // update plan ভাবত নতুন version আছে, pack নেই অথচ
      // download আর হতো না।
      if (prevVersion == null) {
        _packVersions.remove(key);
      } else {
        _packVersions[key] = prevVersion;
      }
    }
    // eh: offline তালিকা marker থেকে seed হয় — cache বাতিল।
    _subjectsCache.clear();
    _chaptersCache.clear();
    notifyListeners();
    return (ok, ok ? '' : (fileCode.isNotEmpty ? fileCode : prefsCode));
  }

  /// ei: download মোছায় memory থেকেও প্রশ্ন সরে (select/
  /// সেটে থাকা বাদে) + cache পরিষ্কার — নাহলে মোছা
  /// অধ্যায় offline আছে বলে দেখাত, জায়গাও ছাড়ত না।
  void _evictDownloadedFromMemory({
    Set<String> chapterKeys = const <String>{},
    Set<String> subjectKeys = const <String>{},
  }) {
    if (chapterKeys.isEmpty && subjectKeys.isEmpty) return;
    final Set<String> keepIds = <String>{
      ...selectedIds,
      for (final QuestionSet set in sets) ...set.questionIds,
    };
    bool belongs(Question q) {
      if (subjectKeys.contains(subjectCacheKey(q.classNo, q.subject))) {
        return true;
      }
      for (final String k in chapterKeys) {
        final List<String> parts = k.split('|');
        if (parts.length < 3) continue;
        final int c = int.tryParse(parts[0]) ?? 0;
        final String subj = parts[1];
        final String ch = parts.sublist(2).join('|');
        if (questionMatchesSubject(q, c, subj) &&
            (chapterMatches(q.chapter, ch) ||
                (ch == 'সাধারণ' && q.chapter.trim().isEmpty))) {
          return true;
        }
      }
      return false;
    }

    final int before = _remoteQuestions.length;
    _remoteQuestions = _remoteQuestions
        .where((Question q) => keepIds.contains(q.id) || !belongs(q))
        .toList();
    for (final String k in chapterKeys) {
      _loadedChapterPackKeys.remove(k);
    }
    _subjectsCache.clear();
    _chaptersCache.clear();
    if (_remoteQuestions.length != before) {
      _rebuildQuestions();
    } else {
      dataVersion.value++;
    }
  }

  /// ei: unique .part variant-সহ সব part file মোছা।
  Future<void> _deletePackParts(String packFileName) async {
    _streamBuffers.removeWhere((String name, StringBuffer _) =>
        name == '$packFileName.part' || name.startsWith('$packFileName.part.'));
    if (!packFilesSupported) return;
    await deletePackFile('$packFileName.part');
    for (final String name in await listPackFileNames()) {
      if (name.startsWith('$packFileName.part.')) {
        await deletePackFile(name);
      }
    }
  }

  /// আংশিক/ব্যর্থ download-এ আগের ভুল marker সরানো।
  /// Download মুছলে অধ্যায়ের pack file-ও মুছে যাবে।
  /// ff #13: ফেরত (সফল কিনা, error code) — আগে void ছিল,
  /// মোছা ব্যর্থ হলেও caller সফল ধরে নিত।
  Future<(bool, String)> unmarkChapterDownloaded(
      int classNo, String subject, String chapter) async {
    // eg: load-এর আগে remove করলে index load marker আবার
    // যোগ করে দিত (resurrect) — আগে load, তারপর mutate।
    await _loadPackIndexFile();
    final String key = chapterCacheKey(classNo, subject, chapter);
    // ff #11: চলমান persist/stream-এর ফল এই delete-এর পর
    // বসতে পারবে না (generation বাতিল)।
    _bumpChapterPackGen(key);
    _loadedSubjectPackCounts.remove(
        subjectCacheKey(normalizeClassNo(classNo), subject));
    final bool wasMarked = _downloadedChapters.remove(key);
    _chapterPackCounts.remove(key);
    _packVersions.remove(key);
    bool prefsOk = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (wasMarked) {
        prefsOk = await prefs.setString(
            _chapterDownloadKey, jsonEncode(_downloadedChapters.toList()));
      }
      prefsOk = await prefs.setString(
              _chapterPackIndexKey, jsonEncode(_chapterPackCounts)) &&
          prefsOk;
      await prefs.remove(_chapterPackPrefsKey(key));
      await _deleteChunkedPack(key);
    } catch (_) {
      prefsOk = false;
    }
    // Index file থেকেও marker সরুক — নাহলে restart-এ ফিরবে।
    // eg: await — পেছনে ছাড়লে এর মধ্যে আবার download/mark
    // হলে পুরনো delete নতুন pack file/marker মুছে দিত (race)।
    final (bool indexOk, String indexCode) = await _writePackIndexFile();
    bool fileOk = true;
    if (packFilesSupported) {
      fileOk = await deletePackFile(_chapterPackFileName(key));
      // File আগেই না থাকলে delete false দিতে পারে — আছে
      // কিনা দেখে তবেই ব্যর্থ ধরা।
      if (!fileOk &&
          await packFileExists(_chapterPackFileName(key)) == false) {
        fileOk = true;
      }
    }
    await _deletePackParts(_chapterPackFileName(key));
    _evictDownloadedFromMemory(chapterKeys: <String>{key});
    notifyListeners();
    // Web-এ index file নেই, prefs-ই প্রমাণ; mobile-এ
    // index file-ই আসল (prefs cache ব্যর্থ হলেও চলবে)।
    final bool ok = packFilesSupported ? (indexOk && fileOk) : prefsOk;
    return (
      ok,
      ok
          ? ''
          : (indexCode.isNotEmpty
              ? indexCode
              : (!fileOk ? 'DL-DELETE-File' : 'DL-DELETE-Prefs'))
    );
  }

  // ---- অধ্যায় pack file (akter, ২০২৬-১২-২৫) ----
  // আগে download করা অধ্যায় পুরো বিষয়ের সব প্রশ্নসহ একটা
  // বিশাল SharedPreferences string-এ লেখা হতো; বড় অধ্যায়ে
  // (HSC উচ্চতর গণিত ১৩৪৭ প্রশ্ন) লেখা ব্যর্থ হয়ে download
  // সফল হতো না। এখন শুধু ওই অধ্যায়ের প্রশ্ন+উত্তর আলাদা
  // file-এ (mobile) / অধ্যায়প্রতি আলাদা key-তে (web), লিখে
  // আবার পড়ে সংখ্যা মিললেই সফল।
  static const String _chapterPackIndexKey = 'examelia_chapter_pack_index_v1';
  final Map<String, int> _chapterPackCounts = <String, int>{};

  // ff #11: chapter pack generation — delete/unmark হলে
  // বাড়ে; চলমান persist/stream শেষে generation মিললেই
  // count/index বসে, নাহলে মোছা pack ফিরে আসত।
  final Map<String, int> _chapterPackGen = <String, int>{};
  int _chapterGenOf(String key) => _chapterPackGen[key] ?? 0;
  void _bumpChapterPackGen(String key) =>
      _chapterPackGen[key] = _chapterGenOf(key) + 1;

  // ff #9: subject pack একবার load হলে কয়টা ছিল — memory
  // -তে ততটা থাকলে আবার read+decode+merge নয়।
  final Map<String, int> _loadedSubjectPackCounts = <String, int>{};

  /// Test hook: file লেখা ব্যর্থ করানো (persist-failure যাচাই)।
  @visibleForTesting
  Future<(bool, String)> Function(String name, String contents)?
      packWriteOverride;

  @visibleForTesting
  static String packHashForTest(String key) => _packHash(key);

  static String _packHash(String key) {
    // FNV-1a 64-bit: run ভেদে একই নাম (String.hashCode নয়)।
    // Web (dart2js) 64-bit integer literal নিতে পারে না, তাই
    // একই hash দুই 32-bit অর্ধেকে ভেঙে হিসাব — ফলাফল
    // হুবহু আগেরটাই, পুরনো pack file/key orphan হবে না।
    // সব মধ্যবর্তী মান 2^53-এর নিচে, JavaScript-এ নির্ভুল।
    const int mod32 = 4294967296; // 2^32
    int hi = 0xcbf29ce4; // offset basis-এর উপরের অর্ধেক
    int lo = 0x84222325; // offset basis-এর নিচের অর্ধেক
    for (final int unit in key.codeUnits) {
      // lo ^= unit (শুধু নিচের 16 bit; JS bitwise signed
      // 32-bit বলে সরাসরি ^ নয়)।
      final int loLow = lo % 65536;
      lo = lo - loLow + (loLow ^ unit);
      // (hi,lo) *= 0x100000001b3 (prime hi=0x100, lo=0x1b3),
      // mod 2^64।
      final int loProduct = lo * 0x1b3;
      final int carry = loProduct ~/ mod32;
      hi = (hi * 0x1b3 + lo * 0x100 + carry) % mod32;
      lo = loProduct % mod32;
    }
    return hi.toRadixString(16).padLeft(8, '0') +
        lo.toRadixString(16).padLeft(8, '0');
  }

  static String _chapterPackFileName(String key) => 'ch_${_packHash(key)}.json';
  static String _subjectPackFileName(String subjectKey) =>
      'sub_${_packHash(subjectKey)}.json';
  static String _chapterPackPrefsKey(String key) =>
      'examelia_chapter_pack_v1_${_packHash(key)}';
  // Fallback chunked storage (akter, 2026-12-25): file লেখা
  // কোনো কারণে ব্যর্থ হলে (plugin না পৌঁছানোসহ) অধ্যায়
  // ১০০ প্রশ্নের chunk key-তে থাকে — এক বিশাল string নয়,
  // download তবু সফল হয়।
  static String _chapterPackChunkMetaKey(String key) =>
      'examelia_chapter_pack_chunks_v1_${_packHash(key)}';
  static String _chapterPackChunkKey(String key, int i) =>
      'examelia_chapter_pack_chunk_v1_${_packHash(key)}_$i';
  // ef: generation chunk key — নতুন pack আলাদা key-তে লিখে
  // meta একবারে বদলায়; মাঝপথে fail হলে পুরনো pack অক্ষত,
  // মিশ্র pack হয় না। Meta: JSON string {g: generation,
  // n: chunks}; পুরনো int meta-ও পড়া হয় (legacy key)।
  static String _chapterPackChunkGenKey(String key, String gen, int i) =>
      'examelia_chapter_pack_chunk_v1_${_packHash(key)}_g${gen}_$i';

  int _chunkGenCounter = 0;

  (String, int) _chunkMeta(SharedPreferences prefs, String key) {
    try {
      final String? raw = prefs.getString(_chapterPackChunkMetaKey(key));
      if (raw != null && raw.isNotEmpty) {
        final Object? d = jsonDecode(raw);
        if (d is Map) {
          return ('${d['g'] ?? ''}', (d['n'] as num?)?.toInt() ?? 0);
        }
      }
    } catch (_) {}
    try {
      return ('', prefs.getInt(_chapterPackChunkMetaKey(key)) ?? 0);
    } catch (_) {
      return ('', 0);
    }
  }

  Future<bool> _writeChunkedPack(String key, String rawJsonl) {
    return _serializedWrite<bool>('chunked:$key', () async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final List<String> lines = rawJsonl
            .split('\n')
            .where((String l) => l.trim().isNotEmpty)
            .toList();
        final String gen =
            '${DateTime.now().microsecondsSinceEpoch}_${_chunkGenCounter++}';
        int chunks = 0;
        Future<void> gcOrphans({required bool keepCurrent}) async {
          // ei: orphan GC — এই অধ্যায়ের সব chunk key-র মধ্যে
          // current generation ছাড়া বাকি (পুরনো gen/legacy/
          // ব্যর্থ লেখার অর্ধেক) মুছে যায়।
          final String prefix =
              'examelia_chapter_pack_chunk_v1_${_packHash(key)}_';
          final String keepPrefix = '${prefix}g${gen}_';
          for (final String k in prefs.getKeys().toList()) {
            if (!k.startsWith(prefix)) continue;
            if (keepCurrent && k.startsWith(keepPrefix)) continue;
            await prefs.remove(k);
          }
        }

        for (int i = 0; i < lines.length; i += 100) {
          final int end = i + 100 > lines.length ? lines.length : i + 100;
          final bool ok = await prefs.setString(
              _chapterPackChunkGenKey(key, gen, chunks),
              lines.sublist(i, end).join('\n'));
          if (!ok) {
            // ব্যর্থ লেখা: শুধু নতুন gen-এর orphan সরাও,
            // meta যেদিকে আছে (পুরনো pack) অক্ষত।
            final String prefix =
                'examelia_chapter_pack_chunk_v1_${_packHash(key)}_g${gen}_';
            for (final String k in prefs.getKeys().toList()) {
              if (k.startsWith(prefix)) await prefs.remove(k);
            }
            return false;
          }
          chunks++;
        }
        final bool metaOk = await prefs.setString(_chapterPackChunkMetaKey(key),
            jsonEncode(<String, dynamic>{'g': gen, 'n': chunks}));
        if (metaOk) {
          await gcOrphans(keepCurrent: true);
        } else {
          // Meta বসেনি: নতুন gen orphan, পুরনোটাই আসল।
          final String prefix =
              'examelia_chapter_pack_chunk_v1_${_packHash(key)}_g${gen}_';
          for (final String k in prefs.getKeys().toList()) {
            if (k.startsWith(prefix)) await prefs.remove(k);
          }
        }
        return metaOk;
      } catch (_) {
        return false;
      }
    });
  }

  Future<String?> _readChunkedPack(String key) {
    // ei: read-ও chunked chain-এ — write/delete-এর মাঝখানে
    // অর্ধেক generation পড়া হবে না।
    return _serializedWrite<String?>(
        'chunked:$key', () => _readChunkedPackInner(key));
  }

  Future<String?> _readChunkedPackInner(String key) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final (String gen, int chunks) = _chunkMeta(prefs, key);
      if (chunks <= 0) return null;
      final StringBuffer buf = StringBuffer();
      for (int i = 0; i < chunks; i++) {
        final String? part = prefs.getString(gen.isEmpty
            ? _chapterPackChunkKey(key, i)
            : _chapterPackChunkGenKey(key, gen, i));
        if (part == null) return null;
        buf.writeln(part);
      }
      return buf.toString();
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteChunkedPack(String key) {
    // ei: delete serialized (write-এর সঙ্গে একই chain) +
    // orphan GC — meta-র বাইরের সব gen/legacy chunk-ও যাবে।
    return _serializedWrite<void>('chunked:$key', () async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final String prefix =
            'examelia_chapter_pack_chunk_v1_${_packHash(key)}_';
        for (final String k in prefs.getKeys().toList()) {
          if (k.startsWith(prefix)) await prefs.remove(k);
        }
        await prefs.remove(_chapterPackChunkMetaKey(key));
      } catch (_) {}
    });
  }

  /// Download bar-এর count: memory-তে প্রশ্ন থাকলে সেটাই,
  /// নাহলে pack index-এর সংরক্ষিত সংখ্যা।
  int chapterPackStoredCount(int classNo, String subject, String chapter) =>
      _chapterPackCounts[chapterCacheKey(classNo, subject, chapter)] ?? 0;

  // ef: প্রতি file/key write chain — parallel write-এ পুরনো
  // snapshot-এর rename নতুনের পরে বসে rollback হতো। একই
  // key-র write call-ক্রমেই disk-এ যাবে।
  final Map<String, Future<void>> _writeChains = <String, Future<void>>{};

  Future<T> _serializedWrite<T>(String key, Future<T> Function() op) {
    final Future<void> prev = _writeChains[key] ?? Future<void>.value();
    final Future<T> result = prev.then((_) => op());
    final Future<void> tail = result.then<void>((_) {}, onError: (Object _) {});
    _writeChains[key] = tail;
    // ei: chain map cleanup — শেষ হলে entry সরাও।
    tail.whenComplete(() {
      if (identical(_writeChains[key], tail)) _writeChains.remove(key);
    });
    return result;
  }

  Future<(bool, String)> _writePack(String name, String contents) {
    return _serializedWrite<(bool, String)>('pack:$name', () {
      final Future<(bool, String)> Function(String, String)? override =
          packWriteOverride;
      if (override != null) return override(name, contents);
      return writePackFileAtomic(name, contents);
    });
  }

  /// অধ্যায়ের প্রশ্ন+উত্তর pack file-এ লেখে, আবার পড়ে
  /// সংখ্যা [expectedTotal]-এর সঙ্গে মিলিয়ে তবেই সফল।
  /// ফেরত: (সফল কিনা, error code, file-এ থাকা সংখ্যা)।
  Future<(bool, String, int)> persistChapterPack(
    int classNo,
    String subject,
    String chapter,
    List<Question> questions, {
    required int expectedTotal,
  }) async {
    final String key = chapterCacheKey(classNo, subject, chapter);
    final int gen = _chapterGenOf(key);
    // শুধু এই অধ্যায়ের প্রশ্ন, একই id একবার, tombstone বাদ।
    final Map<String, Question> byId = <String, Question>{};
    for (final Question q in questions) {
      if (_tombstoneIds.contains(q.id)) continue;
      if (!questionMatchesSubject(q, classNo, subject)) continue;
      // অধ্যায়হীন প্রশ্ন 'সাধারণ' অধ্যায়ে থাকে (split-এর নাম);
      // chapterMatches('', 'সাধারণ') false বলে আগে ওই
      // প্রশ্নগুলো pack থেকে বাদ গিয়ে DL-SAVE-PARTIAL হতো।
      final bool chapterOk = chapterMatches(q.chapter, chapter) ||
          (chapter == 'সাধারণ' && q.chapter.trim().isEmpty);
      if (!chapterOk) continue;
      byId[q.id] = q;
    }
    final List<Question> pack = byId.values.toList();
    if (pack.isEmpty || pack.length < expectedTotal) {
      return (false, 'DL-SAVE-PARTIAL', pack.length);
    }
    try {
      // Encode আলাদা isolate-এ: ১৩৪৭ প্রশ্নেও UI আটকাবে না।
      final String encoded = await compute(
        _encodeRemoteCache,
        <String, dynamic>{
          'v': 1,
          'key': key,
          'count': pack.length,
          'questions': pack.map((Question q) => q.toJson()).toList(),
          'tombstones': <String>[],
        },
      );
      String? readBack;
      if (packFilesSupported) {
        final (bool ok, String _) =
            await _writePack(_chapterPackFileName(key), encoded);
        if (ok) {
          readBack = await readPackFile(_chapterPackFileName(key));
        }
        if (readBack == null || readBack.isEmpty) {
          // Fallback: chunked storage-এ JSONL আকারে।
          final String lines = await compute(_encodeQuestionLines,
              pack.map((Question q) => q.toJson()).toList());
          final String rawLines =
              '{"_meta":1,"key":${jsonEncode(key)}}\n$lines';
          if (await _writeChunkedPack(key, rawLines)) {
            readBack = await _readChunkedPack(key);
          }
        }
        if (readBack == null || readBack.isEmpty) {
          cacheSaveFailed.value = true;
          return (false, 'DL-SAVE-FileSystem', 0);
        }
      } else {
        // Web: অধ্যায়প্রতি আলাদা key — পুরো বিষয়ের বিশাল
        // string নয়, তাই quota-তে আটকানোর ঝুঁকি অনেক কম।
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final bool ok =
            await prefs.setString(_chapterPackPrefsKey(key), encoded);
        if (!ok) {
          cacheSaveFailed.value = true;
          return (false, 'DL-SAVE-Quota', 0);
        }
        await prefs.reload();
        readBack = prefs.getString(_chapterPackPrefsKey(key));
      }
      if (readBack == null || readBack.isEmpty) {
        cacheSaveFailed.value = true;
        return (false, 'DL-SAVE-READBACK', 0);
      }
      final (List<Question>, Set<String>) decoded =
          await compute(_decodeRemoteCache, readBack);
      final Set<String> storedIds =
          decoded.$1.map((Question q) => q.id).toSet();
      final int stored = storedIds.length;
      // eh: exact id set — শুধু সংখ্যা মিললেই নয়, লেখা
      // প্রশ্নগুলোই file-এ আছে কিনা (stale/অন্য অধ্যায়ের
      // প্রশ্ন দিয়ে সংখ্যা মিলিয়ে success নয়)।
      final Set<String> wantIds = pack.map((Question q) => q.id).toSet();
      if (stored < expectedTotal ||
          storedIds.length != wantIds.length ||
          !storedIds.containsAll(wantIds)) {
        cacheSaveFailed.value = true;
        return (false, 'DL-SAVE-READBACK', stored);
      }
      if (gen != _chapterGenOf(key)) {
        // ff #11: এর মধ্যে delete হয়েছে — লেখা file সরিয়ে
        // ব্যর্থ বলো, মোছা pack ফিরবে না।
        if (packFilesSupported) {
          await deletePackFile(_chapterPackFileName(key));
        }
        return (false, 'DL-SAVE-Deleted', 0);
      }
      _chapterPackCounts[key] = stored;
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(
            _chapterPackIndexKey, jsonEncode(_chapterPackCounts));
        // পুরনো বিশাল subject-pack string আর দরকার নেই:
        // অধ্যায় file-এ চলে গেছে, prefs হালকা হোক। বিষয়ের
        // অন্য download করা অধ্যায়ের file আলাদা আছে, হারাবে না।
        if (packFilesSupported) {
          await prefs.remove(_packCacheKey(subjectCacheKey(classNo, subject)));
        }
      } catch (_) {}
      // Count index file-এও থাকুক (marker-এর সঙ্গে একই ঘর)।
      await _writePackIndexFile();
      cacheSaveFailed.value = false;
      return (true, '', stored);
    } catch (e) {
      cacheSaveFailed.value = true;
      return (false, 'DL-SAVE-${e.runtimeType}', 0);
    }
  }

  // --- Streaming chapter download (akter, ২০২৬-১২-২৫) ---
  // Page আসে, batch সঙ্গে সঙ্গে temp file-এ append হয়;
  // ১৩৪৭ প্রশ্ন একসঙ্গে memory-তে জমে না, একবারে বিশাল
  // jsonEncode-ও হয় না। শেষে readback count মিললে temp
  // file আসল নামে rename — মাঝপথে ব্যর্থ/বন্ধ হলে পুরনো
  // pack অক্ষত থাকে। Web-এ file নেই: batch লাইন buffer-এ
  // জমে শেষে অধ্যায় key-তে লেখা হয় (encode তবু batch ধরে)।
  final Map<String, StringBuffer> _streamBuffers = <String, StringBuffer>{};
  int _streamCounter = 0;

  Future<String> beginChapterPackStream(
      int classNo, String subject, String chapter) async {
    final String key = chapterCacheKey(classNo, subject, chapter);
    // ei: unique .part per stream — parallel একই অধ্যায়ের
    // দুই download একে অপরের .part মুছে/মিশিয়ে দেবে না।
    final String tmp =
        '${_chapterPackFileName(key)}.part.${DateTime.now().microsecondsSinceEpoch}_${_streamCounter++}';
    if (packFilesSupported) {
      final (bool ok, String _) =
          await _writePack(tmp, '{"_meta":1,"key":${jsonEncode(key)}}\n');
      if (!ok) {
        // File পথ ব্যর্থ (plugin/file system): buffer-এ জমিয়ে
        // শেষে chunked storage — download ফেল নয়।
        _streamBuffers[tmp] =
            StringBuffer('{"_meta":1,"key":${jsonEncode(key)}}\n');
      }
    } else {
      _streamBuffers[tmp] =
          StringBuffer('{"_meta":1,"key":${jsonEncode(key)}}\n');
    }
    return tmp;
  }

  Future<void> appendChapterPackStream(String tmp, List<Question> batch) {
    if (batch.isEmpty) return Future<void>.value();
    // ff #11: append serialized chain-এ — abort/delete-এর
    // সঙ্গে race-এ অর্ধেক/মোছা file-এ লেখা নয়।
    return _serializedWrite<void>(
        'stream:$tmp', () => _appendChapterPackStreamInner(tmp, batch));
  }

  Future<void> _appendChapterPackStreamInner(
      String tmp, List<Question> batch) async {
    final String lines = await compute(
        _encodeQuestionLines, batch.map((Question q) => q.toJson()).toList());
    if (_streamBuffers.containsKey(tmp)) {
      _streamBuffers[tmp]?.write(lines);
    } else if (packFilesSupported) {
      final (bool ok, String _) = packWriteOverride != null
          ? await packWriteOverride!(tmp, lines)
          : await appendPackFile(tmp, lines);
      if (!ok) {
        // মাঝপথে file ব্যর্থ: আগের batch temp file থেকে তুলে
        // buffer-এ, বাকিটা buffer-এই — শেষে chunked save।
        final String? soFar = await readPackFile(tmp);
        _streamBuffers[tmp] = StringBuffer(soFar ?? '');
        _streamBuffers[tmp]?.write(lines);
      }
    } else {
      _streamBuffers[tmp]?.write(lines);
    }
  }

  Future<void> abortChapterPackStream(String tmp) {
    return _serializedWrite<void>('stream:$tmp', () async {
      _streamBuffers.remove(tmp);
      if (packFilesSupported) await deletePackFile(tmp);
    });
  }

  /// Stream শেষ: readback decode করে unique count যাচাই,
  /// মিললেই rename + index। ফেরত persistChapterPack-এর মতো।
  Future<(bool, String, int)> finishChapterPackStream(
    String tmp,
    int classNo,
    String subject,
    String chapter, {
    required int expectedTotal,
  }) async {
    final String key = chapterCacheKey(classNo, subject, chapter);
    final int gen = _chapterGenOf(key);
    bool buffered = false;
    String? raw;
    try {
      buffered = _streamBuffers.containsKey(tmp);
      if (buffered) {
        raw = _streamBuffers[tmp]?.toString();
      } else if (packFilesSupported) {
        raw = await readPackFile(tmp);
      }
      if (raw == null || raw.isEmpty) {
        // ei: fail-এ .part থাকে — resume ওখান থেকে।
        return (false, 'DL-SAVE-READBACK', 0);
      }
      final (bool metaOk, int declared) = _packRawMeta(raw, expectedKey: key);
      if (!metaOk || (declared > 0 && declared != expectedTotal)) {
        cacheSaveFailed.value = true;
        return (false, 'DL-SAVE-PARTIAL', 0);
      }
      final (List<Question>, Set<String>) decoded =
          await compute(_decodeRemoteCache, raw);
      final Set<String> storedIds =
          decoded.$1.map((Question q) => q.id).toSet();
      final int stored = storedIds.length;
      // eh: exact — প্রত্যাশিত সংখ্যার বেশি unique id মানেই
      // stale/অন্য অংশ মিশেছে, duplicate line-ও নয়।
      if (stored != expectedTotal || decoded.$1.length != stored) {
        // ei: partial-এ .part মোছা নয় — হয়ে যাওয়া অংশ
        // resume-এ কাজে লাগবে।
        cacheSaveFailed.value = true;
        return (false, 'DL-SAVE-PARTIAL', stored);
      }
      bool saved = false;
      if (!buffered && packFilesSupported) {
        final (bool ok, String _) =
            await renamePackFile(tmp, _chapterPackFileName(key));
        saved = ok;
      }
      if (!saved) {
        // Fallback chain: file -> chunked storage (১০০/কী)।
        saved = await _writeChunkedPack(key, raw);
        if (saved) {
          final String? back = await _readChunkedPack(key);
          if (back == null || back.isEmpty) {
            saved = false;
          } else {
            // eh: chunked readback-ও exact id set যাচাই।
            final (List<Question>, Set<String>) backDecoded =
                await compute(_decodeRemoteCache, back);
            final Set<String> backIds =
                backDecoded.$1.map((Question q) => q.id).toSet();
            saved = backIds.length == storedIds.length &&
                backIds.containsAll(storedIds);
          }
        }
      }
      if (!saved) {
        // ei: chunked-ও ব্যর্থ হলে .part/buffer থাকে।
        cacheSaveFailed.value = true;
        return (false, 'DL-SAVE-Quota', 0);
      }
      // ei: সফল হলে .part/buffer পরিষ্কার — rename পথে
      // file সরে গেছে, chunked পথে এখানে মোছা হয়।
      _streamBuffers.remove(tmp);
      if (packFilesSupported) await deletePackFile(tmp);
      if (gen != _chapterGenOf(key)) {
        // ff #11: rename-এর পর delete হয়ে থাকলে file
        // সরাও, count/index বসবে না।
        if (packFilesSupported) {
          await deletePackFile(_chapterPackFileName(key));
        }
        return (false, 'DL-SAVE-Deleted', 0);
      }
      _chapterPackCounts[key] = stored;
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(
            _chapterPackIndexKey, jsonEncode(_chapterPackCounts));
        if (packFilesSupported) {
          await prefs.remove(_packCacheKey(subjectCacheKey(classNo, subject)));
        }
      } catch (_) {}
      // Count index file-এও থাকুক (marker-এর সঙ্গে একই ঘর)।
      await _writePackIndexFile();
      cacheSaveFailed.value = false;
      return (true, '', stored);
    } catch (e) {
      cacheSaveFailed.value = true;
      return (false, 'DL-SAVE-${e.runtimeType}', 0);
    }
  }

  /// Memory-তে থাকা download করা অধ্যায়ের ক্রম (eviction)।
  final List<String> _loadedChapterPackKeys = <String>[];

  // ei: pack load in-flight dedupe — একই অধ্যায়/বিষয়
  // parallel খুললে একবারই decode/merge।
  final Map<String, Future<int>> _chapterPackLoadJobs = <String, Future<int>>{};
  final Map<String, Future<int>> _subjectPackLoadJobs = <String, Future<int>>{};

  /// একসঙ্গে অনেক অধ্যায় memory-তে নয়: ২টার বেশি অধ্যায়
  /// pack থাকলে পুরনোটা (select/set-এ থাকা বাদে) ছেড়ে
  /// দেওয়া হয়; file আছে, আবার খুললে lazy load হবে।
  void _evictOldChapterPacks(String keepKey) {
    // ff #16: এক pass-এ সব পুরনো অধ্যায় evict — আগে প্রতি
    // অধ্যায়ে পুরো bank scan + পুরো rebuild হতো।
    final List<String> olds = <String>[];
    while (_loadedChapterPackKeys.length - olds.length > 2) {
      final String old = _loadedChapterPackKeys.firstWhere(
          (String k) => k != keepKey && !olds.contains(k),
          orElse: () => '');
      if (old.isEmpty) break;
      olds.add(old);
    }
    if (olds.isEmpty) return;
    for (final String old in olds) {
      _loadedChapterPackKeys.remove(old);
    }
    final List<(int, String, String)> scopes = <(int, String, String)>[];
    for (final String old in olds) {
      final List<String> parts = old.split('|');
      if (parts.length < 3) continue;
      scopes.add((
        int.tryParse(parts[0]) ?? 0,
        parts[1],
        parts.sublist(2).join('|'),
      ));
    }
    if (scopes.isEmpty) return;
    final Set<String> keepIds = <String>{
      ...selectedIds,
      for (final QuestionSet set in sets) ...set.questionIds,
    };
    _remoteQuestions = _remoteQuestions
        .where((Question q) =>
            keepIds.contains(q.id) ||
            !scopes.any(((int, String, String) sc) =>
                questionMatchesSubject(q, sc.$1, sc.$2) &&
                chapterMatches(q.chapter, sc.$3)))
        .toList();
    _rebuildQuestions();
    dataVersion.value++;
  }

  /// Pack file থেকে অধ্যায়ের প্রশ্ন memory-তে তোলে (একবারই;
  /// আগেই থাকলে আবার পড়ে না)। ফেরত: কয়টা প্রশ্ন পাওয়া গেল।
  Future<int> ensureChapterPackLoaded(
      int classNo, String subject, String chapter) {
    final String jobKey = chapterCacheKey(classNo, subject, chapter);
    final Future<int>? running = _chapterPackLoadJobs[jobKey];
    if (running != null) return running;
    late final Future<int> job;
    job = _ensureChapterPackLoadedInner(classNo, subject, chapter)
        .whenComplete(() {
      if (identical(_chapterPackLoadJobs[jobKey], job)) {
        _chapterPackLoadJobs.remove(jobKey);
      }
    });
    _chapterPackLoadJobs[jobKey] = job;
    return job;
  }

  Future<int> _ensureChapterPackLoadedInner(
      int classNo, String subject, String chapter) async {
    // Index file এখনো পড়া না হলে আগে পড়ো — offline count/
    // marker prefs-এর ওপর নির্ভর করে না।
    await _loadPackIndexFile();
    final int inMemory = chapterQuestionCount(classNo, subject, chapter);
    final int stored = chapterPackStoredCount(classNo, subject, chapter);
    // ef: stored==0 কিন্তু download marker আছে মানেই pack
    // file-এ প্রশ্ন থাকতে পারে — memory-তে কয়েকটা থাকলেই
    // ফিরে যাওয়া নয়, pack যাচাই/load হবে।
    final bool marked = _downloadedChapters
        .contains(chapterCacheKey(classNo, subject, chapter));
    if (inMemory > 0 && inMemory >= stored && !(stored == 0 && marked)) {
      return inMemory;
    }
    final String key = chapterCacheKey(classNo, subject, chapter);
    // eh: corrupt/খালি pack-এ থামা নয় — file, chunked,
    // prefs candidate একে একে decode করে প্রথম ভালোটা।
    // ff #17: candidate একটা একটা করে পড়া — ভালোটা
    // পেলেই থামা, বাকিগুলো আগেই memory-তে তোলা নয়।
    bool anyDataPresent = false;
    Future<int?> tryCandidate(String? raw) async {
      if (raw == null || raw.isEmpty) return null;
      anyDataPresent = true;
      try {
        // ei: candidate validate count/meta + belongs —
        // ভুল অধ্যায়ের/অর্ধেক pack দিয়ে ভালো count shrink
        // নয়, পরের candidate চেষ্টা হবে।
        final (bool metaOk, int declared) = _packRawMeta(raw, expectedKey: key);
        if (!metaOk) return null;
        final (List<Question>, Set<String>) decoded =
            await compute(_decodeRemoteCache, raw);
        final Set<String> decodedIds =
            decoded.$1.map((Question q) => q.id).toSet();
        if (decodedIds.isEmpty ||
            decodedIds.length != decoded.$1.length ||
            (declared > 0 && declared != decodedIds.length)) {
          return null;
        }
        final List<Question> belongs = decoded.$1
            .where((Question q) =>
                !_tombstoneIds.contains(q.id) &&
                questionMatchesSubject(q, classNo, subject) &&
                (chapterMatches(q.chapter, chapter) ||
                    (chapter == 'সাধারণ' && q.chapter.trim().isEmpty)))
            .toList();
        if (belongs.isEmpty) return null;
        final int tombstonedInPack = decoded.$1
            .where((Question q) => _tombstoneIds.contains(q.id))
            .length;
        if (stored > 0 && belongs.length + tombstonedInPack < stored) {
          return null;
        }
        await mergeRemotePack(belongs, _tombstoneIds, persist: false);
        _loadedChapterPackKeys.remove(key);
        _loadedChapterPackKeys.add(key);
        _evictOldChapterPacks(key);
        final int now = chapterQuestionCount(classNo, subject, chapter);
        // ei: count কখনো shrink নয়।
        final int best = now > belongs.length ? now : belongs.length;
        if (best > (_chapterPackCounts[key] ?? 0)) {
          _chapterPackCounts[key] = best;
        }
        return now;
      } catch (_) {
        return null;
      }
    }

    int? loaded;
    try {
      if (packFilesSupported) {
        if (await packFileLength(_chapterPackFileName(key)) > 0) {
          anyDataPresent = true;
        }
        loaded = await tryCandidate(
            await readPackFile(_chapterPackFileName(key)));
      }
      loaded ??= await tryCandidate(await _readChunkedPack(key));
      if (loaded == null) {
        final SharedPreferences prefs =
            await SharedPreferences.getInstance();
        loaded = await tryCandidate(
            prefs.getString(_chapterPackPrefsKey(key)));
      }
    } catch (_) {}
    if (loaded != null) return loaded;
    // eh: marker আছে অথচ কোথাও data-ই নেই (corrupt data
    // থাকলে নয় — সেটা repair-এর সুযোগ থাকে) — ভুয়া
    // marker পরিষ্কার, নাহলে offline আছে বলে দেখাত।
    if (marked && inMemory == 0 && !anyDataPresent) {
      await unmarkChapterDownloaded(classNo, subject, chapter);
    }
    return inMemory;
  }

  /// Download করা বিষয়ের pack file থেকে lazy load (বিষয়
  /// খুললেই; startup/Home-এ নয়)। পুরনো prefs pack থাকলে
  /// পড়ে file-এ migration + বিশাল string মোছা।
  Future<int> ensureSubjectPackLoaded(int classNo, String subject) {
    final String jobKey = subjectCacheKey(normalizeClassNo(classNo), subject);
    final Future<int>? running = _subjectPackLoadJobs[jobKey];
    if (running != null) return running;
    late final Future<int> job;
    job = _ensureSubjectPackLoadedInner(classNo, subject).whenComplete(() {
      if (identical(_subjectPackLoadJobs[jobKey], job)) {
        _subjectPackLoadJobs.remove(jobKey);
      }
    });
    _subjectPackLoadJobs[jobKey] = job;
    return job;
  }

  Future<int> _ensureSubjectPackLoadedInner(int classNo, String subject) async {
    final String key = subjectCacheKey(normalizeClassNo(classNo), subject);
    if (!_downloadedSubjects.contains(key)) return 0;
    final int inMemory = questionsForSubject(classNo, subject).length;
    // ff #9: পুরো subject pack আগেই memory-তে থাকলে
    // আবার read+decode+merge নয় (chapter-এর মতো early
    // exit; আগে inMemory হিসাব করেও ব্যবহার হতো না)।
    final int loadedCount = _loadedSubjectPackCounts[key] ?? 0;
    if (loadedCount > 0 && inMemory >= loadedCount) return inMemory;
    // eh: file corrupt/খালি হলেও prefs copy চেষ্টা হবে।
    // ff #17: candidate একটা একটা করে, ভালোটা পেলেই থামা।
    bool anyDataPresent = false;
    Future<int?> tryCandidate(String? raw, {bool fromPrefs = false}) async {
      if (raw == null || raw.isEmpty) return null;
      anyDataPresent = true;
      try {
        // ei: candidate validate count/meta + subject belongs।
        final (bool metaOk, int declared) = _packRawMeta(raw, expectedKey: key);
        if (!metaOk) return null;
        final (List<Question>, Set<String>) decoded =
            await compute(_decodeRemoteCache, raw);
        final Set<String> decodedIds =
            decoded.$1.map((Question q) => q.id).toSet();
        if (decodedIds.isEmpty ||
            decodedIds.length != decoded.$1.length ||
            (declared > 0 && declared != decodedIds.length)) {
          return null;
        }
        final List<Question> belongs = decoded.$1
            .where((Question q) =>
                !_tombstoneIds.contains(q.id) &&
                subjectCacheKey(q.classNo, q.subject) == key)
            .toList();
        final int tombstonedInPack = decoded.$1
            .where((Question q) => _tombstoneIds.contains(q.id))
            .length;
        if (belongs.isEmpty ||
            belongs.length + tombstonedInPack != decodedIds.length) {
          return null;
        }
        await mergeRemotePack(belongs, _tombstoneIds, persist: false);
        // Prefs copy থেকে উঠলে file-এ migration + prefs হালকা।
        if (packFilesSupported && fromPrefs) {
          try {
            final SharedPreferences prefs =
                await SharedPreferences.getInstance();
            final (bool wrote, String _) =
                await _writePack(_subjectPackFileName(key), raw);
            if (wrote) await prefs.remove(_packCacheKey(key));
          } catch (_) {}
        }
        final int now = questionsForSubject(classNo, subject).length;
        _loadedSubjectPackCounts[key] =
            now > belongs.length ? now : belongs.length;
        return now;
      } catch (_) {
        return null;
      }
    }

    int? loaded;
    try {
      if (packFilesSupported) {
        if (await packFileLength(_subjectPackFileName(key)) > 0) {
          anyDataPresent = true;
        }
        loaded = await tryCandidate(
            await readPackFile(_subjectPackFileName(key)));
      }
      if (loaded == null) {
        final SharedPreferences prefs =
            await SharedPreferences.getInstance();
        loaded = await tryCandidate(prefs.getString(_packCacheKey(key)),
            fromPrefs: true);
      }
    } catch (_) {}
    if (loaded != null) return loaded;
    // eh: marker আছে, data কোথাও নেই — ভুয়া marker পরিষ্কার।
    if (inMemory == 0 && !anyDataPresent) {
      _downloadedSubjects.remove(key);
      _completeSubjects.remove(key);
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(
            _packIndexKey, jsonEncode(_downloadedSubjects.toList()));
        await prefs.setString(
            _packCompleteKey, jsonEncode(_completeSubjects.toList()));
      } catch (_) {}
      _subjectsCache.clear();
      _chaptersCache.clear();
      dataVersion.value++;
      notifyListeners();
    }
    return inMemory;
  }

  /// এই অধ্যায়ের local প্রশ্নসংখ্যা (download যাচাই + bar-এর
  /// count): subject index থেকেই, পুরো bank scan নয়।
  int chapterQuestionCount(int classNo, String subject, String chapter) {
    if (chapter.isEmpty) return 0;
    int n = 0;
    for (final Question q in _subjectIndexQuestions(classNo, subject)) {
      if (questionMatchesSubject(q, classNo, subject) &&
          chapterMatches(q.chapter, chapter)) {
        n++;
      }
    }
    return n;
  }

  Set<String> get downloadedChapterKeys =>
      Set<String>.unmodifiable(_downloadedChapters);

  /// মাঝপথে থামা chapter stream আবার ধরো (download engine
  /// resume): .part file থাকলে সেটাই থাকে, ভেতরে থাকা
  /// প্রশ্নের id ফেরত আসে — বাকি page শুধু নামবে, হয়ে
  /// যাওয়া অংশ আবার নয় (২৫% rule অধ্যায়ের মাপে)।
  /// ফেরত: (tmp নাম, আগে থেকে থাকা id set) — না থাকলে
  /// নতুন stream শুরু করে খালি set।
  Future<(String, Set<String>)> resumeChapterPackStream(
      int classNo, String subject, String chapter) async {
    final String key = chapterCacheKey(classNo, subject, chapter);
    final String partPrefix = '${_chapterPackFileName(key)}.part';
    // ei: unique .part গুলোর মধ্যে সবচেয়ে বেশি salvage
    // হওয়াটাই resume-এর ভিত্তি (legacy canonical-সহ)।
    final List<String> partNames = <String>[partPrefix];
    if (packFilesSupported) {
      for (final String name in await listPackFileNames()) {
        if (name.startsWith('$partPrefix.') && !partNames.contains(name)) {
          partNames.add(name);
        }
      }
    }
    for (final String name in _streamBuffers.keys) {
      if ((name == partPrefix || name.startsWith('$partPrefix.')) &&
          !partNames.contains(name)) {
        partNames.add(name);
      }
    }
    String? bestTmp;
    Set<String> bestIds = <String>{};
    for (final String tmp in partNames) {
      final (String, Set<String>)? got =
          await _tryResumePart(tmp, key, classNo, subject, chapter);
      if (got != null && got.$2.length > bestIds.length) {
        bestTmp = got.$1;
        bestIds = got.$2;
      }
    }
    if (bestTmp != null) return (bestTmp, bestIds);
    final String fresh =
        await beginChapterPackStream(classNo, subject, chapter);
    return (fresh, <String>{});
  }

  Future<(String, Set<String>)?> _tryResumePart(String tmp, String key,
      int classNo, String subject, String chapter) async {
    // ed: .part যাচাই — meta line-এর key এই অধ্যায়েরই কিনা
    // (hash collision/পুরনো file হলে অন্য অধ্যায়ের প্রশ্ন এই
    // অধ্যায়ের pack-এ ঢুকত), আর শেষ লাইন অর্ধেক লেখা থাকলে
    // (kill মাঝপথে) পুরো progress ফেলে না দিয়ে ভালো লাইন
    // গুলো রেখে file পরিষ্কার করে resume। আগে decode fail
    // মানেই শুরু থেকে — আবার cursor page থেকে শুরু হলে
    // মাঝের page চিরকাল বাদ যেত (caller এখন সেটাও যাচাই করে)।
    if (packFilesSupported && !_streamBuffers.containsKey(tmp)) {
      final String? raw = await readPackFile(tmp);
      if (raw != null && raw.isNotEmpty) {
        final (Set<String>, String)? got = await compute(_salvageChapterPart,
            (raw, key, classNo, subject, chapter, _tombstoneIds.toList()));
        if (got != null) {
          if (got.$2.length != raw.length) {
            final (bool ok, String _) = await _writePack(tmp, got.$2);
            if (!ok) return null;
          }
          return (tmp, got.$1);
        }
      }
    }
    if (_streamBuffers.containsKey(tmp)) {
      final (Set<String>, String)? got = await compute(_salvageChapterPart, (
        _streamBuffers[tmp]!.toString(),
        key,
        classNo,
        subject,
        chapter,
        _tombstoneIds.toList()
      ));
      if (got != null) {
        _streamBuffers[tmp] = StringBuffer(got.$2);
        return (tmp, got.$1);
      }
      _streamBuffers.remove(tmp);
    }
    return null;
  }

  /// এই class-এর download করা অধ্যায়: key -> প্রশ্নসংখ্যা।
  Map<String, int> downloadedChaptersForClass(int classNo) {
    final String prefix = '${normalizeClassNo(classNo)}|';
    return <String, int>{
      for (final String k in _downloadedChapters)
        if (k.startsWith(prefix)) k: _chapterPackCounts[k] ?? 0,
    };
  }

  int downloadedQuestionCountForClass(int classNo) =>
      downloadedChaptersForClass(classNo)
          .values
          .fold<int>(0, (int a, int b) => a + b);

  /// Subject unit-এর download করা প্রশ্নসংখ্যা (update plan)।
  int downloadedCountForSubject(int classNo, String subject) {
    final String prefix =
        '${normalizeClassNo(classNo)}|${canonicalSubject(subject)}|';
    int n = 0;
    _chapterPackCounts.forEach((String k, int v) {
      if (k.startsWith(prefix) && _downloadedChapters.contains(k)) n += v;
    });
    return n;
  }

  /// Pack folder-এ আসল storage (byte) — অনুমান নয়।
  Future<int> packStorageBytes() async {
    if (!packFilesSupported) return 0;
    final Map<String, int> sizes = await listPackFileSizes();
    return sizes.values.fold<int>(0, (int a, int b) => a + b);
  }

  Future<int> packStorageBytesForClass(int classNo) async {
    if (!packFilesSupported) return 0;
    final Map<String, int> sizes = await listPackFileSizes();
    int total = 0;
    int withParts(String fileName) {
      int sum = sizes[fileName] ?? 0;
      sizes.forEach((String name, int bytes) {
        if (name == '$fileName.part' || name.startsWith('$fileName.part.')) {
          sum += bytes;
        }
      });
      return sum;
    }

    for (final String k in downloadedChaptersForClass(classNo).keys) {
      // eh: .part-ও storage হিসাবে (unique variant-সহ)।
      total += withParts(_chapterPackFileName(k));
    }
    final String prefix = '${normalizeClassNo(classNo)}|';
    for (final String k in _downloadedSubjects) {
      if (!k.startsWith(prefix)) continue;
      total += withParts(_subjectPackFileName(k));
    }
    return total;
  }

  /// পুরো class-এর download মুছে ফেলো: অধ্যায় file + index
  /// + version। অন্য class ছোঁয়া হয় না। ফেরত: মোছা অধ্যায়।
  /// ff #13: শেষ delete-এর error ('' = সফল)।
  String lastDeleteError = '';

  Future<int> deleteClassDownloads(int classNo) async {
    await _loadPackIndexFile();
    final List<String> keys = downloadedChaptersForClass(classNo).keys.toList();
    for (final String k in keys) {
      _bumpChapterPackGen(k); // ff #11
      _downloadedChapters.remove(k);
      _chapterPackCounts.remove(k);
      _packVersions.remove(k);
      _loadedChapterPackKeys.remove(k);
      if (packFilesSupported) {
        await deletePackFile(_chapterPackFileName(k));
      }
      await _deletePackParts(_chapterPackFileName(k));
      await _deleteChunkedPack(k);
    }
    // Subject unit version-ও সরুক (নাহলে update plan ভুল হবে)।
    final String prefix = '${normalizeClassNo(classNo)}|';
    _packVersions.removeWhere((String k, String v) => k.startsWith(prefix));
    // eb: পুরো-বিষয় pack + marker-ও মুছবে — আগে শুধু
    // অধ্যায় মুছত, subject pack file/marker থেকে গিয়ে
    // "download করা" দেখাত আর জায়গাও খেত।
    final List<String> subjectKeys =
        _downloadedSubjects.where((String k) => k.startsWith(prefix)).toList();
    for (final String k in subjectKeys) {
      _downloadedSubjects.remove(k);
      _completeSubjects.remove(k);
      if (packFilesSupported) {
        await deletePackFile(_subjectPackFileName(k));
      }
      await _deletePackParts(_subjectPackFileName(k));
    }
    for (final String k in subjectKeys) {
      _loadedSubjectPackCounts.remove(k);
    }
    bool prefsOk = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      prefsOk = await prefs.setString(
          _chapterDownloadKey, jsonEncode(_downloadedChapters.toList()));
      prefsOk = await prefs.setString(
              _chapterPackIndexKey, jsonEncode(_chapterPackCounts)) &&
          prefsOk;
      prefsOk = await prefs.setString(
              _packIndexKey, jsonEncode(_downloadedSubjects.toList())) &&
          prefsOk;
      prefsOk = await prefs.setString(
              _packCompleteKey, jsonEncode(_completeSubjects.toList())) &&
          prefsOk;
      for (final String k in subjectKeys) {
        await prefs.remove(_packCacheKey(k));
      }
      // অধ্যায় pack-এর prefs copy-ও (web/chunk fallback)।
      for (final String k in keys) {
        await prefs.remove(_chapterPackPrefsKey(k));
      }
    } catch (_) {
      prefsOk = false;
    }
    final (bool indexOk, String indexCode) = await _writePackIndexFile();
    // ff #13: মোছা ব্যর্থ হলে lastDeleteError-এ জানা যাবে
    // (return আগের মতোই মোছা অধ্যায়ের সংখ্যা)।
    lastDeleteError = (packFilesSupported ? indexOk : prefsOk)
        ? ''
        : (indexCode.isNotEmpty ? indexCode : 'DL-DELETE-Prefs');
    _evictDownloadedFromMemory(
      chapterKeys: keys.toSet(),
      subjectKeys: subjectKeys.toSet(),
    );
    notifyListeners();
    return keys.length;
  }

  static String subjectCacheKey(int classNo, String subject) =>
      '${normalizeClassNo(classNo)}|${canonicalSubject(subject)}';
  static const String _selfTestKey = 'examelia_selftest_history_v1';

  /// Examelia watermark: default ON, শুধু Settings থেকে বদলানো যায়।
  bool watermarkEnabled = true;

  /// উত্তরমালায় প্রশ্নের পাশে বোর্ডের নাম+সাল দেখাবে কিনা
  /// (Settings → Exam Settings থেকে বদলানো যায়, default
  /// চালু — আগের মতোই)। শুধু উত্তরমালায়; প্রশ্নপত্রের
  /// board tag আগের format বাছাই অনুযায়ীই থাকবে।
  bool answerKeyBoardName = true;

  /// OMR Generate কোথায় দেখাবে (Settings → Exam Settings):
  /// Home-এ সবসময় চালু (toggle নেই)। প্রশ্নপত্র/উত্তরমালা
  /// preview আর সেভ করা সেটে default বন্ধ — চালু করলেই
  /// ওই জায়গায় OMR বাটন আসবে (akter, ২০২৬-১২-২৪)।
  bool omrInPaper = false;
  bool omrInSavedSet = false;

  /// Self Test ইতিহাস (তারিখ/বিষয়/score/ভুল প্রশ্নের id)।
  List<Map<String, dynamic>> selfTestHistory = <Map<String, dynamic>>[];

  /// Settings: theme 'white' / 'dark' / 'amoled', font ছোট-বড়,
  /// ভাষা 'bn' (বাংলা) / 'en' (English)।
  String themeName = 'white';
  double fontScale = 0.95; // default Very Small; saved choice থাকলে সেটাই আসবে
  // Passage fullscreen reading-এর নিজের font মাপ (15–28):
  // global fontScale দিয়ে গুণ হয় না, বাছা মাপটাই থাকে আর
  // app বন্ধ/খুললেও সেভ থাকে (akter, ২০২৬-১২-২৬)।
  double readingFontSize = 19;
  String language = 'bn'; // নতুন user/first open: বাংলা default
  // fo: English Version Translate Settings থেকে চালু
  // করলেই প্রশ্নে Translate বাটন আসবে (akter)।
  bool translateEnabled = false;
  // eg customize: নিজের class/group-এর বাইরে কিছু দেখাবে না।
  bool customizeEnabled = false;
  int customizeClass = 0;
  String customizeDivision = '';
  bool customizeCardDismissed = false;
  bool _settingsDirty = false;
  bool _settingsLoaded = false;
  Future<void>? _settingsLoadJob;
  Map<String, int> cachedHomeCounts = <String, int>{};

  /// Settings শুধু (ভাষা/theme/font/watermark) app শুরুর আগেই
  /// দ্রুত পড়া — পুরো question cache load-এর অপেক্ষায় ভাষা
  /// বাংলা হয়ে থাকবে না, exit/re-enter-এ reset হবে না
  /// (akter, ২০২৬-১২-২৪)। আলাদা ছোট key-ও পড়ে, যাতে বড়
  /// prefs লেখা ব্যর্থ হলেও ভাষা থাকে।
  /// Settings-এর আসল ঘর: আলাদা ছোট secure ফাইল।
  /// SharedPreferences-এর একই XML ফাইলে MB-র question cache-ও
  /// থাকে; Android apply() পুরো ফাইলটা পেছনে লেখে — বড় ফাইলে
  /// লেখা শেষ হওয়ার আগেই app background থেকে kill হলে
  /// theme/language বদল হারিয়ে default ফিরে আসত
  /// (akter, ২০২৬-১২-২৪: AMOLED→White, English→বাংলা)।
  /// Secure storage আলাদা ফাইলে সঙ্গে সঙ্গে commit হয়।
  static const FlutterSecureStorage _settingsSecure = FlutterSecureStorage();
  static const String _settingsSecureKey = 'examelia_settings_secure_v1';
  static const String _countsSecureKey = 'examelia_home_counts_secure_v1';

  void _applySettingsJson(Map<String, dynamic> j) {
    themeName = (j['theme'] ?? themeName).toString();
    fontScale =
        ((j['fontScale'] as num?)?.toDouble() ?? fontScale).clamp(0.80, 1.65);
    readingFontSize =
        ((j['readingFontSize'] as num?)?.toDouble() ?? readingFontSize)
            .clamp(15, 28);
    language = (j['language'] ?? language).toString() == 'en' ? 'en' : 'bn';
    watermarkEnabled = j['watermark'] != false;
    answerKeyBoardName = j['answerKeyBoardName'] != false;
    omrInPaper = j['omrInPaper'] == true;
    omrInSavedSet = j['omrInSavedSet'] == true;
    customizeEnabled = j['customizeEnabled'] == true;
    customizeClass = (j['customizeClass'] as num?)?.toInt() ?? 0;
    customizeDivision = (j['customizeDivision'] ?? '').toString();
    customizeCardDismissed = j['customizeCardDismissed'] == true;
    translateEnabled = j['translateEnabled'] == true;
  }

  Future<void> loadSettingsFast() {
    if (_settingsLoaded) return Future<void>.value();
    // ei: shared future — parallel caller একই load-ই
    // অপেক্ষা করবে, secure/prefs বারবার পড়া নয় (Home slow)।
    return _settingsLoadJob ??= _loadSettingsFastInner().whenComplete(() {
      _settingsLoadJob = null;
    });
  }

  Future<void> _loadSettingsFastInner() async {
    if (_settingsLoaded) return;
    bool readOk = false;
    // ১) Secure ফাইল আগে — এটাই সবশেষ বদল।
    try {
      // Settings + counts পাশাপাশি পড়া — পরপর পড়ায় প্রথম
      // frame দেরি হতো; দুটোই শেষ হলে একবারে apply+notify,
      // মাঝখানে default মানের কোনো frame নয়।
      final List<String?> secureBoth =
          await Future.wait<String?>(<Future<String?>>[
        _settingsSecure.read(key: _settingsSecureKey),
        _settingsSecure.read(key: _countsSecureKey),
      ]);
      readOk = true;
      final String? secureRaw = secureBoth[0];
      if (secureRaw != null && secureRaw.isNotEmpty) {
        _applySettingsJson(jsonDecode(secureRaw) as Map<String, dynamic>);
        // eg: corrupt home-counts আলাদা try — আগে counts
        // parse fail হলে পুরো secure settings বাদ গিয়ে
        // পুরনো prefs মান theme/language overwrite করত।
        try {
          final String? countsRaw = secureBoth[1];
          if (countsRaw != null && countsRaw.isNotEmpty) {
            final Object? d = jsonDecode(countsRaw);
            if (d is Map) {
              cachedHomeCounts = <String, int>{
                for (final e in d.entries)
                  if (e.value is num) '${e.key}': (e.value as num).toInt()
              };
            }
          }
        } catch (_) {}
        currentPalette = paletteFor(themeName);
        _settingsLoaded = true;
        _appearanceChanged();
        notifyListeners();
        return;
      }
    } catch (_) {
      // Secure পড়া না গেলে (web/test) পুরনো prefs পথই চলবে।
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      readOk = true;
      final String? raw = prefs.getString(_settingsKey); // eh: reload নয়
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> j = jsonDecode(raw) as Map<String, dynamic>;
        themeName = (j['theme'] ?? themeName).toString();
        fontScale = ((j['fontScale'] as num?)?.toDouble() ?? fontScale)
            .clamp(0.80, 1.65);
        readingFontSize =
            ((j['readingFontSize'] as num?)?.toDouble() ?? readingFontSize)
                .clamp(15, 28);
        language = (j['language'] ?? language).toString() == 'en' ? 'en' : 'bn';
        watermarkEnabled = j['watermark'] != false;
        answerKeyBoardName = j['answerKeyBoardName'] != false;
        omrInPaper = j['omrInPaper'] == true;
        omrInSavedSet = j['omrInSavedSet'] == true;
        customizeEnabled = j['customizeEnabled'] == true;
        customizeClass = (j['customizeClass'] as num?)?.toInt() ?? 0;
        customizeDivision = (j['customizeDivision'] ?? '').toString();
        customizeCardDismissed = j['customizeCardDismissed'] == true;
        translateEnabled = j['translateEnabled'] == true;
      }
      final String? lang = prefs.getString('examelia_language_v1');
      if (lang != null) language = lang == 'en' ? 'en' : 'bn';
      final String? theme = prefs.getString('examelia_theme_v1');
      if (theme != null && theme.isNotEmpty) themeName = theme;
      final double? font = prefs.getDouble('examelia_font_v1');
      if (font != null) fontScale = font.clamp(0.80, 1.65);
      final double? readingFont = prefs.getDouble('examelia_reading_font_v1');
      if (readingFont != null) {
        readingFontSize = readingFont.clamp(15, 28);
      }
      final bool? wm = prefs.getBool('examelia_watermark_v1');
      if (wm != null) watermarkEnabled = wm;
      final bool? akb = prefs.getBool('examelia_answer_key_board_v1');
      if (akb != null) answerKeyBoardName = akb;
      final bool? trLegacy = prefs.getBool('examelia_translate_v1');
      if (trLegacy != null) translateEnabled = trLegacy;
      // eg: legacy OMR key না থাকলে (null) settings JSON-এর
      // মান মুছবে না — শুধু non-null হলেই override।
      final bool? omrPaperLegacy = prefs.getBool('examelia_omr_in_paper_v1');
      if (omrPaperLegacy != null) omrInPaper = omrPaperLegacy;
      final bool? omrSavedLegacy =
          prefs.getBool('examelia_omr_in_saved_set_v1');
      if (omrSavedLegacy != null) omrInSavedSet = omrSavedLegacy;
      try {
        final String? countsRaw = prefs.getString('examelia_home_counts_v1');
        if (countsRaw != null && countsRaw.isNotEmpty) {
          final Object? d = jsonDecode(countsRaw);
          if (d is Map)
            cachedHomeCounts = <String, int>{
              for (final e in d.entries)
                if (e.value is num) '${e.key}': (e.value as num).toInt()
            };
        }
      } catch (_) {}
    } catch (_) {}
    currentPalette = paletteFor(themeName);
    // ei: loaded শুধু সত্যিই পড়া গেলে — দুটোই ব্যর্থ হলে
    // পরের call-এ আবার চেষ্টা, default সিল নয়।
    if (readOk) _settingsLoaded = true;
    _appearanceChanged();
    notifyListeners();
    if (!readOk) return;
    // পুরনো prefs থেকে পড়া settings secure ফাইলে তুলে রাখো —
    // পরেরবার থেকে kill হলেও হারাবে না।
    unawaited(_writeSettingsSecure());
  }

  Future<void> _writeSettingsSecure() async {
    try {
      await _settingsSecure.write(
        key: _settingsSecureKey,
        value: jsonEncode(<String, dynamic>{
          'theme': themeName,
          'fontScale': fontScale,
          'fontScaleVersion': 4,
          'readingFontSize': readingFontSize,
          'language': language,
          'watermark': watermarkEnabled,
          'answerKeyBoardName': answerKeyBoardName,
          'omrInPaper': omrInPaper,
          'omrInSavedSet': omrInSavedSet,
          'customizeEnabled': customizeEnabled,
          'customizeClass': customizeClass,
          'customizeDivision': customizeDivision,
          'customizeCardDismissed': customizeCardDismissed,
          'translateEnabled': translateEnabled,
        }),
      );
    } catch (_) {}
  }

  /// Home হিসাবও secure ফাইলে — count-up-এর cached total
  /// kill-এর পরেও থাকবে, ০ থেকে শুরু নয়।
  Timer? _homeCountsSaveTimer;
  Completer<void>? _homeCountsSaveCompleter;

  Future<void> saveHomeCounts(Map<String, int> counts) {
    // eh: একই counts বারবার লেখা নয় (startup churn)।
    if (cachedHomeCounts.length == counts.length &&
        counts.entries.every(
            (MapEntry<String, int> e) => cachedHomeCounts[e.key] == e.value)) {
      return Future<void>.value();
    }
    cachedHomeCounts = Map<String, int>.of(counts);
    // ei: debounce + serialized — Home rebuild-এ প্রতি
    // count বদলে secure+prefs write নয়, শেষ মানটাই একবার।
    _homeCountsSaveCompleter ??= Completer<void>();
    final Future<void> done = _homeCountsSaveCompleter!.future;
    _homeCountsSaveTimer?.cancel();
    _homeCountsSaveTimer = Timer(const Duration(milliseconds: 800), () {
      unawaited(_flushHomeCounts());
    });
    return done;
  }

  Future<void> _flushHomeCounts() async {
    _homeCountsSaveTimer?.cancel();
    _homeCountsSaveTimer = null;
    final Completer<void>? completer = _homeCountsSaveCompleter;
    _homeCountsSaveCompleter = null;
    await _serializedWrite<void>('home-counts', () async {
      final Map<String, int> snapshot = Map<String, int>.of(cachedHomeCounts);
      try {
        await _settingsSecure.write(
            key: _countsSecureKey, value: jsonEncode(snapshot));
      } catch (_) {}
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('examelia_home_counts_v1', jsonEncode(snapshot));
      } catch (_) {}
    });
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  /// প্রতি প্রশ্নের reaction / priority / star rating (ফোনেই সেভ থাকে)।
  final Map<String, String> reactions = <String, String>{}; // got/wrong/doubt
  final Map<String, String> priorities = <String, String>{}; // high/medium/low
  final Map<String, int> ratings = <String, int>{}; // 0-5

  List<Question> questions = <Question>[];

  /// প্রশ্ন/marks বদলালে বাড়ে — তালিকা screen শুধু তখনই rebuild হয়,
  /// background sync-এর অন্য notify-তে নয়।
  final ValueNotifier<int> dataVersion = ValueNotifier<int>(0);

  /// Select বদলালে বাড়ে — শুধু select বক্স আর নিচের বার rebuild হয়,
  /// পুরো প্রশ্নের তালিকা নয় (আগে এক tap-এ পুরো screen + সব প্রশ্ন
  /// scan হতো, তাই select দেরিতে দেখাত, দ্বিতীয় tap-এ deselect হতো)।
  final ValueNotifier<int> selectionVersion = ValueNotifier<int>(0);
  void _bumpSelection() => selectionVersion.value++;

  /// প্রতি প্রশ্নের নিজস্ব select notifier: একটা প্রশ্ন select করলে
  /// শুধু ওই কার্ডের বক্সটাই rebuild হয় — তালিকার সব কার্ডের বক্স নয়
  /// (১৩–১৫টা select-এর পর প্রতিটা tap-এ সব বক্স rebuild হয়ে
  /// স্লো লাগত, akter ২০২৬-১২-২১)।
  final Map<String, ValueNotifier<bool>> _selectionNotifiers =
      <String, ValueNotifier<bool>>{};
  ValueNotifier<bool> selectionNotifier(String id) {
    final ValueNotifier<bool>? hit = _selectionNotifiers.remove(id);
    if (hit != null) {
      _selectionNotifiers[id] = hit; // LRU: শেষে
      return hit;
    }
    // ff #37: map অনির্দিষ্টকাল বাড়ত — ১০২৪ cap, পুরনো
    // non-selected entry সরানো হয় (dispose নয়: widget
    // এখনো শুনতে পারে; ওই card আবার এলে নতুন notifier
    // সঠিক মান নিয়েই তৈরি হবে)।
    while (_selectionNotifiers.length >= 1024) {
      String? evict;
      for (final String k in _selectionNotifiers.keys) {
        if (!selectedIds.contains(k)) {
          evict = k;
          break;
        }
      }
      if (evict == null) break;
      _selectionNotifiers.remove(evict);
    }
    final ValueNotifier<bool> n =
        ValueNotifier<bool>(selectedIds.contains(id));
    _selectionNotifiers[id] = n;
    return n;
  }
  void _syncSelectionNotifier(String id) {
    final ValueNotifier<bool>? n = _selectionNotifiers[id];
    if (n != null) n.value = selectedIds.contains(id);
  }

  /// Marks (reaction/priority/star) বদলালে বাড়ে — কার্ডের marks সারি
  /// শুধু তখনই rebuild হয়, Store-এর যেকোনো notify-তে নয়।
  final ValueNotifier<int> marksVersion = ValueNotifier<int>(0);

  /// শুধু theme/language/font বদলালে বাড়ে — root MaterialApp
  /// শুধু এতেই rebuild হয়। আগে Store-এর যেকোনো notify-তে
  /// (background sync/download/cache) পুরো app tree rebuild
  /// হতো, চলমান Self Test-এর মাঝখানেও (akter, ২০২৬-১২-২৫)।
  final ValueNotifier<int> appearanceVersion = ValueNotifier<int>(0);
  void _appearanceChanged() => appearanceVersion.value++;
  List<QuestionSet> sets = <QuestionSet>[];

  /// fy (akter, গুরুতর): saved set/marks কোন account-এর —
  /// আগে owner ছিল না বলে একই ফোনে নতুন account খুললেই
  /// আগের account-এর সব saved set দেখা যেত আর নতুন
  /// account-এ push-ও হয়ে যেত। এখন owner মিললেই শুধু
  /// দেখা/push; অন্য account এলে local copy সরে যায়
  /// (আসল account-এর server copy অক্ষত থাকে)।
  String setsOwnerUid = '';
  static const String _setsOwnerKey = 'examelia_sets_owner_v1';

  /// gd (live audit FAIL): logout→guest Browse-এ আগের user-এর
  /// saved set/count/drawer দেখা যেত, reload-এর পর guest Saved
  /// পুরো খুলে যেত। Root: set memory-তে থাকলেই সব screen
  /// দেখাত, কে login আছে তা দেখত না। এখন একটাই gate:
  /// activeUid (live login) owner-এর সঙ্গে মিললেই set দৃশ্যমান।
  /// Guest/logout/reload-guest-এ activeUid ফাঁকা = কিছুই নয়।
  String activeUid = '';
  bool get setsVisible =>
      activeUid.isNotEmpty && activeUid == setsOwnerUid;
  List<QuestionSet> get visibleSets =>
      setsVisible ? sets : const <QuestionSet>[];

  /// Logout/guest-এ memory থেকে set/marks সরিয়ে তালা।
  /// Disk copy মোছে না — owner ফিরে login করলে bindSetsOwner
  /// আবার পড়ে নেবে (load job reset করা হলো বলে)।
  void lockSets() {
    activeUid = '';
    sets = <QuestionSet>[];
    deletedSetIds.clear();
    reactions.clear();
    priorities.clear();
    ratings.clear();
    _savedSetQuestions = <Question>[];
    cachedHomeCounts.remove('sets');
    setsLoaded = false;
    _setsLoadJob = null;
    dataVersion.value++;
    marksVersion.value++;
    notifyListeners();
  }

  Future<void> _persistSetsOwner() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_setsOwnerKey, setsOwnerUid);
    } catch (_) {}
  }

  /// Login-এর পর/sync-এর আগে ডাকতে হয়। Owner ফাঁকা হলে
  /// (fy-র আগের local copy) এই account-ই owner ধরা হয় —
  /// akter নিজের login-এ update পেলেই তাঁর সেট তাঁরই থাকে।
  Future<void> bindSetsOwner(String uid) async {
    if (uid.isEmpty) return;
    await loadSetsFast();
    if (setsOwnerUid == uid) {
      if (activeUid != uid) {
        activeUid = uid;
        dataVersion.value++;
        notifyListeners();
      }
      return;
    }
    if (setsOwnerUid.isEmpty) {
      setsOwnerUid = uid;
      activeUid = uid;
      await _persistSetsOwner();
      _persistSetsInBackground();
      return;
    }
    // অন্য account: আগের account-এর saved কিছুই দেখা/
    // push হবে না। Server-এ তাঁর copy আছেই, ফিরে login
    // করলে pull হয়ে আসবে।
    sets = <QuestionSet>[];
    deletedSetIds.clear();
    reactions.clear();
    priorities.clear();
    ratings.clear();
    _savedSetQuestions = <Question>[];
    cachedHomeCounts.remove('sets');
    setsOwnerUid = uid;
    activeUid = uid;
    _setsRawCorrupt = false;
    _setsFileCorrupt = false;
    await _persistSetsOwner();
    await _saveSets();
    await _saveMarks();
    schedulePersistSavedSetQuestions();
    dataVersion.value++;
    marksVersion.value++;
    notifyListeners();
  }

  /// সেভ করা সেট ফোনের storage থেকে পড়া শেষ হয়েছে কিনা।
  /// আগে সেট পড়া হতো পুরো load()-এর একদম শেষে — বড় remote
  /// cache decode/pack index-এর পরে — তাই Saved tab/Home-এ
  /// সেট আসতে দেরি হতো, internet না থাকলে আরো (akter,
  /// ২০২৬-১২-২৬)। এখন শুধু সেট+deleted-id আগে পড়া হয়
  /// (loadSetsFast), বাকি load পেছনে চলে; account sync তার
  /// পরে background-এ মেশে।
  bool setsLoaded = false;
  Future<void>? _setsLoadJob;

  // ea: সেভ করা সেটের raw JSON-ই parse না হলে (ভাঙা/corrupt)
  // disk-এর copy overwrite করা বন্ধ — নাহলে একটা corrupt
  // entry-তে সব সেট অদৃশ্য হয়ে পরের save-এ চিরতরে মুছত।
  bool _setsRawCorrupt = false;

  // সেটের আসল ঘর আলাদা file (mobile): আগে সেট শুধু
  // SharedPreferences-এ ছিল — prefs-এ বড় cache/pack string
  // জমলে ছোট সেট লেখাও পুরো বিশাল XML rewrite/quota-য়
  // ব্যর্থ বা ৮ সেকেন্ডের বেশি ধীর হয়ে Auto/Sort দুই পথেই
  // 'Set could not be saved' আসত (নাম ঠিক থাকলেও)। Marker/
  // index-এর মতোই (pack_index.json) সেটও এখন file-এ;
  // prefs পুরনো copy শুধু migration/fallback (web-এ file
  // নেই বলে prefs-ই ঘর, সেখানে regenerable cache সরিয়ে
  // জায়গা করা হয়)। Envelope-এ deleted id-ও থাকে, নাহলে
  // পুরনো prefs copy থেকে মোছা সেট ফিরে আসত।
  static const String _setsFileName = 'saved_sets_v1.json';
  bool _setsFileCorrupt = false;

  /// Test hook: prefs-এ সেট লেখা ব্যর্থ করানো (বড় prefs/
  /// quota-র অনুকরণ) — file পথে সেভ তবু সফল হতে হবে।
  @visibleForTesting
  bool debugFailSetsPrefs = false;

  /// Entry ধরে parse: একটা ভাঙা entry বাদ, বাকি সব সেট থাকে।
  /// Top-level JSON/list-ই ভাঙা হলে null (overwrite বন্ধের সংকেত)।
  List<QuestionSet>? _parseSetsRaw(String sRaw) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(sRaw);
    } catch (_) {
      return null;
    }
    if (decoded is! List) return null;
    return _parseSetsList(decoded);
  }

  /// ff #24: decoded list সরাসরি parse — আগে encode করে
  /// আবার decode হতো (তিনবার ঘোরানো)।
  List<QuestionSet> _parseSetsList(List<dynamic> decoded) {
    final List<QuestionSet> out = <QuestionSet>[];
    for (final dynamic e in decoded) {
      try {
        if (e is Map) {
          out.add(QuestionSet.fromJson(Map<String, dynamic>.from(e)));
        }
      } catch (_) {
        // ভাঙা entry শুধু বাদ — বাকি সেট অক্ষত।
      }
    }
    return out;
  }

  Future<void> loadSetsFast() => _setsLoadJob ??= _loadSetsFastInner();

  Future<void> _loadSetsFastInner() async {
    // File copy আগে (আসল ঘর), prefs পুরনো copy পরে শুধু
    // migration union — একই id-তে file-ই জেতে, deleted
    // দুই জায়গা থেকেই union, তাই মোছা সেট ফিরবে না।
    final List<QuestionSet> fromFile = <QuestionSet>[];
    bool fileRead = false;
    if (packFilesSupported) {
      try {
        final String? raw = await readPackFile(_setsFileName);
        if (raw != null && raw.isNotEmpty) {
          final Object? decoded = jsonDecode(raw);
          if (decoded is Map && decoded['sets'] is List) {
            // ew: fileRead শুধু সত্যিই parse হলেই — corrupt
            // file-কে 'পড়া হয়েছে' ধরে ০ সেট দেখানো নয়।
            fileRead = true;
            fromFile.addAll(
                _parseSetsList(decoded['sets'] as List<dynamic>));
            final Object? del = decoded['deleted'];
            if (del is List) {
              deletedSetIds.addAll(del.map((dynamic e) => e.toString()));
            }
            final Object? owner = decoded['owner'];
            if (owner is String && owner.isNotEmpty) {
              setsOwnerUid = owner;
            }
          } else if (decoded is List) {
            fileRead = true;
            fromFile.addAll(_parseSetsRaw(raw) ?? <QuestionSet>[]);
          } else {
            _setsFileCorrupt = true;
          }
        } else if (await packFileExists(_setsFileName) == true) {
          // File আছে অথচ পড়া যায়নি — খালি ধরে overwrite নয়।
          _setsFileCorrupt = true;
        }
      } catch (_) {
        _setsFileCorrupt = true;
      }
    }
    // ew: file-এর সেট সঙ্গে সঙ্গে memory-তে — Home count/
    // Saved list বড় prefs পড়ার অপেক্ষায় আটকাবে না (prefs
    // ধীর/hang হলেও আসল সংখ্যা file থেকেই দেখাবে)। Prefs
    // union পরে এসে যোগ/বাদ ঠিক করে দেবে।
    if (fromFile.isNotEmpty && sets.isEmpty) {
      sets = fromFile
          .where((QuestionSet e) => !deletedSetIds.contains(e.id))
          .toList();
      if (sets.isNotEmpty) {
        cachedHomeCounts['sets'] = sets.length;
        dataVersion.value++;
        notifyListeners();
      }
    }
    final List<QuestionSet> fromPrefs = <QuestionSet>[];
    bool prefsRead = false;
    try {
      // ew: বড় prefs-এ getInstance আটকে থাকলে চিরকাল
      // অপেক্ষা নয় — timeout-এ file-এর সেটই চলবে।
      final SharedPreferences prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 4));
      prefsRead = true;
      // মুছে ফেলা set-এর id সেটের আগেই — নাহলে মুছে ফেলা
      // set এক মুহূর্তের জন্য ফিরে দেখাত/sync-এ ফিরে আসত।
      try {
        final List<String>? deleted =
            prefs.getStringList('examelia_deleted_sets_v1');
        if (deleted != null) deletedSetIds.addAll(deleted);
      } catch (_) {}
      if (setsOwnerUid.isEmpty) {
        setsOwnerUid = prefs.getString(_setsOwnerKey) ?? '';
      }
      final String? sRaw = prefs.getString(_setsKey);
      if (sRaw != null && sRaw.isNotEmpty) {
        final List<QuestionSet>? parsed = _parseSetsRaw(sRaw);
        if (parsed == null) {
          _setsRawCorrupt = true;
        } else {
          fromPrefs.addAll(parsed);
        }
      }
    } catch (_) {
      // Prefs পড়া ব্যর্থ হলেও file/memory-র সেট থাকবে;
      // পরের load-এ আবার চেষ্টা হবে (job ছেড়ে দেওয়া হয়)।
      // ea: পড়াই যায়নি এমন copy খালি তালিকা দিয়ে মোছা নয়।
      if (!fileRead) {
        _setsRawCorrupt = true;
        _setsLoadJob = null;
      }
    }
    // ক্রম file-এরটাই (নতুন সেট আগে); prefs-এর শুধু
    // file-এ না থাকা পুরনো সেট শেষে যোগ হয়।
    final Map<String, QuestionSet> byId = <String, QuestionSet>{};
    for (final QuestionSet s in fromFile) {
      if (s.id.isNotEmpty) byId[s.id] = s;
    }
    for (final QuestionSet s in fromPrefs) {
      if (s.id.isNotEmpty) byId.putIfAbsent(s.id, () => s);
    }
    final List<QuestionSet> loaded = byId.values
        .where((QuestionSet e) => !deletedSetIds.contains(e.id))
        .toList();
    if (sets.isEmpty) {
      sets = loaded;
    } else {
      // এর মধ্যে memory-তে নতুন/বদলানো সেট থাকলে সেটাই
      // জিতবে; disk-এর বাকিগুলো শুধু যোগ হবে।
      final Set<String> have = sets.map((QuestionSet e) => e.id).toSet();
      sets = <QuestionSet>[
        ...sets.where((QuestionSet e) => !deletedSetIds.contains(e.id)),
        ...loaded.where((QuestionSet e) => !have.contains(e.id)),
      ];
    }
    // ew: setsLoaded শুধু সত্যিই পড়া গেলে (file parse বা
    // prefs পড়া)। দুটোই ব্যর্থ হলে Home/Saved '০ সেট' ভুল
    // দেখাবে না — cached সংখ্যা থাকবে, job ছেড়ে দেওয়ায়
    // পরের loadSetsFast call-এ আবার চেষ্টা হবে।
    if (fileRead || prefsRead) {
      setsLoaded = true;
      if (sets.isNotEmpty) {
        cachedHomeCounts['sets'] = sets.length;
      } else {
        cachedHomeCounts.remove('sets');
      }
    } else {
      _setsLoadJob = null;
    }
    dataVersion.value++;
    notifyListeners();
    // সেটের প্রশ্নগুলোও ফোনের cache থেকে সঙ্গে সঙ্গে memory-তে
    // — সেট খুললেই internet ছাড়া পুরো প্রশ্ন দেখাবে।
    unawaited(ensureSavedSetQuestionsLoaded());
  }

  /// সেভ করা সেটের প্রশ্নের নিজস্ব ছোট local cache (pack file,
  /// web-এ prefs): সাধারণ remote cache cap (৫০০০/২MB)-এ
  /// সেটের প্রশ্ন বাদ পড়ে যেত, আর download করা অধ্যায়ের
  /// pack lazy বলে memory-তে থাকত না — তাই সেট খুললে
  /// ০/কম প্রশ্ন দেখাত আর internet ছাড়া আসতই না। এখন
  /// সেটে থাকা প্রতিটা প্রশ্ন (memory-তে থাকলেই) এখানে
  /// সেভ থাকে; সেট খোলা মানেই local থেকে পুরোটা।
  static const String _savedSetQuestionsFile = 'saved_set_questions_v1.json';
  static const String _savedSetQuestionsKey = 'examelia_saved_set_questions_v1';
  List<Question> _savedSetQuestions = <Question>[];
  bool _savedSetQuestionsLoaded = false;
  // eg: load fail (corrupt/পড়া যায়নি) হলে persist বন্ধ —
  // নাহলে subset/খালি দিয়ে ভালো copy overwrite হতো।
  bool _savedSetQuestionsLoadFailed = false;
  Future<void>? _savedSetQuestionsJob;
  Timer? _savedSetQuestionsSaveTimer;

  Future<void> ensureSavedSetQuestionsLoaded() {
    if (_savedSetQuestionsLoadFailed && _savedSetQuestionsJob == null) {
      // স্পষ্ট আবার চাইলে retry; persist ততক্ষণ বন্ধই থাকে।
      _savedSetQuestionsLoadFailed = false;
      _savedSetQuestionsLoaded = false;
    }
    return _savedSetQuestionsJob ??= _loadSavedSetQuestions();
  }

  Future<void> _loadSavedSetQuestions() async {
    try {
      String? raw;
      if (packFilesSupported) {
        raw = await readPackFile(_savedSetQuestionsFile);
      }
      if (raw == null || raw.isEmpty) {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        raw = prefs.getString(_savedSetQuestionsKey);
      }
      if (raw != null && raw.isNotEmpty) {
        final (List<Question>, Set<String>) decoded =
            await compute(_decodeRemoteCache, raw);
        _savedSetQuestions = decoded.$1
            .where((Question q) => !_tombstoneIds.contains(q.id))
            .toList();
        if (_savedSetQuestions.isNotEmpty) {
          // Incremental merge: পুরো bank rebuild নয়, শুধু
          // সেটের প্রশ্নগুলোই index-এ বসে।
          await mergeRemotePack(_savedSetQuestions, _tombstoneIds,
              persist: false);
        }
      }
    } catch (_) {
      _savedSetQuestionsJob = null;
      _savedSetQuestionsLoadFailed = true;
    }
    _savedSetQuestionsLoaded = true;
  }

  /// সেট বদলালে/সেটের প্রশ্ন memory-তে এলে cache আবার লেখা
  /// (debounce — প্রতি tap-এ file লেখা নয়)।
  void schedulePersistSavedSetQuestions() {
    if (!_savedSetQuestionsLoaded) {
      // ef: load চলমান থাকলেও অপেক্ষা — আগে job থাকলে
      // timer বসত, load শেষের আগেই subset overwrite হতো।
      unawaited(ensureSavedSetQuestionsLoaded()
          .then((_) => schedulePersistSavedSetQuestions()));
      return;
    }
    _savedSetQuestionsSaveTimer?.cancel();
    _savedSetQuestionsSaveTimer = Timer(const Duration(milliseconds: 800), () {
      unawaited(persistSavedSetQuestionsNow());
    });
  }

  Future<void> persistSavedSetQuestionsNow() {
    _savedSetQuestionsSaveTimer?.cancel();
    // ef: serial write + load শেষ না হলে আগে load।
    return _serializedWrite<void>('saved-set-questions', () async {
      if (!_savedSetQuestionsLoaded) {
        await ensureSavedSetQuestionsLoaded();
      }
      await _persistSavedSetQuestionsInner();
    });
  }

  Future<void> _persistSavedSetQuestionsInner() async {
    if (_savedSetQuestionsLoadFailed) return;
    try {
      final Set<String> wantIds = <String>{
        for (final QuestionSet s in sets) ...s.questionIds,
      };
      final Map<String, Question> byId = <String, Question>{
        // আগের cache-এর প্রশ্নও থাকবে (এখন memory-তে না
        // থাকলেও), যতক্ষণ কোনো সেটে আছে।
        for (final Question q in _savedSetQuestions)
          if (wantIds.contains(q.id)) q.id: q,
        for (final String id in wantIds)
          if (questionById(id) != null) id: questionById(id)!,
      };
      _savedSetQuestions = byId.values.toList();
      final String encoded = await compute(
        _encodeRemoteCache,
        <String, dynamic>{
          'v': 1,
          'count': _savedSetQuestions.length,
          'questions':
              _savedSetQuestions.map((Question q) => q.toJson()).toList(),
          'tombstones': <String>[],
        },
      );
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (packFilesSupported) {
        final (bool ok, String _) =
            await _writePack(_savedSetQuestionsFile, encoded);
        if (ok) {
          // en: পুরনো বড় prefs copy সরাও — নাহলে prefs
          // বিশাল থেকে read PlatformException দিত।
          await prefs.remove(_savedSetQuestionsKey);
          return;
        }
        // en: mobile-এ file fail হলে বিশাল string prefs-এ
        // নয় (সেটাই prefs নষ্ট করত); পরের বদলে আবার চেষ্টা।
        cacheSaveFailed.value = true;
        return;
      }
      await prefs.setString(_savedSetQuestionsKey, encoded);
    } catch (_) {
      // Cache লেখা ব্যর্থ হলে সেট নিজে অক্ষত (prefs-এ আছে);
      // পরের বদলে আবার চেষ্টা হবে।
    }
  }

  @visibleForTesting
  void resetSavedSetsLoadForTest() {
    setsLoaded = false;
    _setsLoadJob = null;
    _setsRawCorrupt = false;
    _setsFileCorrupt = false;
    debugFailSetsPrefs = false;
    _savedSetQuestionsLoaded = false;
    _savedSetQuestionsLoadFailed = false;
    _savedSetQuestionsJob = null;
    _savedSetQuestions = <Question>[];
  }

  /// নিজের যোগ করা প্রশ্ন (ফোনে সেভ থাকে) আর Supabase থেকে আসা
  /// প্রকাশিত প্রশ্ন (cache থাকে, offline-এও দেখা যায়)।
  List<Question> _localQuestions = <Question>[];
  bool _localRawCorrupt = false;
  List<Question> _remoteQuestions = <Question>[];
  Set<String> _tombstoneIds = <String>{};

  /// id দিয়ে সরাসরি খোঁজা (৭৫ হাজার প্রশ্নে linear scan নয়)।
  Map<String, Question> _byId = <String, Question>{};

  /// class|subject index: chapter/subject খুললে শুধু ওই বিষয়ের
  /// প্রশ্নই scan হয়, পুরো ৭৫ হাজার নয়। Data বদলালে একবার তৈরি।
  Map<String, List<Question>> _subjectIndex = <String, List<Question>>{};
  // eh: division refcount — প্রশ্ন সরলে/বদলালে পুরনো
  // division তালিকায় থেকে যেত (delta-তে বাদ হতো না)।
  Map<String, Map<String, int>> _subjectDivisions =
      <String, Map<String, int>>{};

  /// (subject, EV?, class, division) -> count, একবার হিসাব।
  Map<(String, bool, int, String), int> groupCounts =
      <(String, bool, int, String), int>{};
  int subjectCount = 0;
  int chapterCount = 0;

  // Incremental merge-এর index (akter, ২০২৬-১২-২৪): পেজের
  // ২৫টা প্রশ্ন merge হলেই আগে পুরো cache (২৫ হাজার+) আবার
  // rebuild হতো — প্রশ্নের পেজ বদলালেই app ধীর লাগত। এখন
  // ছোট pack শুধু নিজের জায়গায় বসে, বাকি index অক্ষত।
  Map<String, int> _questionPos = <String, int>{};
  Map<String, int> _remotePos = <String, int>{};
  Map<String, int> _subjectRefCount = <String, int>{};
  Map<String, int> _chapterRefCount = <String, int>{};

  final Map<String, List<String>> _subjectsCache = <String, List<String>>{};
  final Map<String, List<String>> _chaptersCache = <String, List<String>>{};

  /// শুধু এই class+subject-এর প্রশ্ন (Admission HSC-তে, EV জোড়াসহ)।
  List<Question> questionsForSubject(int classNo, String subject) {
    classNo = normalizeClassNo(classNo);
    final Set<String> names = <String>{subject};
    final String? bangla = banglaSubjectForEnglishVersion(subject);
    if (bangla != null) names.add(bangla);
    final String? ev = englishVersionName(subject);
    if (ev != null) names.add(ev);
    final List<Question> out = <Question>[];
    for (final int c in visibleClassNos(classNo)) {
      for (final String n in names) {
        final List<Question>? list = _subjectIndex['$c|$n'];
        if (list != null) out.addAll(list);
      }
      if (c == 13 && classNo == 11) {
        for (final String n in admissionSubjectsForHsc(subject)) {
          if (names.contains(n)) continue;
          final List<Question>? list = _subjectIndex['13|$n'];
          if (list != null) out.addAll(list);
        }
      }
    }
    return out;
  }

  /// ff #27: subject index-এর list-গুলো সরাসরি (copy
  /// ছাড়া) — শুধু পড়ার জন্য, caller বদলাবে না।
  Iterable<Question> _subjectIndexQuestions(
      int classNo, String subject) sync* {
    classNo = normalizeClassNo(classNo);
    final Set<String> names = <String>{subject};
    final String? bangla = banglaSubjectForEnglishVersion(subject);
    if (bangla != null) names.add(bangla);
    final String? ev = englishVersionName(subject);
    if (ev != null) names.add(ev);
    for (final int c in visibleClassNos(classNo)) {
      for (final String n in names) {
        final List<Question>? list = _subjectIndex['$c|$n'];
        if (list != null) yield* list;
      }
      if (c == 13 && classNo == 11) {
        for (final String n in admissionSubjectsForHsc(subject)) {
          if (names.contains(n)) continue;
          final List<Question>? list = _subjectIndex['13|$n'];
          if (list != null) yield* list;
        }
      }
    }
  }

  bool hasSubjectQuestions(int classNo, String subject) {
    // ff #27: শুধু খালি কিনা জানতে পুরো list copy নয়।
    classNo = normalizeClassNo(classNo);
    final Set<String> names = <String>{subject};
    final String? bangla = banglaSubjectForEnglishVersion(subject);
    if (bangla != null) names.add(bangla);
    final String? ev = englishVersionName(subject);
    if (ev != null) names.add(ev);
    for (final int c in visibleClassNos(classNo)) {
      for (final String n in names) {
        if ((_subjectIndex['$c|$n'] ?? const <Question>[]).isNotEmpty) {
          return true;
        }
      }
      if (c == 13 && classNo == 11) {
        for (final String n in admissionSubjectsForHsc(subject)) {
          if ((_subjectIndex['13|$n'] ?? const <Question>[]).isNotEmpty) {
            return true;
          }
        }
      }
    }
    return false;
  }

  /// পুরো বিষয়টা download হয়ে offline cache-এ আছে কিনা।
  /// থাকলে chapter খুলতে আর download নয়, exit/reopen/update-এর
  /// পরেও থাকবে।
  bool isSubjectDownloaded(int classNo, String subject) {
    classNo = normalizeClassNo(classNo);
    final Set<String> names = <String>{subject};
    final String? bangla = banglaSubjectForEnglishVersion(subject);
    if (bangla != null) names.add(bangla);
    final String? ev = englishVersionName(subject);
    if (ev != null) names.add(ev);
    for (final int c in visibleClassNos(classNo)) {
      for (final String n in names) {
        if (_completeSubjects.contains(subjectCacheKey(c, n))) return true;
      }
      if (c == 13 && classNo == 11) {
        for (final String n in admissionSubjectsForHsc(subject)) {
          if (_completeSubjects.contains(subjectCacheKey(c, n))) return true;
        }
      }
    }
    return false;
  }

  /// নিজের + Supabase মিলিয়ে চূড়ান্ত তালিকা।
  /// একই id হলে Supabase-এরটাই জেতে; tombstone থাকলে প্রশ্নটা সরে যায়।
  List<Question>? _rebuildLocalSnapshot;
  List<Question>? _rebuildRemoteSnapshot;
  Set<String>? _rebuildTombstoneSnapshot;

  void _rebuildQuestions() {
    // ei: unchanged হলে skip — একই local/remote object
    // তালিকা + একই tombstone-এ পুরো index আবার বানানো আর
    // dataVersion bump নয় (Home/background sync slow)।
    final List<Question>? localSnap = _rebuildLocalSnapshot;
    final List<Question>? remoteSnap = _rebuildRemoteSnapshot;
    final Set<String>? tombSnap = _rebuildTombstoneSnapshot;
    if (localSnap != null &&
        remoteSnap != null &&
        tombSnap != null &&
        localSnap.length == _localQuestions.length &&
        remoteSnap.length == _remoteQuestions.length &&
        tombSnap.length == _tombstoneIds.length &&
        tombSnap.containsAll(_tombstoneIds)) {
      bool same = true;
      for (int i = 0; i < localSnap.length; i++) {
        if (!identical(localSnap[i], _localQuestions[i])) {
          same = false;
          break;
        }
      }
      if (same) {
        for (int i = 0; i < remoteSnap.length; i++) {
          if (!identical(remoteSnap[i], _remoteQuestions[i])) {
            same = false;
            break;
          }
        }
      }
      if (same) return;
    }
    // এক pass-এ byId (Map insertion order-ই আগের ক্রম রাখে,
    // remote একই id-তে বসলে জায়গা বদলায় না) — আগে order
    // list + আবার _byId বানিয়ে মোট ৩ pass হতো, বড় cache-এ
    // download merge-এর সময় UI আটকাত (ANR audit ২০২৬-১২-২৩)।
    final Map<String, Question> byId = <String, Question>{};
    for (final Question q in _localQuestions) {
      byId[q.id] = q;
    }
    for (final Question q in _remoteQuestions) {
      byId[q.id] = q;
    }
    if (_tombstoneIds.isNotEmpty) {
      byId.removeWhere((String id, Question _) => _tombstoneIds.contains(id));
    }
    _byId = byId;
    questions = byId.values.toList();
    _questionPos = <String, int>{
      for (int i = 0; i < questions.length; i++) questions[i].id: i,
    };
    _remotePos = <String, int>{
      for (int i = 0; i < _remoteQuestions.length; i++)
        _remoteQuestions[i].id: i,
    };
    // Index/count এক pass-এ; screen build-এ আর পুরো scan নয়।
    _subjectIndex = <String, List<Question>>{};
    _subjectDivisions = <String, Map<String, int>>{};
    groupCounts = <(String, bool, int, String), int>{};
    _subjectRefCount = <String, int>{};
    _chapterRefCount = <String, int>{};
    for (final Question q in questions) {
      _indexDelta(q, 1);
    }
    subjectCount = _subjectRefCount.length;
    chapterCount = _chapterRefCount.length;
    _subjectsCache.clear();
    _chaptersCache.clear();
    _rebuildLocalSnapshot = List<Question>.of(_localQuestions);
    _rebuildRemoteSnapshot = List<Question>.of(_remoteQuestions);
    _rebuildTombstoneSnapshot = Set<String>.of(_tombstoneIds);
    dataVersion.value++;
  }

  /// একটা প্রশ্ন index/count-এ যোগ (+1) বা বাদ (-1)।
  /// _rebuildQuestions আর incremental merge দুটোই এটাই
  /// ব্যবহার করে, তাই দুই পথের হিসাব কখনো আলাদা হবে না।
  void _indexDelta(Question q, int delta) {
    final int c = normalizeClassNo(q.classNo);
    final String subjectKey = '$c|${q.subject}';
    final String division = canonicalDivision(q.division);
    if (delta > 0) {
      (_subjectIndex[subjectKey] ??= <Question>[]).add(q);
    } else {
      _subjectIndex[subjectKey]?.remove(q);
      if (_subjectIndex[subjectKey]?.isEmpty ?? false) {
        _subjectIndex.remove(subjectKey);
      }
    }
    // eh: division refcount দুই দিকেই — শেষ প্রশ্ন সরলে
    // division-ও তালিকা থেকে সরে।
    final Map<String, int> divCounts =
        _subjectDivisions[subjectKey] ??= <String, int>{};
    final int divNext = (divCounts[division] ?? 0) + delta;
    if (divNext <= 0) {
      divCounts.remove(division);
      if (divCounts.isEmpty) _subjectDivisions.remove(subjectKey);
    } else {
      divCounts[division] = divNext;
    }
    final (String, bool, int, String) key = (
      q.subject,
      questionIsEnglishVersion(q.subject, q.sourceLabel, q.division),
      c,
      // eh: groupCounts-এ canonical division — variant
      // ('কারিগরি বোর্ড') আলাদা group হয়ে count ভাগ হতো।
      division,
    );
    final int groupNext = (groupCounts[key] ?? 0) + delta;
    if (groupNext <= 0) {
      groupCounts.remove(key);
    } else {
      groupCounts[key] = groupNext;
    }
    if (q.subject.isNotEmpty) {
      // eh: count key-তে class-ও — একই বিষয় দুই class-এ
      // একটা ধরা হতো (subjectCount কম দেখাত)।
      final String refKey = '$c|${q.subject}';
      final int next = (_subjectRefCount[refKey] ?? 0) + delta;
      if (next <= 0) {
        _subjectRefCount.remove(refKey);
      } else {
        _subjectRefCount[refKey] = next;
      }
    }
    final String chapterKey = '$c|${q.subject}|${q.chapter}';
    final int chapterNext = (_chapterRefCount[chapterKey] ?? 0) + delta;
    if (chapterNext <= 0) {
      _chapterRefCount.remove(chapterKey);
    } else {
      _chapterRefCount[chapterKey] = chapterNext;
    }
  }

  /// ছোট pack (পেজের ২৫টা / search-এর ফল) পুরো cache
  /// rebuild না করে জায়গায় বসায়। Tombstone বদলালে বা
  /// বড় download/sync pack হলে আগের পুরো rebuild-ই চলে।
  void _mergeIncremental(List<Question> pack) {
    for (final Question q in pack) {
      final Question? old = _byId[q.id];
      final int? remoteAt = _remotePos[q.id];
      if (remoteAt != null) {
        _remoteQuestions[remoteAt] = q;
      } else {
        _remotePos[q.id] = _remoteQuestions.length;
        _remoteQuestions.add(q);
      }
      if (old != null) {
        _indexDelta(old, -1);
        final int? at = _questionPos[q.id];
        if (at != null) {
          questions[at] = q;
        } else {
          _questionPos[q.id] = questions.length;
          questions.add(q);
        }
      } else {
        _questionPos[q.id] = questions.length;
        questions.add(q);
      }
      _byId[q.id] = q;
      _indexDelta(q, 1);
    }
    subjectCount = _subjectRefCount.length;
    chapterCount = _chapterRefCount.length;
    _subjectsCache.clear();
    _chaptersCache.clear();
    dataVersion.value++;
  }

  /// Supabase sync-এর পর নতুন তালিকা বসায় আর cache করে রাখে।
  Future<void> applyRemoteQuestions(
    List<Question> remote,
    Set<String> tombstones, {
    bool persist = true,
  }) async {
    _mergeGen++; // ff #11: চলমান merge-এর পুরনো ফল বাতিল
    _remoteQuestions = remote;
    _tombstoneIds = tombstones.map(remapQuestionId).toSet();
    _rebuildQuestions();
    notifyListeners();
    // Cache লেখা UI আটকাবে না: page-এর পর page merge এলেও
    // পুরো cache বারবার encode না করে ২ সেকেন্ডে একবার,
    // আলাদা isolate-এ encode হয়ে background-এ সেভ হয়।
    if (!persist) return;
    _scheduleCachePersist();
  }

  Timer? _cachePersistTimer;
  bool _remoteCacheDirty = false; // eh: বদল না হলে 1.6MB আবার লেখা নয়

  /// Cache সেভ ব্যর্থ হলে true — UI সতর্কতা দেখাতে পারে।
  final ValueNotifier<bool> cacheSaveFailed = ValueNotifier<bool>(false);

  /// App বন্ধ/background-এ যাওয়ার আগে cache এখনই লিখে ফেলো।
  int _cachePersistGen = 0;

  /// ফেরত: remote cache disk-এ লেখা সত্যিই সফল কিনা
  /// (sync cursor এগোনোর শর্ত — eg)।
  Future<bool> flushRemoteCache() async {
    _cachePersistTimer?.cancel();
    // ff #35: প্রতি save আলাদা try — একটা fail করলে
    // বাকিগুলো (remote cache-সহ) বাদ যাবে না; ফলাফলে
    // ব্যর্থতা জানা যাবে।
    bool ok = true;
    Future<void> attempt(Future<void> Function() fn) async {
      try {
        await fn();
      } catch (_) {
        ok = false;
        cacheSaveFailed.value = true;
      }
    }

    // Debounce করা marks save app background-এ যাওয়ার আগেই
    // লিখে ফেলো — নাহলে শেষ tap-এর mark হারাতে পারে।
    if (_marksSaveTimer?.isActive ?? false) {
      _marksSaveTimer?.cancel();
      await attempt(_saveMarks);
    }
    if (_selectionSaveTimer?.isActive ?? false) {
      _selectionSaveTimer?.cancel();
      await attempt(_writeSelectionNow);
    }
    if (_settingsSaveTimer?.isActive ?? false) {
      _settingsSaveTimer?.cancel();
      await attempt(_saveSettings);
    }
    if (_localSaveTimer?.isActive ?? false) {
      _localSaveTimer?.cancel();
      await attempt(_saveQuestions);
    }
    if (_savedSetQuestionsSaveTimer?.isActive ?? false) {
      await attempt(persistSavedSetQuestionsNow);
    }
    if (_homeCountsSaveTimer?.isActive ?? false) {
      await attempt(_flushHomeCounts);
    }
    if (_taxonomySaveTimer?.isActive ?? false) {
      await attempt(_flushTaxonomy);
    }
    // ff #41: timer fire হয়ে চলমান write-এর শেষের
    // অপেক্ষা — kill হলে শেষ বদল হারাত। (ঝুলে থাকা
    // chain-এ অনির্দিষ্ট অপেক্ষা নয়, ১০s cap।)
    if (_writeChains.isNotEmpty) {
      try {
        await Future.wait<void>(_writeChains.values.toList())
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        ok = false;
      }
    }
    // Load শেষ হওয়ার আগে pause হলে ফাঁকা তালিকা দিয়ে ভালো
    // cache overwrite করা যাবে না।
    if (!cacheLoaded) return false;
    if (!_remoteCacheDirty) return ok;
    return await _persistRemoteCache() && ok;
  }

  void _scheduleCachePersist() {
    _remoteCacheDirty = true;
    _cachePersistTimer?.cancel();
    _cachePersistTimer = Timer(const Duration(seconds: 5), () {
      unawaited(_persistRemoteCache());
    });
  }

  // ২৫ হাজার/৮MB prefs string startup-এ পুরো XML পড়া আর
  // প্রতি লেখায় পুরো file rewrite — ANR-এর বড় কারণ ছিল।
  // সাধারণ cache এখন ছোট (৫ হাজার/২MB); download করা
  // অধ্যায়/বিষয় আলাদা pack file-এ থাকে, এখানে নয়।
  static const int kMaxCachedQuestions = 5000;
  Future<bool> _persistRemoteCache() {
    if (!cacheLoaded) return Future<bool>.value(false);
    final int gen = ++_cachePersistGen;
    // ef: serial — পুরনো encode-এর write নতুনের পরে বসে
    // rollback হবে না; নতুন persist queue-তে থাকলে পুরনোটা
    // বাদ (নতুনটাই সর্বশেষ অবস্থা লিখবে)।
    return _serializedWrite<bool>('remote-cache', () async {
      // eg: superseded হলে সফল বলা নয় (নতুনটা লিখবে,
      // cursor ততক্ষণ এগোবে না — নিরাপদ দিকে)।
      if (gen != _cachePersistGen) return false;
      return _persistRemoteCacheInner(gen);
    });
  }

  Future<bool> _persistRemoteCacheInner(int gen) async {
    if (!cacheLoaded) return false;
    try {
      // পুরো bank (১.৬ লাখ+) একটা SharedPreferences string-এ রাখলে
      // OOM হয়। Cache cap: শেষ ২৫ হাজারই persist, বাকি বিষয়
      // খুললে pack আবার আসে। In-memory তালিকা অক্ষত থাকে।
      // Download করা বিষয় আলাদা pack cache-এ থাকে — এই সাধারণ
      // cache-এর cap-এ সেগুলো বাদ/দ্বিগুণ হবে না।
      final List<Question> rest = _remoteQuestions
          .where((Question q) =>
              !_downloadedSubjects
                  .contains(subjectCacheKey(q.classNo, q.subject)) &&
              !_downloadedChapters
                  .contains(chapterCacheKey(q.classNo, q.subject, q.chapter)))
          .toList();
      List<Question> toCache = rest.length > kMaxCachedQuestions
          ? rest.sublist(rest.length - kMaxCachedQuestions)
          : rest;
      final List<String> tombs = _tombstoneIds.toList();
      Future<String> encodeChunked(List<Question> qs) async {
        final List<Map<String, dynamic>> maps = <Map<String, dynamic>>[];
        for (int i = 0; i < qs.length; i++) {
          maps.add(qs[i].toJson());
          if (i > 0 && i % 500 == 0) {
            await Future<void>.delayed(Duration.zero);
          }
        }
        return compute(_encodeRemoteCache, <String, dynamic>{
          'questions': maps,
          'tombstones': tombs,
        });
      }

      String encoded = await encodeChunked(toCache);
      // SharedPreferences-এর পুরো file একবারে memory-তে ওঠে:
      // cache string বড় হলে পরের startup-এই OOM/'প্রশ্ন আসেনি'।
      // eh: byte মাপ utf8-তে — বাংলা লেখায় char সংখ্যার
      // প্রায় ৩ গুণ byte, char মাপে cap পেরিয়ে যেত।
      // ff #25: byte হিসাব একবার করে রাখা; cap না মানলে
      // অর্ধেক করে ছোট হতেই থাকবে (আগে ১০০-তে থেমে
      // 2MB-এর বেশিও লিখতে পারত)।
      int encodedBytes = utf8.encode(encoded).length;
      while (encodedBytes > 2 * 1024 * 1024 && toCache.length > 1) {
        toCache = toCache.sublist(toCache.length ~/ 2);
        encoded = await encodeChunked(toCache);
        encodedBytes = utf8.encode(encoded).length;
      }
      if (encodedBytes > 2 * 1024 * 1024) {
        // একটা প্রশ্নই cap-এর বড় — লেখা বাদ, flag-এ জানাও।
        cacheSaveFailed.value = true;
        return false;
      }
      // এর মধ্যে নতুন persist শুরু হলে পুরনো encode লিখবে না।
      if (gen != _cachePersistGen) return false;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      bool ok;
      if (packFilesSupported) {
        // General cache pack file-এ (akter ২০২৬-১২-২৫:
        // ~2MB prefs string লিখতে গিয়ে cache save ব্যর্থ +
        // warning)। Prefs-এ শুধু ছোট marker/settings থাকে।
        final (bool wrote, String _) =
            await _writePack('remote_cache_v1.json', encoded);
        ok = wrote;
        if (ok) await prefs.remove(_remoteCacheKey);
      } else {
        ok = await prefs.setString(_remoteCacheKey, encoded);
      }
      cacheSaveFailed.value = !ok;
      if (ok && gen == _cachePersistGen) _remoteCacheDirty = false;
      return ok;
    } catch (_) {
      // Cache ব্যর্থ হলে (web quota) নীরবে নয় — flag দিয়ে জানানো হয়।
      cacheSaveFailed.value = true;
      return false;
    }
  }

  List<Question> get remoteQuestions =>
      List<Question>.unmodifiable(_remoteQuestions);
  Set<String> get tombstoneIds => Set<String>.unmodifiable(_tombstoneIds);
  int get remoteCount => _remoteQuestions.length;

  /// একটা class+subject pack download হলে আগের cache-এর সঙ্গে মিশিয়ে রাখে।
  /// ফেরত: subjectPack হলে disk-এ pack লেখা সত্যিই সফল কিনা —
  /// ব্যর্থ হলে download সফল বলা যাবে না (আগে নীরবে হারাত)।
  int _mergeGen = 0;

  Future<bool> mergeRemotePack(List<Question> pack, Set<String> tombstones,
      {bool persist = true,
      bool subjectPack = false,
      bool packComplete = false,
      bool tombstonesAuthoritative = false}) async {
    // ff #11: এই merge-এর generation — await-এর মধ্যে
    // নতুন merge/apply এলে পুরনোটার refresh/persist
    // নতুন অবস্থা overwrite করবে না।
    final int gen = ++_mergeGen;
    // ed: tombstone replace শুধু authoritative set-এ (server থেকে
    // পুরো তালিকা পেজ ধরে আনা হলে)। আগে সবসময় union হতো —
    // server-এ tombstone মুছলে (প্রশ্ন ফেরত/duplicate merge
    // undo) ফোনে চিরকাল মোছাই থাকত। কিন্তু সব caller
    // authoritative নয়: pack-file download const {} পাঠায়,
    // local caller বর্তমান set-ই পাঠায় — সেগুলোতে replace
    // করলে সব tombstone মুছে মোছা প্রশ্ন ফিরে আসত। তাই
    // default আগের union-ই; authoritative caller আলাদা করে
    // বলে দেয়। ফাঁকা authoritative set-ও বিশ্বাস নয় যখন
    // local-এ tombstone আছে (RLS/আংশিক উত্তরে ০ row এলে
    // সব ফিরে আসত) — সেক্ষেত্রে union-ই থাকে, নিরাপদ দিক।
    final Set<String> wantTombs = tombstonesAuthoritative &&
            !(tombstones.isEmpty && _tombstoneIds.isNotEmpty)
        ? tombstones.map(remapQuestionId).toSet()
        : <String>{
            ..._tombstoneIds,
            ...tombstones.map(remapQuestionId),
          };
    // Background sync-এ একই প্রশ্ন আবার এলে পুরো তালিকা rebuild +
    // screen refilter হবে না — tap/keyboard আটকাবে না।
    final bool tombChanged = wantTombs.length != _tombstoneIds.length ||
        !wantTombs.containsAll(_tombstoneIds);
    // শুধু সত্যিই বদলানো/নতুন প্রশ্ন merge হবে: sync-এ ৬০০০
    // row এলেও ৫টা বদলালে ৫টাই index-এ বসবে, পুরো bank নয়।
    final List<Question> effectivePack = <Question>[];
    for (final Question q in pack) {
      final Question? old = _byId[q.id];
      // ef: অজানা linkage হলে আগেরটাই থাকে (মুছে যায় না)।
      if (q.passageId == kUnknownPassageId) {
        q.passageId = old?.passageId ?? '';
      }
      if (old == null ||
          old.stem != q.stem ||
          old.answer != q.answer ||
          old.explanation != q.explanation ||
          old.chapter != q.chapter ||
          old.subChapter != q.subChapter ||
          old.subject != q.subject ||
          old.classNo != q.classNo ||
          old.division != q.division ||
          old.source != q.source ||
          old.type != q.type ||
          old.board != q.board ||
          old.year != q.year ||
          old.institution != q.institution ||
          old.sourceLabel != q.sourceLabel ||
          old.passageId != q.passageId ||
          old.options.join('\u0001') != q.options.join('\u0001')) {
        effectivePack.add(q);
      }
    }
    final bool changed = tombChanged || effectivePack.isNotEmpty;
    // eh: merge-এ ছোঁয়া download করা অধ্যায় — merge-এর পর
    // ওই অধ্যায়ের pack file-ও refresh হবে, নাহলে offline
    // reload-এ পুরনো/মোছা প্রশ্ন ফিরে আসত (stale pack)।
    final Set<String> touchedDownloadedChapters = <String>{};
    if (changed && persist) {
      void touch(Question? q) {
        if (q == null) return;
        final String k = chapterCacheKey(q.classNo, q.subject, q.chapter);
        if (_downloadedChapters.contains(k)) {
          touchedDownloadedChapters.add(k);
        }
      }

      for (final Question q in effectivePack) {
        touch(q);
        touch(_byId[q.id]);
      }
      for (final String id in wantTombs) {
        if (!_tombstoneIds.contains(id)) touch(_byId[id]);
      }
      for (final String id in _tombstoneIds) {
        if (!wantTombs.contains(id)) touch(_byId[id]);
      }
    }
    if (!changed) {
      // প্রশ্ন একই থাকলেও download করা বিষয় pack cache-এ
      // নিশ্চিতভাবে লিখে রাখো (আগেরবার cap-এ বাদ পড়ে থাকতে পারে)।
      if (subjectPack) {
        return _persistSubjectPacks(pack, markComplete: packComplete);
      }
      return true;
    }
    // ছোট pack + নতুন tombstone নেই: পুরো cache rebuild নয়,
    // শুধু এই প্রশ্নগুলোই index-এ বসবে (পেজ বদল/search)।
    // Tombstone সেট হুবহু একই হলেই incremental; একটা সরলেও
    // (restore) পুরো rebuild — নাহলে _remoteQuestions-এ থাকা
    // ফেরত-আসা প্রশ্ন তালিকায় উঠত না।
    final bool canIncremental = effectivePack.length <= 2000 &&
        !tombChanged &&
        !effectivePack.any((Question q) => _tombstoneIds.contains(q.id));
    if (canIncremental) {
      _mergeIncremental(effectivePack);
      notifyListeners();
      if (persist) _scheduleCachePersist();
    } else {
      final Map<String, Question> byId = <String, Question>{
        for (final Question q in _remoteQuestions) q.id: q,
      };
      for (final Question q in effectivePack) {
        byId[q.id] = q;
      }
      await applyRemoteQuestions(byId.values.toList(), wantTombs,
          persist: persist);
    }
    // সেটের প্রশ্ন memory-তে এলেই (id ধরে টানা/chapter load)
    // সেটের নিজস্ব local cache-এও সেভ থাকুক — পরেরবার
    // internet ছাড়াই সেট পুরোটা খুলবে।
    if (sets.isNotEmpty) {
      // ff #10: সব set-এর id এক Set-এ একবার — আগে
      // O(pack × sets × set-size) scan প্রতি merge-এ।
      final Set<String> setIds = <String>{
        for (final QuestionSet set in sets) ...set.questionIds,
      };
      if (effectivePack.any((Question q) => setIds.contains(q.id))) {
        schedulePersistSavedSetQuestions();
      }
    }
    if (gen != _mergeGen) return true; // নতুন merge-ই সামলাবে
    if (touchedDownloadedChapters.isNotEmpty) {
      await _refreshDownloadedChapterPacks(touchedDownloadedChapters);
    }
    if (gen != _mergeGen) return true;
    if (subjectPack ||
        pack.any((Question q) => _completeSubjects
            .contains(subjectCacheKey(q.classNo, q.subject)))) {
      return _persistSubjectPacks(pack, markComplete: packComplete);
    }
    return true;
  }

  /// eh: sync merge-এ বদলানো download করা অধ্যায়ের pack
  /// file refresh: আগের file-এর প্রশ্ন ∪ memory-র বর্তমান
  /// অধ্যায়-প্রশ্ন (memory-রটাই জেতে, tombstone/অন্য
  /// অধ্যায়ে সরে যাওয়া বাদ)। File পড়া না গেলে/ভাঙা হলে
  /// subset দিয়ে overwrite নয় — পুরনো pack-ই থাকে।
  Future<void> _refreshDownloadedChapterPacks(Set<String> keys) async {
    for (final String key in keys) {
      try {
        final List<String> parts = key.split('|');
        if (parts.length < 3) continue;
        final int classNo = int.tryParse(parts[0]) ?? 0;
        final String subject = parts[1];
        final String chapter = parts.sublist(2).join('|');
        bool belongs(Question q) =>
            questionMatchesSubject(q, classNo, subject) &&
            (chapterMatches(q.chapter, chapter) ||
                (chapter == 'সাধারণ' && q.chapter.trim().isEmpty));
        String? raw;
        if (packFilesSupported) {
          raw = await readPackFile(_chapterPackFileName(key));
        }
        if (raw == null || raw.isEmpty) raw = await _readChunkedPack(key);
        if (raw == null || raw.isEmpty) {
          final SharedPreferences prefs = await SharedPreferences.getInstance();
          raw = prefs.getString(_chapterPackPrefsKey(key));
        }
        final Map<String, Question> union = <String, Question>{};
        if (raw != null && raw.isNotEmpty) {
          final (List<Question>, Set<String>) decoded =
              await compute(_decodeRemoteCache, raw);
          if (decoded.$1.isEmpty) continue; // ভাঙা pack: ছোঁয়া নয়
          for (final Question q in decoded.$1) {
            if (_tombstoneIds.contains(q.id)) continue;
            final Question? current = _byId[q.id];
            // অন্য অধ্যায়/বিষয়ে সরে গেছে: এই pack থেকে বাদ।
            if (current != null && !belongs(current)) continue;
            union[q.id] = current ?? q;
          }
        } else {
          // File-ই নেই: memory-তে সংরক্ষিত সংখ্যার কম থাকলে
          // subset লিখে আংশিক pack সিল করা নয়।
          final int stored = _chapterPackCounts[key] ?? 0;
          final List<Question> inMemory =
              questionsForSubject(classNo, subject).where(belongs).toList();
          if (inMemory.isEmpty || (stored > 0 && inMemory.length < stored)) {
            continue;
          }
          for (final Question q in inMemory) {
            union[q.id] = q;
          }
        }
        for (final Question q in _subjectIndexQuestions(classNo, subject)) {
          if (belongs(q) && !_tombstoneIds.contains(q.id)) {
            union[q.id] = q;
          }
        }
        if (union.isEmpty) continue;
        // ei: union stored count-এর কম হলে abort — subset
        // দিয়ে পুরো pack overwrite নয়, পুরনো pack-ই থাকে।
        final int storedCount = _chapterPackCounts[key] ?? 0;
        if (storedCount > 0 && union.length < storedCount) continue;
        await persistChapterPack(
            classNo, subject, chapter, union.values.toList(),
            expectedTotal: union.length);
      } catch (_) {
        // Refresh ব্যর্থ হলে পুরনো pack-ই থাকে; merge সফল।
      }
    }
  }

  /// Download করা বিষয়ের সব প্রশ্ন বিষয়প্রতি আলাদা pack
  /// file-এ সঙ্গে সঙ্গে লেখা — debounce নয়, তাই download
  /// শেষে app বন্ধ করলেও offline cache থাকবে। আগে এটা
  /// SharedPreferences-এর বিশাল string ছিল; বড় বিষয়ে লেখা
  /// ব্যর্থ হতো (akter, ২০২৬-১২-২৫)। Web-এ file নেই বলে
  /// আগের prefs key-ই থাকে।
  Future<bool> _persistSubjectPacks(List<Question> pack,
      {bool markComplete = false}) async {
    try {
      final Set<String> keys = <String>{
        for (final Question q in pack) subjectCacheKey(q.classNo, q.subject),
      };
      if (keys.isEmpty) return false;
      bool allOk = true;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      // ff #18: এক pass-এ subject ধরে group — প্রতি
      // subject-এ পুরো bank scan নয়।
      final Map<String, List<Question>> byKey =
          <String, List<Question>>{};
      for (final Question q in _remoteQuestions) {
        if (_tombstoneIds.contains(q.id)) continue;
        final String k = subjectCacheKey(q.classNo, q.subject);
        if (keys.contains(k)) {
          byKey.putIfAbsent(k, () => <Question>[]).add(q);
        }
      }
      for (final String key in keys) {
        final List<Question> all = byKey[key] ?? const <Question>[];
        if (all.isEmpty) {
          allOk = false;
          continue;
        }
        // eh: আগের pack rewrite শুধু completeness প্রমাণ
        // হলেই — markComplete (caller পুরো pack এনেছে) অথবা
        // memory-তে আগের pack-এর সব id আছে (tombstone বাদে)।
        // নাহলে lazy-load না হওয়া বিষয়ের subset দিয়ে পুরো
        // download করা pack overwrite হয়ে যেত; persist বাদ,
        // আগের pack অক্ষত (merge নিজে সফল)।
        if (!markComplete) {
          String? existingRaw;
          if (packFilesSupported) {
            existingRaw = await readPackFile(_subjectPackFileName(key));
          }
          if (existingRaw == null || existingRaw.isEmpty) {
            existingRaw = prefs.getString(_packCacheKey(key));
          }
          if (existingRaw != null && existingRaw.isNotEmpty) {
            Set<String> existingIds = <String>{};
            try {
              final (List<Question>, Set<String>) existingDecoded =
                  await compute(_decodeRemoteCache, existingRaw);
              existingIds =
                  existingDecoded.$1.map((Question q) => q.id).toSet();
            } catch (_) {
              existingIds = <String>{};
            }
            final Set<String> memoryIds = all.map((Question q) => q.id).toSet();
            final bool proven = existingIds.isNotEmpty &&
                existingIds.every((String id) =>
                    memoryIds.contains(id) || _tombstoneIds.contains(id));
            if (!proven) {
              // ei: corrupt/unproven existing pack — allOk
              // false, নীরবে সফল নয়; পুরনো pack অক্ষত।
              allOk = false;
              cacheSaveFailed.value = true;
              continue;
            }
          }
        }
        final String encoded = await compute(
          _encodeRemoteCache,
          <String, dynamic>{
            'v': 1,
            'key': key,
            'count': all.length,
            'questions': all.map((Question q) => q.toJson()).toList(),
            'tombstones': <String>[],
          },
        );
        bool ok;
        if (packFilesSupported) {
          final (bool wrote, String _) =
              await _writePack(_subjectPackFileName(key), encoded);
          ok = wrote;
          if (ok) {
            // পড়ে যাচাই: file-এ সত্যিই সব প্রশ্ন আছে কিনা।
            final String? back = await readPackFile(_subjectPackFileName(key));
            if (back == null || back.isEmpty) {
              ok = false;
            } else {
              final (List<Question>, Set<String>) decoded =
                  await compute(_decodeRemoteCache, back);
              // eh: exact id set যাচাই।
              final Set<String> backIds =
                  decoded.$1.map((Question q) => q.id).toSet();
              final Set<String> wantIds = all.map((Question q) => q.id).toSet();
              ok = backIds.length == wantIds.length &&
                  backIds.containsAll(wantIds);
            }
          }
          if (ok) {
            // Migration শেষ: পুরনো বিশাল prefs string মুছে
            // prefs হালকা করো (settings/marker লেখাও সহজ হবে)।
            await prefs.remove(_packCacheKey(key));
          }
        } else {
          ok = await prefs.setString(_packCacheKey(key), encoded);
        }
        if (ok) {
          // ei: subset pack downloaded marker পাবে না — শুধু
          // markComplete (পুরো pack প্রমাণিত) হলেই marker;
          // আগের marker থাকলে সেটা আগের complete-এরই।
          if (markComplete) {
            _downloadedSubjects.add(key);
            _completeSubjects.add(key);
          }
        } else {
          allOk = false;
          cacheSaveFailed.value = true;
        }
      }
      // ef: snapshot chain-এর ভেতরে, serial — parallel
      // subject persist-এ পুরনো index নতুনের পরে বসবে না।
      final (bool indexOk, bool completeOk) =
          await _serializedWrite<(bool, bool)>('pack-index-prefs', () async {
        final bool a = await prefs.setString(
            _packIndexKey, jsonEncode(_downloadedSubjects.toList()));
        final bool b = await prefs.setString(
            _packCompleteKey, jsonEncode(_completeSubjects.toList()));
        return (a, b);
      });
      if (!indexOk || !completeOk) {
        allOk = false;
        cacheSaveFailed.value = true;
      }
      if (allOk) cacheSaveFailed.value = false;
      return allOk;
    } catch (_) {
      cacheSaveFailed.value = true;
      return false;
    }
  }

  /// লুকানো/মোছা প্রশ্ন cache থেকে সরায় (পুরো sync ছাড়াই)।
  Future<void> removeRemoteQuestions(Set<String> ids) async {
    final Set<String> want = ids.map(remapQuestionId).toSet();
    _remoteQuestions =
        _remoteQuestions.where((Question q) => !want.contains(q.id)).toList();
    _tombstoneIds = <String>{..._tombstoneIds, ...want};
    _rebuildQuestions();
    notifyListeners();
    await applyRemoteQuestions(_remoteQuestions, _tombstoneIds);
  }

  /// eg: republish হলে local tombstone সরাও — নাহলে
  /// merge-এ প্রশ্নটা আবার মুছে যেত। Cache-ও persist হয়।
  Future<void> clearTombstoneIds(Set<String> ids) async {
    final Set<String> want = ids.map(remapQuestionId).toSet();
    final int before = _tombstoneIds.length;
    _tombstoneIds = _tombstoneIds.difference(want);
    if (_tombstoneIds.length == before) return;
    _rebuildQuestions();
    notifyListeners();
    _scheduleCachePersist();
  }

  /// Account sync থেকে আসা set/marks বসায় (local-এও সেভ থাকে, offline চলবে)।
  /// eh: synced set বসায় — deleted id ফিরবে না, local-only
  /// set (sync চলার মধ্যে বানানো/এখনো push হয়নি) হারাবে
  /// না। [replaceAll] শুধু account মুছে ফেলার মতো ক্ষেত্রে
  /// (caller-কে আলাদা করে বলতে হবে)।
  Future<void> applySyncedSets(List<QuestionSet> synced,
      {bool replaceAll = false}) async {
    // Account sync-এ optionOrder থাকে না — local-এরটা id ধরে বাঁচিয়ে রাখো,
    // নাহলে Set ক/খ-র অপশন ক্রম হারিয়ে উত্তরমালা মিলবে না।
    final Map<String, QuestionSet> local = <String, QuestionSet>{
      for (final QuestionSet s in sets) s.id: s
    };
    final Map<String, QuestionSet> merged = <String, QuestionSet>{};
    for (final QuestionSet s in synced) {
      if (s.id.isEmpty || deletedSetIds.contains(s.id)) continue;
      merged[s.id] = s.optionOrder.isNotEmpty ||
              local[s.id] == null ||
              local[s.id]!.optionOrder.isEmpty
          ? s
          : QuestionSet(
              id: s.id,
              name: s.name,
              questionIds: s.questionIds,
              createdAt: s.createdAt,
              optionOrder: local[s.id]!.optionOrder,
            );
    }
    if (!replaceAll) {
      for (final QuestionSet s in sets) {
        if (s.id.isEmpty || deletedSetIds.contains(s.id)) continue;
        merged.putIfAbsent(s.id, () => s);
      }
    } else {
      // Account মোছা: সরানো সেটের id deleted তালিকায় —
      // নাহলে পুরনো prefs backup copy থেকে restart-এ
      // মুছে ফেলা account-এর সেট ফিরে আসত।
      for (final QuestionSet s in sets) {
        if (s.id.isNotEmpty && !merged.containsKey(s.id)) {
          deletedSetIds.add(s.id);
        }
      }
    }
    sets = merged.values.toList();
    // ew: Home count/Saved list dataVersion শোনে — sync-এ
    // সেট বদলালে সংখ্যা/তালিকা সঙ্গে সঙ্গে টাটকা হবে।
    if (sets.isNotEmpty) {
      cachedHomeCounts['sets'] = sets.length;
    } else {
      cachedHomeCounts.remove('sets');
    }
    dataVersion.value++;
    notifyListeners();
    _persistSetsInBackground();
    // Sync-এ আসা সেটের প্রশ্ন memory-তে থাকলে local cache-এও
    // থাকুক — পরেরবার offline-এ সেট পুরোটা খুলবে।
    schedulePersistSavedSetQuestions();
  }

  /// eh: marks union — timestamp ছাড়া synced map-এ না
  /// থাকা মানেই মোছা নয়; local mark হারাবে না। একই id-তে
  /// synced মানই জেতে, ফাঁকা/০ মান তথ্য নয় বলে বাদ।
  /// [replaceAll] শুধু account মুছে ফেলার ক্ষেত্রে।
  Future<void> applySyncedMarks(
      Map<String, String> r, Map<String, String> pr, Map<String, int> ra,
      {bool replaceAll = false}) async {
    if (replaceAll) {
      reactions.clear();
      priorities.clear();
      ratings.clear();
    }
    r.forEach((String k, String v) {
      if (v.isNotEmpty) reactions[remapQuestionId(k)] = v;
    });
    pr.forEach((String k, String v) {
      if (v.isNotEmpty) priorities[remapQuestionId(k)] = v;
    });
    ra.forEach((String k, int v) {
      if (v > 0) ratings[remapQuestionId(k)] = v.clamp(1, 5);
    });
    await _saveMarks();
    dataVersion.value++;
    notifyListeners();
  }

  /// সিলেক্ট করা প্রশ্নের id — filter বদলালেও থেকে যায়,
  /// তাই আলাদা অধ্যায়/source/type মিলিয়ে এক সেট বানানো যায়।
  /// তবে draft আলাদা প্রতি class+subject-এ (akter ২০২৬-১২-২৪):
  /// Intermediate Higher Math সিলেক্ট করে Class 3-তে গেলে সেগুলো
  /// ওখানে দেখাবে না/মিশবে না; ফিরে এলে আগের draft-ই ফিরবে।
  /// selectedIds সব draft-এর union, _selectionScopes বলে কোন id
  /// কোন class+subject draft-এর।
  final Set<String> selectedIds = <String>{};
  final Map<String, String> _selectionScopes = <String, String>{};
  String? _lastSelectionScope;
  // ef: startup load-এর আগেই selection বদলালে dirty —
  // load তখন clear না করে merge করবে, আর load-এর আগে
  // subset prefs-এ লেখাও হবে না।
  bool _selectionLoaded = false;
  bool _selectionDirtyBeforeLoad = false;

  static String selectionScopeKey(int classNo, String subject) =>
      '${normalizeClassNo(classNo)}|${canonicalSubject(subject.trim())}';

  String? _scopeOf(String id) {
    final String? known = _selectionScopes[id];
    if (known != null && known.isNotEmpty) return known;
    final Question? q = questionById(id);
    if (q == null) return null;
    // পুরনো (scope ছাড়া) সিলেকশন: প্রশ্ন থেকেই draft চেনা যায়।
    final String key = selectionScopeKey(q.classNo, q.subject);
    _selectionScopes[id] = key;
    return key;
  }

  /// এই class+subject draft-এর id, সিলেক্টের ক্রমে।
  List<String> selectedIdsFor(int classNo, String subject) {
    final String key = selectionScopeKey(classNo, subject);
    return selectedIds.where((String id) => _scopeOf(id) == key).toList();
  }

  int selectedCountFor(int classNo, String subject) =>
      selectedIdsFor(classNo, subject).length;

  /// eh: scope জানা নেই এমন selection-এর সংখ্যা — কোনো
  /// draft-এর count-এ মেশে না, কিন্তু হারিয়েও যায় না;
  /// UI চাইলে আলাদা করে দেখাতে পারবে।
  int get selectedUnknownCount =>
      selectedIds.where((String id) => _scopeOf(id) == null).length;

  /// সবশেষে ছোঁয়া draft (Search/Live Exam-এর মতো scope-ছাড়া
  /// জায়গায়): ওই draft খালি হলে প্রথম draft-টাই।
  String? activeSelectionScope() {
    final String? last = _lastSelectionScope;
    if (last != null && selectedIds.any((String id) => _scopeOf(id) == last)) {
      return last;
    }
    for (final String id in selectedIds) {
      final String? k = _scopeOf(id);
      if (k != null) return k;
    }
    return null;
  }

  List<String> selectedIdsForScopeKey(String? key) {
    if (key == null) return <String>[];
    return selectedIds.where((String id) => _scopeOf(id) == key).toList();
  }

  (int, String)? selectionScopeParts(String? key) {
    if (key == null) return null;
    final int i = key.indexOf('|');
    if (i <= 0) return null;
    final int? c = int.tryParse(key.substring(0, i));
    if (c == null) return null;
    return (normalizeClassNo(c), canonicalSubject(key.substring(i + 1)));
  }

  Future<void>? _loadJob;
  bool cacheLoaded = false;

  /// ff #12: শেষ load-এর error (null = সফল/চলমান) —
  /// আগে await load() সফল মনে হতো fail হলেও।
  Object? lastLoadError;

  /// Cache load একবারই; sync/banner সিদ্ধান্তের আগে এটা শেষ হওয়া
  /// পর্যন্ত অপেক্ষা করতে হবে (আগে load চলার মধ্যেই refresh fail
  /// হলে cache থাকা সত্ত্বেও 'প্রশ্ন আসেনি' banner এসে যেত)।
  Future<void> load() => _loadJob ??= _loadInner().then((_) {
        cacheLoaded = true;
        lastLoadError = null;
        // eo: Home/Saved dataVersion শোনে — cache ready হলে
        // count/তালিকা সঙ্গে সঙ্গে টাটকা হবে।
        dataVersion.value++;
      }).catchError((Object e) {
        lastLoadError = e;
        // একবার fail হলে চিরকাল fail নয়: পরের call-এ আবার চেষ্টা।
        // eg: fail-এ cacheLoaded নয় — নাহলে খালি/আংশিক
        // memory দিয়ে ভালো cache overwrite হতে পারত।
        _loadJob = null;
      });

  Future<void> _loadInner() async {
    // সেভ করা সেট সবার আগে (শুধু ছোট prefs পড়া): Saved tab/
    // Home-এর count বড় cache decode-এর জন্য অপেক্ষা করবে না।
    await loadSetsFast();
    // ey: prefs বিশাল হলে getInstance-ই PlatformException
    // দেয়, cleanup চলতেই পারত না (em→eo একই report)। আগে
    // rescue (শুধু বড় candidate key file-এ সরিয়ে), তারপর
    // আবার getInstance। Load background-এ, Home আটকায় না।
    SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      prefsHealthReport =
          'prefs read failed (${e.runtimeType}'
          '${e is PlatformException ? ' code=${e.code}' : ''}), rescue চলছে';
      await rescueHugePrefs();
      prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 8));
    }
    // dl: prefs failure-এর root — পুরনো বিশাল cache/chunk
    // prefs-এ জমে getInstance/read ব্যর্থ ও ধীর হতো। Load-এর
    // শুরুতেই regenerable বড় cache মুছে prefs হালকা করা হয়
    // (set/প্রশ্ন/marks ছোঁয়া হয় না)।
    unawaited(_cleanupHugePrefsCache(prefs));
    unawaited(loadShelfCountsCache());
    // Settings আগেই load হয়ে থাকলে (secure ফাইল থেকে) পুরনো
    // prefs-এর বাসি মান দিয়ে theme/font/language আবার
    // overwrite নয় — এটাই AMOLED→White / English→বাংলা
    // reset-এর একটা কারণ ছিল।
    final String? setRaw = (_settingsLoaded || _settingsDirty)
        ? null
        : prefs.getString(_settingsKey);
    bool fontMigrated = false;
    if (setRaw != null && setRaw.isNotEmpty) {
      try {
        final Map<String, dynamic> j =
            jsonDecode(setRaw) as Map<String, dynamic>;
        themeName = (j['theme'] ?? 'white').toString();
        // আগের Extra Large (1.35) এখন Normal/default; পুরোনো saved
        // মাপ একবারই একই অনুপাতে বড় করে নেওয়া হয়।
        final double savedFont = (j['fontScale'] as num?)?.toDouble() ?? 1.12;
        final int fontVersion = (j['fontScaleVersion'] as num?)?.toInt() ?? 1;
        fontScale = (fontVersion >= 3
                ? savedFont
                : fontVersion == 2
                    ? savedFont * 1.35 / 1.25
                    : savedFont * 1.35 / 1.12)
            .clamp(0.80, 1.65);
        // v4: আগের default Normal (1.35) একবার Small (1.15) হবে;
        // নিজে বাছা অন্য মাপ বদলাবে না।
        if (fontVersion < 4 && (fontScale - 1.35).abs() < 0.03) {
          fontScale = 1.15;
        }
        fontMigrated = fontVersion < 4;
        if (!_settingsDirty && !_settingsLoaded) {
          readingFontSize =
              ((j['readingFontSize'] as num?)?.toDouble() ?? readingFontSize)
                  .clamp(15, 28);
          language = (j['language'] ?? 'bn').toString() == 'en' ? 'en' : 'bn';
          watermarkEnabled = j['watermark'] != false;
          answerKeyBoardName = j['answerKeyBoardName'] != false;
          omrInPaper = j['omrInPaper'] == true;
          omrInSavedSet = j['omrInSavedSet'] == true;
          customizeEnabled = j['customizeEnabled'] == true;
          customizeClass = (j['customizeClass'] as num?)?.toInt() ?? 0;
          customizeDivision = (j['customizeDivision'] ?? '').toString();
          customizeCardDismissed = j['customizeCardDismissed'] == true;
          // fq root fix: আগে এই লাইন if-এর বাইরে ছিল — পুরো
          // load শেষে পুরনো prefs JSON (key ছাড়া) চালু করা
          // Translate আবার বন্ধ করে দিত, বাটন আসত না।
          translateEnabled = j['translateEnabled'] == true;
        }
      } catch (_) {}
    }
    if (!_settingsLoaded) await loadSettingsFast();
    currentPalette = paletteFor(themeName);
    if (fontMigrated && !_settingsDirty) await _saveSettings();
    // ey: marks-এর ঘর file; পুরনো prefs copy fallback।
    String? marksRaw;
    if (packFilesSupported) {
      marksRaw = await readPackFile(_marksFile);
    }
    if (marksRaw == null || marksRaw.isEmpty) {
      marksRaw = prefs.getString(_marksKey);
    }
    if (marksRaw != null && marksRaw.isNotEmpty) {
      try {
        final Map<String, dynamic> j =
            jsonDecode(marksRaw) as Map<String, dynamic>;
        (j['reactions'] as Map<String, dynamic>? ?? <String, dynamic>{})
            .forEach((String k, dynamic v) =>
                reactions[remapQuestionId(k)] = v.toString());
        (j['priorities'] as Map<String, dynamic>? ?? <String, dynamic>{})
            .forEach((String k, dynamic v) =>
                priorities[remapQuestionId(k)] = v.toString());
        (j['ratings'] as Map<String, dynamic>? ?? <String, dynamic>{}).forEach(
            (String k, dynamic v) =>
                ratings[remapQuestionId(k)] = (v as num?)?.toInt() ?? 0);
        // eo: marks load-এর পর star/reaction state আবার আঁকা
        // হবে — আগে load আগের card-এ state দেখাত না।
        marksVersion.value++;
      } catch (_) {}
    }
    // ey: নিজের প্রশ্নের ঘর file; পুরনো prefs copy fallback।
    String? qRaw;
    if (packFilesSupported) {
      qRaw = await readPackFile(_localQuestionsFile);
    }
    if (qRaw == null || qRaw.isEmpty) {
      qRaw = prefs.getString(_questionsKey);
    }
    if (qRaw != null && qRaw.isNotEmpty) {
      // eb: entry ধরে parse — একটা ভাঙা entry-র জন্য সব
      // local প্রশ্ন বাদ যেত, তারপর খালি তালিকা prefs-এ
      // overwrite হয়ে আসল copy চিরতরে হারাত। এখন ভালো
      // entry থাকে; পুরো JSON-ই ভাঙা হলে _localRawCorrupt
      // flag-এ overwrite বন্ধ (নতুন প্রশ্ন যোগ হলে তবেই
      // লেখা যাবে, সেটের নিয়মের মতোই)।
      try {
        final dynamic decoded = jsonDecode(qRaw);
        if (decoded is List) {
          final List<Question> parsed = <Question>[];
          for (final dynamic e in decoded) {
            try {
              if (e is Map) {
                parsed.add(Question.fromJson(Map<String, dynamic>.from(e)));
              }
            } catch (_) {}
          }
          _localQuestions = parsed;
        } else {
          _localRawCorrupt = true;
        }
      } catch (_) {
        _localQuestions = <Question>[];
        _localRawCorrupt = true;
      }
    }
    String? remoteRaw;
    if (packFilesSupported) {
      // ed: আকার আগে দেখো — giant file পুরোটা memory-তে
      // তুলে তারপর ফেললে startup-এই OOM/slow, আর file না
      // মুছলে প্রতি খোলায় একই ঘটনা। বড় হলে file-ই মুছে
      // prefs-এর ছোট copy থাকলে সেটাই চলবে।
      final int remoteFileBytes = await packFileLength('remote_cache_v1.json');
      if (remoteFileBytes > 25 * 1024 * 1024) {
        await deletePackFile('remote_cache_v1.json');
      } else if (remoteFileBytes > 0) {
        remoteRaw = await readPackFile('remote_cache_v1.json');
      }
    }
    // eh: file খালি হলে prefs copy-ই fallback (খালি string
    // non-null বলে আগে prefs দেখাই হতো না)।
    if (remoteRaw == null || remoteRaw.isEmpty) {
      remoteRaw = prefs.getString(_remoteCacheKey);
    }
    if (remoteRaw != null && remoteRaw.length > 25 * 1024 * 1024) {
      // পুরনো giant cache decode করলে OOM — ফেলে দাও, বিষয়
      // খুললে pack download হবে।
      await prefs.remove(_remoteCacheKey);
      if (packFilesSupported) {
        await deletePackFile('remote_cache_v1.json');
      }
    } else if (remoteRaw != null && remoteRaw.isNotEmpty) {
      // ৭৫ হাজার প্রশ্নের cache decode main thread-এ নয়:
      // আলাদা isolate-এ, তাই app খোলা/chapter tap আটকায় না।
      try {
        final (List<Question>, Set<String>) decoded =
            await compute(_decodeRemoteCache, remoteRaw);
        // eg: load চলার মধ্যে sync/pack-এ আসা নতুন remote
        // প্রশ্ন বাসি cache দিয়ে overwrite নয় — id ধরে
        // merge, memory-র নতুনটাই জেতে; tombstone union।
        final Set<String> haveRemote =
            _remoteQuestions.map((Question q) => q.id).toSet();
        _remoteQuestions = <Question>[
          ..._remoteQuestions,
          ...decoded.$1.where((Question q) => !haveRemote.contains(q.id)),
        ];
        _tombstoneIds = <String>{..._tombstoneIds, ...decoded.$2};
      } catch (_) {
        try {
          final Map<String, dynamic> j =
              jsonDecode(remoteRaw) as Map<String, dynamic>;
          final List<Question> salvaged = <Question>[];
          for (final dynamic e
              in ((j['questions'] as List<dynamic>?) ?? <dynamic>[])) {
            try {
              if (e is Map) {
                salvaged.add(Question.fromJson(Map<String, dynamic>.from(e)));
              }
            } catch (_) {
              // eg: ভাঙা entry শুধু বাদ, বাকি cache থাকে।
            }
          }
          final Set<String> haveRemote =
              _remoteQuestions.map((Question q) => q.id).toSet();
          _remoteQuestions = <Question>[
            ..._remoteQuestions,
            ...salvaged.where((Question q) => !haveRemote.contains(q.id)),
          ];
          _tombstoneIds = <String>{
            ..._tombstoneIds,
            ...((j['tombstones'] as List<dynamic>?) ?? <dynamic>[])
                .map((dynamic e) => remapQuestionId(e.toString())),
          };
        } catch (_) {}
      }
    }
    // Download করা বিষয়/অধ্যায়ের pack LAZY (akter,
    // ২০২৬-১২-২৫ ANR): startup/Home-এ কোনো pack প্রশ্ন
    // memory-তে ওঠে না — শুধু ছোট index/marker/count।
    // অধ্যায় খুললে ensureChapterPackLoaded, বিষয় খুললে
    // ensureSubjectPackLoaded file থেকে তোলে (isolate decode)।
    try {
      final String? idxRaw = prefs.getString(_packIndexKey);
      if (idxRaw != null && idxRaw.isNotEmpty) {
        for (final dynamic k in jsonDecode(idxRaw) as List<dynamic>) {
          _downloadedSubjects.add(k.toString());
        }
      }
      final String? compRaw = prefs.getString(_packCompleteKey);
      if (compRaw != null && compRaw.isNotEmpty) {
        for (final dynamic k in jsonDecode(compRaw) as List<dynamic>) {
          if (_downloadedSubjects.contains(k.toString())) {
            _completeSubjects.add(k.toString());
          }
        }
      }
      try {
        final String? chIdxRaw = prefs.getString(_chapterPackIndexKey);
        if (chIdxRaw != null && chIdxRaw.isNotEmpty) {
          final dynamic decodedIdx = jsonDecode(chIdxRaw);
          if (decodedIdx is Map) {
            decodedIdx.forEach((dynamic k, dynamic v) {
              if (v is num) _chapterPackCounts[k.toString()] = v.toInt();
            });
          }
        }
      } catch (_) {}
      try {
        final String? chRaw = prefs.getString(_chapterDownloadKey);
        if (chRaw != null && chRaw.isNotEmpty) {
          for (final dynamic k in jsonDecode(chRaw) as List<dynamic>) {
            _downloadedChapters.add(k.toString());
          }
        }
      } catch (_) {}
      // Marker/index-এর আসল ঘর pack index file — prefs
      // ব্যর্থ হয়ে থাকলেও offline marker এখান থেকে ফিরবে।
      await _loadPackIndexFile();
      // পুরনো বিশাল prefs subject-pack string: decode না
      // করে পেছনে file-এ তুলে string মুছে ফেলা (একবারই) —
      // prefs হালকা হলে startup/সব prefs লেখা দ্রুত হয়।
      if (packFilesSupported && _downloadedSubjects.isNotEmpty) {
        unawaited(() async {
          for (final String key in _downloadedSubjects.toList()) {
            try {
              final String? old = prefs.getString(_packCacheKey(key));
              if (old == null || old.isEmpty) continue;
              final String? existing =
                  await readPackFile(_subjectPackFileName(key));
              if (existing == null || existing.isEmpty) {
                final (bool wrote, String _) =
                    await _writePack(_subjectPackFileName(key), old);
                if (!wrote) continue;
              }
              await prefs.remove(_packCacheKey(key));
            } catch (_) {}
          }
        }());
      }
    } catch (_) {}
    // মুছে ফেলা set-এর id + সেট startup-এই load (loadSetsFast,
    // উপরে) — এখানে আবার পড়লে load চলার মধ্যে বদলানো সেট
    // বাসি prefs snapshot দিয়ে overwrite হয়ে যেত। Fast load
    // না হয়ে থাকলেই শুধু এখানে পড়া হয়।
    if (!setsLoaded) {
      // একই পথ (file আসল ঘর + prefs migration union) —
      // আলাদা prefs-only copy এখানে থাকলে file-এর নতুন
      // সেট বাসি prefs দিয়ে ঢাকা পড়ত।
      _setsLoadJob = null;
      await loadSetsFast();
    }
    // অর্ধেক সিলেক্ট করে app বন্ধ হলেও সিলেকশন (ক্রমসহ) ফিরবে।
    try {
      final List<String>? selRaw =
          prefs.getStringList('examelia_selected_ids_v1');
      if (selRaw != null) {
        final List<String> loaded =
            selRaw.map(remapQuestionId).toSet().toList();
        if (_selectionDirtyBeforeLoad) {
          // ef: load-এর আগের বদল মোছা নয় — পুরনো ক্রমে
          // loaded, তারপর নতুন যোগগুলো।
          final List<String> fresh =
              selectedIds.where((String id) => !loaded.contains(id)).toList();
          selectedIds
            ..clear()
            ..addAll(loaded)
            ..addAll(fresh);
        } else {
          selectedIds
            ..clear()
            ..addAll(loaded);
        }
      }
      final String? scopeRaw = prefs.getString('examelia_selected_scopes_v1');
      if (scopeRaw != null && scopeRaw.isNotEmpty) {
        final dynamic decoded = jsonDecode(scopeRaw);
        if (decoded is Map) {
          decoded.forEach((dynamic k, dynamic v) {
            final String id = remapQuestionId(k.toString());
            if (selectedIds.contains(id) && !_selectionScopes.containsKey(id)) {
              // eh: scope key canonical (class/subject রূপ),
              // '' মানে স্পষ্ট unknown — বসানো হয় না।
              final String rawScope = v.toString();
              final (int, String)? parsed = selectionScopeParts(rawScope);
              if (parsed != null) {
                _selectionScopes[id] = selectionScopeKey(parsed.$1, parsed.$2);
              }
            }
          });
        }
      }
      if (!_selectionDirtyBeforeLoad || _lastSelectionScope == null) {
        final String? rawLast =
            prefs.getString('examelia_selected_scope_last_v1');
        final (int, String)? parsedLast = selectionScopeParts(rawLast);
        _lastSelectionScope = parsedLast == null
            ? null
            : selectionScopeKey(parsedLast.$1, parsedLast.$2);
      }
    } catch (_) {}
    _selectionLoaded = true;
    if (_selectionDirtyBeforeLoad) {
      _selectionDirtyBeforeLoad = false;
      _persistSelection();
    }
    final String? stRaw = prefs.getString(_selfTestKey);
    if (stRaw != null && stRaw.isNotEmpty) {
      try {
        selfTestHistory = (jsonDecode(stRaw) as List<dynamic>)
            .map((dynamic e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {}
    }
    // সেভ করা সেটের প্রশ্ন local cache থেকে: remote cache
    // decode-এ _remoteQuestions নতুন করে বসেছে, তাই সেটের
    // প্রশ্ন (remote cache cap-এ বাদ পড়া থাকলেও) আবার
    // মিশিয়ে দাও — নাহলে সেট খুললে প্রশ্ন কম দেখাত।
    await ensureSavedSetQuestionsLoaded();
    if (_savedSetQuestions.isNotEmpty) {
      final Set<String> have =
          _remoteQuestions.map((Question q) => q.id).toSet();
      for (final Question q in _savedSetQuestions) {
        if (!have.contains(q.id) && !_tombstoneIds.contains(q.id)) {
          _remoteQuestions.add(q);
        }
      }
    }
    // প্রশ্ন আসে Supabase cache আর নিজের যোগ করা প্রশ্ন থেকে;
    // built-in প্রশ্ন আর app-এর ভিতরে নেই (database-এ আছে)।
    _rebuildQuestions();
    notifyListeners();
  }

  Future<void> _saveQuestions() async {
    // eb: disk-এর local JSON parse হয়নি আর memory খালি —
    // খালি তালিকা লিখে আসল copy মোছা যাবে না।
    if (_localRawCorrupt && _localQuestions.isEmpty) return;
    // ff #24: বড় encode isolate-এ, Save tap-এ freeze নয়।
    final String encoded = await compute(
      _encodeJsonList,
      _localQuestions.map((Question q) => q.toJson()).toList(),
    );
    // ey: mobile-এ file-ই ঘর — বড় string prefs-এ আবার নয়।
    if (packFilesSupported) {
      if (await _backupRawToFile(_localQuestionsFile, encoded)) {
        try {
          final SharedPreferences prefs =
              await SharedPreferences.getInstance();
          await prefs.remove(_questionsKey);
        } catch (_) {}
        return;
      }
      // File ব্যর্থ হলে prefs fallback (data হারানো নয়)।
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_questionsKey, encoded);
  }

  Future<bool> _saveSets() {
    // ef: serial + snapshot chain-এর ভেতরে — পুরনো snapshot
    // নতুনের পরে লিখে rollback হবে না।
    return _serializedWrite<bool>('sets', _saveSetsInner);
  }

  /// Prefs-এ সেট লিখতে জায়গা না হলে সরানো যায় এমন
  /// regenerable cache key (server/pack থেকে আবার আসবে)।
  /// সেট/marks/নিজের প্রশ্ন/session কখনো নয়।
  @visibleForTesting
  static List<String> regenerablePrefsKeysForSetSave(Iterable<String> keys) {
    const Set<String> exact = <String>{
      _remoteCacheKey,
      _savedSetQuestionsKey,
      'examelia_dashboard_cache_v1',
      'examelia_home_counts_v1',
      'examelia_home_counts_secure_v1',
      'examelia_shelf_counts',
      'examelia_shelf_counts_v1',
      'examelia_chapter_taxonomy',
      'examelia_chapter_taxonomy_v1',
    };
    return keys
        .where((String k) => exact.contains(k) || k.startsWith('passage_pack_'))
        .toList();
  }

  Future<bool> _saveSetsInner() async {
    // ea: disk-এর সেট JSON parse হয়নি আর memory খালি —
    // খালি তালিকা লিখে আসল copy চিরতরে মোছা যাবে না।
    // Memory-তে সেট থাকলে (নতুন সেট বানানো হয়েছে) লেখা
    // যাবে, নাহলে নতুন সেটটাই হারাত।
    if ((_setsRawCorrupt || _setsFileCorrupt) && sets.isEmpty) {
      return false;
    }
    final List<Map<String, dynamic>> setMaps =
        sets.map((QuestionSet s) => s.toJson()).toList();
    // Mobile: আসল ঘর file — বড় prefs XML/quota Save
    // আটকাতে পারবে না (Auto/Sort দুই পথের root fix)।
    if (packFilesSupported) {
      final String envelope = await compute(_encodeRemoteCache,
          <String, dynamic>{
            'v': 2,
            'owner': setsOwnerUid,
            'sets': setMaps,
            'deleted': deletedSetIds.toList(),
          });
      final (bool wrote, String _) = await _writePack(_setsFileName, envelope);
      if (wrote) {
        _setsFileCorrupt = false;
        // পুরনো prefs copy backup হিসেবেই থাকে (মোছা হয়
        // না): file নষ্ট হলে ওখান থেকে ফিরবে, আর deleted
        // envelope + file-জেতে নিয়মে বাসি copy থেকে মোছা/
        // বদলানো সেট ফিরবে না।
        return true;
      }
      // File ব্যর্থ হলে prefs fallback (নিচে) — দুটোই
      // ব্যর্থ হলেই UI সত্যি fail দেখাবে।
    }
    final String encoded = await compute(_encodeJsonList, setMaps);
    try {
      if (debugFailSetsPrefs) throw StateError('sets prefs debug fail');
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (await prefs.setString(_setsKey, encoded)) {
        _setsRawCorrupt = false;
        return true;
      }
      throw StateError('sets write false');
    } catch (_) {
      // Web localStorage ভরে গেলে (বড় question cache একই
      // storage-এ) ছোট set-ও লেখা যায় না — সেটাই web-এ
      // 'Set could not be saved' regression। শুধু remote
      // cache সরানো যথেষ্ট ছিল না: saved-set প্রশ্নের বড়
      // cache-ও একই quota খায়। সব regenerable cache
      // (প্রশ্ন server থেকে আবার আসবে) সরিয়ে set আবার
      // লেখা হয়; set কখনো cache-এর জন্য হারাবে না।
      try {
        if (debugFailSetsPrefs) return false;
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        for (final String k
            in regenerablePrefsKeysForSetSave(prefs.getKeys())) {
          await prefs.remove(k);
        }
        final bool ok = await prefs.setString(_setsKey, encoded);
        if (ok) _setsRawCorrupt = false;
        return ok;
      } catch (_) {
        return false;
      }
    }
  }

  /// সেট disk-এ লেখা background-এ: একই prefs ফাইলে বড় question
  /// cache থাকায় লেখা ধীর হতে পারে, কিন্তু Save বাটন/UI কখনো
  /// আটকে থাকবে না। ব্যর্থ হলে একবার আবার চেষ্টা হয়।
  void _persistSetsInBackground() {
    unawaited(() async {
      if (!await _saveSets()) {
        await Future<void>.delayed(const Duration(seconds: 1));
        await _saveSets();
      }
    }());
  }

  int _newIdCounter = 0;
  static final Random _newIdRandom = Random();

  /// ff #36: শুধু timestamp নয় — counter+random, একই
  /// মুহূর্তে দুটো id collision-এ আগের set হারাবে না।
  String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}_${_newIdCounter++}_'
      '${_newIdRandom.nextInt(1 << 30)}';

  Timer? _localSaveTimer;

  void _scheduleSaveQuestions() {
    _localSaveTimer?.cancel();
    _localSaveTimer = Timer(const Duration(milliseconds: 400), () {
      // ff #35: unhandled error নয় — flag-এ জানা যাবে।
      unawaited(_saveQuestions().catchError((Object _) {
        cacheSaveFailed.value = true;
      }));
    });
  }

  // একটা local প্রশ্নের জন্য পুরো bank rebuild নয়: শুধু ওই
  // প্রশ্নটাই index/count-এ বসে (passage select tap-এর পথ)।
  void _upsertVisibleLocal(Question q) {
    if (_remotePos.containsKey(q.id) || _tombstoneIds.contains(q.id)) {
      return; // remote/tombstone-ই জেতে, আগের নিয়মই
    }
    final Question? old = _byId[q.id];
    if (old != null) {
      _indexDelta(old, -1);
      final int? at = _questionPos[q.id];
      if (at != null) {
        questions[at] = q;
      } else {
        _questionPos[q.id] = questions.length;
        questions.add(q);
      }
    } else {
      _questionPos[q.id] = questions.length;
      questions.add(q);
    }
    _byId[q.id] = q;
    _indexDelta(q, 1);
    subjectCount = _subjectRefCount.length;
    chapterCount = _chapterRefCount.length;
    _subjectsCache.clear();
    _chaptersCache.clear();
    dataVersion.value++;
  }

  Future<void> addQuestion(Question q) async {
    // ff #36: একই id আবার এলে upsert — duplicate জমবে না।
    _localQuestions.removeWhere((Question e) => e.id == q.id);
    _localQuestions.add(q);
    _upsertVisibleLocal(q);
    notifyListeners();
    _scheduleSaveQuestions();
  }

  Future<void> updateQuestion(Question q) async {
    final int i = _localQuestions.indexWhere((Question e) => e.id == q.id);
    if (i >= 0) {
      _localQuestions[i] = q;
    } else {
      _localQuestions.add(q);
    }
    _upsertVisibleLocal(q);
    notifyListeners();
    _scheduleSaveQuestions();
  }

  /// অনেক প্রশ্ন একসঙ্গে local bank-এ: প্রতি প্রশ্নে notify/save
  /// নয়, শেষে একবারই। Passage-এর সব প্রশ্ন select-এ আগে প্রতি
  /// tap-এ ১০-১২ বার পুরো app rebuild + bank encode হতো —
  /// Unseen select স্লো হওয়ার মূল কারণ (akter, 2026-12-26)।
  void addQuestionsBatch(List<Question> batch) {
    if (batch.isEmpty) return;
    for (final Question q in batch) {
      final int i = _localQuestions.indexWhere((Question e) => e.id == q.id);
      if (i >= 0) {
        _localQuestions[i] = q;
      } else {
        _localQuestions.add(q);
      }
      _upsertVisibleLocal(q);
    }
    notifyListeners();
    _scheduleSaveQuestions();
  }

  /// অনেক id একসঙ্গে select/deselect: selectionVersion একবারই
  /// বাড়ে, persist একবারই schedule হয়।
  void setSelectedBatch(List<String> ids,
      {required bool selected, int? classNo, String? subject}) {
    if (ids.isEmpty) return;
    for (final String id in ids) {
      if (selected) {
        selectedIds.add(id);
        _recordScope(id, classNo, subject);
      } else {
        selectedIds.remove(id);
        _selectionScopes.remove(id);
      }
      _syncSelectionNotifier(id);
    }
    _bumpSelection();
    _persistSelection();
  }

  /// Select করা item-কে অন্য select করা itemগুলোর আগে বসাও
  /// (passage পরে select করলেও প্রশ্নপত্রে তার প্রশ্নের আগেই
  /// passage থাকবে)।
  void moveSelectedBefore(String id, List<String> beforeIds) {
    if (!selectedIds.contains(id)) return;
    final List<String> rest = selectedIds.where((String e) => e != id).toList();
    int at = rest.length;
    for (int i = 0; i < rest.length; i++) {
      if (beforeIds.contains(rest[i])) {
        at = i;
        break;
      }
    }
    rest.insert(at, id);
    selectedIds
      ..clear()
      ..addAll(rest);
    _persistSelection();
  }

  /// নিজের যোগ করা (local) প্রশ্ন কিনা — bank-এর প্রশ্ন সাধারণ
  /// user edit/delete করতে পারবে না (আগে menu দেখাত, কিন্তু
  /// remote প্রশ্ন মুছত না — মিথ্যা প্রতিশ্রুতি ছিল)।
  bool isLocalQuestion(String id) =>
      // en: পুরো remote তালিকা scan নয়, position map-ই প্রমাণ।
      _localQuestions.any((Question e) => e.id == id) &&
      !_remotePos.containsKey(id);

  Future<void> deleteQuestion(String id) => deleteQuestionsBatch(<String>[id]);

  /// অনেক local প্রশ্ন একসঙ্গে মোছা: set scan/notify/save একবারই।
  Future<void> deleteQuestionsBatch(List<String> ids) async {
    if (ids.isEmpty) return;
    final Set<String> idSet = ids.toSet();
    _localQuestions.removeWhere((Question e) => idSet.contains(e.id));
    bool selectionChanged = false;
    for (final String id in ids) {
      if (selectedIds.remove(id)) {
        _selectionScopes.remove(id);
        _syncSelectionNotifier(id);
        selectionChanged = true;
      }
    }
    if (selectionChanged) {
      _bumpSelection();
      _persistSelection();
    }
    // সেভ করা সেট থেকেও সত্যিই বাদ যাবে (dialog-এর কথা মতো)।
    bool setsChanged = false;
    sets = sets.map((QuestionSet set) {
      if (!set.questionIds.any(idSet.contains)) return set;
      setsChanged = true;
      return QuestionSet(
        id: set.id,
        name: set.name,
        questionIds:
            set.questionIds.where((String e) => !idSet.contains(e)).toList(),
        createdAt: set.createdAt,
        optionOrder: Map<String, List<int>>.of(set.optionOrder)
          ..removeWhere((String k, List<int> v) => idSet.contains(k)),
      );
    }).toList();
    if (ids.any(_remotePos.containsKey)) {
      _rebuildQuestions();
    } else {
      bool removedAny = false;
      for (final String id in ids) {
        final Question? old = _byId.remove(id);
        if (old == null) continue;
        removedAny = true;
        _indexDelta(old, -1);
        final int? at = _questionPos.remove(id);
        if (at != null && at < questions.length) {
          questions.removeAt(at);
          for (int i = at; i < questions.length; i++) {
            _questionPos[questions[i].id] = i;
          }
        }
      }
      if (removedAny) {
        subjectCount = _subjectRefCount.length;
        chapterCount = _chapterRefCount.length;
        _subjectsCache.clear();
        _chaptersCache.clear();
        dataVersion.value++;
      }
    }
    if (setsChanged) {
      _persistSetsInBackground();
      schedulePersistSavedSetQuestions();
    }
    notifyListeners();
    _scheduleSaveQuestions();
  }

  Question? questionById(String id) => _byId[remapQuestionId(id)];

  int questionCountOfSet(QuestionSet set) =>
      set.questionIds.where((String id) => questionById(id) != null).length;

  List<Question> questionsOfSet(QuestionSet set) {
    final List<Question> result = <Question>[];
    for (final String id in set.questionIds) {
      final Question? q = questionById(id);
      if (q == null) continue;
      final List<int>? order = set.optionOrder[id];
      // eo slow: toSet+any+indexOf তিন scan নয়, এক pass-এ
      // বৈধতা + সঠিক option-এর নতুন জায়গা।
      int newAt = -1;
      bool orderOk = order != null && order.length == q.options.length;
      if (orderOk) {
        final List<bool> seen = List<bool>.filled(order.length, false);
        final int? correct0 = correctOptionIndex(q);
        for (int i = 0; i < order.length; i++) {
          final int v = order[i];
          if (v < 0 || v >= order.length || seen[v]) {
            orderOk = false;
            break;
          }
          seen[v] = true;
          if (v == correct0) newAt = i;
        }
      }
      if (!orderOk || order == null) {
        result.add(q);
        continue;
      }
      final int? correct = correctOptionIndex(q);
      const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
      // eb: ৬+ option-এ letters-এর বাইরে index গিয়ে
      // RangeError হতো — অক্ষর না থাকলে উত্তরের লেখাটাই
      // (সঠিক option-এর text) answer হিসেবে থাকবে।
      result.add(q.copyWith(
        options: order.map((int i) => q.options[i]).toList(),
        answer: correct == null
            ? q.answer
            : newAt >= 0 && newAt < letters.length
                ? letters[newAt]
                : q.options[correct],
      ));
    }
    return result;
  }

  /// সেটের কয়টা প্রশ্ন এখন পাওয়া যাচ্ছে না (missing)।
  int missingInSet(QuestionSet set) =>
      set.questionIds.where((String id) => questionById(id) == null).length;

  /// সেট সেভ: disk-এ লেখা সফল হলেই true। আগে background-এ
  /// লিখে আগেই "সেভ হয়েছে" বলা হতো — app kill/prefs fail হলে
  /// সেট হারাত। এখন UI সত্যি জেনেই success দেখায়; fail হলে
  /// background-এ আবার চেষ্টা চলতে থাকে।
  Future<bool> addSet(QuestionSet set) async {
    // একই id আবার এলে duplicate নয়, নতুনটাই থাকবে।
    // eg: আগে মোছা id আবার যোগ হলে deleted তালিকা থেকে
    // সরিয়ে persist — নাহলে restart/sync-এ আবার মুছত।
    if (deletedSetIds.remove(set.id)) {
      unawaited(_saveDeletedSetIds());
    }
    sets.removeWhere((QuestionSet e) => e.id == set.id);
    sets.insert(0, set);
    // ew: Home-এর cached সেট-সংখ্যা সঙ্গে সঙ্গে টাটকা।
    cachedHomeCounts['sets'] = sets.length;
    dataVersion.value++;
    notifyListeners();
    bool ok = false;
    try {
      ok = await _saveSets().timeout(const Duration(seconds: 8));
    } catch (_) {
      ok = false;
    }
    if (!ok) _persistSetsInBackground();
    schedulePersistSavedSetQuestions();
    // সত্যি ফল: disk-এ না লিখলে UI fail দেখাবে, মিথ্যা
    // success নয় (background retry চলতে থাকে)।
    return ok;
  }

  /// আগের সেটে নতুন প্রশ্ন যোগ / দুই সেট মার্জ
  /// (akter, ২০২৬-১২-২৪): যেমন SSC অধ্যায় ৪-এর ৪.১ থেকে
  /// Auto ৪টা CQ সেভ, পরে ৪.২ থেকে আরো ৪টা একই সেটে —
  /// মোট ৮টা। একই প্রশ্ন দুইবার নয় (id ধরে dedupe),
  /// আগের ক্রম থাকে, নতুনগুলো শেষে যোগ হয়। ফেরত:
  /// (disk-এ সেভ হলো কিনা, কয়টা নতুন যোগ হলো)।
  Future<(bool, int)> addQuestionsToSet(
    String setId,
    Iterable<String> questionIds, {
    Map<String, List<int>> optionOrder = const <String, List<int>>{},
  }) async {
    final int at = sets.indexWhere((QuestionSet e) => e.id == setId);
    if (at < 0) return (false, 0);
    final QuestionSet old = sets[at];
    final List<String> merged =
        mergedSetQuestionIds(old.questionIds, questionIds);
    final int added = merged.length - old.questionIds.length;
    if (added == 0) return (true, 0);
    final Map<String, List<int>> order = <String, List<int>>{
      ...optionOrder,
      // আগের সেটের অপশন ক্রমই জিতবে (ছাপানো paper-এর
      // উত্তরমালা যেন না বদলায়)।
      ...old.optionOrder,
    };
    sets[at] = QuestionSet(
      id: old.id,
      name: old.name,
      questionIds: merged,
      createdAt: old.createdAt,
      optionOrder: order,
    );
    dataVersion.value++;
    notifyListeners();
    bool ok = false;
    try {
      ok = await _saveSets().timeout(const Duration(seconds: 8));
    } catch (_) {
      ok = false;
    }
    if (!ok) _persistSetsInBackground();
    schedulePersistSavedSetQuestions();
    return (ok, added);
  }

  /// সেভ করা সেট থেকে প্রশ্ন বাদ (akter ২০২৬-১২-২৪, held round):
  /// সেটের ভেতর থেকেই remove; প্রশ্ন নিজে মুছবে না, শুধু এই
  /// সেট থেকে যাবে। optionOrder-ও পরিষ্কার। ফেরত (ok, removed)।
  Future<(bool, int)> removeQuestionsFromSet(
      String setId, Iterable<String> questionIds) async {
    final int at = sets.indexWhere((QuestionSet e) => e.id == setId);
    if (at < 0) return (false, 0);
    final QuestionSet old = sets[at];
    final Set<String> drop = questionIds.toSet();
    final List<String> kept =
        old.questionIds.where((String id) => !drop.contains(id)).toList();
    final int removed = old.questionIds.length - kept.length;
    if (removed == 0) return (true, 0);
    sets[at] = QuestionSet(
      id: old.id,
      name: old.name,
      questionIds: kept,
      createdAt: old.createdAt,
      optionOrder: <String, List<int>>{
        for (final MapEntry<String, List<int>> e in old.optionOrder.entries)
          if (!drop.contains(e.key)) e.key: e.value,
      },
    );
    dataVersion.value++;
    notifyListeners();
    bool ok = false;
    try {
      ok = await _saveSets().timeout(const Duration(seconds: 8));
    } catch (_) {
      ok = false;
    }
    if (!ok) _persistSetsInBackground();
    schedulePersistSavedSetQuestions();
    return (ok, removed);
  }

  /// id ধরে live সেট (add/remove-এর পর পুরনো copy নয়)।
  QuestionSet? setById(String id) {
    for (final QuestionSet e in sets) {
      if (e.id == id) return e;
    }
    return null;
  }

  final Set<String> deletedSetIds = <String>{};

  Future<void> deleteSet(String id) async {
    sets.removeWhere((QuestionSet e) => e.id == id);
    deletedSetIds.add(id);
    // ew: Home-এর cached সেট-সংখ্যা সঙ্গে সঙ্গে টাটকা।
    if (sets.isNotEmpty) {
      cachedHomeCounts['sets'] = sets.length;
    } else {
      cachedHomeCounts.remove('sets');
    }
    dataVersion.value++;
    notifyListeners();
    _persistSetsInBackground();
    schedulePersistSavedSetQuestions();
    unawaited(_saveDeletedSetIds());
  }

  Future<void> _saveDeletedSetIds() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
          'examelia_deleted_sets_v1', deletedSetIds.toList());
    } catch (_) {}
  }

  Future<void> clearDeletedSetIds(Set<String> done) async {
    deletedSetIds.removeAll(done);
    await _saveDeletedSetIds();
    // File envelope-এর deleted তালিকাও হালনাগাদ — নাহলে
    // restart-এ মোছা id আবার push হতো (ক্ষতি নেই, তবু
    // অকারণ server delete)।
    _persistSetsInBackground();
  }

  Timer? _selectionSaveTimer;

  void _persistSelection() {
    if (!_selectionLoaded) _selectionDirtyBeforeLoad = true;
    // প্রতি tap-এ ৩টা prefs write নয়: শেষ tap-এর ৪০০ms পরে
    // একবার। Background-এ গেলে flushRemoteCache লিখে দেয়।
    _selectionSaveTimer?.cancel();
    _selectionSaveTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_writeSelectionNow());
    });
  }

  Future<void> _writeSelectionNow() {
    // ef: load-এর আগে subset লিখলে disk-এর পুরো selection
    // হারাত — load merge-এর পর persist হবে।
    if (!_selectionLoaded) return Future<void>.value();
    // eh: serial + snapshot chain-এর ভেতরে — parallel
    // write-এ পুরনো selection নতুনের পরে বসে rollback নয়।
    return _serializedWrite<void>('selection', () async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(
            'examelia_selected_ids_v1', selectedIds.toList());
        await prefs.setString(
            'examelia_selected_scopes_v1',
            jsonEncode(<String, String>{
              // eh: unknown scope-ও স্পষ্ট '' হিসেবে থাকে —
              // reload-এ ওই id কোন draft-এর তা অনুমান নয়।
              for (final String id in selectedIds) id: _scopeOf(id) ?? '',
            }));
        final String? last = _lastSelectionScope;
        if (last == null) {
          await prefs.remove('examelia_selected_scope_last_v1');
        } else {
          await prefs.setString('examelia_selected_scope_last_v1', last);
        }
      } catch (_) {}
    });
  }

  void _recordScope(String id, int? classNo, String? subject) {
    if (classNo != null && subject != null && subject.trim().isNotEmpty) {
      final String key = selectionScopeKey(classNo, subject);
      _selectionScopes[id] = key;
      _lastSelectionScope = key;
    } else {
      final String? k = _scopeOf(id);
      if (k != null) _lastSelectionScope = k;
    }
  }

  void toggleSelected(String id, {int? classNo, String? subject}) {
    id = remapQuestionId(id);
    if (selectedIds.contains(id)) {
      selectedIds.remove(id);
      _selectionScopes.remove(id);
    } else {
      selectedIds.add(id);
      _recordScope(id, classNo, subject);
    }
    _syncSelectionNotifier(id);
    _bumpSelection();
    _persistSelection();
  }

  /// একটা সিলেকশন বাদ (Sort remove/swap থেকে): notifier sync +
  /// count rebuild + persist — আগে সরাসরি set বদলানোয় আগের
  /// screen-এর checkbox/count পুরনো থাকত।
  void deselect(String id) {
    id = remapQuestionId(id);
    if (!selectedIds.remove(id)) return;
    _selectionScopes.remove(id);
    _syncSelectionNotifier(id);
    _bumpSelection();
    _persistSelection();
  }

  /// সিলেকশনের ক্রম বসাও (Sort-এ সাজানো ক্রম): Back গিয়ে আবার
  /// ঢুকলেও একই ক্রম থাকবে, app restart-এর পরেও। Scope দিলে
  /// শুধু ওই draft-এর জায়গাগুলোতেই নতুন ক্রম বসে, অন্য
  /// class+subject-এর draft একদম ছোঁয়া হয় না।
  void setSelectedOrder(List<String> ids, {int? classNo, String? subject}) {
    final List<String> keep = ids.where(selectedIds.contains).toList();
    if (classNo == null || subject == null) {
      final List<String> rest =
          selectedIds.where((String id) => !keep.contains(id)).toList();
      selectedIds
        ..clear()
        ..addAll(keep)
        ..addAll(rest);
    } else {
      final String key = selectionScopeKey(classNo, subject);
      final List<String> scoped =
          keep.where((String id) => _scopeOf(id) == key).toList();
      int next = 0;
      final List<String> merged = <String>[
        for (final String id in selectedIds)
          if (_scopeOf(id) == key)
            (next < scoped.length ? scoped[next++] : id)
          else
            id,
      ];
      // Sort-এ যোগ হওয়া নতুন id (আগে draft-এ ছিল না) শেষে।
      for (final String id in scoped) {
        if (!merged.contains(id)) merged.add(id);
      }
      selectedIds
        ..clear()
        ..addAll(merged);
    }
    _persistSelection();
  }

  /// যেসব id-র প্রশ্ন এখন আর নেই, সিলেকশন থেকে ফেলে দাও —
  /// count আর আসল তালিকা মিলবে। Scope দিলে শুধু ওই draft
  /// prune হয়; অন্য draft-এর প্রশ্ন load না থাকলেও মুছবে না।
  void pruneSelected({int? classNo, String? subject}) {
    if (questions.isEmpty) return;
    final String? key = (classNo != null && subject != null)
        ? selectionScopeKey(classNo, subject)
        : null;
    // ef: memory-তে না থাকলেই prune নয় — lazy pack-এর
    // বৈধ selection মুছে যেত। শুধু tombstone (সত্যিই মোছা)
    // id-ই prune হবে।
    final List<String> gone = selectedIds
        .where((String id) =>
            (key == null || _scopeOf(id) == key) && _tombstoneIds.contains(id))
        .toList();
    if (gone.isEmpty) return;
    for (final String id in gone) {
      selectedIds.remove(id);
      _selectionScopes.remove(id);
      _syncSelectionNotifier(id);
    }
    _bumpSelection();
    _persistSelection();
  }

  /// Scope দিলে শুধু ওই class+subject draft মোছে (সেট সেভের
  /// পর অন্য draft থেকে যায়); scope ছাড়া সব।
  void clearSelected({int? classNo, String? subject}) {
    final List<String> old = (classNo != null && subject != null)
        ? selectedIdsFor(classNo, subject)
        : selectedIds.toList();
    if (old.isEmpty) return;
    for (final String id in old) {
      selectedIds.remove(id);
      _selectionScopes.remove(id);
      _syncSelectionNotifier(id);
    }
    _bumpSelection();
    _persistSelection();
  }

  void selectAll(Iterable<String> ids, {int? classNo, String? subject}) {
    final List<String> list = ids.map(remapQuestionId).toSet().toList();
    selectedIds.addAll(list);
    for (final String id in list) {
      _recordScope(id, classNo, subject);
      _syncSelectionNotifier(id);
    }
    _bumpSelection();
    _persistSelection();
  }

  void deselectAll(Iterable<String> ids) {
    final List<String> list = ids.map(remapQuestionId).toList();
    selectedIds.removeAll(list);
    for (final String id in list) {
      _selectionScopes.remove(id);
      _syncSelectionNotifier(id);
    }
    _bumpSelection();
    _persistSelection();
  }

  Future<void> _saveSettings() async {
    _settingsDirty = true;
    _settingsLoaded = true;
    // আসল save secure ফাইলে, সঙ্গে সঙ্গে commit — app তখনই
    // background থেকে kill হলেও theme/language থাকবে।
    await _writeSettingsSecure();
    // পুরনো prefs-এ mirror শুধু পেছনে: বড় cache ফাইলের
    // লেখা ধীর হলেও settings আটকাবে না, হারাবেও না।
    unawaited(() async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('examelia_language_v1', language);
        await prefs.setString('examelia_theme_v1', themeName);
        await prefs.setDouble('examelia_font_v1', fontScale);
        await prefs.setDouble('examelia_reading_font_v1', readingFontSize);
        await prefs.setBool('examelia_watermark_v1', watermarkEnabled);
        await prefs.setBool('examelia_answer_key_board_v1', answerKeyBoardName);
        await prefs.setBool('examelia_translate_v1', translateEnabled);
        await prefs.setBool('examelia_omr_in_paper_v1', omrInPaper);
        await prefs.setBool('examelia_omr_in_saved_set_v1', omrInSavedSet);
        await prefs.setString(
          _settingsKey,
          jsonEncode(<String, dynamic>{
            'theme': themeName,
            'fontScale': fontScale,
            'fontScaleVersion': 4,
            'readingFontSize': readingFontSize,
            'language': language,
            'watermark': watermarkEnabled,
            'answerKeyBoardName': answerKeyBoardName,
            'omrInPaper': omrInPaper,
            'omrInSavedSet': omrInSavedSet,
            'customizeEnabled': customizeEnabled,
            'customizeClass': customizeClass,
            'customizeDivision': customizeDivision,
            'customizeCardDismissed': customizeCardDismissed,
            'translateEnabled': translateEnabled,
          }),
        );
      } catch (_) {}
    }());
  }

  Future<void> setTheme(String name) async {
    // eo: অজানা theme save হলে Settings-এ কোনোটাই selected
    // দেখাত না — palette-এর fallback-এর সঙ্গে মিলিয়ে white।
    const Map<String, String> aliases = <String, String>{
      'white': 'white',
      'whitemode': 'white',
      'light': 'white',
      'lightmode': 'white',
      'dark': 'dark',
      'darkmode': 'dark',
      'amoled': 'amoled',
      'amoledblack': 'amoled',
      'black': 'amoled',
      'ocean': 'ocean',
      'oceanblue': 'ocean',
      'sea': 'ocean',
    };
    themeName =
        aliases[name.trim().toLowerCase().replaceAll(' ', '')] ?? 'white';
    currentPalette = paletteFor(themeName);
    _appearanceChanged();
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setLanguage(String lang) async {
    // eo: 'EN'/'English' এলে বাংলা হয়ে যেত।
    final String l = lang.trim().toLowerCase();
    language = (l == 'en' || l == 'english') ? 'en' : 'bn';
    _appearanceChanged();
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setTranslateEnabled(bool v) async {
    translateEnabled = v;
    _settingsDirty = true;
    _appearanceChanged();
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setCustomize({
    required bool enabled,
    required int classNo,
    required String division,
    bool? cardDismissed,
  }) async {
    customizeEnabled = enabled && classNo > 0;
    // eo: সীমার বাইরের class/division রূপ save নয়।
    customizeClass = classNo.clamp(0, 13);
    customizeDivision = division.trim();
    if (cardDismissed != null) customizeCardDismissed = cardDismissed;
    // eh: Bookshelf/Home dataVersion শোনে — customize on/off
    // সাথে সাথে apply হতে এই bump লাগবেই (আগে restart লাগত)।
    dataVersion.value++;
    notifyListeners();
    await _saveSettings();
  }

  Future<void> dismissCustomizeCard() async {
    customizeCardDismissed = true;
    dataVersion.value++;
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setWatermark(bool on) async {
    watermarkEnabled = on;
    _appearanceChanged();
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setAnswerKeyBoardName(bool on) async {
    answerKeyBoardName = on;
    _appearanceChanged();
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setOmrInPaper(bool on) async {
    omrInPaper = on;
    _appearanceChanged();
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setOmrInSavedSet(bool on) async {
    omrInSavedSet = on;
    _appearanceChanged();
    notifyListeners();
    await _saveSettings();
  }

  Future<void> addSelfTestResult(Map<String, dynamic> result) async {
    // একই পরীক্ষা (একই 'at') আবার এলে পুরনোটা বদলে যায় —
    // Short self-mark পরে দিলে history-তে score update হয়,
    // দ্বিগুণ entry হয় না।
    final int at = (result['at'] as num?)?.toInt() ?? 0;
    // eo: at না থাকলে (0) আগের সব 0-at result মুছে যেত;
    // caller-এর map পরে বদলালে history-ও বদলে যেত — copy।
    if (at != 0) {
      selfTestHistory.removeWhere(
          (Map<String, dynamic> e) => (e['at'] as num?)?.toInt() == at);
    }
    selfTestHistory.insert(0, Map<String, dynamic>.of(result));
    if (selfTestHistory.length > 50) {
      selfTestHistory = selfTestHistory.take(50).toList();
    }
    dataVersion.value++;
    notifyListeners();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selfTestKey, jsonEncode(selfTestHistory));
  }

  Timer? _settingsSaveTimer;

  void _scheduleSaveSettings() {
    _settingsSaveTimer?.cancel();
    _settingsSaveTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(_saveSettings());
    });
  }

  Future<void> setFontScale(double scale) async {
    if (!scale.isFinite) return;
    final double next = scale.clamp(0.80, 1.65);
    if ((next - fontScale).abs() < 0.001) return;
    fontScale = next;
    _appearanceChanged();
    notifyListeners();
    // Slider drag-এ প্রতি step-এ secure+prefs ১০টা write নয়।
    _scheduleSaveSettings();
  }

  Future<void> setReadingFontSize(double size) async {
    // eo: NaN clamp-এ NaN-ই থাকে, save হয়ে যেত।
    if (!size.isFinite) return;
    final double next = size.clamp(15, 28);
    if ((next - readingFontSize).abs() < 0.01) return;
    readingFontSize = next;
    _appearanceChanged();
    notifyListeners();
    _scheduleSaveSettings();
  }

  Future<void> _saveMarks() async {
    final String encoded = await compute(_encodeRemoteCache,
        <String, dynamic>{
          'reactions': Map<String, String>.of(reactions),
          'priorities': Map<String, String>.of(priorities),
          'ratings': Map<String, int>.of(ratings),
        });
    // ey: mobile-এ file-ই ঘর; readback মিললেই prefs copy সরবে।
    if (packFilesSupported) {
      if (await _backupRawToFile(_marksFile, encoded)) {
        try {
          final SharedPreferences prefs =
              await SharedPreferences.getInstance();
          await prefs.remove(_marksKey);
        } catch (_) {}
        return;
      }
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_marksKey, encoded);
  }

  Timer? _marksSaveTimer;

  /// Marks disk-এ লেখা debounce করে: প্রতি tap/submit-এর প্রতি
  /// প্রশ্নে পুরো marks encode + SharedPreferences লেখা (একই
  /// file-এ MB-র question cache-ও থাকে) হলে ফোন আটকে যেত —
  /// Self Test submit-এ ৫০-১০০ বার একসঙ্গে হতো (ANR-এর মূল
  /// কারণ, akter ২০২৬-১২-২৩)। এখন শেষ বদলের ৬০০ms পরে
  /// একবারই লেখা হয়।
  void _scheduleSaveMarks() {
    _marksSaveTimer?.cancel();
    _marksSaveTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(_saveMarks().catchError((Object _) {
        cacheSaveFailed.value = true;
      }));
    });
  }

  void _marksChanged() {
    // ck slow audit: প্রতি marks tap-এ dataVersion/notify
    // পুরো app rebuild + subject scan করত। এখন শুধু
    // marksVersion — marks filter চালু থাকলেই refilter।
    marksVersion.value++;
    _scheduleSaveMarks();
  }

  Future<void> setReaction(String id, String value) async {
    if (value.isEmpty || reactions[id] == value) {
      reactions.remove(id);
    } else {
      reactions[id] = value;
    }
    _marksChanged();
  }

  /// Practice/Self Test-এর জন্য: একই value আবার এলে মুছবে না।
  Future<void> setReactionValue(String id, String value) async {
    if (value.isEmpty) {
      reactions.remove(id);
    } else {
      reactions[id] = value;
    }
    _marksChanged();
  }

  Future<void> setReactionsBatch(Map<String, String> values) async {
    reactions.addAll(values);
    _marksChanged();
  }

  Future<void> setPriority(String id, String value) async {
    if (value.isEmpty) {
      priorities.remove(id);
    } else {
      priorities[id] = value;
    }
    _marksChanged();
  }

  Future<void> setRating(String id, int value) async {
    if (value <= 0) {
      ratings.remove(id);
    } else {
      ratings[id] = value.clamp(1, 5);
    }
    _marksChanged();
  }

  /// বিষয়ের তালিকা: data.dart-এর তালিকা + প্রশ্ন থেকে পাওয়া নতুন বিষয়।
  /// Database-এ নতুন বই/বিষয় উঠলে build ছাড়াই এখানে দেখা যাবে।
  /// SSC/HSC-তে বিভাগ মিলতে হবে; বিভাগ ফাঁকা থাকা প্রশ্নের বিষয়
  /// 'সাধারণ' বিভাগে দেখায় (যাতে হারিয়ে না যায়)।
  List<String> subjectsWithRemote(int classNo, String division) {
    classNo = normalizeClassNo(classNo);
    // ee: বিভাগের variant ('কারিগরি বোর্ড'/'Technical') canonical।
    division = canonicalDivision(division);
    final String cacheKey = '$classNo|$division';
    final List<String>? hit = _subjectsCache[cacheKey];
    if (hit != null) return List<String>.of(hit);
    final List<String> result = List<String>.of(subjectsFor(classNo, division));
    // eb: কারিগরিতে সাধারণ/EV বিষয় যোগ নয় — কারিগরির
    // নিজের তালিকাই (বাংলা-২, গণিত-২…) থাকবে, সাধারণ
    // SSC বই ঢুকে তাক/filter নোংরা করত।
    final bool karigari = isKarigariDivision(division);
    // সাধারণ বিষয় (বাংলা/English/ICT/গণিত) যেকোনো বিভাগ থেকেই
    // দেখা যাবে — fresh phone-এ বিজ্ঞান বাছলেও যেন হারিয়ে না যায়।
    if (classNo > 8 && division != 'সাধারণ' && !karigari) {
      for (final String s in subjectsFor(classNo, 'সাধারণ')) {
        if (!result.contains(s)) result.add(s);
      }
    }
    // পুরো প্রশ্ন scan নয়: index-এর subject entry (কয়েকশো) দেখা হয়।
    _subjectDivisions.forEach((String key, Map<String, int> divMap) {
      final Set<String> divs = divMap.keys.toSet();
      final int bar = key.indexOf('|');
      final int qClass = int.tryParse(key.substring(0, bar)) ?? 0;
      final String subject = key.substring(bar + 1);
      if (!classVisibleIn(qClass, classNo)) return;
      if (classNo == 11 && qClass == 13) return;
      if (subject.isEmpty || result.contains(subject)) return;
      if (classNo <= 2) return;
      // শুধু ওই বিভাগের বিষয় (+common/ঐচ্ছিক)। আগে
      // 'সাধারণ'-এ visible হলেই সব বিভাগে যোগ হতো, তাই
      // বিজ্ঞানে মানবিক/ব্যবসায়ের, মানবিকে বিজ্ঞানের
      // বিষয়ও দেখাত (akter, ২০২৬-১২-২৪)।
      // ee: stored division variant হলেও কারিগরি বিষয় আসবে;
      // কারিগরি বিষয় অন্য বিভাগে ঢুকবে না (subjectVisible)।
      if (karigari &&
          !divs.any((String d) => isKarigariDivision(d)) &&
          !isKarigariSubject(subject)) {
        return;
      }
      if (classNo > 8 &&
          !divs.any((String d) =>
              subjectVisibleInDivision(classNo, subject, d, division))) {
        return;
      }
      result.add(subject);
    });
    // eh: offline seed — download marker থাকা বিষয় memory-তে
    // প্রশ্ন না থাকলেও তালিকায় থাকবে (pack lazy load হয়,
    // তালিকা থেকেই ঢুকতে হবে)। Division জানা না থাকলে
    // বিষয়ের নিজের division তালিকা মিললেই, অজানা বিষয়
    // শুধু সাধারণ/ফাঁকা division-এ (সব বিভাগে নয়)।
    final Set<String> downloadedSubjects = <String>{};
    for (final String k in _downloadedChapters) {
      final List<String> parts = k.split('|');
      if (parts.length < 3) continue;
      if (int.tryParse(parts[0]) != classNo) continue;
      downloadedSubjects.add(parts[1]);
    }
    for (final String k in _downloadedSubjects) {
      final int bar = k.indexOf('|');
      if (bar <= 0) continue;
      if (int.tryParse(k.substring(0, bar)) != classNo) continue;
      downloadedSubjects.add(k.substring(bar + 1));
    }
    for (final String sub in downloadedSubjects) {
      if (sub.isEmpty || result.contains(sub)) continue;
      if (karigari) {
        if (isKarigariSubject(sub)) result.add(sub);
        continue;
      }
      if (isKarigariSubject(sub)) continue;
      final bool inDivision = division.isEmpty ||
          division == 'সাধারণ' ||
          subjectsFor(classNo, division).contains(sub) ||
          isCommonDivisionSubject(sub, classNo: classNo);
      if (inDivision) result.add(sub);
    }
    List<String> out = result;
    if (classNo != 13 && !karigari) {
      final List<String> withEv = <String>[];
      for (final String sub in result) {
        withEv.add(sub);
        final String? ev = englishVersionName(sub);
        if (ev != null && !result.contains(ev) && !withEv.contains(ev)) {
          withEv.add(ev);
        }
      }
      out = withEv;
    }
    _subjectsCache[cacheKey] = out;
    return List<String>.of(out);
  }

  // ---- Server chapter taxonomy (akter, 2026-12-25) ----
  // আগে chapter list শুধু cache/download করা প্রশ্ন থেকে
  // বানানো হতো: cache-এ 2 chapter থাকলে list-এ 2টাই,
  // cache খালি হলে বানানো অধ্যায় ১-১২ (বাংলা পাঠ/গল্প আর
  // English Unit-এর সঙ্গে মিলত না — প্রথমে blank)।
  // এখন server থেকে আসল chapter নাম+count আসে
  // (AuthController.ensureChapterTaxonomy), prefs-এ cache
  // থাকে offline-এর জন্য, list-এ সেটাই আগে।
  final Map<String, List<String>> _taxonomyChapters = <String, List<String>>{};
  final Map<String, Map<String, int>> _taxonomyCounts =
      <String, Map<String, int>>{};
  bool _taxonomyLoaded = false;
  // eh: চলমান load-এর shared Future — parallel caller
  // একই load-ই অপেক্ষা করবে, অর্ধেক অবস্থা দেখবে না।
  Future<void>? _taxonomyLoadJob;

  static String _taxonomyKey(int classNo, String subject) =>
      '${normalizeClassNo(classNo)}|${canonicalSubject(subject)}';

  // ---- Server shelf counts (cs, 2026-12-29) ----
  // cr bug: তাকের count শুধু ফোনের cache-এর প্রশ্ন থেকে
  // হতো — cache-এ প্রায় কিছুই না থাকলে সব class-এ
  // "0 books / 0 ready", spine-ও নেই। আসল হিসাব server
  // aggregate থেকে (AuthController.ensureShelfCounts),
  // এখানে শুধু ফল থাকে; local cache-এর সঙ্গে max মিলিয়ে
  // দেখানো হয়, কমটা কখনো নয়।
  /// (class, subject, englishVersion) -> published প্রশ্ন।
  Map<(int, String, bool), int> shelfServerCounts =
      <(int, String, bool), int>{};
  bool shelfCountsLoaded = false;
  String shelfCountsError = '';

  void setShelfServerCounts(Map<(int, String, bool), int> counts) {
    if (counts.isEmpty) return;
    // eh: count key canonical class/subject — variant key-তে
    // হিসাব ভাগ হয়ে tile-এ কম দেখাত।
    final Map<(int, String, bool), int> canonical =
        <(int, String, bool), int>{};
    counts.forEach(((int, String, bool) k, int n) {
      final (int, String, bool) key =
          (normalizeClassNo(k.$1), canonicalSubject(k.$2), k.$3);
      final int prev = canonical[key] ?? 0;
      canonical[key] = n > prev ? n : prev;
    });
    // ei: equality guard — একই counts আবার এলে Home
    // rebuild/dataVersion bump নয়।
    if (shelfCountsLoaded &&
        shelfCountsError.isEmpty &&
        shelfServerCounts.length == canonical.length &&
        canonical.entries.every((MapEntry<(int, String, bool), int> e) =>
            shelfServerCounts[e.key] == e.value)) {
      return;
    }
    shelfServerCounts = canonical;
    shelfCountsLoaded = true;
    shelfCountsError = '';
    dataVersion.value++;
    notifyListeners();
    // ff #42: shelf counts persist — restart-এ server
    // আবার না আসা পর্যন্ত count খালি/কম দেখাত।
    unawaited(() async {
      try {
        final SharedPreferences prefs =
            await SharedPreferences.getInstance();
        await prefs.setString(
            'examelia_shelf_counts_v2',
            jsonEncode(<String, int>{
              for (final MapEntry<(int, String, bool), int> e
                  in canonical.entries)
                '${e.key.$1}|${e.key.$2}|${e.key.$3 ? 1 : 0}': e.value,
            }));
      } catch (_) {}
    }());
  }

  /// ff #42: persist করা shelf counts ফেরত তোলা (load-এ)।
  Future<void> loadShelfCountsCache() async {
    if (shelfCountsLoaded) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString('examelia_shelf_counts_v2');
      if (raw == null || raw.isEmpty) return;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final Map<(int, String, bool), int> counts =
          <(int, String, bool), int>{};
      decoded.forEach((Object? k, Object? v) {
        final List<String> parts = '$k'.split('|');
        if (parts.length < 3 || v is! num) return;
        final int? c = int.tryParse(parts[0]);
        if (c == null) return;
        counts[(
          c,
          parts.sublist(1, parts.length - 1).join('|'),
          parts.last == '1',
        )] = v.toInt();
      });
      if (counts.isNotEmpty && !shelfCountsLoaded) {
        shelfServerCounts = counts;
        shelfCountsLoaded = true;
        dataVersion.value++;
        notifyListeners();
      }
    } catch (_) {}
  }

  void setShelfCountsError(String e) {
    if (shelfCountsLoaded && shelfCountsError == e) return;
    shelfCountsError = e;
    shelfCountsLoaded = true;
    dataVersion.value++;
    notifyListeners();
  }

  bool hasChapterTaxonomy(int classNo, String subject) =>
      (_taxonomyChapters[_taxonomyKey(classNo, subject)] ?? const <String>[])
          .isNotEmpty;

  Map<String, int> chapterTaxonomyCounts(int classNo, String subject) =>
      _taxonomyCounts[_taxonomyKey(classNo, subject)] ?? const <String, int>{};

  /// Server taxonomy থেকে বিষয়ের মোট প্রশ্ন (Build 175:
  /// relogin-এর পর local cache-এ ১টা প্রশ্ন থাকায় subject
  /// tile-এ '১টি' দেখাত — আসল মোট taxonomy-তেই আছে)।
  int subjectTaxonomyTotal(int classNo, String subject) =>
      chapterTaxonomyCounts(classNo, subject)
          .values
          .fold<int>(0, (int a, int n) => a + n);

  Future<void> loadChapterTaxonomyCache() {
    if (_taxonomyLoaded) return Future<void>.value();
    return _taxonomyLoadJob ??= _loadChapterTaxonomyCacheInner()
        .whenComplete(() => _taxonomyLoadJob = null);
  }

  Future<void> _loadChapterTaxonomyCacheInner() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString('examelia_chapter_taxonomy_v1');
      if (raw == null || raw.isEmpty) {
        // Cache নেই — সফল load-ই (খালি), বারবার পড়া নয়।
        _taxonomyLoaded = true;
        return;
      }
      final Object? d = jsonDecode(raw);
      if (d is! Map) return; // eh: ভাঙা cache — loaded নয়, retry হবে
      d.forEach((Object? k, Object? v) {
        if (v is! Map) return;
        final String rawKey = '$k';
        final int bar = rawKey.indexOf('|');
        if (bar <= 0) return;
        final int? c = int.tryParse(rawKey.substring(0, bar));
        if (c == null) return;
        final String key = _taxonomyKey(c, rawKey.substring(bar + 1));
        // eh: load চলার মধ্যে setter-এ আসা টাটকা taxonomy
        // বাসি cache দিয়ে overwrite নয় (merge, replace নয়)।
        if (_taxonomyCounts.containsKey(key)) return;
        final List<String> names = <String>[];
        final Map<String, int> counts = <String, int>{};
        v.forEach((Object? name, Object? n) {
          names.add('$name');
          counts['$name'] = (n as num?)?.toInt() ?? 0;
        });
        _taxonomyChapters[key] = sortChapterNames(names);
        _taxonomyCounts[key] = counts;
      });
      // eh: loaded শুধু সফল parse-এর পরেই।
      _taxonomyLoaded = true;
      _chaptersCache.clear();
      dataVersion.value++;
      notifyListeners();
    } catch (_) {
      // ব্যর্থ load loaded নয় — পরের call-এ আবার চেষ্টা।
    }
  }

  Timer? _taxonomySaveTimer;

  void _persistTaxonomy() {
    // ei: debounce persist — প্রতি subject taxonomy এলে
    // পুরো map prefs-এ লেখা নয়, শেষ অবস্থা একবার।
    _taxonomySaveTimer?.cancel();
    _taxonomySaveTimer = Timer(const Duration(milliseconds: 800), () {
      unawaited(_flushTaxonomy());
    });
  }

  Future<void> _flushTaxonomy() async {
    _taxonomySaveTimer?.cancel();
    _taxonomySaveTimer = null;
    await _serializedWrite<void>('taxonomy', () async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        // ff #42: পুরো map encode isolate-এ।
        final String encoded = await compute(
            _encodeTaxonomy,
            _taxonomyCounts.map((String k, Map<String, int> v) =>
                MapEntry<String, Map<String, int>>(
                    k, Map<String, int>.of(v))));
        await prefs.setString('examelia_chapter_taxonomy_v1', encoded);
      } catch (_) {}
    });
  }

  /// eh: setter merge করে, replace নয় — আংশিক counts এলে
  /// আগের অধ্যায় হারাবে না। Server authoritative পুরো
  /// তালিকা হলে caller [authoritative] বলবে: তখন replace,
  /// খালি হলে clear।
  void setChapterTaxonomy(int classNo, String subject, Map<String, int> counts,
      {bool authoritative = false}) {
    final String key = _taxonomyKey(classNo, subject);
    if (counts.isEmpty) {
      if (!authoritative) return;
      if (!_taxonomyCounts.containsKey(key)) return;
      _taxonomyChapters.remove(key);
      _taxonomyCounts.remove(key);
      _chaptersCache.remove(key);
      dataVersion.value++;
      notifyListeners();
      _persistTaxonomy();
      return;
    }
    final Map<String, int> merged = authoritative
        ? Map<String, int>.of(counts)
        : <String, int>{...?_taxonomyCounts[key], ...counts};
    // ei: equality guard — একই taxonomy আবার এলে rebuild/
    // persist নয়।
    final Map<String, int>? existing = _taxonomyCounts[key];
    if (existing != null &&
        existing.length == merged.length &&
        merged.entries
            .every((MapEntry<String, int> e) => existing[e.key] == e.value)) {
      return;
    }
    _taxonomyCounts[key] = merged;
    _taxonomyChapters[key] = sortChapterNames(merged.keys);
    _chaptersCache.remove(key);
    dataVersion.value++;
    notifyListeners();
    _persistTaxonomy();
  }

  /// অধ্যায়ের তালিকা: server taxonomy + বইয়ের জানা অধ্যায় +
  /// প্রশ্ন থেকে পাওয়া নতুন অধ্যায়।
  /// জানা তালিকা না থাকলে প্রশ্নের অধ্যায়গুলোই দেখায় (সাধারণ
  /// 'অধ্যায় ১-১২' নাম দিয়ে ভরে না); প্রশ্নও না থাকলে সাধারণ নাম।
  List<String> chaptersWithRemote(String subject, int classNo) {
    classNo = normalizeClassNo(classNo);
    subject = canonicalSubject(subject);
    final String cacheKey = '$classNo|$subject';
    final List<String>? hit = _chaptersCache[cacheKey];
    if (hit != null) return List<String>.of(hit);
    final List<String> fromQuestions = <String>[];
    final Set<String> seenChapters = <String>{};
    for (final Question q in _subjectIndexQuestions(classNo, subject)) {
      if (classNo == 11 && normalizeClassNo(q.classNo) == 13) continue;
      if (!questionMatchesSubject(q, classNo, subject)) continue;
      if (q.chapter.isNotEmpty && seenChapters.add(q.chapter)) {
        fromQuestions.add(q.chapter);
      }
    }
    final List<String>? known = knownChapters(subject, classNo);
    final List<String> taxonomy =
        _taxonomyChapters[cacheKey] ?? const <String>[];
    // Taxonomy/known/cache যেকোনো একটা থাকলেই বানানো
    // অধ্যায় ১-১২ নয় — ওগুলো আসল নামের সঙ্গে মিলত না
    // বলেই প্রথম load blank হতো। কিছুই না থাকলে ফাঁকা
    // তালিকা (UI-তে 'সব অধ্যায়' থাকেই), taxonomy এলে
    // dataVersion বেড়ে তালিকা নিজে ভরে যাবে।
    // English section-এর সব topic filter/chapter তালিকায়
    // থাকবেই (akter, 2026-12-26: SSC Rearrangement filter-এ
    // option আসছিল না)। আগে তালিকা শুধু taxonomy/cache থেকে
    // আসত — taxonomy না এলে বা DB chapter নাম ভিন্ন হলে
    // section-টা filter-এ থাকতই না, select করা যেত না।
    // Section নাম সবার শেষে: আসল DB chapter নাম আগে থাকে,
    // resolveEnglishTopicChapter আসল নামটাই বেছে নেয়।
    final List<String> sectionChapters = <String>[
      for (final EnglishSection section in englishSectionsFor(classNo, subject))
        for (final EnglishTopic topic in section.topics) topic.chapterFilter,
    ];
    // eh: offline seed — download করা অধ্যায় taxonomy/cache
    // না থাকলেও তালিকায় থাকবে (marker-ই প্রমাণ)।
    final List<String> downloadedChapters = <String>[];
    final String? banglaOfSubject = banglaSubjectForEnglishVersion(subject);
    for (final String k in _downloadedChapters) {
      final List<String> parts = k.split('|');
      if (parts.length < 3) continue;
      if (int.tryParse(parts[0]) != classNo) continue;
      final String markerSubject = parts[1];
      if (markerSubject != canonicalSubject(subject) &&
          markerSubject != banglaOfSubject &&
          englishVersionName(markerSubject) != subject) {
        continue;
      }
      downloadedChapters.add(parts.sublist(2).join('|'));
    }
    final Set<String> seenNorm = <String>{};
    final List<String> merged = <String>[
      for (final String c in <String>[
        ...taxonomy,
        ...?known,
        ...downloadedChapters,
        ...fromQuestions,
        ...sectionChapters,
      ])
        if (seenNorm.add(normalizeChapterDigits(c))) c,
    ];
    // eo web check: 'অধ্যায় ৭' আর 'অধ্যায় ৭: তরঙ্গ ও শব্দ'
    // একই অধ্যায় দুবার আসত — পূর্ণ নাম থাকলে সাধারণ
    // prefix-টাই বাদ (filter-এ chapterMatches দুটোই মেলে)।
    String? genericNo(String c) {
      final RegExpMatch? m = RegExp(
              r'^(?:অধ্যায়|chapter)\s*([0-9]+)\s*[:：.\-–—]?\s*$',
              caseSensitive: false)
          .firstMatch(normalizeChapterDigits(c).trim());
      return m?.group(1);
    }

    final Set<String> fullNos = <String>{};
    for (final String c in merged) {
      if (genericNo(c) != null) continue;
      final RegExpMatch? m = RegExp(
              r'^(?:অধ্যায়|chapter)\s*([0-9]+)\s*[:：.\-–—]\s*\S',
              caseSensitive: false)
          .firstMatch(normalizeChapterDigits(c).trim());
      if (m != null) fullNos.add(m.group(1)!);
    }
    final List<String> out = <String>[
      for (final String c in merged)
        if (genericNo(c) == null || !fullNos.contains(genericNo(c))) c,
    ];
    // স্বাভাবিক ক্রমে: cache-এ প্রশ্ন যে ক্রমে এসেছে সেই
    // ক্রমে অধ্যায় দেখাবে না (১-এর পর ৮,৭,৬… নয়)।
    final List<String> sorted = sortChapterNames(out);
    _chaptersCache[cacheKey] = sorted;
    return List<String>.of(sorted);
  }

  final Map<String, List<String>> _subChaptersCache = <String, List<String>>{};
  int _subChaptersCacheVersion = -1;

  /// এই অধ্যায়ের উপ-অধ্যায় chip তালিকা: taxonomy (data.dart)
  /// + download/cache করা প্রশ্নের tag মিলিয়ে। Scope-এর বাইরে
  /// (গণিত/উচ্চতর গণিত ছাড়া) বা অধ্যায় বাছা না থাকলে ফাঁকা —
  /// chip-ই দেখাবে না। Scan শুধু এই বিষয়ের index-এ, আর
  /// dataVersion না বদলালে cache — প্রতি rebuild-এ scan নয়।
  List<String> subChaptersFor(int classNo, String subject, String chapter) {
    if (!subChapterScope(classNo, subject) || chapter.trim().isEmpty) {
      return const <String>[];
    }
    if (_subChaptersCacheVersion != dataVersion.value) {
      _subChaptersCacheVersion = dataVersion.value;
      _subChaptersCache.clear();
    }
    final String key = '${normalizeClassNo(classNo)}|$subject|$chapter';
    final List<String>? hit = _subChaptersCache[key];
    if (hit != null) return hit;
    final Set<String> derived = <String>{};
    for (final Question q in _subjectIndexQuestions(classNo, subject)) {
      if (q.subChapter.isEmpty) continue;
      if (!questionMatchesSubject(q, classNo, subject)) continue;
      if (!chapterMatches(q.chapter, chapter)) continue;
      derived.add(q.subChapter);
    }
    final List<String> out = mergeSubChapterOptions(
        taxonomySubChapters(classNo, subject, chapter), derived);
    _subChaptersCache[key] = out;
    return out;
  }

  /// eb: ফেরত disk-এ সেভ হলো কিনা — আগে UI সবসময়
  /// "কপি সেভ হয়েছে" বলত, সেভ fail হলেও।
  Future<bool> duplicateSet(QuestionSet set) async {
    final QuestionSet copy = QuestionSet(
      id: newId(),
      name: language == 'en' ? '${set.name} (copy)' : '${set.name} (কপি)',
      questionIds: List<String>.of(set.questionIds),
      createdAt: DateTime.now().millisecondsSinceEpoch,
      optionOrder: set.optionOrder.map((String k, List<int> v) =>
          MapEntry<String, List<int>>(k, List<int>.of(v))),
    );
    return addSet(copy);
  }
}

/// MCQ-এর সঠিক অপশনের index, উত্তর জানা থাকলে। না জানলে null।
/// বইয়ের উত্তর অপশনের লেখার সঙ্গে মিললে বা ক/খ/গ/ঘ দিয়ে শুরু হলে ধরা হয়।
// eb: ফল cache — একই প্রশ্নে বারবার (card build, উত্তর
// মালা, OMR) regex+scan চলত। Key-তে answer+options, তাই
// উত্তর বদলালে পুরনো ফল আসবে না। Null-ও cache।
final Map<String, int?> _correctOptionCache = <String, int?>{};
final RegExp _answerPrefixRe = RegExp(
    r'^(answer|ans|উত্তর|সঠিক উত্তর)\s*[:：\-–]?\s*',
    caseSensitive: false);
final RegExp _whitespaceRe = RegExp(r'\s+');

int? correctOptionIndex(Question q) {
  if (q.options.isEmpty || q.answer.trim().isEmpty) return null;
  // ff #39: key-তে পুরো লেখা নয় — id + দুই hash।
  int h1 = 5381;
  int h2 = 0;
  for (final int u in q.answer.codeUnits) {
    h1 = ((h1 * 33) ^ u) & 0x7fffffff;
    h2 = (h2 * 31 + u) & 0x7fffffff;
  }
  for (final String opt in q.options) {
    h1 = ((h1 * 33) ^ 1) & 0x7fffffff;
    h2 = (h2 * 31 + 1) & 0x7fffffff;
    for (final int u in opt.codeUnits) {
      h1 = ((h1 * 33) ^ u) & 0x7fffffff;
      h2 = (h2 * 31 + u) & 0x7fffffff;
    }
  }
  final String cacheKey = '${q.id}\u0000$h1\u0000$h2';
  if (_correctOptionCache.containsKey(cacheKey)) {
    final int? hit = _correctOptionCache.remove(cacheKey);
    _correctOptionCache[cacheKey] = hit;
    return hit;
  }
  final int? out = _correctOptionIndexUncached(q);
  _correctOptionCache[cacheKey] = out;
  while (_correctOptionCache.length > 1024) {
    _correctOptionCache.remove(_correctOptionCache.keys.first);
  }
  return out;
}

int? _correctOptionIndexUncached(Question q) {
  // 'Answer: খ', 'উত্তর: b', 'Ans-গ' জাতীয় prefix বাদ দিয়ে পড়ো।
  String ans = q.answer.trim();
  ans = ans.replaceFirst(_answerPrefixRe, '').trim();
  const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
  // উত্তরের শুরুতে অপশনের অক্ষর: 'গ', 'গ.', 'গ)', 'গ;' (পূর্ণ সমাধানেও এমনই থাকে)।
  for (int i = 0; i < letters.length && i < q.options.length; i++) {
    if (ans == letters[i] ||
        ans.startsWith('${letters[i]})') ||
        ans.startsWith('${letters[i]}.') ||
        ans.startsWith('${letters[i]};') ||
        ans.startsWith('${letters[i]}:')) {
      return i;
    }
  }
  // English অক্ষর: 'b', 'B)', 'c.', 'd:' — অপশনের ক্রমেই।
  const List<String> enLetters = <String>['a', 'b', 'c', 'd', 'e'];
  final String low = ans.toLowerCase();
  for (int i = 0; i < enLetters.length && i < q.options.length; i++) {
    if (low == enLetters[i] ||
        low.startsWith('${enLetters[i]})') ||
        low.startsWith('${enLetters[i]}.') ||
        low.startsWith('${enLetters[i]}:') ||
        low.startsWith('${enLetters[i]};')) {
      return i;
    }
  }
  String norm(String s) => s.replaceAll(_whitespaceRe, '').toLowerCase();
  final String na = norm(ans);
  for (int i = 0; i < q.options.length; i++) {
    if (norm(q.options[i]) == na) return i;
  }
  return null;
}

String _encodeRemoteCache(Map<String, dynamic> data) => jsonEncode(data);

String _encodeJsonList(List<Map<String, dynamic>> rows) => jsonEncode(rows);

String _encodeTaxonomy(Map<String, Map<String, int>> data) =>
    jsonEncode(data);

/// এক page batch-এর প্রশ্ন JSONL লাইনে (isolate-এ encode)।
String _encodeQuestionLines(List<Map<String, dynamic>> rows) =>
    rows.map(jsonEncode).join('\n') + (rows.isEmpty ? '' : '\n');

/// ed: মাঝপথে থামা chapter .part যাচাই (isolate-এ): meta
/// key এই অধ্যায়েরই কিনা, ভাঙা/অর্ধেক শেষ লাইন বাদ দিয়ে
/// ভালো প্রশ্নের id + পরিষ্কার JSONL। মিল না হলে null —
/// caller নতুন stream শুরু করে, ভুল অধ্যায়ের প্রশ্ন ঢোকে না।
(Set<String>, String)? _salvageChapterPart(
    (String, String, int, String, String, List<String>) args) {
  final String raw = args.$1;
  final String key = args.$2;
  final int classNo = args.$3;
  final String subject = args.$4;
  final String chapter = args.$5;
  final Set<String> tombstones = args.$6.toSet();
  final List<String> lines = raw.split('\n');
  if (lines.isEmpty) return null;
  try {
    final dynamic meta = jsonDecode(lines.first.trim());
    if (meta is! Map || '${meta['key'] ?? ''}' != key) return null;
  } catch (_) {
    return null;
  }
  final Set<String> ids = <String>{};
  final List<String> good = <String>[lines.first.trim()];
  for (final String line in lines.skip(1)) {
    final String t = line.trim();
    if (t.isEmpty) continue;
    try {
      final Question q =
          Question.fromJson(jsonDecode(t) as Map<String, dynamic>);
      if (q.id.isEmpty) continue;
      // ei: salvage filter — অন্য অধ্যায়/বিষয়ের বা tombstone
      // প্রশ্ন resume-এর seen set-এ ঢুকবে না (নাহলে আসল
      // প্রশ্ন আর নামত না, pack-এ ভুল প্রশ্ন সিল হতো)।
      if (tombstones.contains(q.id)) continue;
      if (!questionMatchesSubject(q, classNo, subject)) continue;
      final bool chapterOk = chapterMatches(q.chapter, chapter) ||
          (chapter == 'সাধারণ' && q.chapter.trim().isEmpty);
      if (!chapterOk) continue;
      if (ids.add(q.id)) good.add(t);
    } catch (_) {
      // অর্ধেক/ভাঙা লাইন বাদ — ওই প্রশ্ন আবার নামবে।
    }
  }
  if (ids.isEmpty) return null;
  return (ids, '${good.join('\n')}\n');
}

/// Cache decode isolate-এ (main thread/UI আটকায় না)।
(List<Question>, Set<String>) _decodeRemoteCache(String raw) {
  // Streaming chapter pack (JSONL): প্রথম লাইন meta, তারপর
  // প্রতি লাইনে একটা প্রশ্ন — download-এর সময় page ধরে
  // append হয়েছিল, পুরোটা একসঙ্গে encode হয়নি।
  if (raw.startsWith('{"_meta"')) {
    final List<Question> qs = <Question>[];
    for (final String line in raw.split('\n')) {
      final String t = line.trim();
      if (t.isEmpty || t.startsWith('{"_meta"')) continue;
      try {
        qs.add(Question.fromJson(jsonDecode(t) as Map<String, dynamic>));
      } catch (_) {
        // eg: একটা ভাঙা line-এর জন্য পুরো pack/cache বাদ নয়।
      }
    }
    return (qs, <String>{});
  }
  final Map<String, dynamic> j = jsonDecode(raw) as Map<String, dynamic>;
  final List<Question> qs = <Question>[];
  for (final dynamic e in ((j['questions'] as List<dynamic>?) ?? <dynamic>[])) {
    try {
      if (e is Map) qs.add(Question.fromJson(Map<String, dynamic>.from(e)));
    } catch (_) {
      // eg: corrupt entry skip, ভালোগুলো salvage।
    }
  }
  final Set<String> tombs = ((j['tombstones'] as List<dynamic>?) ?? <dynamic>[])
      .map((dynamic e) => remapQuestionId(e.toString()))
      .toSet();
  return (qs, tombs);
}
