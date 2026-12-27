import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC board রূপ (akter, 2026-12-27-ax Q7): instruction-এর
// সঙ্গে marks (1×8=8) আর board+year stem-এ জোড়া, item
// কিছু এক লাইনে চাপা — card/paper-এ marks শুধু heading-এ
// একবার ডানদিকে, board+year ডানদিকে একবার, (a)–(j)
// প্রতিটা আলাদা লাইনে, double numbering নয়।
const String dirtyStem =
    '7. Put the following parts of the story in correct order to make '
    'the whole story. Only the corresponding numbers of the sentences '
    'need to be written: 1×8=8 [Dhaka Board 2024]\n'
    '(a) He was born in a poor family. (b) He went to London.\n'
    '(c) Penicillin is the life-saving medicine. (d) He was the '
    'seventh brother.\n'
    '(e) He was never absent from school. (f) He studied medicine.\n'
    '(g) He discovered penicillin. (h) He was a regular student.\n'
    '(i) He got the Nobel Prize. (j) He died in old age.';

const String answerText = 'Correct order: c-g-a-d-h-e-b-f-i-j\n'
    'Penicillin is the life-saving medicine. He discovered '
    'penicillin and the whole arranged passage follows here.';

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

List<String> itemLines(String text) => text
    .split('\n')
    .where((String l) => RegExp(r'^\([a-j]\)\s').hasMatch(l.trim()))
    .toList();

