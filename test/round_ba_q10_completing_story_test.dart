import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC Q8 Poems a–h any five (sample/Standard 8) + Q10
// Completing Story (akter, 2026-12-27-ba): marks 15 শুধু
// heading-এ একবার ডানদিকে, board+year ডানদিকে একবার,
// stem-এ marks/নম্বর prefix নয়, Paragraph item Q10
// slot-এ নয়, double numbering নয়।
const String dirtyStem =
    '10. Complete the following story with a suitable ending. '
    '15 [Dhaka Board 2024]\n'
    'Once there was a king. He was very kind to his people '
    'and lived happily in his palace.';

const String answerText = 'The king helped the poor people of his '
    'kingdom and everyone lived in peace and happiness.';

Question q(String id, String chapter, String stem,
        {String board = 'Dhaka Board', String year = '2024'}) =>
    Question(
        id: id,
        classNo: 9,
        division: '',
        subject: 'English 1st Paper',
        chapter: chapter,
        type: 'short',
        stem: stem,
        options: const <String>[],
        answer: answerText,
        board: board,
        year: year,
        source: 'board');

List<PaperBlock> blocksOf(List<Question> qs,
        {bool withAnswers = false, bool answerOnly = false}) =>
    paperFlowPaginate(qs, PaperFormat(),
            withAnswers: withAnswers, answerOnly: answerOnly)
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();

