import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

const String dirtyStem =
    '6. Match the parts of sentences given in columns A, B and C '
    'to write five complete sentences. (1 × 5 = 5) [Dhaka Board 2024]\n'
    'Column A:\n'
    '(a) Independence\n'
    '(b) No nation\n'
    '(c) Our War of Independence\n'
    '(d) People from all walks of life\n'
    '(e) They\n'
    'Column B:\n'
    '(i) fought\n'
    '(ii) joined\n'
    '(iii) can achieve\n'
    '(iv) took\n'
    '(v) is\n'
    'Column C:\n'
    '(i) place in 1971.\n'
    '(ii) face to face with the enemies.\n'
    '(iii) the birth right of a man.\n'
    '(iv) the war.\n'
    '(v) it without struggle.';

const String answerText =
    '(a+v+iii) Independence is the birth right of a man.\n'
    '(b+iii+v) No nation can achieve it without struggle.\n'
    '(c+iv+i) Our War of Independence took place in 1971.\n'
    '(d+ii+iv) People from all walks of life joined the war.\n'
    '(e+i+ii) They fought face to face with the enemies.';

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
  test('build marker aw', () {
    expect(kBuildMarker, 'build 2026.12.27-ax');
  });

  test('Q6 slot: marks 5, count 1, whole table, board instruction', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 1st Paper');
    final EnglishPatternSlot q6 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q6');
    expect(q6.label, 'Matching');
    expect(q6.marks, 5);
    expect(q6.count, 1);
    expect(q6.wholeTable, isTrue);
    expect(
        q6.instruction,
        'Match the parts of sentences given in columns A, B and C '
        'to write five complete sentences.');
    // Q1–Q5 আগের মতোই (regression নয়)।
    expect(
        slots
            .where((EnglishPatternSlot s) =>
                <String>['Q1', 'Q2', 'Q3', 'Q4', 'Q5', 'Q6'].contains(s.q))
            .map((EnglishPatternSlot s) => s.marks)
            .toList(),
        <double>[7, 10, 5, 5, 10, 5]);
    // Class 6–8 Matching শুধু Column A/B।
    final EnglishPatternSlot c8 = englishPatternSlots(8, 'English 1st Paper')
        .firstWhere((EnglishPatternSlot s) => s.label == 'Matching');
    expect(c8.q, 'Q8');
    expect(c8.wholeTable, isTrue);
    expect(c8.instruction, contains('columns A and B'));
    expect(c8.instruction, isNot(contains('and C')));
  });

  test('normalize: no marks prefix/board in stem, table intact', () {
    for (final String stem in <String>[
      dirtyStem,
      '5 Match the parts of sentences given in columns A, B and C '
          'to write five complete sentences. Dhaka Board 2024\n'
          'Column A:\n(a) Independence\nColumn B:\n(i) fought\n'
          'Column C:\n(i) place in 1971.',
      'Q6 · Matching [5]\nMatch the parts of sentences given in '
          'columns A, B and C to write five complete sentences. [5]\n'
          'Column A:\n(a) Independence',
    ]) {
      final String clean = normalizeEnglishStem(stem,
          subject: 'English 1st Paper', chapter: 'Matching');
      expect(clean, startsWith('Match the parts'), reason: stem);
      expect(clean, isNot(contains('1 × 5')), reason: stem);
      expect(clean, isNot(contains('Dhaka Board')), reason: stem);
      expect(clean, isNot(contains('[5]')), reason: stem);
      expect(clean, contains('Column A:'), reason: stem);
    }
    final MatchingColumns m = parseMatchingColumns(normalizeEnglishStem(
        dirtyStem,
        subject: 'English 1st Paper',
        chapter: 'Matching'))!;
    expect(m.columns.length, 3);
    expect(m.columns.every((List<String> c) => c.length == 5), isTrue);
    expect(m.intro, isNot(contains('2024')));
  });

  test('flattened one-line matching parses 3 columns x 5 rows', () {
    const String flat =
        'Match the parts of sentences given in columns A, B and C to '
        'write five complete sentences. Column A: (a) Independence '
        '(b) No nation (c) Our War (d) People (e) They Column B: '
        '(i) fought (ii) joined (iii) can achieve (iv) took (v) is '
        'Column C: (i) place in 1971. (ii) face to face. '
        '(iii) the birth right. (iv) the war. (v) it without struggle.';
    final MatchingColumns m = parseMatchingColumns(flat)!;
    expect(m.headers, <String>['Column A', 'Column B', 'Column C']);
    expect(m.columns.length, 3);
    expect(m.columns.every((List<String> c) => c.length == 5), isTrue);
    expect(m.columns[0].first, '(a) Independence');
    expect(m.columns[1].last, '(v) is');
    expect(m.columns[2].last, '(v) it without struggle.');
  });

  test('row-major headings: wrapped cell does not shift rows', () {
    const String stem = 'Match the parts of sentences.\n'
        'Column A\nColumn B\nColumn C\n'
        '(a) Independence\n(v) is\n(iii) the birth right\n'
        'of a man.\n'
        '(b) No nation\n(iii) can achieve\n(v) it without struggle.\n'
        '(c) Our War\n(iv) took\n(i) place in 1971.';
    final MatchingColumns m = parseMatchingColumns(stem)!;
    expect(m.columns.length, 3);
    expect(m.columns.every((List<String> c) => c.length == 3), isTrue);
    expect(m.columns[2].first, '(iii) the birth right of a man.');
    expect(m.columns[0][1], '(b) No nation');
  });

  test('pipe matching without header gets Column A/B/C header', () {
    const String stem =
        'Match the parts of sentences given in columns A, B and C '
        'to write five complete sentences.\n'
        '| (a) Independence | (v) is | (iii) the birth right. |\n'
        '| (b) No nation | (iii) can achieve | (v) it. |';
    final String clean = normalizeEnglishStem(stem,
        subject: 'English 1st Paper', chapter: 'Matching');
    final PipeTable t = parsePipeTable(clean)!;
    expect(t.header, isTrue);
    expect(t.rows.first, <String>['Column A', 'Column B', 'Column C']);
    expect(t.rows.length, 3);
    expect(t.rows.every((List<String> r) => r.length == 3), isTrue);
  });

  testWidgets(
      'Practice: heading marks 5 far right once, card table 3-col, '
      'board far right once, answer key opens',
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
              instructionHeaderCard(
                  'Match the parts of sentences given in columns A, B '
                  'and C to write five complete sentences.',
                  marks: '5'),
              QuestionCard(
                  question: q('aw-practice', 'Matching', dirtyStem),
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
    // Marks শুধু heading-এ একবার, একদম ডানে।
    expect(find.text('5'), findsOneWidget);
    expect(tester.getTopRight(find.text('5')).dx, greaterThan(800));
    // Board+year card-এ ডানদিকে একবারই, stem-এ আবার নয়।
    expect(find.text('DB 2024'), findsOneWidget);
    expect(tester.getTopRight(find.text('DB 2024')).dx, greaterThan(800));
    expect(find.textContaining('Dhaka Board', findRichText: true),
        findsNothing);
    expect(find.textContaining('1 × 5', findRichText: true), findsNothing);
    // আসল ৩-কলাম টেবিল: header + ৫ row, প্রতি row-তে ৩ cell।
    final Table table = tester.widget<Table>(find.byType(Table));
    expect(table.children.length, 6);
    expect(
        table.children.every((TableRow r) => r.children.length == 3), isTrue);
    expect(find.text('Column A'), findsOneWidget);
    expect(find.text('Column B'), findsOneWidget);
    expect(find.text('Column C'), findsOneWidget);
    // উত্তর: tap-এ পুরো answer key (৫টা বাক্য)।
    await tester.tap(find.byType(TextButton).first);
    await tester.pump();
    expect(
        find.textContaining('Independence is the birth right',
            findRichText: true),
        findsOneWidget);
    expect(
        find.textContaining('fought face to face', findRichText: true),
        findsOneWidget);
  });

  testWidgets(
      'Make: instruction+board once, no marks, whole table one select',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Store.instance.deselect('aw-make');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: 860,
            child: QuestionCard(
              question: q('aw-make', 'Matching (Q.6)', dirtyStem),
              number: 3,
              selectable: true),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('5'), findsNothing);
    expect(find.text('DB 2024'), findsOneWidget);
    expect(
        find.textContaining('Match the parts of sentences',
            findRichText: true),
        findsOneWidget);
    final Table table = tester.widget<Table>(find.byType(Table));
    expect(table.children.length, 6);
    // পুরো টেবিল একটাই item: এক tap-এ একটাই id select।
    await tester.tap(find.byType(QuestionCard));
    await tester.pump();
    expect(Store.instance.selectedIds.contains('aw-make'), isTrue);
    expect(
        Store.instance
            .selectedIdsFor(9, 'English 1st Paper')
            .where((String id) => id == 'aw-make')
            .length,
        1);
    await tester.tap(find.byType(QuestionCard));
    await tester.pump(const Duration(seconds: 1));
    expect(Store.instance.selectedIds.contains('aw-make'), isFalse);
  });

  test('paper: selection-order numbering, heading marks/board once, '
      'main table only, no duplicate number', () {
    final List<Question> qs = <Question>[
      q('aw-d', 'Q11 · Dialogue', 'Write a dialogue on a picnic.',
          board: '', year: ''),
      q('aw-m', 'Matching', dirtyStem),
    ];
    expect(paperTotalMarks(qs), 20);
    final List<PaperBlock> blocks = blocksOf(qs);
    final PaperBlock heading = blocks.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Match the parts'));
    expect(heading.text, startsWith('2. Match the parts'));
    expect(heading.marks, '5');
    expect(heading.boardTag, 'DB 2024');
    expect(blocks.where((PaperBlock b) => b.marks == '5').length, 1);
    final PaperBlock main = blocks
        .firstWhere((PaperBlock b) => b.kind == 'main' && b.q.id == 'aw-m');
    expect(main.serialLabel, ' ');
    expect(main.hideBoardTag, isTrue);
    expect(main.text, startsWith('Column A:'));
    expect(main.text, isNot(contains('Match the parts')));
    expect(main.text, isNot(contains('Dhaka Board')));
    expect(main.text, isNot(contains('1 × 5')));
    // Heading + টেবিল এক group: column ভাঙলে একসঙ্গে যাবে।
    expect(heading.groupKey, isNotEmpty);
    expect(main.groupKey, heading.groupKey);
    // টেবিল শব্দ ধরে split হয় না।
    expect(paperSplitBlock(main, 40, PaperFormat()), isNull);
    final MatchingColumns m = parseMatchingColumns(main.text)!;
    expect(m.columns.length, 3);
    expect(m.columns.every((List<String> c) => c.length == 5), isTrue);
  });

  testWidgets('paper widget: board+marks far right, 3-col grid fits',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<PaperBlock> blocks = blocksOf(<Question>[
      q('aw-m2', 'Q6 · Matching', dirtyStem),
    ]);
    final List<PaperBlock> shown = blocks
        .where((PaperBlock b) =>
            b.kind == 'main' ||
            (b.kind == 'heading' && b.text.contains('Match')))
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
    expect(find.text('5'), findsOneWidget);
    final double boardX = tester.getTopRight(find.text('DB 2024')).dx;
    final double marksX = tester.getTopRight(find.text('5')).dx;
    expect(boardX, greaterThan(200));
    expect(marksX, greaterThan(boardX));
    expect(marksX, lessThanOrEqualTo(340));
    final Table table = tester.widget<Table>(find.byType(Table));
    expect(table.children.length, 6);
    expect(
        table.children.every((TableRow r) => r.children.length == 3), isTrue);
    expect(tester.getSize(find.byType(Table)).width, lessThanOrEqualTo(340));
  });

  test('paper: two Matching marks once; duplicate stem one table', () {
    final List<Question> two = <Question>[
      q('aw-m3', 'Matching', dirtyStem),
      q('aw-m4', 'Matching', dirtyStem.replaceAll('Independence', 'Freedom'),
          board: 'Rajshahi Board', year: '2023'),
    ];
    expect(paperTotalMarks(two), 5);
    final List<PaperBlock> blocks = blocksOf(two);
    expect(blocks.where((PaperBlock b) => b.marks == '5').length, 1);
    expect(
        blocks
            .where((PaperBlock b) => b.kind == 'main')
            .every((PaperBlock b) => b.serialLabel == ' '),
        isTrue);
    final List<PaperBlock> dup = blocksOf(<Question>[
      q('aw-m5', 'Matching', dirtyStem),
      q('aw-m6', 'Matching', dirtyStem),
    ]);
    expect(dup.where((PaperBlock b) => b.kind == 'main').length, 1);
  });

  test('answer key: heading number/marks/board once + full answer', () {
    for (final bool answerOnly in <bool>[true, false]) {
      final List<PaperBlock> blocks = blocksOf(
          <Question>[q('aw-m7', 'Matching', dirtyStem)],
          withAnswers: true,
          answerOnly: answerOnly);
      final PaperBlock heading = blocks.firstWhere((PaperBlock b) =>
          b.kind == 'heading' && b.text.contains('Match the parts'));
      expect(heading.text, startsWith('1. Match the parts'),
          reason: 'answerOnly=$answerOnly');
      expect(heading.marks, '5');
      expect(heading.boardTag, 'DB 2024');
      final List<PaperBlock> answers =
          blocks.where((PaperBlock b) => b.kind == 'answer').toList();
      expect(answers, isNotEmpty, reason: 'answerOnly=$answerOnly');
      final String answerAll =
          answers.map((PaperBlock b) => b.text).join(' ');
      for (final String part in <String>[
        '(a+v+iii)',
        '(b+iii+v)',
        '(c+iv+i)',
        '(d+ii+iv)',
        '(e+i+ii)',
      ]) {
        expect(answerAll, contains(part),
            reason: 'answerOnly=$answerOnly $part');
      }
    }
  });

  test('sample: matching column-major becomes 3-col table rows', () {
    final List<SampleBlock> sample = parseSampleBlocks(
        '6. Match the parts of sentences given in columns A, B and C '
        'to write five complete sentences. 1x5=5\n$dirtyStem');
    final List<List<String>>? rows = sample
        .firstWhere((SampleBlock b) => b.rows != null,
            orElse: () => const SampleBlock(''))
        .rows;
    expect(rows, isNotNull);
    expect(rows!.first, <String>['Column A', 'Column B', 'Column C']);
    expect(rows.length, 6);
    expect(rows.every((List<String> r) => r.length == 3), isTrue);
  });

  test('Q3/Q4/Q5 paper regression: marks/board/numbering intact', () {
    final List<PaperBlock> q4 = blocksOf(<Question>[
      q('aw-q4', 'Q4 · Information Transfer',
          'Complete the table below with information from the passage.\n'
          '| No. | Information |\n|---|---|\n| (i) | a ____ |'),
    ]);
    final PaperBlock h4 = q4.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Complete the table'));
    expect(h4.marks, '5');
    expect(h4.boardTag, 'DB 2024');
    final List<PaperBlock> q5 = blocksOf(<Question>[
      q('aw-q5', 'Q5 · Summary',
          'Write a summary of the passage. [Dhaka Board 2024]'),
    ]);
    final PaperBlock h5 = q5.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('summary'));
    expect(h5.marks, '10');
    expect(h5.boardTag, 'DB 2024');
    expect(q5.where((PaperBlock b) => b.kind == 'main'), isEmpty);
  });
}