void main() {
  test('build marker ax', () {
    expect(kBuildMarker, 'build 2026.12.27-ax');
  });

  test('Q7 slot: marks 8, count 1, canonical instruction', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 1st Paper');
    final EnglishPatternSlot q7 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q7');
    expect(q7.label, 'Rearranging');
    expect(q7.marks, 8);
    expect(q7.count, 1);
    expect(q7.instruction,
        'Rearrange the following sentences in a coherent order.');
    // Q6 Matching / Q8 Poems আগের মতোই (regression নয়)।
    expect(
        slots
            .where((EnglishPatternSlot s) =>
                <String>['Q6', 'Q7', 'Q8'].contains(s.q))
            .map((EnglishPatternSlot s) => s.marks)
            .toList(),
        <double>[5, 8, 10]);
  });

  test('normalize: no number/marks/board prefix, a-j own lines', () {
    for (final String stem in <String>[
      dirtyStem,
      '8 Rearrange the following sentences in a coherent order. '
          'Dhaka Board 2024 (a) One came. (b) Two went. (c) Three '
          'stayed. (d) Four left.',
      'Q7 · Rearranging [8]\nRearrange the following sentences in a '
          'coherent order. [8]\n(a) One came. (b) Two went. '
          '(c) Three stayed. (d) Four left.',
    ]) {
      final String clean = normalizeEnglishStem(stem,
          subject: 'English 1st Paper', chapter: 'Rearranging');
      expect(clean, isNot(contains('1×8')), reason: stem);
      expect(clean, isNot(contains('Dhaka Board')), reason: stem);
      expect(clean, isNot(contains('[8]')), reason: stem);
      expect(clean, isNot(startsWith('7.')), reason: stem);
      expect(clean, isNot(startsWith('8 ')), reason: stem);
      expect(clean, isNot(startsWith('Q7')), reason: stem);
    }
    final String clean = normalizeEnglishStem(dirtyStem,
        subject: 'English 1st Paper', chapter: 'Rearranging');
    expect(clean, startsWith('Put the following parts'));
    final List<String> items = itemLines(clean);
    expect(items.length, 10);
    for (int i = 0; i < 10; i++) {
      expect(items[i], startsWith('(${String.fromCharCode(97 + i)})'));
    }
    // Instruction ছাড়া stem শুধু item-ই থাকে (Practice
    // header/paper heading canonical instruction বসায়)।
    final String bare = normalizeEnglishStem(
        '(a) One came. (b) Two went. (c) Three stayed. (d) Four left.',
        subject: 'English 1st Paper',
        chapter: 'Rearranging');
    expect(bare, startsWith('(a)'));
    expect(itemLines(bare).length, 4);
    // a. b. c. রূপও প্রতিটা আলাদা লাইনে।
    final String dotted = normalizeEnglishStem(
        'Rearrange the following sentences in a coherent order. '
        'a. One came. b. Two went. c. Three stayed. d. Four left.',
        subject: 'English 1st Paper',
        chapter: 'Rearranging');
    expect(
        dotted
            .split('\n')
            .where((String l) => RegExp(r'^[a-d]\.\s').hasMatch(l.trim()))
            .length,
        4);
  });

  test('answer order only: Correct order form, passage বাদ', () {
    expect(rearrangeOrderOnly('Rearranging', dirtyStem, answerText),
        'c-g-a-d-h-e-b-f-i-j');
    expect(
        rearrangeOrderOnly('Rearranging Sentences', '',
            'The correct order is (c) → (a) → (b). Passage here.'),
        'c-a-b');
    expect(
        rearrangeOrderOnly(
            'Part B: Rearranging Sentences', '', 'সঠিক ক্রম: iv-vii-v\nText'),
        'iv-vii-v');
    // Grammar rearranging words ছোঁয়া নয়।
    expect(
        rearrangeOrderOnly('Grammar: Rearranging Words', '',
            'Correct order: a cat is on a mat.'),
        'Correct order: a cat is on a mat.');
    // Order display: বড় arrow রূপ।
    expect(
        formatAnswerSteps('উত্তর: c-g-a-d'), contains('c  →  g  →  a  →  d'));
  });

  testWidgets(
      'Practice: heading marks 8 far right once, card a-j lines, '
      'board far right once, answer order arrows', (WidgetTester tester) async {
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
                instructionHeaderCard(
                    'Rearrange the following sentences in a coherent '
                    'order.',
                    marks: '8'),
                QuestionCard(
                    question: q('ax-practice', 'Rearranging', dirtyStem),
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
    expect(find.text('8'), findsOneWidget);
    expect(tester.getTopRight(find.text('8')).dx, greaterThan(800));
    expect(find.text('DB 2024'), findsOneWidget);
    expect(tester.getTopRight(find.text('DB 2024')).dx, greaterThan(800));
    expect(
        find.textContaining('Dhaka Board', findRichText: true), findsNothing);
    expect(find.textContaining('1×8', findRichText: true), findsNothing);
    expect(find.textContaining('Put the following', findRichText: true),
        findsNothing);
    for (final String label in <String>['(a)', '(e)', '(j)']) {
      expect(find.textContaining(label, findRichText: true), findsOneWidget);
    }
    // উত্তর: শুধু order, arrow রূপে; সাজানো passage নয়।
    await tester.tap(find.byType(TextButton).first);
    await tester.pump();
    expect(find.textContaining('→', findRichText: true), findsOneWidget);
    expect(find.textContaining('whole arranged passage', findRichText: true),
        findsNothing);
  });

  testWidgets('Make: instruction+board once, no marks, one select',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Store.instance.deselect('ax-make');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: 860,
            child: QuestionCard(
                question: q('ax-make', 'Rearranging (Q.7)', dirtyStem),
                number: 3,
                selectable: true),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('8'), findsNothing);
    expect(find.text('DB 2024'), findsOneWidget);
    expect(find.textContaining('Put the following parts', findRichText: true),
        findsOneWidget);
    expect(find.textContaining('1×8', findRichText: true), findsNothing);
    await tester.tap(find.byType(QuestionCard));
    await tester.pump();
    expect(Store.instance.selectedIds.contains('ax-make'), isTrue);
    await tester.tap(find.byType(QuestionCard));
    await tester.pump(const Duration(seconds: 1));
    expect(Store.instance.selectedIds.contains('ax-make'), isFalse);
  });

  test(
      'paper: selection-order numbering, heading marks/board once, '
      'a-j main only, no duplicate number', () {
    final List<Question> qs = <Question>[
      q('ax-d', 'Q11 · Dialogue', 'Write a dialogue on a picnic.',
          board: '', year: ''),
      q('ax-r', 'Rearranging', dirtyStem),
    ];
    expect(paperTotalMarks(qs), 23);
    final List<PaperBlock> blocks = blocksOf(qs);
    final PaperBlock heading = blocks.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Rearrange the following'));
    expect(heading.text, startsWith('2. Rearrange the following'));
    expect(heading.marks, '8');
    expect(heading.boardTag, 'DB 2024');
    expect(blocks.where((PaperBlock b) => b.marks == '8').length, 1);
    final PaperBlock main = blocks
        .firstWhere((PaperBlock b) => b.kind == 'main' && b.q.id == 'ax-r');
    expect(main.serialLabel, ' ');
    expect(main.hideBoardTag, isTrue);
    expect(main.text, startsWith('(a)'));
    expect(itemLines(main.text).length, 10);
    expect(main.text, isNot(contains('Put the following')));
    expect(main.text, isNot(contains('Dhaka Board')));
    expect(main.text, isNot(contains('1×8')));
    expect(heading.groupKey, isNotEmpty);
    expect(main.groupKey, heading.groupKey);
    // Column split-এ item লাইন ভাঙে না, newline হারায় না।
    final (PaperBlock, PaperBlock)? split =
        paperSplitBlock(main, 130, PaperFormat());
    expect(split, isNotNull);
    expect(itemLines(split!.$1.text).length, greaterThan(0));
    expect(
        itemLines(split.$1.text).length + itemLines(split.$2.text).length, 10);
    expect(split.$2.text, startsWith('('));
  });

  testWidgets('paper widget: board+marks far right, a-j lines fit',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<PaperBlock> blocks = blocksOf(<Question>[
      q('ax-r2', 'Q7 · Rearranging', dirtyStem),
    ]);
    final List<PaperBlock> shown = blocks
        .where((PaperBlock b) =>
            b.kind == 'main' ||
            (b.kind == 'heading' && b.text.contains('Rearrange')))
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
    expect(find.text('DB 2024'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    final double boardX = tester.getTopRight(find.text('DB 2024')).dx;
    final double marksX = tester.getTopRight(find.text('8')).dx;
    expect(boardX, greaterThan(200));
    expect(marksX, greaterThan(boardX));
    expect(marksX, lessThanOrEqualTo(340));
    expect(
        find.textContaining('(j) He died', findRichText: true), findsOneWidget);
  });

  test('paper: two Rearranging marks once; duplicate stem one main', () {
    final List<Question> two = <Question>[
      q('ax-r3', 'Rearranging', dirtyStem),
      q('ax-r4', 'Rearranging', dirtyStem.replaceAll('Penicillin', 'Insulin'),
          board: 'Rajshahi Board', year: '2023'),
    ];
    expect(paperTotalMarks(two), 8);
    final List<PaperBlock> blocks = blocksOf(two);
    expect(blocks.where((PaperBlock b) => b.marks == '8').length, 1);
    expect(
        blocks
            .where((PaperBlock b) => b.kind == 'main')
            .every((PaperBlock b) => b.serialLabel == ' '),
        isTrue);
    final List<PaperBlock> dup = blocksOf(<Question>[
      q('ax-r5', 'Rearranging', dirtyStem),
      q('ax-r6', 'Rearranging', dirtyStem),
    ]);
    expect(dup.where((PaperBlock b) => b.kind == 'main').length, 1);
  });

  test('answer key: heading number/marks/board once + order only', () {
    for (final bool answerOnly in <bool>[true, false]) {
      final List<PaperBlock> blocks = blocksOf(
          <Question>[q('ax-r7', 'Rearranging', dirtyStem)],
          withAnswers: true, answerOnly: answerOnly);
      final PaperBlock heading = blocks.firstWhere((PaperBlock b) =>
          b.kind == 'heading' && b.text.contains('Rearrange the following'));
      expect(heading.text, startsWith('1. Rearrange the following'),
          reason: 'answerOnly=$answerOnly');
      expect(heading.marks, '8');
      expect(heading.boardTag, 'DB 2024');
      final List<PaperBlock> answers =
          blocks.where((PaperBlock b) => b.kind == 'answer').toList();
      expect(answers, isNotEmpty, reason: 'answerOnly=$answerOnly');
      final String answerAll = answers.map((PaperBlock b) => b.text).join(' ');
      expect(answerAll, contains('→'), reason: 'answerOnly=$answerOnly');
      expect(answerAll, isNot(contains('whole arranged passage')),
          reason: 'answerOnly=$answerOnly');
      expect(answerAll, isNot(contains('Correct order')),
          reason: 'answerOnly=$answerOnly');
    }
  });

  test('flattened a-j formatting: each item own line everywhere', () {
    const String flat = 'Rearrange the following sentences. '
        '(a) One came. (b) Two went. (c) Three stayed. '
        '(d) Four left. (e) Five returned. (f) Six waited. '
        '(g) Seven called. (h) Eight answered. (i) Nine smiled. '
        '(j) Ten slept.';
    final List<String> lines = formatCqStem(flat).split('\n');
    expect(itemLines(lines.join('\n')).length, 10);
  });
}
