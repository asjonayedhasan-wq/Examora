// English Marks Distribution + Sample Question (akter,
// 2026-12-26): 1st Paper-এরটা 1st-এর জায়গায়, 2nd
// Paper-এরটা 2nd-এর জায়গায় — আলাদা screen। প্রথমে
// রঙিন শান্ত Marks Distribution table, নিচে Sample
// Question। Table code-এ (instant, কোনো load নয়);
// sample লেখা file-storage pack থেকে শুধু screen
// খুললেই আসে — subject খুললেই preload নয় (slowness)।
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart' show kSupabaseAnonKey, kSupabaseUrl;
import 'data.dart'
    show
        EnglishSection,
        EnglishTopic,
        isKarigariEnglishSubject,
        karigariEnglishSections,
        normalizeClassNo;
import 'math_text.dart' show MathText, parseMatchingColumns, parsePipeTable;
import 'i18n.dart';
import 'paper_pdf.dart' show NotePdfItem, pushNotePdf;
import 'theme.dart';

/// কোন paper: '1st' / '2nd' / 'admission'। Subject নাম
/// থেকে ঠিক হয়, যাতে 1st-এর sample 2nd-এ না যায়।
String? englishSamplePaper(int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  final String s = subject.toLowerCase();
  // ef: আসল English বিষয়ই — 'English Version Chemistry'-তে
  // contains('english') ধরে sample card আসত। Version শব্দ
  // বাদ দিয়ে নামটা English/ইংরেজি দিয়ে শুরু হতে হবে।
  final String base = s
      .replaceAll('english version', '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final bool isEnglishSubject = base == 'english' ||
      base.startsWith('english ') ||
      subject.trim().startsWith('ইংরেজি');
  if (c == 13) {
    return isEnglishSubject ? 'admission' : null;
  }
  if (!const <int>[6, 7, 8, 9, 11].contains(c)) return null;
  // কারিগরি English (ইংরেজি-১/-২): BTEB pattern, সাধারণ
  // 1st/2nd Paper নয়। SSC ইংরেজি-১-এর slot মানবণ্টন
  // যাচাই হয়নি (held) — card-ই আসবে না, ভুল table নয়।
  if (isKarigariEnglishSubject(subject)) {
    final bool second =
        subject.trim().endsWith('-২') || subject.trim().endsWith('-2');
    if (c == 9 && !second) return null;
    if (c == 9 || c == 11) return second ? 'karigari2' : 'karigari1';
    return null;
  }
  // শুধু English বিষয়েই — বাংলা ১ম পত্রে '১ম' দেখে English
  // card আসবে না (বাংলার নিজের card আছে)।
  if (!isEnglishSubject) return null;
  if (s.contains('1st') || s.contains('first') || subject.contains('১ম')) {
    return '1st';
  }
  if (s.contains('2nd') || s.contains('second') || subject.contains('২য়')) {
    return '2nd';
  }
  // eg audit: Class 6–8-এ বিষয় শুধু 'English'/'English for
  // Today' নামে থাকলে সেটাই 1st Paper sample (আগে card-ই
  // আসত না)। SSC/HSC-তে plain নামে অনুমান নয়।
  if (c >= 6 &&
      c <= 8 &&
      (base == 'english' ||
          base == 'english for today' ||
          subject.trim() == 'ইংরেজি')) {
    return '1st';
  }
  return null;
}

String englishSamplePackPath(int classNo, String paper) =>
    'samples/${normalizeClassNo(classNo)}/english-$paper-paper.json';

/// HSC বাংলা ১ম/২য় পত্রেরও একই Marks + Sample screen
/// (akter, ২০২৬-১২-২৬): ১ম-এরটা ১ম-এ, ২য়-এরটা ২য়-এ।
/// শুধু HSC — অন্য class-এ এই card আসবে না।
String? banglaSamplePaper(int classNo, String subject) {
  if (normalizeClassNo(classNo) != 11) return null;
  final String s = subject.trim();
  final String lower = s.toLowerCase();
  // 'Bangla 1st/2nd Paper' নামেও একই বিষয় (app-এর অন্য
  // জায়গায় এই নাম চেনা) — আগে শুধু 'বাংলা' দিয়ে শুরু
  // হলেই card আসত, English নামে আসত না। 'Bangla
  // Meaning/Version'-এ আসবে না।
  // ff: 'বাংলা ব্যাকরণ ২য় পত্র' জাতীয় আলাদা বিষয়ে নয় —
  // শুধু বাংলা ১ম/২য় (পত্র) রূপে।
  final bool isBangla =
      RegExp(r'^বাংলা\s*(১ম|২য়)\s*(পত্র)?\s*$').hasMatch(s) ||
          RegExp(r'^bangla\s+(1st|2nd|first|second)(\s+paper)?\s*$')
              .hasMatch(lower);
  if (!isBangla) return null;
  if (s.contains('১ম') || lower.contains('1st') || lower.contains('first')) {
    return '1st';
  }
  if (s.contains('২য়') || lower.contains('2nd') || lower.contains('second')) {
    return '2nd';
  }
  return null;
}

/// কোন বিষয়ের sample: 'english' / 'bangla' / null।
String? sampleKindFor(int classNo, String subject) =>
    englishSamplePaper(classNo, subject) != null
        ? 'english'
        : banglaSamplePaper(classNo, subject) != null
            ? 'bangla'
            : null;

String? samplePaperFor(int classNo, String subject) =>
    englishSamplePaper(classNo, subject) ?? banglaSamplePaper(classNo, subject);

String samplePackPath(String kind, int classNo, String paper) =>
    'samples/${normalizeClassNo(classNo)}/$kind-$paper-paper.json';

typedef SampleMarkRow = ({String q, String item, String section, int marks});

const List<SampleMarkRow> _first68 = <SampleMarkRow>[
  (
    q: '1',
    item: 'Seen Passage · MCQ (1×7)',
    section: 'Part A—Reading Test',
    marks: 7
  ),
  (
    q: '2',
    item: 'Seen Passage · Answering Questions (2×5)',
    section: 'Part A—Reading Test',
    marks: 10
  ),
  (q: '3', item: 'Gap Filling (1×5)', section: 'Part A—Reading Test', marks: 5),
  (
    q: '4',
    item: 'Vocabulary · Synonym/Antonym (1×5)',
    section: 'Part A—Reading Test',
    marks: 5
  ),
  (
    q: '5',
    item: 'Unseen Passage · Information Transfer (1×5)',
    section: 'Part A—Reading Test',
    marks: 5
  ),
  (
    q: '6',
    item: 'Unseen Passage · True/False (1×5)',
    section: 'Part A—Reading Test',
    marks: 5
  ),
  (
    q: '7',
    item: 'Unseen Passage · Summary',
    section: 'Part A—Reading Test',
    marks: 10
  ),
  (q: '8', item: 'Matching (1×5)', section: 'Part A—Reading Test', marks: 5),
  (
    q: '9',
    item: 'Re-arranging Sentences (1×8)',
    section: 'Part A—Reading Test',
    marks: 8
  ),
  (
    q: '10',
    item: 'Questions from Poems (any 5, 2×5)',
    section: 'Part A—Reading Test',
    marks: 10
  ),
  (
    q: '11',
    item: 'Completing Story',
    section: 'Part B—Writing Test',
    marks: 10
  ),
  (q: '12', item: 'Paragraph', section: 'Part B—Writing Test', marks: 10),
  (q: '13', item: 'Dialogue', section: 'Part B—Writing Test', marks: 10),
];

List<SampleMarkRow> englishSampleMarks(int classNo, String paper) {
  final int c = normalizeClassNo(classNo);
  // কারিগরি English: data.dart-র BTEB slot থেকেই table
  // (মোট চূড়ান্ত ৬০; ধারাবাহিক ৪০ মিলে বিষয় ১০০) —
  // আলাদা তালিকা নয়, drift হবে না।
  if (paper == 'karigari1' || paper == 'karigari2') {
    final String subject = paper == 'karigari2' ? 'ইংরেজি-২' : 'ইংরেজি-১';
    return <SampleMarkRow>[
      for (final EnglishSection section in karigariEnglishSections(c, subject))
        for (final EnglishTopic topic in section.topics)
          (
            q: RegExp(r'Q(\d+)').firstMatch(topic.marks)?.group(1) ?? '',
            item: topic.marksExpression.isEmpty
                ? topic.title
                : '${topic.title} (${topic.marksExpression})',
            section: section.title,
            marks: int.tryParse(topic.marks.split('·').last.trim()) ?? 0,
          ),
    ];
  }
  if (paper == '1st' && c >= 6 && c <= 8) return _first68;
  if (paper == '1st' && c == 9) {
    // SSC নতুন pattern (Reading 70 + Writing 30)।
    return const <SampleMarkRow>[
      (
        q: '1',
        item: 'Seen Passage · MCQ (1×7)',
        section: 'Part A—Reading Test',
        marks: 7
      ),
      (
        q: '2',
        item: 'Seen Passage · Answering Questions (2×5)',
        section: 'Part A—Reading Test',
        marks: 10
      ),
      (
        q: '3',
        item: 'Seen Passage · Gap Filling (1×5)',
        section: 'Part A—Reading Test',
        marks: 5
      ),
      (
        q: '4',
        item: 'Unseen Passage · Information Transfer (1×5)',
        section: 'Part A—Reading Test',
        marks: 5
      ),
      (
        q: '5',
        item: 'Unseen Passage · Summary',
        section: 'Part A—Reading Test',
        marks: 10
      ),
      (
        q: '6',
        item: 'Matching (1×5)',
        section: 'Part A—Reading Test',
        marks: 5
      ),
      (
        q: '7',
        item: 'Re-arranging Sentences (1×8)',
        section: 'Part A—Reading Test',
        marks: 8
      ),
      (
        q: '8',
        item: 'Questions from Poems (any 5, 2×5)',
        section: 'Part A—Reading Test',
        marks: 10
      ),
      (
        q: '9',
        item: 'Questions from Stories (any 5, 2×5)',
        section: 'Part A—Reading Test',
        marks: 10
      ),
      (
        q: '10',
        item: 'Completing Story',
        section: 'Part B—Writing Test',
        marks: 15
      ),
      (q: '11', item: 'Dialogue', section: 'Part B—Writing Test', marks: 15),
    ];
  }
  if (paper == '1st' && c == 11) {
    return const <SampleMarkRow>[
      (
        q: '1',
        item: 'Seen Passage · MCQ (1×5)',
        section: 'Part A—Reading Test',
        marks: 5
      ),
      (
        q: '1',
        item: 'Seen Passage · Answering Questions (2×5)',
        section: 'Part A—Reading Test',
        marks: 10
      ),
      (
        q: '2',
        item: 'Flow Chart (2×5)',
        section: 'Part A—Reading Test',
        marks: 10
      ),
      (q: '3', item: 'Summary', section: 'Part A—Reading Test', marks: 10),
      (
        q: '4',
        item: 'Cloze with Clues (0.5×10)',
        section: 'Part A—Reading Test',
        marks: 5
      ),
      (
        q: '5',
        item: 'Cloze without Clues (1×10)',
        section: 'Part A—Reading Test',
        marks: 10
      ),
      (
        q: '6',
        item: 'Re-arranging Sentences (1×10)',
        section: 'Part A—Reading Test',
        marks: 10
      ),
      (q: '7', item: 'Paragraph', section: 'Part B—Guided Writing', marks: 10),
      (
        q: '8',
        item: 'Completing Story',
        section: 'Part B—Guided Writing',
        marks: 7
      ),
      (q: '9', item: 'E-mail', section: 'Part B—Guided Writing', marks: 5),
      (
        q: '10',
        item: 'Graph/Chart Description',
        section: 'Part B—Guided Writing',
        marks: 10
      ),
      (
        q: '11',
        item: 'Theme of Poem',
        section: 'Part B—Guided Writing',
        marks: 8
      ),
    ];
  }
  if (paper == '2nd' && c >= 6 && c <= 8) {
    return const <SampleMarkRow>[
      (
        q: '1',
        item: 'Gap Filling with Box (0.5×10)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '2',
        item: 'Substitution Table (1×5)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '3',
        item: 'Right Form of Verbs',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '4',
        item: 'Changing / Reported Speech',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '5',
        item: 'Changing Sentences (1×5)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (q: '6', item: 'Punctuation', section: 'Part A—Grammar', marks: 5),
      (
        q: '7',
        item: 'Letter / Application / E-mail',
        section: 'Part B—Writing',
        marks: 8
      ),
      (q: '8', item: 'Composition', section: 'Part B—Writing', marks: 12),
    ];
  }
  if (paper == '2nd' && c == 9) {
    return const <SampleMarkRow>[
      (
        q: '1',
        item: 'Fill in the Blanks with Box (1×10)',
        section: 'Part A—Grammar',
        marks: 10
      ),
      (
        q: '2',
        item: 'Substitution Table (1×5)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '3',
        item: 'Right Form of Verbs (1×10)',
        section: 'Part A—Grammar',
        marks: 10
      ),
      (
        q: '4',
        item: 'Changing Sentences (1×10)',
        section: 'Part A—Grammar',
        marks: 10
      ),
      (
        q: '5',
        item: 'Tag Questions (1×5)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '6',
        item: 'Suffix/Prefix (1×5)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (q: '7', item: 'Prepositions (1×5)', section: 'Part A—Grammar', marks: 5),
      (q: '8', item: 'Connectors (1×5)', section: 'Part A—Grammar', marks: 5),
      (q: '9', item: 'Punctuation', section: 'Part A—Grammar', marks: 5),
      (q: '10', item: 'Paragraph', section: 'Part B—Composition', marks: 10),
      (q: '11', item: 'Application', section: 'Part B—Composition', marks: 10),
      (q: '12', item: 'Composition', section: 'Part B—Composition', marks: 20),
    ];
  }
  if (paper == '2nd' && c == 11) {
    return const <SampleMarkRow>[
      (q: '1', item: 'Articles (0.5×10)', section: 'Part A—Grammar', marks: 5),
      (
        q: '2',
        item: 'Prepositions (0.5×10)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '3',
        item: 'Words/Phrases in Box (0.5×10)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '4',
        item: 'Completing Sentences (0.5×10)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '5',
        item: 'Right Form of Verbs (0.5×10)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '6',
        item: 'Changing Sentences (1×5)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (q: '7', item: 'Narrative Style', section: 'Part A—Grammar', marks: 5),
      (
        q: '8',
        item: 'Pronoun Reference (1×5)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (q: '9', item: 'Modifiers (0.5×10)', section: 'Part A—Grammar', marks: 5),
      (
        q: '10',
        item: 'Connectors (0.5×10)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '11',
        item: 'Synonym/Antonym (0.5×10)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (
        q: '12',
        item: 'Punctuation (0.5×10)',
        section: 'Part A—Grammar',
        marks: 5
      ),
      (q: '13', item: 'Application', section: 'Part B—Composition', marks: 8),
      (q: '14', item: 'Report', section: 'Part B—Composition', marks: 8),
      (q: '15', item: 'Paragraph', section: 'Part B—Composition', marks: 10),
      (q: '16', item: 'Composition', section: 'Part B—Composition', marks: 14),
    ];
  }
  // Admission: sample-এ marks লেখা নেই — বানানো নয়।
  // ff: অজানা combination-এ Admission row নয়, খালি।
  if (paper == 'admission' && c == 13) {
    return const <SampleMarkRow>[
      (
        q: '1',
        item: 'English MCQ · Vocabulary, Grammar, Literature',
        section: 'Admission',
        marks: 0
      ),
    ];
  }
  return const <SampleMarkRow>[];
}

/// HSC বাংলা মানবণ্টন (যাচাই করা: একাধিক প্রকাশিত
/// মানবণ্টন মিলিয়ে, ২০২৬-১২-২৬): ১ম পত্র সৃজনশীল ৭০
/// (১১টি থেকে ৭টি: গদ্য কমপক্ষে ২, পদ্য কমপক্ষে ২,
/// উপন্যাস কমপক্ষে ১, নাটক কমপক্ষে ১, বাকি ১টি যেকোনো
/// বিভাগ থেকে; প্রতিটি ১০ = ক১+খ২+গ৩+ঘ৪) + বহুনির্বাচনি
/// ৩০ (গদ্য ১২, পদ্য ১২, উপন্যাস ৩, নাটক ৩)।
/// ২য় পত্র ব্যাকরণ ৩০ (৬×৫) + নির্মিতি ৭০ (৫×১০ +
/// প্রবন্ধ ২০), বহুনির্বাচনি নেই।
List<SampleMarkRow> banglaSampleMarks(String paper) {
  if (paper == '1st') {
    return const <SampleMarkRow>[
      (
        q: 'ক বিভাগ',
        item: 'গদ্য · সৃজনশীল ৪টি থেকে কমপক্ষে ২টি (২×১০)',
        section: 'সৃজনশীল',
        marks: 20
      ),
      (
        q: 'খ বিভাগ',
        item: 'পদ্য · সৃজনশীল ৩টি থেকে কমপক্ষে ২টি (২×১০)',
        section: 'সৃজনশীল',
        marks: 20
      ),
      (
        q: 'গ বিভাগ',
        item: 'উপন্যাস (লালসালু) · ২টি থেকে কমপক্ষে ১টি (১×১০)',
        section: 'সৃজনশীল',
        marks: 10
      ),
      (
        q: 'ঘ বিভাগ',
        item: 'নাটক (সিরাজউদ্দৌলা) · ২টি থেকে কমপক্ষে ১টি (১×১০)',
        section: 'সৃজনশীল',
        marks: 10
      ),
      (
        q: 'বাকি ১টি',
        item: 'সৃজনশীল যেকোনো বিভাগ থেকে (১×১০)',
        section: 'সৃজনশীল',
        marks: 10
      ),
      (
        q: 'বহুনির্বাচনি',
        item: 'MCQ ৩০টি · গদ্য ১২ + পদ্য ১২ + উপন্যাস ৩ + নাটক ৩ (৩০×১)',
        section: 'বহুনির্বাচনি',
        marks: 30
      ),
    ];
  }
  return const <SampleMarkRow>[
    (
      q: '১',
      item: 'বাংলা উচ্চারণের নিয়ম / শুদ্ধ উচ্চারণ',
      section: 'ব্যাকরণ',
      marks: 5
    ),
    (
      q: '২',
      item: 'বাংলা বানানের নিয়ম / শুদ্ধ বানান',
      section: 'ব্যাকরণ',
      marks: 5
    ),
    (q: '৩', item: 'ব্যাকরণিক শব্দশ্রেণি', section: 'ব্যাকরণ', marks: 5),
    (
      q: '৪',
      item: 'বাংলা শব্দগঠন (উপসর্গ, প্রত্যয়, সমাস)',
      section: 'ব্যাকরণ',
      marks: 5
    ),
    (
      q: '৫',
      item: 'বাক্যতত্ত্ব / বাক্য রূপান্তর',
      section: 'ব্যাকরণ',
      marks: 5
    ),
    (
      q: '৬',
      item: 'বাংলা ভাষার অপপ্রয়োগ ও শুদ্ধ প্রয়োগ',
      section: 'ব্যাকরণ',
      marks: 5
    ),
    (
      q: '৭',
      item: 'পারিভাষিক শব্দ / বঙ্গানুবাদ',
      section: 'নির্মিতি',
      marks: 10
    ),
    (
      q: '৮',
      item: 'দিনলিপি/অভিজ্ঞতা বর্ণনা অথবা ভাষণ/প্রতিবেদন',
      section: 'নির্মিতি',
      marks: 10
    ),
    (
      q: '৯',
      item: 'ই-মেইল/খুদেবার্তা অথবা পত্র/আবেদনপত্র',
      section: 'নির্মিতি',
      marks: 10
    ),
    (
      q: '১০',
      item: 'সারাংশ/সারমর্ম অথবা ভাবসম্প্রসারণ',
      section: 'নির্মিতি',
      marks: 10
    ),
    (q: '১১', item: 'সংলাপ অথবা খুদে গল্প', section: 'নির্মিতি', marks: 10),
    (q: '১২', item: 'প্রবন্ধ রচনা', section: 'নির্মিতি', marks: 20),
  ];
}

List<SampleMarkRow> sampleMarksFor(String kind, int classNo, String paper) =>
    kind == 'bangla'
        ? banglaSampleMarks(paper)
        : englishSampleMarks(classNo, paper);

/// Subject screen-এর ওপরে ছোট entry card। Tap ছাড়া
/// কিছুই load হয় না।
class EnglishSampleEntryCard extends StatelessWidget {
  const EnglishSampleEntryCard({
    super.key,
    required this.classNo,
    required this.subject,
  });
  final int classNo;
  final String subject;

  @override
  Widget build(BuildContext context) {
    final String? kind = sampleKindFor(classNo, subject);
    final String? paper = samplePaperFor(classNo, subject);
    if (kind == null || paper == null) return const SizedBox.shrink();
    final String paperLabel = kind == 'bangla'
        ? 'বাংলা ${paper == '1st' ? '১ম' : '২য়'} পত্র'
        : paper == 'admission'
            ? 'Admission English'
            : paper == 'karigari1'
                ? 'ইংরেজি-১ (কারিগরি)'
                : paper == 'karigari2'
                    ? 'ইংরেজি-২ (কারিগরি)'
                    : 'English ${paper == '1st' ? '1st' : '2nd'} Paper';
    // ef: Admission-এ total 0 হলে '0 Marks' নয়।
    final int sampleTotal = sampleMarksFor(kind, classNo, paper)
        .fold<int>(0, (int a, SampleMarkRow r) => a + r.marks);
    final String paperMarksLabel =
        sampleTotal > 0 ? '$paperLabel · $sampleTotal Marks' : paperLabel;
    // Marks Distribution + Sample (akter, 2026-12-28):
    // সাদা background, cool cyan highlight — আগের teal
    // gradient আশপাশের রঙে মিশে চোখে পড়ত না।
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EnglishSampleScreen(
                classNo: classNo, subject: subject, paper: paper, kind: kind),
          ),
        ),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            // eh: theme surface — dark mode-এ সাদা card নয়।
            color: kSurface,
            border: Border.all(
              color: const Color(0xFF00A6C8),
              width: 2.5,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF00A6C8).withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: <Color>[Color(0xFF00B4D8), Color(0xFF0077B6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.assignment_turned_in,
                    color: Colors.white, size: 32),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      kind == 'bangla'
                          ? tr('নম্বর বণ্টন + নমুনা প্রশ্ন',
                              'Marks Distribution + Sample Question')
                          : 'Marks Distribution + Sample Question',
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: kInk,
                          fontSize: 17.5,
                          height: 1.25),
                    ),
                    const SizedBox(height: 4),
                    Text(paperMarksLabel,
                        style: TextStyle(
                            color: modeColor(const Color(0xFF0077B6),
                                const Color(0xFF7DD3FC)),
                            fontSize: 13,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right,
                  color: Color(0xFF00A6C8), size: 32),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sample/Board প্রশ্নের সাজানো রূপ (akter, 2026-12-26):
/// instruction bold, নম্বর প্রশ্নের সঙ্গে লেগে না থেকে
/// একদম ডানে, Substitution/Matching/word-box আসল
/// কলাম টেবিলে, আর পুরো sample PDF download যোগ্য।
class SampleBlock {
  const SampleBlock(this.text,
      {this.marks = '', this.bold = false, this.center = false, this.rows});
  final String text;
  final String marks;
  final bool bold;
  final bool center;
  final List<List<String>>? rows;
}

final RegExp _sampleMarksRe = RegExp(
    r'[\s\t]*\(?\s*(?:marks?\s*:?\s*)?(\d*\.?\d+|[০-৯]*\.?[০-৯]+)\s*[x×]\s*(\d+|[০-৯]+)\s*(?:=\s*(\d+|[০-৯]+))?\s*\)?\s*$',
    caseSensitive: false);
final RegExp _sampleMarksOnlyRe = RegExp(
    r'^\$?\s*\(?\s*(?:marks?\s*:?\s*)?(\d*\.?\d+)\s*[x×]\s*(\d+)\s*(?:=\s*(\d+))?\s*\)?\s*\$?$',
    caseSensitive: false);

String _marksLabel(RegExpMatch m) {
  final String total = m.group(3) ?? '';
  return total.isEmpty
      ? '${m.group(1)}×${m.group(2)}'
      : '${m.group(1)}×${m.group(2)}=$total';
}

bool _isSampleInstruction(String line) {
  final String t = line.trim();
  final String lower = t.toLowerCase();
  if (RegExp(r'^(section|part)[\s\-–—:]*[abc]?\b', caseSensitive: false)
      .hasMatch(t)) {
    return true;
  }
  if (lower.startsWith('read the following') ||
      lower.startsWith('read the text') ||
      lower.startsWith('read the passage')) {
    return true;
  }
  // নম্বরসহ প্রশ্নের instruction: "1. Choose…", "02. Read…",
  // "A. Choose…", বাংলা "১। (ক) …"।
  final RegExpMatch? numbered =
      RegExp(r'^(?:\d{1,2}|[০-৯]{1,2}|[AB])\s*[.)।]\s*(.*)$').firstMatch(t);
  final String rest = (numbered?.group(1) ?? t).toLowerCase();
  const List<String> verbs = <String>[
    'choose',
    'answer',
    'read',
    'fill',
    'complete',
    'make',
    'write',
    'match',
    'put',
    'rearrange',
    'change',
    'use',
    'identify',
    're-write',
    'rewrite',
    'replace',
    'summarize',
    'summarise',
    'describe',
    'explain',
    'discuss',
    'translate',
    'correct',
    'give',
    'list',
    'find',
    'underline',
    'circle',
    'tick',
    'উদাহরণসহ',
    'নির্দেশ',
    'নিচের',
    'শুদ্ধ',
    'ব্যাখ্যা',
    'আলোচনা',
  ];
  if (numbered != null && verbs.any(rest.startsWith)) return true;
  if (numbered == null && verbs.any(lower.startsWith) && t.length < 220) {
    return true;
  }
  return false;
}

/// eh word box columns: ৯ শব্দ = ৩×৩, ১০ শব্দ = ৫×২ —
/// শেষ সারিতে খালি cell নয় (board রূপ)। অন্য সংখ্যায়
/// caller-এর পছন্দের কলামই।
List<List<String>> _wordBoxRows(List<String> words, int preferredCols) {
  final int cols = words.length == 9
      ? 3
      : words.length == 10
          ? 5
          : preferredCols;
  return <List<String>>[
    for (int r = 0; r < words.length; r += cols)
      <String>[
        for (int c = 0; c < cols; c++) r + c < words.length ? words[r + c] : '',
      ],
  ];
}

// eh parse cache: build-এ প্রতি rebuild পুরো sample আবার
// parse হতো — একই লেখায় আগের ফলই।
final Map<String, List<SampleBlock>> _sampleBlocksCache =
    <String, List<SampleBlock>>{};

List<SampleBlock> parseSampleBlocks(String raw) {
  final List<SampleBlock>? hit = _sampleBlocksCache.remove(raw);
  if (hit != null) {
    _sampleBlocksCache[raw] = hit;
    return hit;
  }
  final List<SampleBlock> out = _parseSampleBlocksUncached(raw);
  _sampleBlocksCache[raw] = out;
  while (_sampleBlocksCache.length > 4) {
    _sampleBlocksCache.remove(_sampleBlocksCache.keys.first);
  }
  return out;
}

List<SampleBlock> _parseSampleBlocksUncached(String raw) {
  final List<SampleBlock> out = <SampleBlock>[];
  final List<String> lines = raw.replaceAll('(text cut off)', '').split('\n');
  int i = 0;
  // eh: arrow লাইন শুধু flow chart context-এই বাক্স হবে —
  // আগের লাইনে flow chart নির্দেশ, বা লাইন নিজেই
  // 'Flow chart:' / নম্বর-বাক্স রূপ (1. … → 2 → 3)।

  void addText(String text, {String marks = '', bool bold = false}) {
    final String t = text.trim();
    if (t.isEmpty && marks.isEmpty) return;
    out.add(SampleBlock(t, marks: marks, bold: bold));
  }

  while (i < lines.length) {
    String line = lines[i].trim();
    i++;
    if (line.isEmpty || line.startsWith('<!--')) continue;
    // Markdown চিহ্ন সরানো; **bold** থাকলে bold।
    bool bold = line.contains('**');
    line = line.replaceAll('**', '').replaceAll(RegExp(r'^#+\s*'), '');
    if (line.isEmpty) continue;
    final bool thisFlowLine = line.toLowerCase().contains('flow chart') ||
        line.toLowerCase().contains('flowchart');

    // শুধু নম্বরের লাইন ($.5x10=05$): আগের প্রশ্নের ডানে যাবে।
    final RegExpMatch? only = _sampleMarksOnlyRe.firstMatch(line);
    if (only != null && out.isNotEmpty && out.last.marks.isEmpty) {
      final SampleBlock last = out.removeLast();
      out.add(SampleBlock(last.text,
          marks: _marksLabel(only),
          bold: last.bold,
          center: last.center,
          rows: last.rows));
      continue;
    }

    // Column A / Column B / Column C পরপর (Matching /
    // Substitution): পরের লাইনগুলো row ধরে কলামে।
    if (RegExp(r'^column[\s\-–—]*a$', caseSensitive: false).hasMatch(line)) {
      final List<String> heads = <String>[line];
      while (i < lines.length &&
          RegExp(r'^column[\s\-–—]*[bc]$', caseSensitive: false)
              .hasMatch(lines[i].trim())) {
        heads.add(lines[i].trim());
        i++;
      }
      if (heads.length >= 2) {
        final List<String> cells = <String>[];
        while (i < lines.length) {
          final String next = lines[i].trim();
          if (next.isEmpty) {
            i++;
            continue;
          }
          // পরের নম্বরওয়ালা instruction এলে টেবিল শেষ।
          if (cells.length >= heads.length &&
              RegExp(r'^(?:\d{1,2}|[০-৯]{1,2})\s*[.)।]\s+\S').hasMatch(next) &&
              _isSampleInstruction(next)) {
            break;
          }
          cells.add(next.replaceAll('**', ''));
          i++;
          if (cells.length >= 90) break;
        }
        if (cells.length >= heads.length) {
          final List<List<String>> rows = <List<String>>[heads];
          for (int r = 0; r < cells.length; r += heads.length) {
            rows.add(<String>[
              for (int c = 0; c < heads.length; c++)
                r + c < cells.length ? cells[r + c] : '',
            ]);
          }
          out.add(SampleBlock('', rows: rows, bold: true));
          continue;
        }
      }
    }

    // Matching-এর বাকি রূপ: "Column A Column B Column C"
    // এক লাইনে, বা Column A-এর নিচে item তারপর Column B…
    // (column-major)। আগের code শুধু পরপর আলাদা heading
    // লাইন ধরত (akter, build 171)।
    // eh: বাক্যের ভেতরের 'columns A' heading নয় — লাইন
    // Column দিয়ে শুরু হলেই matching chunk (নইলে পরের
    // ২২ লাইন টেবিলে ঢুকে যেত)।
    if (RegExp(r'^columns?\s*[-–—:]?\s*a\b', caseSensitive: false)
        .hasMatch(line)) {
      final List<String> chunk = <String>[line];
      int j = i;
      while (j < lines.length && chunk.length < 66) {
        final String next = lines[j].trim();
        if (next.isNotEmpty &&
            chunk.length > 3 &&
            RegExp(r'^(?:\d{1,2}|[০-৯]{1,2})\s*[.)।]\s+\S').hasMatch(next) &&
            _isSampleInstruction(next)) {
          break;
        }
        chunk.add(lines[j]);
        j++;
      }
      final matching = parseMatchingColumns(chunk.join('\n'));
      if (matching != null && matching.columns.isNotEmpty) {
        if (matching.intro.isNotEmpty) addText(matching.intro);
        // ff: ragged/3-এর বেশি column-এ crash নয় — pad।
        int maxRows = 0;
        for (final List<String> col in matching.columns) {
          if (col.length > maxRows) maxRows = col.length;
        }
        out.add(SampleBlock('', bold: true, rows: <List<String>>[
          <String>[
            for (int c = 0; c < matching.columns.length; c++)
              c < matching.headers.length
                  ? matching.headers[c]
                  : 'Column ${c + 1}'
          ],
          for (int r = 0; r < maxRows; r++)
            <String>[
              for (int c = 0; c < matching.columns.length; c++)
                r < matching.columns[c].length ? matching.columns[c][r] : ''
            ],
        ]));
        i = j;
        continue;
      }
    }

    // Semicolon-row pipe টেবিল (Flow Chart / Information
    // Transfer-এর database রূপ এক লাইনে)।
    if (line.contains('|') && line.contains(';')) {
      final pipe = parsePipeTable(line);
      if (pipe != null) {
        if (pipe.before.isNotEmpty) addText(pipe.before);
        out.add(SampleBlock('', bold: true, rows: pipe.rows));
        continue;
      }
    }

    // Pipe টেবিল (Substitution/Matching/Information/word box)।
    // HSC Q5 top verb box 'Box: reign | speak | …'
    // (2026-12-27-bo): 'Box:' label cell নয়, প্রথম verb-এর
    // গায়ে লেগে থাকবে না।
    // eh table guard: একটা '|' ওয়ালা সাধারণ লেখা/গণিত
    // টেবিল নয় — সারি '|' দিয়ে শুরু/শেষ, অন্তত ২টা '|',
    // বা Box: থাকলেই টেবিল পথ।
    if (line.contains('|') &&
        !line.startsWith('[') &&
        (line.trim().startsWith('|') ||
            line.trim().endsWith('|') ||
            '|'.allMatches(line).length >= 2 ||
            RegExp(r'^Box\s*:', caseSensitive: false).hasMatch(line))) {
      line =
          line.replaceFirst(RegExp(r'^Box\s*:\s*', caseSensitive: false), '');
      final List<List<String>> rawRows = <List<String>>[];
      String cur = line;
      while (true) {
        String t = cur.trim();
        if (t.startsWith('|')) t = t.substring(1);
        if (t.endsWith('|')) t = t.substring(0, t.length - 1);
        final List<String> cells =
            t.split('|').map((String e) => e.trim()).toList();
        if (!cells.every((String c) => RegExp(r'^:?-+:?$').hasMatch(c))) {
          rawRows.add(cells);
        }
        if (i < lines.length &&
            lines[i].contains('|') &&
            !lines[i].trim().startsWith('<!--')) {
          cur = lines[i];
          i++;
        } else {
          break;
        }
      }
      if (rawRows.isNotEmpty) {
        int cols = 0;
        for (final List<String> r in rawRows) {
          if (r.length > cols) cols = r.length;
        }
        if (rawRows.length == 1 && cols > 5) {
          // Word box: ৫ কলামে ভাগ করে টেবিল।
          out.add(SampleBlock('', rows: _wordBoxRows(rawRows.first, 5)));
        } else if (cols >= 2 && cols <= 7) {
          // Ragged সারি ফাঁকা cell দিয়ে পূরণ — ৩/৪/৫ কলাম
          // হুবহু grid-এ, flatten নয় (akter, 2026-12-27-av)।
          out.add(SampleBlock('',
              rows: <List<String>>[
                for (final List<String> r in rawRows)
                  <String>[
                    ...r,
                    for (int i = r.length; i < cols; i++) '',
                  ],
              ],
              bold: true));
        } else {
          for (final List<String> r in rawRows) {
            addText(r.join('  '));
          }
        }
        continue;
      }
    }

    // [word | word] word box (HSC Cloze)।
    if (line.startsWith('[') && line.contains('|')) {
      final List<String> words = line
          .replaceAll('[', ' ')
          .replaceAll(']', ' ')
          .split('|')
          .map((String e) => e.trim())
          .where((String e) => e.isNotEmpty)
          .toList();
      if (words.length >= 5) {
        out.add(SampleBlock('', rows: _wordBoxRows(words, 3)));
        continue;
      }
    }

    // Flattened table (akter, build 171): sample-এ
    // Information Transfer / Substitution / word box
    // অনেক সময় pipe ছাড়া প্রতি cell আলাদা লাইনে থাকে —
    // আগে একটানা লেখা হতো, টেবিল হতো না।
    final String lowerLine = line.toLowerCase();
    final bool tableInstruction = lowerLine.contains('complete the table') ||
        lowerLine.contains('substitution table') ||
        lowerLine.contains('each column of the table') ||
        lowerLine.contains('parts of sentences from') ||
        lowerLine.contains('words from the box') ||
        lowerLine.contains('words in the box') ||
        lowerLine.contains('words given in the box');
    if (tableInstruction) {
      // Instruction নিজে bold + marks ডানে (নিচের সাধারণ
      // পথে যাবে না বলে এখানেই বসানো)।
      String ins = line;
      String insMarks = '';
      final RegExpMatch? mm0 = _sampleMarksRe.firstMatch(ins);
      if (mm0 != null && mm0.start > 8) {
        insMarks = _marksLabel(mm0);
        ins = ins.substring(0, mm0.start).trim();
      }
      out.add(SampleBlock(ins, marks: insMarks, bold: true));
      final List<String> chunk = <String>[];
      int j = i;
      while (j < lines.length && chunk.length < 120) {
        final String next = lines[j].trim().replaceAll('**', '');
        if (next.isEmpty) {
          j++;
          if (chunk.isNotEmpty) break;
          continue;
        }
        if (chunk.isNotEmpty &&
            RegExp(r'^(?:\d{1,2}|[০-৯]{1,2})\s*[.)।]\s+\S').hasMatch(next) &&
            _isSampleInstruction(next)) {
          break;
        }
        // লম্বা paragraph এলে table chunk শেষ।
        if (next.length > 160 && !next.contains('|')) break;
        // শুধু নম্বরের লাইন chunk নয় — instruction-এর
        // marks হিসেবে নিচে বসবে।
        if (_sampleMarksOnlyRe.hasMatch(next)) break;
        // Word box-এর পরের gap-ওয়ালা লেখা chunk নয়।
        // Pipe box-এর পরেও নয় (Q3 top box, 2026-12-27-be):
        // ছোট passage লাইন chunk-এ ঢুকলে box flatten হয়ে
        // raw pipe লেখা দেখাত, passage-ও টেবিলে মিশত।
        if (chunk.isNotEmpty &&
            (chunk.first.contains('/') || chunk.first.contains('|')) &&
            !next.contains('|') &&
            RegExp(r'\([a-j]\)\s*(?:—|–|-|_|\()').hasMatch(next)) {
          break;
        }
        chunk.add(next);
        j++;
      }
      if (insMarks.isEmpty &&
          j < lines.length &&
          _sampleMarksOnlyRe.hasMatch(lines[j].trim())) {
        final RegExpMatch mm1 = _sampleMarksOnlyRe.firstMatch(lines[j].trim())!;
        out[out.length - 1] =
            SampleBlock(ins, marks: _marksLabel(mm1), bold: true);
        j++;
      }
      bool handled = false;
      if (chunk.isNotEmpty) {
        // Pipe row থাকলে সরাসরি টেবিল।
        if (chunk.every((String e) => e.contains('|'))) {
          final List<List<String>> rows = <List<String>>[
            for (final String e in chunk)
              e
                  .replaceFirst(
                      RegExp(r'^Box\s*:\s*', caseSensitive: false), '')
                  .replaceAll(RegExp(r'^\||\|$'), '')
                  .split('|')
                  .map((String c) => c.trim())
                  .toList(),
          ]
              .where((List<String> r) =>
                  !r.every((String c) => RegExp(r'^:?-+:?$').hasMatch(c)))
              .toList();
          final int cols = rows.isEmpty ? 0 : rows.first.length;
          if (rows.length == 1 && cols > 5) {
            // এক সারির word/verb box: ৫ কলামে ভাগ করে
            // টেবিল (সাধারণ pipe পথের মতোই), চাপা নয়।
            out.add(SampleBlock('', rows: _wordBoxRows(rows.first, 5)));
            handled = true;
          } else if (cols >= 2 &&
              rows.every((List<String> r) => r.length == cols)) {
            out.add(SampleBlock('', bold: true, rows: rows));
            handled = true;
          }
        }
        // Word box: "word / word / word" এক লাইনে।
        if (!handled &&
            chunk.length == 1 &&
            chunk.first.split('/').length >= 5 &&
            !chunk.first.contains(' ' * 3)) {
          final List<String> words = chunk.first
              .split('/')
              .map((String e) => e.trim())
              .where((String e) => e.isNotEmpty && e.length <= 32)
              .toList();
          if (words.length >= 5) {
            out.add(SampleBlock('', rows: _wordBoxRows(words, 5)));
            handled = true;
          }
        }
        // Information Transfer flattened: header শব্দগুলো
        // (Who/What, Event, Year/When…) আলাদা লাইনে,
        // তার আগে জোড়া লাইন (Purpose / ...), পরে
        // header-সংখ্যা ধরে row।
        if (!handled) {
          const List<String> headerWords = <String>[
            'who/what',
            'who',
            'event',
            'event/activities',
            'activity',
            'year/when',
            'time/when',
            'when/where',
            'place/where',
            'time/place',
            'when',
            'where',
            'place',
            'time',
            'topic',
            'information',
            'purpose',
          ];
          int headerAt = -1;
          int headerCount = 0;
          for (int k = 0; k < chunk.length; k++) {
            if (headerWords.contains(chunk[k].toLowerCase()) ||
                chunk[k].toLowerCase().startsWith('where/')) {
              headerAt = k;
              while (k + headerCount < chunk.length &&
                  (headerWords.contains(chunk[k + headerCount].toLowerCase()) ||
                      chunk[k + headerCount]
                          .toLowerCase()
                          .startsWith('where/'))) {
                headerCount++;
              }
              if (headerCount >= 2) break;
              headerAt = -1;
              headerCount = 0;
            }
          }
          if (headerAt >= 0 && headerCount >= 2) {
            final List<List<String>> rows = <List<String>>[];
            // Header-এর আগের জোড়া লাইন: label | value।
            // ef: header ৩+ কলাম হলে এই row-ও তত কলামে pad —
            // আগে প্রথম row ২ কলাম বলে render-এ ৩য়+ header
            // কেটে যেত। বিজোড় শেষ label-ও হারাবে না।
            for (int k = 0; k < headerAt; k += 2) {
              final List<String> row = <String>[
                chunk[k],
                if (k + 1 < headerAt) chunk[k + 1],
              ];
              while (row.length < headerCount) {
                row.add('');
              }
              rows.add(row);
            }
            final List<String> rest = chunk.sublist(headerAt + headerCount);
            if (rest.isNotEmpty) {
              rows.add(chunk.sublist(headerAt, headerAt + headerCount));
              for (int r = 0; r < rest.length; r += headerCount) {
                final List<String> row = rest.sublist(
                    r,
                    r + headerCount <= rest.length
                        ? r + headerCount
                        : rest.length);
                while (row.length < headerCount) {
                  row.add('');
                }
                rows.add(row);
              }
              out.add(SampleBlock('', bold: true, rows: rows));
              handled = true;
            }
          }
        }
        // Substitution flattened: প্রতি cell আলাদা লাইন,
        // ৩ কলাম ধরে row (সব লাইন ছোট হলেই)।
        if (!handled &&
            lowerLine.contains('substitution') &&
            chunk.length >= 6 &&
            chunk.length % 3 == 0 &&
            chunk.every((String e) => e.length <= 70)) {
          out.add(SampleBlock('', bold: true, rows: <List<String>>[
            for (int r = 0; r < chunk.length; r += 3) chunk.sublist(r, r + 3),
          ]));
          handled = true;
        }
      }
      if (handled) {
        i = j;
        continue;
      }
      // টেবিল বোঝা না গেলে chunk লেখা হিসেবেই থাকবে —
      // কিছু হারাবে না।
      for (final String e in chunk) {
        addText(e);
      }
      i = j;
      continue;
    }

    // Box: phrase; phrase; … (HSC Q3 Special Phrases,
    // 2026-12-27-bp): sample-এও phrase box টেবিলে,
    // raw semicolon লাইন নয়। লম্বা phrase বলে 2 কলাম।
    if (RegExp(r'^Box\s*:', caseSensitive: false).hasMatch(line) &&
        line.contains(';')) {
      final List<String> words = line
          .replaceFirst(RegExp(r'^Box\s*:\s*', caseSensitive: false), '')
          .split(';')
          .map((String e) => e.trim().replaceAll(RegExp(r'\.$'), '').trim())
          .where((String e) => e.isNotEmpty)
          .toList();
      if (words.length >= 5) {
        final bool longPhrase = words.any((String w) => w.length > 16);
        out.add(SampleBlock('',
            rows: longPhrase
                ? <List<String>>[
                    for (int r = 0; r < words.length; r += 2)
                      <String>[
                        for (int c = 0; c < 2; c++)
                          r + c < words.length ? words[r + c] : '',
                      ],
                  ]
                : _wordBoxRows(words, 5)));
        continue;
      }
    }

    // Flow Chart arrow লাইন: "1. text → 2 → 3 → 4" /
    // "text -> 2 -> 3" — বাক্সের টেবিলে (প্রথমটা করা,
    // বাকি ফাঁকা, HSC Q2 2026-12-27-bp)।
    bool prevFlow = false;
    for (int k = i - 2; k >= 0; k--) {
      final String prev = lines[k].trim().toLowerCase();
      if (prev.isEmpty) continue;
      prevFlow = prev.contains('flow chart') || prev.contains('flowchart');
      break;
    }
    final bool numberedBoxes = RegExp(
            r'^(?:flow\s*chart\s*:\s*)?1\s*[.)]\s*[^→]+(?:→|->)\s*2\b',
            caseSensitive: false)
        .hasMatch(line);
    if ((prevFlow || thisFlowLine || numberedBoxes) &&
        (line.contains('->') || line.contains('→')) &&
        line.split(RegExp(r'->|→')).length >= 3) {
      final List<String> parts = line
          .replaceFirst(
              RegExp(r'^flow\s*chart\s*:\s*', caseSensitive: false), '')
          .split(RegExp(r'->|→'))
          .map((String e) => e
              .trim()
              .replaceFirst(RegExp(r'^\d+\s*[.)]\s*'), '')
              .replaceAll(RegExp(r'^\d+$'), '')
              .trim())
          .toList();
      if (parts.length >= 3) {
        out.add(SampleBlock('', bold: true, rows: <List<String>>[
          <String>[for (int k = 0; k < parts.length; k++) '${k + 1}'],
          <String>[
            parts.first,
            for (int k = 1; k < parts.length; k++) '',
          ],
        ]));
        continue;
      }
    }

    // শেষের নম্বর আলাদা করে ডানে।
    // ef: instruction context বাধ্যতামূলক — আগে গণিতের লাইন
    // শেষের '2 x 3' marks ধরে কেটে যেত। Instruction/heading
    // বা স্পষ্ট 'marks'/'(…)' লেখা থাকলেই strip হবে।
    final bool headingLine = RegExp(
            r'^(section|part|time|subject|class|grade|full marks|সময়|বিষয়|বোর্ড প্রশ্ন|sample question|english|বাংলা|set \d)',
            caseSensitive: false)
        .hasMatch(line);
    final bool instructionContext = headingLine || _isSampleInstruction(line);
    String marks = '';
    final RegExpMatch? mm = _sampleMarksRe.firstMatch(line);
    final bool mmExplicit = mm != null &&
        (mm.group(0)!.contains('(') ||
            mm.group(0)!.toLowerCase().contains('mark'));
    if (mm != null && mm.start > 8 && (instructionContext || mmExplicit)) {
      marks = _marksLabel(mm);
      line = line.substring(0, mm.start).trim();
      line = line.replaceAll(RegExp(r'[:：]\s*$'), ':');
    }
    if (marks.isEmpty) {
      // "(10)" / "(Marks: 10)" / শেষে বাংলা নম্বর "৫" — ডানে যাবে।
      final RegExpMatch? pm = RegExp(
              r'[\s\t]*\(\s*(?:marks?\s*[-:]?\s*)?(\d+|[০-৯]+)\s*\)\s*$',
              caseSensitive: false)
          .firstMatch(line);
      if (pm != null &&
          pm.start > 8 &&
          (instructionContext || pm.group(0)!.toLowerCase().contains('mark'))) {
        marks = pm.group(1)!;
        line = line.substring(0, pm.start).trim();
      } else {
        final RegExpMatch? bm = RegExp(r'\s([০-৯]{1,2})\s*$').firstMatch(line);
        if (bm != null && RegExp(r'^(?:[০-৯]{1,2})\s*[।.)]').hasMatch(line)) {
          marks = bm.group(1)!;
          line = line.substring(0, bm.start).trim();
        }
      }
    }
    final bool heading = headingLine;
    bold = bold || heading || _isSampleInstruction(line);
    out.add(SampleBlock(line,
        marks: marks, bold: bold, center: heading && line.length < 90));
  }
  // Passage/সাধারণ লেখা: পরপর plain লাইন এক paragraph-এ
  // জোড়া — নাহলে প্রতি লাইন আলাদা block হয়ে justified
  // alignment ভেঙে যেত, ডান ধার উল্টাপাল্টা দেখাত
  // (akter, build 171)। প্রশ্ন বানানোর paper-এর মতোই
  // পুরো paragraph justified, প্রশ্নে প্রশ্নে ফাঁক।
  final List<SampleBlock> merged = <SampleBlock>[];
  for (final SampleBlock b in out) {
    final bool plain = !b.bold &&
        !b.center &&
        b.rows == null &&
        b.marks.isEmpty &&
        b.text.isNotEmpty;
    if (plain && merged.isNotEmpty) {
      final SampleBlock last = merged.last;
      final bool lastPlain = !last.bold &&
          !last.center &&
          last.rows == null &&
          last.marks.isEmpty &&
          last.text.isNotEmpty;
      // নতুন নম্বরওয়ালা item শুরু হলে জোড়া নয়।
      final bool newItem =
          RegExp(r'^(?:\d{1,2}|[০-৯]{1,2})\s*[.)।]\s').hasMatch(b.text) ||
              RegExp(r'^\([a-z]\)\s').hasMatch(b.text);
      if (lastPlain && !newItem) {
        merged[merged.length - 1] = SampleBlock('${last.text} ${b.text}');
        continue;
      }
    }
    merged.add(b);
  }
  return merged;
}

Widget sampleBlockWidget(SampleBlock b,
    {required Color ink, required Color border, double fontSize = 16}) {
  final TextStyle style = TextStyle(
    color: ink,
    fontSize: fontSize,
    height: 1.55,
    fontWeight: b.bold ? FontWeight.w800 : FontWeight.w400,
  );
  Widget main;
  if (b.rows != null) {
    final List<List<String>> rows = b.rows!;
    // ef: ragged row-তে সবচেয়ে লম্বা row-এর কলামই — প্রথম
    // row ছোট হলে বাকি কলাম কেটে যেত/ক্র্যাশ হতো।
    int cols = 0;
    for (final List<String> r in rows) {
      if (r.length > cols) cols = r.length;
    }
    final Map<int, TableColumnWidth> widths = <int, TableColumnWidth>{};
    for (int c = 0; c < cols; c++) {
      int longest = 4;
      for (final List<String> r in rows) {
        if (c < r.length && r[c].length > longest) longest = r[c].length;
      }
      widths[c] = FlexColumnWidth(1 + longest / 18);
    }
    main = Table(
      columnWidths: widths,
      border: TableBorder.all(color: border, width: 1.1),
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      children: <TableRow>[
        for (int r = 0; r < rows.length; r++)
          TableRow(children: <Widget>[
            for (int c = 0; c < cols; c++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                child: Text(c < rows[r].length ? rows[r][c] : '',
                    textAlign: b.bold && r == 0
                        ? TextAlign.center
                        : ((c < rows[r].length ? rows[r][c].length : 0) >= 40
                            ? TextAlign.justify
                            : TextAlign.start),
                    style: style.copyWith(
                        fontWeight: b.bold && r == 0
                            ? FontWeight.w800
                            : FontWeight.w500)),
              ),
          ]),
      ],
    );
  } else {
    // Shared rendering path: Practice/Make/paper-এর একই
    // MathText — justified, ভেতরে table থাকলে আসল
    // table, sample আলাদা পথে drift করবে না।
    main = MathText(
      b.text,
      textAlign: b.center ? TextAlign.center : TextAlign.justify,
      style: style,
    );
  }
  // প্রশ্নে প্রশ্নে ফাঁক: instruction-এর ওপরে বেশি জায়গা।
  final double top = b.bold && b.rows == null ? 16 : 0;
  if (b.marks.isEmpty) {
    return Padding(padding: EdgeInsets.only(top: top, bottom: 12), child: main);
  }
  // নম্বর একদম ডানে (right margin), প্রশ্নের গায়ে নয়।
  return Padding(
    padding: EdgeInsets.only(top: b.bold ? 16 : 0, bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: main),
        const SizedBox(width: 12),
        SizedBox(
          width: 84,
          child: Text(b.marks,
              textAlign: TextAlign.right,
              style: style.copyWith(fontWeight: FontWeight.w800)),
        ),
      ],
    ),
  );
}

Object? _decodeSamplePack(Uint8List bytes) => jsonDecode(utf8.decode(bytes));

class EnglishSampleScreen extends StatefulWidget {
  const EnglishSampleScreen({
    super.key,
    required this.classNo,
    required this.subject,
    required this.paper,
    this.kind = 'english',
  });
  final int classNo;
  final String subject;
  final String paper;
  final String kind; // 'english' / 'bangla'
  @override
  State<EnglishSampleScreen> createState() => _EnglishSampleScreenState();
}

class _EnglishSampleScreenState extends State<EnglishSampleScreen> {
  static final Map<String, (String, String, DateTime)> _cache =
      <String, (String, String, DateTime)>{};
  bool _loading = true;
  String _sampleText = '';
  String _sampleTitle = '';
  String _error = '';
  bool _errorRetryable = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // শুধু এই screen খুললেই একটা ছোট pack download।
    _error = '';
    _errorRetryable = false;
    try {
      final String path =
          samplePackPath(widget.kind, widget.classNo, widget.paper);
      final (String, String, DateTime)? hit = _cache[path];
      // ff: ছোট TTL — server-এ pack বদলালে restart ছাড়াই
      // নতুনটা আসবে।
      if (hit != null &&
          DateTime.now().difference(hit.$3) < const Duration(minutes: 30)) {
        _sampleTitle = hit.$1;
        _sampleText = hit.$2;
        if (mounted) setState(() => _loading = false);
        return;
      }
      final http.Response r = await http.get(
        Uri.parse(
            '$kSupabaseUrl/storage/v1/object/public/examelia-formulas/$path'),
        headers: <String, String>{'apikey': kSupabaseAnonKey},
      ).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) {
        throw StateError('HTTP ${r.statusCode}');
      }
      final dynamic decoded = await compute(_decodeSamplePack, r.bodyBytes);
      if (decoded is Map) {
        _sampleTitle = '${decoded['title'] ?? ''}'.trim();
        _sampleText = '${decoded['sampleText'] ?? ''}'.trim();
        if (_sampleText.isNotEmpty) {
          // ed: sample pack-ও session জুড়ে জমত; সর্বশেষ
          // ৪টাই memory-তে, বাকি আবার download হবে।
          _cache.remove(path);
          _cache[path] = (_sampleTitle, _sampleText, DateTime.now());
          while (_cache.length > 4) {
            _cache.remove(_cache.keys.first);
          }
        }
      }
      if (_sampleText.isEmpty) throw StateError('EMPTY');
    } on TimeoutException {
      // ef: সব error-এ 'আপলোড হয়নি' নয় — কারণ অনুযায়ী বার্তা।
      _errorRetryable = true;
      _error = tr('Sample আনতে দেরি হচ্ছে — internet দেখে আবার চেষ্টা করো।',
          'Loading the sample timed out — check internet and retry.');
    } on http.ClientException {
      _errorRetryable = true;
      _error = tr('Internet সংযোগ পাওয়া যাচ্ছে না — আবার চেষ্টা করো।',
          'No internet connection — please retry.');
    } on FormatException {
      _errorRetryable = true;
      _error = tr('Sample file পড়া যায়নি — আবার চেষ্টা করো।',
          'The sample file could not be read — please retry.');
    } catch (e) {
      final String msg = '$e';
      if (msg.contains('HTTP 404') || msg.contains('EMPTY')) {
        _error = tr('Sample question এখনো আপলোড হয়নি — শীঘ্রই আসবে।',
            'Sample question is not uploaded yet — coming soon.');
      } else {
        _errorRetryable = true;
        _error = tr('Sample আনা যায়নি — internet দেখে আবার চেষ্টা করো।',
            'Could not load the sample — check internet and retry.');
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _downloadSample(String paperLabel) {
    final List<SampleBlock> blocks = parseSampleBlocks(_sampleText);
    final List<NotePdfItem> items = <NotePdfItem>[
      for (final SampleBlock b in blocks)
        NotePdfItem(
          b.rows != null
              ? b.rows!.length * 34.0 + 14
              : (b.text.length / 62).ceil() * 24.0 + (b.bold ? 34 : 18),
          () => sampleBlockWidget(b,
              ink: Colors.black, border: Colors.black54, fontSize: 15),
        ),
    ];
    pushNotePdf(
      context,
      title: '$paperLabel · Sample Question',
      subtitle: _sampleTitle,
      filename:
          'examelia-${widget.kind}-class${widget.classNo}-${widget.paper}-sample.pdf',
      items: items,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool bangla = widget.kind == 'bangla';
    final List<SampleMarkRow> rows =
        sampleMarksFor(widget.kind, widget.classNo, widget.paper);
    final int total =
        rows.fold<int>(0, (int a, SampleMarkRow r) => a + r.marks);
    final String paperLabel = bangla
        ? 'বাংলা ${widget.paper == '1st' ? '১ম' : '২য়'} পত্র'
        : widget.paper == 'admission'
            ? 'Admission English'
            : widget.paper == 'karigari1'
                ? 'ইংরেজি-১ (কারিগরি)'
                : widget.paper == 'karigari2'
                    ? 'ইংরেজি-২ (কারিগরি)'
                    : 'English ${widget.paper == '1st' ? '1st' : '2nd'} Paper';
    // ef: hardcoded সাল নয় — pack title-এর সাল, না থাকলে
    // শুধু Board Question।
    final String? sampleYear =
        RegExp(r'20\d\d').firstMatch(_sampleTitle)?.group(0);
    final String sampleHeading = bangla
        ? tr('বোর্ড প্রশ্ন', 'Board Question')
        : (normalizeClassNo(widget.classNo) == 9 ||
                normalizeClassNo(widget.classNo) == 11)
            ? (sampleYear == null
                ? 'Board Question'
                : 'Board Question $sampleYear')
            : 'Sample Question';
    // সব row একই শান্ত রঙ (akter, build 171): আগে
    // section ধরে রঙ বদলাত বলে শেষের Writing row
    // হলুদ/cream আর বাকি সাদা দেখাত — অসঙ্গত লাগত।
    // এখন header teal, সব row surface, শুধু Total
    // হালকা teal soft-এ আলাদা।
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
          title: Text('$paperLabel · Sample', maxLines: 1),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            children: <Widget>[
              Text(
                bangla
                    ? tr('নম্বর বণ্টন', 'Marks Distribution')
                    : 'Marks Distribution',
                style: TextStyle(
                    color: kPrimary, fontSize: 18, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Table(
                  columnWidths: const <int, TableColumnWidth>{
                    0: FixedColumnWidth(84),
                    1: FlexColumnWidth(1),
                    2: FixedColumnWidth(78),
                  },
                  border: TableBorder.all(color: kBorder, width: 0.7),
                  children: <TableRow>[
                    TableRow(
                      decoration: BoxDecoration(color: kPrimary),
                      children: <Widget>[
                        _cell(bangla ? 'প্রশ্ন নং' : 'Question No',
                            header: true),
                        _cell(bangla ? 'বিষয়' : 'Item', header: true),
                        _cell(bangla ? 'নম্বর' : 'Marks', header: true),
                      ],
                    ),
                    for (final SampleMarkRow r in rows)
                      TableRow(
                        decoration: BoxDecoration(color: kSurface),
                        children: <Widget>[
                          _cell(r.q, bold: true, center: true),
                          // বাংলা table-এ তিন কলামই মাঝখানে।
                          _cell(bangla ? r.item : '${r.section} · ${r.item}',
                              center: bangla),
                          _cell(r.marks == 0 ? '—' : '${r.marks}',
                              bold: true, center: true),
                        ],
                      ),
                    if (total > 0)
                      TableRow(
                        decoration: BoxDecoration(color: kSoft),
                        children: <Widget>[
                          _cell('', bold: true),
                          _cell(tr('মোট', 'Total'), bold: true, center: bangla),
                          _cell('$total', bold: true, center: true),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      sampleHeading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: kPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w900),
                    ),
                  ),
                  if (_sampleText.isNotEmpty)
                    ElevatedButton.icon(
                      // Theme-এর minimumSize width infinite —
                      // Row-তে বসালে পাশের heading চেপে এক
                      // অক্ষর করে নিচে নামত (vertical লেখা,
                      // akter build 171)। এখানে নিজের মাপ।
                      style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44)),
                      onPressed: () => _downloadSample(paperLabel),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: Text(tr('PDF Download', 'PDF Download')),
                    ),
                ],
              ),
              if (_sampleTitle.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(_sampleTitle,
                    style: TextStyle(color: kMuted, fontSize: 13)),
              ],
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _sampleText.isEmpty
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(_error,
                                    style:
                                        TextStyle(color: kMuted, height: 1.5)),
                                if (_errorRetryable) ...<Widget>[
                                  const SizedBox(height: 12),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                        minimumSize: const Size(0, 44)),
                                    onPressed: () {
                                      setState(() => _loading = true);
                                      _load();
                                    },
                                    icon: const Icon(Icons.refresh, size: 18),
                                    label: Text(tr('আবার চেষ্টা করো', 'Retry')),
                                  ),
                                ],
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                for (final SampleBlock b
                                    in parseSampleBlocks(_sampleText))
                                  sampleBlockWidget(b,
                                      ink: kInk, border: kBorder),
                              ],
                            ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(String text,
      {bool header = false, bool bold = false, bool center = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      child: Text(
        text,
        textAlign: center || header ? TextAlign.center : TextAlign.left,
        style: TextStyle(
          color: header ? kOnPrimary : kInk,
          fontSize: 14.5,
          fontWeight: header || bold ? FontWeight.w900 : FontWeight.w600,
          height: 1.35,
        ),
      ),
    );
  }
}
