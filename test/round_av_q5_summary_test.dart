import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

Map<dynamic, dynamic> pq(String section, String stem,
        {String type = 'short', String board = '', String year = ''}) =>
    <dynamic, dynamic>{
      'section': section,
      'type': type,
      'stem': stem,
      'options': const <String>[],
      'answer': 'x',
      if (board.isNotEmpty) 'board': board,
      if (year.isNotEmpty) 'year': year,
    };

Map<dynamic, dynamic> unseenPassage() => <dynamic, dynamic>{
      'id': 'unseen-av',
      'kind': 'unseen',
      'chapter': 'Unseen Passage',
      'title': 'A River Journey',
      'passage': 'An unseen passage about a river journey through '
          'villages, fields and small towns of Bangladesh.',
      'board': 'Dhaka Board',
      'year': '2024',
      'questions': <Map<dynamic, dynamic>>[
        // Pack order এলোমেলো: Summary আগে, Q3 মাঝে, Q4 শেষে।
        pq('Q5',
            'Write a summary of the passage. [Dhaka Board 2024]'),
        pq('Q3', 'Fill in each gap. Text (a) — (b) — end.'),
        pq('Q5', 'Read the following passage and write a summary of it.'),
        pq('Q4',
            'Complete the table below with information from the passage.\n'
            '| No. | Information |\n|---|---|\n| (i) | The river is ____ |',
            type: 'table'),
      ],
    };

Question q(String id, String chapter, String stem,
        {String type = 'short',
        String board = '',
        String year = '',
        String passageId = ''}) =>
    Question(
        id: id,
        classNo: 9,
        division: '',
        subject: 'English 1st Paper',
        chapter: chapter,
        type: type,
        stem: stem,
        options: const <String>[],
        answer: 'x',
        board: board,
        year: year,
        source: 'board',
        passageId: passageId);

List<PaperBlock> blocksOf(List<Question> qs) =>
    paperFlowPaginate(qs, PaperFormat())
        .expand((p) => p)
        .expand((c) => c)
        .toList();

