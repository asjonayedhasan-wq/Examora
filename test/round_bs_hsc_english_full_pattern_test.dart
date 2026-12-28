import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart' show QuestionCard;
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// HSC English 1st+2nd full board pattern (akter,
// 2026-12-27-bs): Part heading/marks, main number slot
// Q নম্বর, sub-number (a)(b)(c) root/shared সব surface-এ।
Question q(String id, String subject, String chapter, String stem,
        {String type = 'short', String passageId = ''}) =>
    Question(
      id: id,
      classNo: 11,
      division: '',
      subject: subject,
      chapter: chapter,
      type: type,
      stem: stem,
      options: const <String>[],
      answer: 'A',
      source: 'board',
      board: 'ঢাকা',
      year: '2025',
      passageId: passageId,
    );

void main() {
  test('marker -bu, HSC1/HSC2 slot section/marks/total 100', () {
    expect(kBuildMarker, 'build 2026.12.28-bx');
    final s1 = englishPatternSlots(11, 'English 1st Paper');
    expect(s1.map((s) => s.q).toList(), <String>[
      'Q1', 'Q1', 'Q2', 'Q3', 'Q4', 'Q5',
      'Q6', 'Q7', 'Q8', 'Q9', 'Q10', 'Q11'
    ]);
    expect(
        s1.where((s) => s.section == 'Part A—Reading Test')
            .fold<double>(0, (a, s) => a + s.marks),
        60);
    expect(
        s1.where((s) => s.section == 'Part B—Guided Writing')
            .fold<double>(0, (a, s) => a + s.marks),
        40);
    expect(s1[0].marksText, '1×5=5');
    expect(s1[1].marksText, '2×5=10');
    expect(s1[2].marksText, '2×5=10');
    expect(s1[4].marksText, '0.5×10=5');
    expect(s1[5].marksText, '1×10=10');
    expect(s1[6].marksText, '1×10=10');
    final s2 = englishPatternSlots(11, 'English 2nd Paper');
    expect(s2.length, 16);
    expect(
        s2.where((s) => s.section == 'Part A—Grammar')
            .fold<double>(0, (a, s) => a + s.marks),
        60);
    expect(
        s2.where((s) => s.section == 'Part B—Composition')
            .fold<double>(0, (a, s) => a + s.marks),
        40);
    expect(s2[0].marksText, '0.5×10=5');
    expect(s2[5].marksText, '1×5=5');
    expect(s2[12].marks, 8);
    expect(s2[13].marks, 8);
    expect(s2[14].marks, 10);
    expect(s2[15].marks, 14);
    // Sample একই section/marks root।
    expect(englishSampleMarks(11, '1st').fold<int>(0, (a, r) => a + r.marks),
        100);
    expect(englishSampleMarks(11, '1st').first.section,
        'Part A—Reading Test');
    expect(englishSampleMarks(11, '1st').last.section,
        'Part B—Guided Writing');
    expect(englishSampleMarks(11, '2nd').fold<int>(0, (a, r) => a + r.marks),
        100);
    expect(englishSampleMarks(11, '2nd').first.section, 'Part A—Grammar');
    expect(englishSampleMarks(11, '2nd').last.section, 'Part B—Composition');
  });

  test('sub-number root: SSC Q8/Q9 + HSC Q1 (a)-(h), সরাসরি নম্বর নয়', () {
    final ssc = englishPatternSlots(9, 'English 1st Paper');
    final poems = ssc.firstWhere((s) => s.q == 'Q8');
    final stories = ssc.firstWhere((s) => s.q == 'Q9');
    expect(
        <String>[for (int i = 0; i < 8; i++) poems.subLabel(i)],
        <String>['(a)', '(b)', '(c)', '(d)', '(e)', '(f)', '(g)', '(h)']);
    expect(stories.subLabel(0), '(a)');
    expect(stories.subLabel(7), '(h)');
    final hsc = englishPatternSlots(11, 'English 1st Paper');
    expect(hsc[0].subLabel(0), '(a)');
    expect(hsc[0].subLabel(4), '(e)');
    expect(hsc[1].subLabel(4), '(e)');
    // Whole-item slot-এ sub-number নেই।
    expect(hsc[2].subLabel(0), '');
  });

  testWidgets('Practice/প্রশ্ন বানানো card-এও sub-number (a)', (tester) async {
    final Question poem = Question(
      id: 'p1',
      classNo: 9,
      division: '',
      subject: 'English 1st Paper',
      chapter: 'Poems',
      type: 'short',
      stem: 'What does the poet mean by the line?',
      options: const <String>[],
      answer: 'A',
      source: 'extra',
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: QuestionCard(question: poem, number: 9)),
    ));
    // 9 নম্বর card হলেও Poems slot-এ (a) — direct ৯ নয়।
    expect(find.text('(a)'), findsOneWidget);
    expect(find.text('9.'), findsNothing);
  });

  testWidgets('HSC1 full paper: Part 60/40, numbering 1,1,2..11, total 100',
      (tester) async {
    const String sub = 'English 1st Paper';
    final List<Question> paper = <Question>[
      q('pass', sub, 'Seen Passage', 'Behula is a legendary folk heroine.',
          type: 'passage'),
      for (int i = 0; i < 5; i++)
        q('mcq$i', sub, 'Q1 · MCQ', 'MCQ question ${i + 1}?',
            type: 'mcq', passageId: 'pass'),
      for (int i = 0; i < 5; i++)
        q('ans$i', sub, 'Q1 · Answering Questions', 'Answering question ${i + 1}?',
            passageId: 'pass'),
      q('flow', sub, 'Q2: Flow Chart',
          'Read the text and make a flow chart.\n'
          '| 1 | Overspending | 2 |  | 3 |  |'),
      q('sum', sub, 'Q3: Summary Writing',
          'Write a summary of the following text.\nA long text here.'),
      q('cloze1', sub, 'Part B: Cloze Test with Clues',
          'Fill in the blanks with suitable words from the box.\n'
          '| a | b | c | d | e |\n| f | g | h | i | j |\n'
          'Text (a) — more (b) — text.'),
      q('cloze2', sub, 'Part B: Cloze Test without Clues',
          'Fill in the blanks with suitable words.\n'
          'Text (a) — more (b) — text.'),
      q('rearr', sub, 'Part B: Rearranging Sentences',
          '(a) First sentence. (b) Second sentence. (c) Third.'),
      q('para', sub, 'Writing Paragraph',
          'Write a paragraph on \'Artificial Intelligence\', answering '
          'the following questions in about 200 words.\n'
          '(a) What does artificial intelligence (AI) refer to?\n'
          '(b) Name some areas where AI is widely used today.'),
      q('story', sub, 'Completing Story',
          'Complete the following story. Once there was a king.'),
      q('mail', sub, 'E-mail',
          'Write an e-mail to your friend about your preparation.'),
      q('graph', sub, 'Analysing Graph/Chart/Map (Part C)',
          'The graph below shows the number of internet users. '
          'Describe it.'),
      q('theme', sub, 'Theme',
          'Write the theme of the following poem.\n'
          'I wandered lonely as a cloud.'),
    ];
    expect(paperTotalMarks(paper), 100);
    final pages = paperFlowPaginate(paper, PaperFormat(),
        headerHeight: paperHeaderHeight(paperHeaderDefaults(paper)));
    final blocks = pages.expand((p) => p).expand((c) => c).toList();
    final headings = blocks.where((b) => b.kind == 'heading').toList();
    expect(headings.first.text, 'Part A—Reading Test');
    expect(headings.first.marks, 'Marks—60');
    expect(
        headings.any((b) =>
            b.text == 'Part B—Guided Writing' && b.marks == 'Marks—40'),
        isTrue);
    expect(
        headings.any((b) =>
            b.text == '1. Read the following passage and answer the questions no. A and B:'),
        isTrue);
    final mains = headings
        .where((b) => RegExp(r'^\d+\.').hasMatch(b.text))
        .toList();
    expect(mains.map((b) => b.text.split('.').first).toList(),
        <String>['1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11']);
    // MCQ/Answering sub-number (a)-(e) paper-এ।
    final subs = blocks
        .where((b) => RegExp(r'^\([a-e]\)$').hasMatch(b.serialLabel))
        .map((b) => b.serialLabel)
        .toList();
    expect(subs.length, greaterThanOrEqualTo(10));
    expect(subs.first, '(a)');
    // HSC paragraph sub-question থাকে (SSC-র মতো বাদ নয়)।
    expect(
        normalizeEnglishStem(
            "Write a paragraph on 'Artificial Intelligence', answering "
            'the following questions in about 200 words.\n'
            '(a) What does AI refer to?\n(b) Where is AI used?',
            subject: sub,
            chapter: 'Writing Paragraph',
            classNo: 11),
        contains('(a) What does AI refer to?'));
    expect(
        normalizeEnglishStem(
            "Write a paragraph on 'Load Shedding'.\n(a) What is it?",
            subject: 'English 2nd Paper',
            chapter: 'Paragraph',
            classNo: 9),
        isNot(contains('(a)')));
    // Header 107, syllabus line HSC-তে নয়।
    final h = paperHeaderDefaults(paper);
    expect(isSscEnglishFirstHeader(h), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SizedBox(width: 700, child: paperHeaderWidget(h))),
    ));
    expect(find.text('FIRST PAPER'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('[According to the Syllabus of 2026]'), findsNothing);
  });

  testWidgets('HSC2 full paper Q1-Q16, Part 60/40, total 100', (tester) async {
    const String sub = 'English 2nd Paper';
    Question g(String id, String chapter, String stem) =>
        q(id, sub, chapter, stem);
    final List<Question> paper = <Question>[
      g('g1', 'Question No 1: Gap Filling Activities by Using Articles',
          'Fill in the blanks with articles.\n(a) — honesty is (b) — best (c) — policy (d) — man (e) — hour (f) — university (g) — sun (h) — moon (i) — earth (j) — sky.'),
      g('g2',
          'Question No 2: Gap Filling Activities by Using Suitable Prepositions',
          'Fill in the blanks with suitable prepositions.\nHe is good (a) — English.'),
      g('g3',
          'Question No 3: Gap Filling with Clues by Using Some Special Phrases/Words',
          'Complete the sentences with suitable words/phrases given in the box.\n'
          '| was born | would rather | let alone |\n(a) He — in 1990.'),
      g('g4', 'Question No 4: Completing Sentences',
          'Complete the following sentences.\n(a) If I were a king —.'),
      g('g5', 'Question No 5: Filling in the Gaps by Using Right Form of Verbs',
          'Fill in the gaps with the correct form of verbs.\nHe (a) — (go) to school.'),
      g('g6', 'Question No 6: Changing Sentences',
          'Change the following sentences as directed.\n(a) He is honest. (Negative)'),
      g('g7', 'Question No 7: Changing Narrative Style',
          'Change the narrative style.\nHe said, "I am ill."'),
      g('g8', 'Question No 8: Pronoun Reference/Pronoun Agreement',
          'Rewrite correcting pronoun references.\nEvery student must do their duty.'),
      g('g9', 'Question No 9: Use of Modifiers',
          'Use the modifiers as directed.\n(a) — (pre-modify the noun) boy.'),
      g('g10', 'Question No 10: Use of Sentence Connectors',
          'Use suitable sentence connectors.\nHe was ill. (a) — he went out.'),
      g('g11', 'Question No 11: Use of Synonym and Antonym',
          'Read the passage and write synonym/antonym.\nPassage text. (a) rapid'),
      g('g12', 'Question No 12: Punctuation',
          'Rewrite correcting capitalization and punctuation.\n'
          'he said i am going to dhaka'),
      g('g13', 'Question No 13: Writing Formal Letter',
          'Suppose you are a student. Write an application to your '
          'principal for a seat in the hostel.'),
      g('g14', 'Report Writing',
          'Write a report on the prize giving ceremony of your college.'),
      g('g15', 'Paragraph Writing', 'Write a paragraph on "Deforestation".'),
      g('g16', 'Composition', 'Write a composition on "Student Life".'),
    ];
    expect(paperTotalMarks(paper), 100);
    final pages = paperFlowPaginate(paper, PaperFormat(),
        headerHeight: paperHeaderHeight(paperHeaderDefaults(paper)));
    final blocks = pages.expand((p) => p).expand((c) => c).toList();
    final headings = blocks.where((b) => b.kind == 'heading').toList();
    expect(headings.first.text, 'Part A—Grammar');
    expect(headings.first.marks, 'Marks—60');
    expect(
        headings.any((b) =>
            b.text == 'Part B—Composition' && b.marks == 'Marks—40'),
        isTrue);
    final mains = headings
        .where((b) => RegExp(r'^\d+\.').hasMatch(b.text))
        .toList();
    expect(mains.map((b) => b.text.split('.').first).toList(),
        <String>[for (int i = 1; i <= 16; i++) '$i']);
    expect(mains.first.marks, '0.5×10=5');
    expect(mains[12].marks, '8');
    expect(mains[15].marks, '14');
    final h = paperHeaderDefaults(paper);
    expect(isSscEnglishSecondHeader(h), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SizedBox(width: 700, child: paperHeaderWidget(h))),
    ));
    expect(find.text('SECOND PAPER'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('[According to the Syllabus of 2026]'), findsOneWidget);
  });

  test('Class 6-8 English 1st/2nd sample pattern total/section/sub', () {
    for (final int c in <int>[6, 7, 8]) {
      final s1 = englishPatternSlots(c, 'English 1st Paper');
      expect(s1.fold<double>(0, (a, s) => a + s.marks), 100, reason: 'c$c 1st');
      expect(
          s1.where((s) => s.section == 'Part A—Reading Test')
              .fold<double>(0, (a, s) => a + s.marks),
          70);
      expect(
          s1.where((s) => s.section == 'Part B—Writing Test')
              .fold<double>(0, (a, s) => a + s.marks),
          30);
      expect(s1.firstWhere((s) => s.q == 'Q10').subLabel(7), '(h)');
      final s2 = englishPatternSlots(c, 'English 2nd Paper');
      expect(s2.fold<double>(0, (a, s) => a + s.marks), 50, reason: 'c$c 2nd');
      expect(
          s2.where((s) => s.section == 'Part A—Grammar')
              .fold<double>(0, (a, s) => a + s.marks),
          30);
      expect(
          s2.where((s) => s.section == 'Part B—Writing')
              .fold<double>(0, (a, s) => a + s.marks),
          20);
      expect(englishSampleMarks(c, '1st').fold<int>(0, (a, r) => a + r.marks),
          100);
      expect(englishSampleMarks(c, '2nd').fold<int>(0, (a, r) => a + r.marks),
          50);
    }
  });
}
// Class 6-8 একই root pattern (akter, 2026-12-27-bs)।