void main() {
  test('build marker ba', () {
    expect(kBuildMarker, 'build 2026.12.27-ba');
  });

  test('Q8 Poems: slot/sample/Standard 8 (a-h), any five, marks 10', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 1st Paper');
    final EnglishPatternSlot q8 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q8');
    expect(q8.marks, 10);
    expect(q8.count, 8);
    expect(q8.effectiveAnswerCount, 5);
    expect(q8.perItemMarks, 2);
    expect(q8.instruction, contains('Any five'));
    expect(passageSampleCount(9, 'Q8 · Poems', 'Q8'), 8);
    final Map<String, dynamic> passage = <String, dynamic>{
      'kind': 'poem',
      'title': 'Books',
      'passage': 'x',
      'questions': <Map<String, String>>[
        for (int i = 0; i < 10; i++)
          <String, String>{
            'id': 'p$i',
            'section': 'Q8',
            'type': 'short',
            'stem': 'Q$i?'
          },
      ],
    };
    final (List<int> idx, bool _) = standardPassageSelectPlan(9, passage);
    expect(idx.length, 8);
    // Sample/marks table-এও any 5।
    final SampleMarkRow row = englishSampleMarks(9, '1st')
        .firstWhere((SampleMarkRow r) => r.q == '8');
    expect(row.item, contains('any 5'));
    expect(row.marks, 10);
  });

  test('Q10 slot: marks 15, count 1, canonical instruction', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 1st Paper');
    final EnglishPatternSlot q10 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q10');
    expect(q10.label, 'Completing Story');
    expect(q10.marks, 15);
    expect(q10.count, 1);
    expect(q10.instruction, 'Complete the following story.');
    expect(q10.section, 'Writing Test');
    final SampleMarkRow row = englishSampleMarks(9, '1st')
        .firstWhere((SampleMarkRow r) => r.q == '10');
    expect(row.marks, 15);
  });

  test('normalize: no number/marks/board prefix, leak বাদ, গল্প অক্ষত', () {
    for (final String stem in <String>[
      dirtyStem,
      '15 Complete the following story. Dhaka Board 2024 '
          'Once there was a king who was very kind.',
      'Q10 · Completing Story [15]\nComplete the following story '
          'with a suitable title and ending. [15]\n'
          'Once there was a poor farmer.',
      'Complete the following story with a suitable ending 15. '
          'Once there was a boy named Rahim.',
      'Marks: 15 Complete the story. Once there lived an old man.',
      '10. Once there was a king. He was honest.',
      '[15] Once there was a king.',
      '15 Once there was a king.',
    ]) {
      final String clean = normalizeEnglishStem(stem,
          subject: 'English 1st Paper', chapter: 'Completing Story');
      expect(clean, isNot(contains('Dhaka Board')), reason: stem);
      expect(clean, isNot(contains('[15]')), reason: stem);
      expect(clean, isNot(startsWith('10.')), reason: stem);
      expect(clean, isNot(startsWith('15 ')), reason: stem);
      expect(clean, isNot(contains('ending 15')), reason: stem);
      expect(clean, isNot(contains('ending. 15')), reason: stem);
    }
    final String clean = normalizeEnglishStem(dirtyStem,
        subject: 'English 1st Paper', chapter: 'Completing Story');
    expect(clean, startsWith('Complete the following story'));
    expect(clean, contains('Once there was a king.'));
    // গল্পের ভেতরের সংখ্যা ছোঁয়া নয়, শেষের marks token বাদ।
    final String inner = normalizeEnglishStem(
        'Once there was a king. He had 15 horses and lived '
        'happily. 15',
        subject: 'English 1st Paper',
        chapter: 'Completing Story');
    expect(inner, contains('15 horses'));
    expect(inner, endsWith('happily.'));
    // পরের section leak (Dialogue/Paragraph) বাদ।
    for (final String leak in <String>[
      '\n11. Write a dialogue between two friends.',
      '\nWrite a paragraph on Trees.',
      '\nQ11. Dialogue writing',
    ]) {
      final String cut = normalizeEnglishStem(
          'Complete the following story. Once there was a fox.$leak',
          subject: 'English 1st Paper',
          chapter: 'Completing Story');
      expect(cut, isNot(contains('dialogue')), reason: leak);
      expect(cut, isNot(contains('paragraph')), reason: leak);
      expect(cut, contains('fox.'));
    }
  });

  test('Paragraph item Q10 slot-এ নয়, story item Paragraph-এ নয়', () {
    // SSC 1st-এ Paragraph slot নেই: ভুল chapter-এ ফেরত নয়।
    expect(
        englishPatternSlotFor(
            classNo: 9,
            subject: 'English 1st Paper',
            chapter: 'Q10 · Completing Story',
            stem: 'Write a paragraph on Trees.'),
        isNull);
    expect(
        englishPatternSlotFor(
            classNo: 9,
            subject: 'English 1st Paper',
            chapter: 'Completing Story',
            stem: 'Paragraph: A Rainy Day'),
        isNull);
    // আসল story stem ঠিক Q10-তেই, chapter যাই হোক।
    expect(
        englishPatternSlotFor(
                classNo: 9,
                subject: 'English 1st Paper',
                chapter: 'Paragraph',
                stem: 'Complete the following story. Once there was a king.')
            ?.q,
        'Q10');
    expect(
        englishPatternSlotFor(
                classNo: 9,
                subject: 'English 1st Paper',
                chapter: 'Q10 · Completing Story',
                stem: dirtyStem)
            ?.marks,
        15);
    // Paper total-এ Paragraph Q10-এর 15 পাবে না।
    expect(
        paperTotalMarks(<Question>[
          q('ba-para', 'Q10 · Completing Story',
              'Write a paragraph on Trees.')
        ]),
        isNot(15));
  });

  test('Practice instruction: stem থেকে, না থাকলে canonical', () {
    expect(
        practiceInstructionFor('Completing Story',
            <Question>[q('ba-i1', 'Completing Story', dirtyStem)]),
        'Complete the following story with a suitable ending.');
    expect(
        practiceInstructionFor('Completing Story', <Question>[
          q('ba-i2', 'Completing Story', 'Once there was a king.')
        ]),
        'Complete the following story.');
    expect(canonicalChapterInstruction('Q10 · Completing Story'),
        'Complete the following story.');
    // Instruction split: body শুধু গল্প।
    final QuestionInstruction? split = splitQuestionInstruction(
        normalizeEnglishStem(dirtyStem,
            subject: 'English 1st Paper', chapter: 'Completing Story'));
    expect(split?.body, startsWith('Once there was a king.'));
  });

  testWidgets(
      'Practice: heading marks 15 far right once, board far right '
      'once, no double number/marks in card',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: 860,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                instructionHeaderCard('Complete the following story.',
                    marks: '15'),
                QuestionCard(
                    question: q('ba-practice', 'Completing Story', dirtyStem),
                    number: 1,
                    hideInstruction: true),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('15'), findsOneWidget);
    expect(tester.getTopRight(find.text('15')).dx, greaterThan(800));
    expect(find.text('DB 2024'), findsOneWidget);
    expect(tester.getTopRight(find.text('DB 2024')).dx, greaterThan(800));
    expect(
        find.textContaining('Dhaka Board', findRichText: true), findsNothing);
    expect(find.textContaining('Complete the following story with',
        findRichText: true), findsNothing);
    expect(find.textContaining('Once there was a king', findRichText: true),
        findsOneWidget);
  });

  testWidgets('Make: instruction+board once, no marks, one select',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Store.instance.deselect('ba-make');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: 860,
            child: QuestionCard(
                question:
                    q('ba-make', 'Q10 · Completing Story [15]', dirtyStem),
                number: 3,
                selectable: true),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('15'), findsNothing);
    expect(find.text('DB 2024'), findsOneWidget);
    expect(tester.getTopRight(find.text('DB 2024')).dx, greaterThan(800));
    expect(
        find.textContaining('Complete the following story with a suitable '
            'ending.',
            findRichText: true),
        findsOneWidget);
    expect(
        find.textContaining('Dhaka Board', findRichText: true), findsNothing);
    await tester.tap(find.byType(QuestionCard));
    await tester.pump();
    expect(Store.instance.selectedIds.contains('ba-make'), isTrue);
    await tester.tap(find.byType(QuestionCard));
    await tester.pump(const Duration(seconds: 1));
    expect(Store.instance.selectedIds.contains('ba-make'), isFalse);
  });

  test(
      'paper/PDF blocks: selection serial, heading marks 15 once, '
      'main গল্প শুধু, board main-এ একবার', () {
    final List<Question> qs = <Question>[
      q('ba-d', 'Q11 · Dialogue', 'Write a dialogue on a picnic.',
          board: '', year: ''),
      q('ba-s', 'Completing Story', dirtyStem),
    ];
    expect(paperTotalMarks(qs), 30);
    final List<PaperBlock> blocks = blocksOf(qs);
    final PaperBlock heading = blocks.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Complete the following'));
    expect(heading.text, '2. Complete the following story.');
    expect(heading.marks, '15');
    // Dialogue (15) + Story (15): প্রতি slot-এ একবার করে।
    expect(blocks.where((PaperBlock b) => b.marks == '15').length, 2);
    final PaperBlock main =
        blocks.firstWhere((PaperBlock b) => b.kind == 'main' && b.q.id == 'ba-s');
    expect(main.serialLabel, ' ');
    expect(main.hideBoardTag, isFalse);
    expect(paperSourceTag(main.q, PaperFormat()), 'DB 2024');
    expect(main.text, startsWith('Once there was a king.'));
    expect(main.text, isNot(contains('Complete the following')));
    expect(main.text, isNot(contains('Dhaka Board')));
    expect(main.text, isNot(contains('15')));
  });

  test('paper: দুটো story-তে marks/total একবারই 15', () {
    final List<Question> two = <Question>[
      q('ba-s1', 'Completing Story', dirtyStem),
      q('ba-s2', 'Completing Story',
          dirtyStem.replaceAll('king', 'farmer'),
          board: 'Rajshahi Board', year: '2023'),
    ];
    expect(paperTotalMarks(two), 15);
    final List<PaperBlock> blocks = blocksOf(two);
    expect(blocks.where((PaperBlock b) => b.marks == '15').length, 1);
    expect(
        blocks
            .where((PaperBlock b) => b.kind == 'main')
            .every((PaperBlock b) => b.serialLabel == ' '),
        isTrue);
  });

  testWidgets('paper widget: marks+board far right, একবার করে',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<PaperBlock> blocks = blocksOf(<Question>[
      q('ba-s3', 'Q10 · Completing Story', dirtyStem),
    ]);
    final List<PaperBlock> shown = blocks
        .where((PaperBlock b) =>
            b.kind == 'main' ||
            (b.kind == 'heading' && b.text.contains('Complete')))
        .toList();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final PaperBlock b in shown)
                paperBlockWidget(b, PaperFormat()),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('15'), findsOneWidget);
    expect(find.text('DB 2024'), findsOneWidget);
    expect(tester.getTopRight(find.text('15')).dx, greaterThan(300));
    expect(tester.getTopRight(find.text('DB 2024')).dx, greaterThan(300));
    expect(find.textContaining('Once there was a king', findRichText: true),
        findsOneWidget);
  });

  test('answer key: heading number/marks once + উত্তর', () {
    for (final bool answerOnly in <bool>[true, false]) {
      final List<PaperBlock> blocks = blocksOf(
          <Question>[q('ba-s4', 'Completing Story', dirtyStem)],
          withAnswers: true,
          answerOnly: answerOnly);
      final PaperBlock heading = blocks.firstWhere((PaperBlock b) =>
          b.kind == 'heading' && b.text.contains('Complete the following'));
      expect(heading.text, startsWith('1. Complete the following'),
          reason: 'answerOnly=$answerOnly');
      expect(heading.marks, '15');
      expect(blocks.where((PaperBlock b) => b.marks == '15').length, 1,
          reason: 'answerOnly=$answerOnly');
      final String answerAll = blocks
          .where((PaperBlock b) => b.kind == 'answer')
          .map((PaperBlock b) => b.text)
          .join(' ');
      expect(answerAll, contains('helped the poor'),
          reason: 'answerOnly=$answerOnly');
    }
  });
}