void main() {
  test('build marker av', () {
    expect(kBuildMarker, 'build 2026.12.27-ax');
  });

  test('Q5 slot: marks 10 once, count 1, after Q4', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 1st Paper');
    final List<EnglishPatternSlot> q5 =
        slots.where((EnglishPatternSlot s) => s.q == 'Q5').toList();
    expect(q5.length, 1);
    expect(q5.first.marks, 10);
    expect(q5.first.count, 1);
    expect(slots.indexWhere((EnglishPatternSlot s) => s.q == 'Q4'),
        lessThan(slots.indexWhere((EnglishPatternSlot s) => s.q == 'Q5')));
    final List<String> unseen = passagePatternSlots(9, true);
    expect(unseen.indexOf('Q4 · Information Transfer'),
        lessThan(unseen.indexOf('Q5 · Summary')));
  });

  test('Standard select Unseen = Q4 whole + Q5 Summary only (no Q3)',
      () {
    final Map<dynamic, dynamic> p = unseenPassage();
    final (List<int> idx, bool info) = standardPassageSelectPlan(9, p);
    expect(info, isTrue);
    // শুধু প্রথম Summary; Q3 Gap Standard Unseen-এ নয়।
    expect(idx, <int>[0]);
    final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(p);
    expect(passageQuestionSlot(9, true, qs[idx.first]), 'Q5 · Summary');
  });

  testWidgets(
      'Practice/Make: Q5 heading marks 10 far right once, '
      'no pack-index number, board far right once',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: PassageReadingScreen(
        classNo: 9,
        subject: 'English 1st Paper',
        passage: unseenPassage(),
        makeMode: true,
      ),
    ));
    await tester.pump();
    expect(find.text('Q5 · Summary'), findsOneWidget);
    // Heading-এর ডানদিকে marks 10 একবারই (per-question নয়)।
    expect(find.text('10'), findsOneWidget);
    final double headingX = tester.getTopLeft(find.text('Q5 · Summary')).dx;
    final double marksX = tester.getTopRight(find.text('10')).dx;
    expect(marksX, greaterThan(headingX + 300));
    // Summary card-এ pack index (১./৩.) নয়।
    expect(find.text('১.'), findsNothing);
    expect(find.text('৩.'), findsNothing);
    // Board+year: passage chip-এ একবার + Summary card-এ
    // ডানদিকে একবার; stem-এর ভেতরে আবার নয়।
    expect(find.textContaining('[Dhaka Board 2024]'), findsNothing);
    final Finder summaryStem = find.textContaining(
        'Write a summary of the passage.',
        findRichText: true);
    expect(summaryStem, findsOneWidget);
    final Finder cardBoard = find.text('DB 2024');
    expect(cardBoard, findsWidgets);
    // Card-এর board stem-এর ডানদিকে বসা।
    bool farRight = false;
    for (int i = 0; i < cardBoard.evaluate().length; i++) {
      if (tester.getTopRight(cardBoard.at(i)).dx >
          tester.getTopLeft(summaryStem).dx + 300) {
        farRight = true;
      }
    }
    expect(farRight, isTrue);
    // Q4 heading Q5-এর আগে।
    expect(tester.getTopLeft(find.textContaining('Q4 · Information')).dy,
        lessThan(tester.getTopLeft(find.text('Q5 · Summary')).dy));
  });

  test('paper: Q4 before Q5 same passage even if Q5 selected first, '
      'numbering in that order', () {
    final List<PaperBlock> blocks = blocksOf(<Question>[
      q('sum1', 'Q5 · Summary',
          'Read the following passage and write a summary of it.',
          board: 'Dhaka Board', year: '2024', passageId: 'p1'),
      q('info1', 'Q4 · Information Transfer',
          'Complete the table below with information from the passage.\n'
          '| No. | Information |\n|---|---|\n| (i) | a ____ |',
          type: 'table', board: 'Dhaka Board', year: '2024',
          passageId: 'p1'),
    ]);
    final List<PaperBlock> headings =
        blocks.where((PaperBlock b) => b.kind == 'heading').toList();
    final List<String> slotHeadings = headings
        .map((PaperBlock b) => b.text)
        .where((String t) => RegExp(r'^[12]\.').hasMatch(t))
        .toList();
    expect(slotHeadings.length, 2);
    expect(slotHeadings[0], startsWith('1. Complete the table'));
    expect(slotHeadings[1], startsWith('2. Read the following passage'));
    expect(headings.where((PaperBlock b) => b.marks == '5').length, 1);
    expect(headings.where((PaperBlock b) => b.marks == '10').length, 1);
  });

  test('paper/PDF: Summary instruction+number once, marks 10 heading, '
      'board tag once on heading, no per-question marks', () {
    final List<Question> qs = <Question>[
      q('sum1', 'Q5 · Summary',
          'Write a summary of the passage. [Dhaka Board 2024]',
          board: 'Dhaka Board', year: '2024', passageId: 'p1'),
    ];
    expect(paperTotalMarks(qs), 10);
    final List<PaperBlock> blocks = blocksOf(qs);
    final List<PaperBlock> headings =
        blocks.where((PaperBlock b) => b.kind == 'heading').toList();
    final PaperBlock summaryHeading = headings
        .firstWhere((PaperBlock b) => b.text.contains('summary'));
    expect(summaryHeading.text, startsWith('1. '));
    expect(summaryHeading.marks, '10');
    expect(summaryHeading.boardTag, 'DB 2024');
    // Instruction দ্বিতীয়বার main block-এ নয়, নম্বরও নয়।
    final String all = blocks.map((PaperBlock b) => b.text).join('\n');
    expect('summary of it'.allMatches(all).length, 1);
    expect(all, isNot(contains('Write a summary of the passage.')));
    expect(blocks.where((PaperBlock b) => b.kind == 'main'), isEmpty);
  });

  test('paper: two Summary items, heading marks 10 and total once', () {
    final List<Question> qs = <Question>[
      q('sum1', 'Q5 · Summary', 'Write a summary of the passage.',
          board: 'Dhaka Board', year: '2024', passageId: 'p1'),
      q('sum2', 'Q5 · Summary',
          'Read the following passage and write a summary of it.',
          board: 'Rajshahi Board', year: '2023', passageId: 'p1'),
    ];
    expect(paperTotalMarks(qs), 10);
    final List<PaperBlock> blocks = blocksOf(qs);
    expect(
        blocks
            .where((PaperBlock b) => b.kind == 'heading' && b.marks == '10')
            .length,
        1);
  });

  group('Q4 Information Transfer multi-column tables', () {
    const Map<int, String> tables = <int, String>{
      3: 'Complete the table below with information from the passage.\n'
          '| Who | What | When |\n|---|---|---|\n'
          '| (i) Salman Khan | founded Khan Academy | (i) ____ |\n'
          '| (ii) ____ | recognised Khan | 2012 |',
      4: 'Complete the table below with information from the passage.\n'
          '| No. | Name | Event | Year |\n|---|---|---|---|\n'
          '| (i) | Salman Khan | founded Khan Academy | (i) ____ |\n'
          '| (ii) | Time magazine | recognised Khan | (ii) ____ |',
      5: 'Complete the table below with information from the passage.\n'
          '| No. | Who | What | When | Where |\n'
          '|---|---|---|---|---|\n'
          '| (i) | Salman Khan | founded Khan Academy | (i) ____ | online |\n'
          '| (ii) | ____ | recognised Khan | 2012 | (ii) ____ |',
    };

    test('3/4/5 columns parse intact, no dropped/flattened cells', () {
      tables.forEach((int cols, String stem) {
        final PipeTable? t = parsePipeTable(stem);
        expect(t, isNotNull, reason: '$cols cols');
        expect(t!.rows.length, 3, reason: '$cols cols rows');
        expect(t.rows.every((List<String> r) => r.length == cols), isTrue,
            reason: '$cols cols every row');
        expect(t.rows.expand((List<String> r) => r).any(
            (String c) => c.contains('|')), isFalse,
            reason: '$cols cols no merged cell');
      });
      expect(parsePipeTable(tables[5]!)!.rows.first,
          <String>['No.', 'Who', 'What', 'When', 'Where']);
      // Semicolon database রূপেও ৪ কলাম হুবহু।
      final PipeTable? semi = parsePipeTable(
          'Complete the table below. No. | Name | Event | Year; '
          '(i) | Salman Khan | founded Khan Academy | ____; '
          '(ii) | Time magazine | recognised Khan | ____');
      expect(semi, isNotNull);
      expect(semi!.rows.every((List<String> r) => r.length == 4), isTrue);
      // Ragged সারি (শেষ cell ফাঁকা/বাদ) হলেও টেবিল ভাঙবে না,
      // কলাম flatten হবে না — ফাঁকা cell দিয়ে পূরণ।
      final PipeTable? raggedSemi = parsePipeTable(
          'Complete the table below. No. | Name | Event | Year; '
          '(i) | Salman Khan | founded Khan Academy; '
          '(ii) | Time magazine | recognised Khan | 2012');
      expect(raggedSemi, isNotNull);
      expect(raggedSemi!.rows.length, 3);
      expect(
          raggedSemi.rows.every((List<String> r) => r.length == 4), isTrue);
      expect(raggedSemi.rows[1].last, '');
      // Header-এ একটা cell বাদ থাকলেও data-র ৫ কলামই থাকবে,
      // শেষ cell-এ ' | ' জুড়ে flatten নয়।
      final PipeTable? shortHeader = parsePipeTable(
          '| No. | Who | What | When |\n|---|---|---|---|\n'
          '| (i) | Salman Khan | founded Khan Academy | ____ | online |\n'
          '| (ii) | Time magazine | recognised Khan | 2012 | print |');
      expect(shortHeader, isNotNull);
      expect(shortHeader!.rows.every((List<String> r) => r.length == 5),
          isTrue);
      expect(shortHeader.rows[1].last, 'online');
      expect(
          shortHeader.rows
              .expand((List<String> r) => r)
              .any((String c) => c.contains('|')),
          isFalse);
      // Sample-এও ragged ৪-কলাম টেবিল flatten নয়।
      final List<SampleBlock> sample = parseSampleBlocks(
          '| No. | Name | Event | Year |\n|---|---|---|---|\n'
          '| (i) | Salman Khan | founded Khan Academy |\n'
          '| (ii) | Time magazine | recognised Khan | 2012 |');
      final List<List<String>>? sampleRows = sample
          .firstWhere((SampleBlock b) => b.rows != null,
              orElse: () => const SampleBlock(''))
          .rows;
      expect(sampleRows, isNotNull);
      expect(sampleRows!.every((List<String> r) => r.length == 4), isTrue);
    });

    testWidgets('Practice/Make + paper widget: 3/4/5 col grid fits width',
        (WidgetTester tester) async {
      for (final MapEntry<int, String> e in tables.entries) {
        // Practice/Make card-এর MathText (phone width)।
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: MathText(e.value,
                  style: const TextStyle(fontSize: 15.5)),
            ),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull,
            reason: '${e.key} cols practice overflow');
        Table table = tester.widget<Table>(find.byType(Table));
        expect(table.columnWidths!.length, e.key,
            reason: '${e.key} cols practice grid');
        expect(tester.getSize(find.byType(Table)).width,
            lessThanOrEqualTo(360),
            reason: '${e.key} cols fits phone width');
        // Paper/PDF block widget (paper column width)।
        final List<PaperBlock> blocks = blocksOf(<Question>[
          q('info${e.key}', 'Q4 · Information Transfer', e.value,
              type: 'table',
              board: 'Dhaka Board',
              year: '2024',
              passageId: 'p1'),
        ]);
        final PaperBlock main =
            blocks.firstWhere((PaperBlock b) => b.kind == 'main');
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              child: paperBlockWidget(main, PaperFormat()),
            ),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull,
            reason: '${e.key} cols paper overflow');
        table = tester.widget<Table>(find.byType(Table));
        expect(table.columnWidths!.length, e.key,
            reason: '${e.key} cols paper grid');
        expect(tester.getSize(find.byType(Table)).width,
            lessThanOrEqualTo(340),
            reason: '${e.key} cols fits paper column');
      }
    });

    testWidgets('Unseen passage screen: 5-col Q4 table whole, Q5 after',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 3400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Map<dynamic, dynamic> p = unseenPassage();
      (p['questions'] as List<Map<dynamic, dynamic>>)[3] =
          pq('Q4', tables[5]!, type: 'table');
      await tester.pumpWidget(MaterialApp(
        home: PassageReadingScreen(
          classNo: 9,
          subject: 'English 1st Paper',
          passage: p,
          makeMode: true,
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final Table table = tester.widget<Table>(find.byType(Table));
      expect(table.columnWidths!.length, 5);
      for (final String head in <String>[
        'No.',
        'Who',
        'What',
        'When',
        'Where'
      ]) {
        expect(find.text(head), findsOneWidget, reason: head);
      }
    });
  });
}
