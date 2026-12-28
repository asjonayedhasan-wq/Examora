import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/i18n.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 1st board preview (akter, 2026-12-27-bq):
// header ENGLISH/FIRST PAPER/Subject Code 107, Part A 70 +
// Part B 30 = 100, main 1–11, Q8/Q9 any-five marks 10
// (16 নয়, মোট 106 নয়), Seen instruction শুধু Q1+Q2,
// Q3 নিজের ছোট text, poem text paper-এ নয়।
Question q(String id, String chapter, String type, String stem,
        {String passageId = '',
        String section = '',
        List<String> options = const <String>[]}) =>
    Question(
      id: id,
      classNo: 9,
      division: '',
      subject: 'English 1st Paper',
      chapter: section.isEmpty ? chapter : '$section · $chapter',
      type: type.toLowerCase(),
      stem: stem,
      options: options,
      answer: 'A',
      source: 'board',
      board: 'ঢাকা',
      year: '2025',
      passageId: passageId,
    );

void main() {
  test('marker -bu, slot marks/section/instruction board হুবহু', () {
    expect(kBuildMarker, 'build 2026.12.28-bx');
    final slots = englishPatternSlots(9, 'English 1st Paper');
    expect(slots.map((s) => s.q).toList(), <String>[
      'Q1',
      'Q2',
      'Q3',
      'Q4',
      'Q5',
      'Q6',
      'Q7',
      'Q8',
      'Q9',
      'Q10',
      'Q11'
    ]);
    final byQ = {for (final s in slots) s.q: s};
    expect(byQ['Q1']!.marksText, '1×7=7');
    expect(byQ['Q1']!.answerCount, 0); // MCQ 7-এর cap 5 নয়
    expect(byQ['Q2']!.marksText, '2×5=10');
    expect(byQ['Q3']!.marksText, '1×5=5');
    expect(byQ['Q3']!.instruction, contains('based on the information'));
    expect(byQ['Q4']!.marksText, '1×5=5');
    expect(byQ['Q5']!.marks, 10);
    expect(byQ['Q6']!.marksText, '1×5=5');
    expect(byQ['Q6']!.instruction, contains('columns A, B and C'));
    expect(byQ['Q7']!.marksText, '1×8=8');
    expect(byQ['Q7']!.instruction, contains('Only the corresponding numbers'));
    expect(byQ['Q8']!.marksText, '2×5=10');
    expect(byQ['Q8']!.count, 8);
    expect(byQ['Q8']!.answerCount, 5);
    expect(byQ['Q9']!.marksText, '2×5=10');
    expect(byQ['Q9']!.count, 8);
    expect(byQ['Q9']!.answerCount, 5);
    expect(byQ['Q10']!.marks, 15);
    expect(byQ['Q10']!.instruction, contains('at least ten sentences'));
    expect(byQ['Q10']!.instruction, contains('title'));
    expect(byQ['Q11']!.marks, 15);
    for (int i = 1; i <= 9; i++) {
      expect(byQ['Q$i']!.section, 'Part A—Reading Test', reason: 'Q$i');
    }
    expect(byQ['Q10']!.section, 'Part B—Writing Test');
    expect(byQ['Q11']!.section, 'Part B—Writing Test');
    // Part A 70 + Part B 30 = 100 (106 নয়)।
    final partA = slots
        .where((s) => s.section.startsWith('Part A'))
        .fold<double>(0, (a, s) => a + s.marks);
    final partB = slots
        .where((s) => s.section.startsWith('Part B'))
        .fold<double>(0, (a, s) => a + s.marks);
    expect(partA, 70);
    expect(partB, 30);
    expect(partA + partB, 100);
  });

  test('header SSC Eng1 board, অন্য subject-এ নয়', () {
    final h = paperHeaderDefaults(
        <Question>[q('x', 'Poems', 'Short', 'What is the theme?')]);
    expect(isSscEnglishFirstHeader(h), isTrue);
    final h2 = <String, String>{
      'subject': 'Subject: English 2nd Paper',
      'classLine': 'Class: SSC'
    };
    expect(isSscEnglishFirstHeader(h2), isFalse);
  });

  testWidgets('full standard paper: main 1–11, মাঝের item, total 100',
      (tester) async {
    final List<Question> paper = <Question>[
      q(
          'seen',
          'Seen Passage',
          'Passage',
          'Meherjan lives in a village. She works hard every day and '
              'helps her family in many ways.'),
      for (int i = 0; i < 7; i++)
        q('mcq$i', 'Seen Passage MCQ', 'MCQ', 'What does Meherjan do ${i + 1}?',
            passageId: 'seen',
            section: 'Q1',
            options: const <String>['works', 'sleeps', 'plays', 'reads']),
      for (int i = 0; i < 5; i++)
        q('ans$i', 'Seen Passage Answering', 'Short',
            'Why does she work hard ${i + 1}?',
            passageId: 'seen', section: 'Q2'),
      q(
          'gap',
          'Seen Passage Fill in the Gaps',
          'Short',
          'Meherjan (a) — in a village. She (b) — hard. Her family '
              '(c) — poor. She (d) — others. Everyone (e) — her.',
          passageId: 'seen',
          section: 'Q3'),
      q('unseen', 'Unseen Passage', 'Passage',
          'Salman Khan was born in 1976. He joined YouTube in 2016.'),
      q(
          'table',
          'Information Transfer',
          'Short',
          'Complete the table below with information from the passage.\n'
              '| Who/What | Event | Time |\n'
              '|---|---|---|\n'
              '| Salman Khan | was born | (i) ____ |\n'
              '| He | (ii) ____ | 2016 |\n'
              '| (iii) ____ | recognized Khan | 2012 |\n'
              '| Khan | (iv) ____ | (v) ____ |',
          passageId: 'unseen',
          section: 'Q4'),
      q('summary', 'Summary', 'Short',
          'Write a summary of the passage in your own words.',
          passageId: 'unseen', section: 'Q5'),
      q(
          'match',
          'Matching',
          'Short',
          'Match the parts of sentences given in columns A, B and C to '
              'write five complete sentences.\n'
              '| Column A | Column B | Column C |\n'
              '|---|---|---|\n'
              '| (a) Man | is | a mortal being |\n'
              '| (b) He | cannot | live alone |\n'
              '| (c) He | needs | company |\n'
              '| (d) A man | without company | suffers |\n'
              '| (e) So | we | should mix |'),
      q(
          'rearrange',
          'Rearranging',
          'Short',
          'Put the following parts of the story in correct order to '
              'rewrite the whole story. Only the corresponding numbers '
              'of the sentences need to be written.\n'
              '(a) He went to school.\n(b) He woke up early.\n'
              '(c) He ate breakfast.\n(d) He met his friend.\n'
              '(e) They played together.\n(f) He returned home.\n'
              '(g) He did his homework.\n(h) He went to bed.'),
      for (int i = 0; i < 8; i++)
        q('poem$i', 'Poems', 'Short',
            'What is the theme of the poem "Poem $i"?'),
      for (int i = 0; i < 8; i++)
        q('story$i', 'Stories', 'Short',
            'What lesson do you learn from the story "Story $i"?'),
      q(
          'complete',
          'Completing Story',
          'Short',
          'Read the beginning of the story. Add at least ten sentences '
              'to complete the story and give a suitable title to it.\n'
              'Once there lived a poor farmer in a village. He had a '
              'golden goose...'),
      q(
          'dialogue',
          'Dialogue',
          'Short',
          'Write a dialogue between you and your friend about the '
              'importance of reading newspapers.'),
    ];
    final blocks = paperFlowPaginate(paper, PaperFormat())
        .expand((p) => p)
        .expand((c) => c)
        .toList();
    final headings =
        blocks.where((b) => b.kind == 'heading').map((b) => b.text).toList();
    // Part A/B + Seen/Unseen instruction ঠিক জায়গায়।
    expect(headings.first, 'Part A—Reading Test');
    expect(headings.any((t) => t.contains('questions no. 1 and 2')), isTrue);
    expect(
        headings.any((t) => t.contains('questions no. 1, 2 and 3')), isFalse);
    expect(headings.any((t) => t.contains('questions no. 4 and 5')), isTrue);
    expect(headings.contains('Part B—Writing Test'), isTrue);
    expect(
        headings.indexOf('Part B—Writing Test') < headings.length - 2, isTrue);
    final partMarks = blocks
        .where((b) => b.text.startsWith('Part '))
        .map((b) => b.marks)
        .toList();
    expect(partMarks, <String>['Marks—70', 'Marks—30']);
    // Main number 1–11, Q10/Q11 17/18 নয়।
    final mains = blocks
        .where((b) => b.kind == 'heading' && RegExp(r'^\d+\.').hasMatch(b.text))
        .map((b) => b.text.split('.').first)
        .toList();
    expect(mains,
        <String>['1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11']);
    final marks = blocks
        .where((b) => b.kind == 'heading' && RegExp(r'^\d+\.').hasMatch(b.text))
        .map((b) => b.marks)
        .toList();
    expect(marks, <String>[
      '1×7=7',
      '2×5=10',
      '1×5=5',
      '1×5=5',
      '10',
      '1×5=5',
      '1×8=8',
      '2×5=10',
      '2×5=10',
      '15',
      '15'
    ]);
    // Board+year heading-এ একবার, sub-item-এ নয়।
    final headingTags = blocks
        .where((b) => b.kind == 'heading' && b.boardTag.isNotEmpty)
        .length;
    expect(headingTags, 11);
    // Seen passage একবারই (Q3-তে repeat নয়), poem text নেই।
    final stimuli =
        blocks.where((b) => b.kind == 'stimulus').map((b) => b.text).toList();
    expect(stimuli.where((t) => t.contains('Meherjan lives')).length, 1);
    expect(stimuli.any((t) => t.contains('Poem 0')), isFalse);
    // Q8/Q9 sub (a)–(h)।
    final poemSubs = blocks
        .where((b) => b.q.id.startsWith('poem') && b.kind == 'main' && !b.continuation)
        .map((b) => b.serialLabel)
        .toList();
    expect(poemSubs,
        <String>['(a)', '(b)', '(c)', '(d)', '(e)', '(f)', '(g)', '(h)']);
    final storySubs = blocks
        .where((b) => b.q.id.startsWith('story') && b.kind == 'main' && !b.continuation)
        .map((b) => b.serialLabel)
        .toList();
    expect(storySubs, poemSubs);
    // Q1 options roman (i)–(iv), 2/line।
    expect(optionLettersForSubject('English 1st Paper').take(4).toList(),
        <String>['i', 'ii', 'iii', 'iv']);
    expect(
        paperOptionsPerRowFor(
            const <String>['works', 'sleeps', 'plays', 'reads'], PaperFormat()),
        2);
    expect(
        paperOptionsPerRowFor(const <String>[
          'a very long option that will not fit in half a line at all',
          'another very long option that will not fit in half a line',
          'third long option here also quite long indeed yes',
          'fourth long option here also quite long indeed yes'
        ], PaperFormat()),
        1);
    // Total 100, blank page নয়।
    expect(paperTotalMarks(paper), 100);
    final pages = paperFlowPaginate(paper, PaperFormat(),
        headerHeight: paperHeaderHeight(paperHeaderDefaults(paper)));
    expect(pages.every((p) => p.isNotEmpty), isTrue);
    // Header widget render: ENGLISH/FIRST PAPER/107/N.B.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 700,
          child: paperHeaderWidget(paperHeaderDefaults(paper)),
        ),
      ),
    ));
    expect(find.text('ENGLISH'), findsOneWidget);
    expect(find.text('FIRST PAPER'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.textContaining('right margin indicate full marks'),
        findsOneWidget);
    expect(find.textContaining('Time: 3 hours'), findsOneWidget);
    expect(find.textContaining('Full marks: 100'), findsOneWidget);
  });

  test('Poems/Stories stem junk/sub-leak normalize', () {
    expect(
        normalizeEnglishStem('What does the speaker ask Time to do? . ‘ 1?',
            subject: 'English 1st Paper', chapter: 'Poems'),
        'What does the speaker ask Time to do?');
    expect(
        normalizeEnglishStem(
            'Write two lessons you learnt by reading the story "Mr. Moti" by Rahad Abir. ac (b): Can we call Rosamond a greedy girl? 3?',
            subject: 'English 1st Paper',
            chapter: 'Stories'),
        'Write two lessons you learnt by reading the story "Mr. Moti" by Rahad Abir.');
  });
}
