import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';

Map<dynamic, dynamic> pq(String section, String stem,
        {String type = 'short', List<String> options = const <String>[]}) =>
    <dynamic, dynamic>{
      'section': section,
      'type': type,
      'stem': stem,
      'options': options,
      'answer': 'x',
    };

Question q(String id, String chapter, String stem,
        {String type = 'short', List<String> options = const <String>[]}) =>
    Question(
        id: id,
        classNo: 9,
        division: '',
        subject: 'English 1st Paper',
        chapter: chapter,
        type: type,
        stem: stem,
        options: options,
        answer: 'x',
        board: '',
        year: '',
        source: 'board');

void main() {
  test('Q3 slot: Q3 / Q.3 / Gap Filling label / stem-only all match', () {
    expect(passageQuestionSlot(9, false, pq('Q3', 'Text (a) — end.')),
        'Q3 · Gap Filling');
    expect(passageQuestionSlot(9, false, pq('Q.3', 'Text (a) — end.')),
        'Q3 · Gap Filling');
    expect(
        passageQuestionSlot(9, false, pq('Gap Filling', 'Text (a) — end.')),
        'Q3 · Gap Filling');
    expect(
        passageQuestionSlot(
            9,
            false,
            pq('',
                'Read the following text and fill in each gap with a suitable word. Text (a) — end.')),
        'Q3 · Gap Filling');
    // Pattern-বাইরের Q9 Seen passage-এ ঢুকবে না।
    expect(passageQuestionSlot(9, false, pq('Q9', 'Why did he go?')), isNull);
  });

  test('Seen Standard select plan: 7 MCQ + 5 short + 1 Q3 gap = 13, '
      'pattern order, Q8/Q9 excluded', () {
    final Map<dynamic, dynamic> passage = <dynamic, dynamic>{
      'kind': 'seen',
      'passage': 'A seen passage text.',
      'questions': <Map<dynamic, dynamic>>[
        // Pack order এলোমেলো: Q3 আগে, Q9 মাঝে।
        pq('Q.3', 'Fill in each gap. Text (a) — (b) — end.'),
        for (int i = 0; i < 10; i++)
          pq('Q1', 'MCQ $i?', type: 'mcq', options: const ['a', 'b']),
        for (int i = 0; i < 8; i++) pq('Q2', 'Short $i?'),
        pq('Q3', 'Another gap variant (a) — end.'),
        for (int i = 0; i < 6; i++) pq('Q9', 'Story $i?'),
      ],
    };
    final (List<int> idx, bool info) = standardPassageSelectPlan(9, passage);
    expect(info, isFalse);
    expect(idx.length, 13);
    final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(passage);
    final List<String?> slots = <String?>[
      for (final int i in idx) passageQuestionSlot(9, false, qs[i]),
    ];
    expect(slots.where((String? s) => s == 'Q1 · MCQ').length, 7);
    expect(
        slots.where((String? s) => s == 'Q2 · Answering Questions').length, 5);
    expect(slots.where((String? s) => s == 'Q3 · Gap Filling').length, 1);
    // Q3 তৃতীয় group-এ, সবার শেষে।
    expect(slots.last, 'Q3 · Gap Filling');
    expect(slots.indexOf('Q2 · Answering Questions'), 7);
  });

  test('Q3 paper: heading serial 3, marks 5 once, instruction once, '
      'total 7+10+5=22', () {
    final List<Question> qs = <Question>[
      for (int i = 0; i < 7; i++)
        q('m$i', 'Q1 · MCQ', 'MCQ $i?',
            type: 'mcq', options: const ['i', 'ii', 'iii', 'iv']),
      for (int i = 0; i < 5; i++)
        q('s$i', 'Q2 · Answering Questions', 'Short $i?'),
      q('g1', 'Q3 · Gap Filling',
          'Read the following text and fill in each gap with a suitable word based on the information of the text.\n\nA warning comes (a) — the wife (b) — home.'),
    ];
    expect(paperTotalMarks(qs), 22);
    final pages = paperFlowPaginate(qs, PaperFormat());
    final List<PaperBlock> blocks =
        pages.expand((p) => p).expand((c) => c).toList();
    final List<PaperBlock> headings =
        blocks.where((PaperBlock b) => b.kind == 'heading').toList();
    // Part heading + 3 slot heading; slot marks একবার করে।
    final List<String> slotHeadings = headings
        .map((PaperBlock b) => b.text)
        .where((String t) => RegExp(r'^[123]\.').hasMatch(t))
        .toList();
    expect(slotHeadings.length, 3);
    expect(slotHeadings[2], startsWith('3. Fill in the gaps'));
    expect(
        headings.where((PaperBlock b) => b.marks == '5').length, 1);
    final String all = blocks.map((PaperBlock b) => b.text).join('\n');
    // Stem-এর নিজের instruction দ্বিতীয়বার নয়।
    expect('fill in each gap'.allMatches(all.toLowerCase()).length, 0);
    expect(all, contains('A warning comes (a)'));
  });

  test('Q3 duplicate whole item: marks still 5 once', () {
    const String stem = 'Text (a) — (b) — end.';
    expect(
        paperTotalMarks(<Question>[
          q('g1', 'Q3 · Gap Filling', stem),
          q('g2', 'Q3 · Gap Filling', stem),
        ]),
        5);
  });

  test('Bengali serial in stem stripped (no double numbering)', () {
    expect(cleanPaperStem('৩. Fill in the gaps in the text.', classNo: 9),
        'Fill in the gaps in the text.');
  });

  test('SSC English 1st slot marks sum 100, Q3 = 5', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 1st Paper');
    expect(slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    expect(
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q3').marks, 5);
  });
}
