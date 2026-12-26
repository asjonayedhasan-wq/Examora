// Round -ao (akter, 2026-12-26): English Writing /
// Rearrange / Information Transfer audit code fix।
// Writing: Completing Story যেন Q9 E-mail-এ না যায়,
// Class 7/8 Letter/Composition আসল Q7/Q8 chapter,
// পুরোনো chapter নামের slot alias, paragraph
// sub-question-এর সব রূপ বাদ। Rearrange: roman label
// আলাদা লাইন, নতুন trigger, chapter ভুল থাকলেও stem
// দেখে answer order-only। Information Transfer: প্রতি
// type:table item আলাদা whole question (stem হুবহু),
// legacy short row sourceLabel group, 7 column পর্যন্ত
// pipe table, board instruction একবারই।
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

EnglishTopic topicOf(int classNo, String subject, String title) {
  for (final EnglishSection section in englishSectionsFor(classNo, subject)) {
    for (final EnglishTopic topic in section.topics) {
      if (topic.title == title) return topic;
    }
  }
  throw StateError('topic not found: $title');
}

Map<dynamic, dynamic> tablePassage() => <dynamic, dynamic>{
      'id': 'p-info',
      'kind': 'unseen',
      'passage': 'Salman Khan was born in 1976 in Louisiana.',
      'questions': <Map<dynamic, dynamic>>[
        <String, dynamic>{
          'id': 'info-table-1',
          'section': 'Q4',
          'type': 'table',
          'sourceLabel': 'Model Test 01, Q4 (unseen)',
          'stem': 'Complete the table below with information from the '
              'passage.\n| Who/What | Event | When |\n|---|---|---|\n'
              '| Salman Khan | was born | (i) ____ |\n'
              '| He | joined YouTube | (ii) ____ |',
          'answer': '(i) 1976\n(ii) 2006',
        },
        <String, dynamic>{
          'id': 'info-table-2',
          'section': 'Q4',
          'type': 'table',
          'sourceLabel': 'Model Test 02, Q4 (unseen) · Or-i',
          'stem': 'Complete the table below with information from the '
              'passage.\n| No. | Information |\n|---|---|\n'
              '| (i) | Khan was born in ____ |\n'
              '| (ii) | His father was from ____ |',
          'answer': '(i) Louisiana\n(ii) Barishal',
        },
        <String, dynamic>{
          'id': 'summary-1',
          'section': 'Q5',
          'type': 'short',
          'stem': 'Write a summary of the above passage.',
          'answer': 'Summary answer.',
        },
      ],
    };

void main() {
  group('Writing topic chapter resolution', () {
    test('HSC Completing Story never resolves to Q9 E-mail', () {
      final EnglishTopic topic =
          topicOf(11, 'English 1st Paper', 'Completing Story');
      expect(
        resolveEnglishTopicChapter(topic, <String>[
          'Q9: E-mail Writing',
          'Completing a Story (Part C)',
        ]),
        'Completing a Story (Part C)',
      );
      // আসল chapter না থাকলে সৎ খালি নামই — Q9/Stories নয়।
      expect(
        resolveEnglishTopicChapter(topic, <String>[
          'Q9: E-mail Writing',
          'Stories (Q.9)',
        ]),
        'Completing Story',
      );
    });

    test('SSC Stories topic still finds Stories (Q.9)', () {
      final EnglishTopic topic = topicOf(
          9, 'English 1st Paper', 'Answering Questions from Stories');
      expect(resolveEnglishTopicChapter(topic, <String>['Stories (Q.9)']),
          'Stories (Q.9)');
    });

    test('Class 7/8 Letter topic chapter is the stored Q7 chapter', () {
      for (final int c in <int>[7, 8]) {
        final EnglishTopic topic =
            topicOf(c, 'English 2nd Paper', 'Letter / Application / E-mail');
        expect(topic.chapterFilter, 'Letter/Application/Email (Q7)');
        expect(
          resolveEnglishTopicChapter(topic, <String>[
            'Unit 19: Letter Writing',
            'Letter writing',
            'Letter/Application/Email (Q7)',
          ]),
          'Letter/Application/Email (Q7)',
        );
      }
    });

    test('Class 7 Composition (Q8), Class 8 Short Composition (Q8)', () {
      final EnglishTopic c7 =
          topicOf(7, 'English 2nd Paper', 'Composition');
      final EnglishTopic c8 =
          topicOf(8, 'English 2nd Paper', 'Composition');
      expect(c7.chapterFilter, 'Composition (Q8)');
      expect(c8.chapterFilter, 'Short Composition (Q8)');
      expect(
        resolveEnglishTopicChapter(c8, <String>[
          'Developing Composition',
          'Short Composition (Q8)',
        ]),
        'Short Composition (Q8)',
      );
      expect(
        resolveEnglishTopicChapter(c7, <String>[
          'Developing Composition',
          'Composition (Q8)',
        ]),
        'Composition (Q8)',
      );
    });

    test('old chapter names map to their pattern slot', () {
      expect(
        englishPatternSlotFor(
                classNo: 11,
                subject: 'English 1st Paper',
                chapter: 'Completing a Story (Part C)')
            ?.q,
        'Q8',
      );
      expect(
        englishPatternSlotFor(
                classNo: 11,
                subject: 'English 1st Paper',
                chapter: 'Appreciating Short Story/Poem (Part C)')
            ?.q,
        'Q11',
      );
      expect(
        englishPatternSlotFor(
                classNo: 9,
                subject: 'English 1st Paper',
                chapter: 'Completing a Story (Part C)')
            ?.q,
        'Q10',
      );
    });
  });

  group('Paragraph sub-questions removed, topic kept', () {
    String norm(String stem) => normalizeEnglishStem(stem,
        subject: 'English 1st Paper', chapter: 'Paragraph');

    test('based on / basis of / answers to variants', () {
      expect(
        norm("Write a paragraph on 'Smartphone' based on the answers "
            'to the following questions:\n(a) What is it?\n(b) Uses?'),
        "Write a paragraph on 'Smartphone'.",
      );
      expect(
        norm('Write a paragraph on Digital Bangladesh on the basis of '
            'your answers to the following questions:\n(a) What?'),
        'Write a paragraph on Digital Bangladesh.',
      );
      expect(
        norm("Write a paragraph on 'Tree Plantation' by answers the "
            'following following questions:\n(a) Why?'),
        "Write a paragraph on 'Tree Plantation'.",
      );
    });

    test('answer-first variant keeps only the main question', () {
      expect(
        norm('Answer the following questions to write a paragraph on '
            "'A Rickshaw Puller':\n(a) Who is he?\n(b) How does he live?"),
        "Write a paragraph on 'A Rickshaw Puller'.",
      );
      expect(
        norm('Answer the following questions and write a paragraph '
            'about Load Shedding:\n(a) What is it?'),
        'Write a paragraph on Load Shedding.',
      );
    });
  });

  group('Rearrange roman labels and triggers', () {
    test('roman (i)-(x) items each on own line', () {
      const String stem = 'Put the following parts of the story in '
          'correct order: (i) He lost his father. (ii) He was fond '
          'of music. (iii) He spent his early life in hardship. '
          '(iv) He became famous. (v) He died in 1976.';
      final String out = normalizeEnglishStem(stem,
          subject: 'English 1st Paper', chapter: 'Letter');
      final List<String> lines = out.split('\n');
      expect(lines.length, 6);
      expect(lines[1], startsWith('(i)'));
      expect(lines[5], startsWith('(v)'));
    });

    test('sentences are jumbled trigger splits letter items', () {
      const String stem = 'The following sentences are jumbled. '
          '(a) He went home. (b) He was tired. (c) He slept.';
      final String out = normalizeEnglishStem(stem,
          subject: 'English 1st Paper', chapter: '');
      expect(out.split('\n').length, 4);
    });

    test('answer order-only detected from stem, not only chapter', () {
      expect(
        rearrangeOrderOnly(
            'Letter',
            'Rearrange the following sentences in a coherent order. '
                '(a) One. (b) Two. (c) Three.',
            'c-a-b. Three. One. Two.'),
        'c-a-b',
      );
      expect(
        rearrangeOrderOnly('Letter', 'Write a letter to your friend.',
            'c-a-b. Dear friend...'),
        'c-a-b. Dear friend...',
      );
      expect(
        rearrangeOrderOnly('Grammar',
            'Rearrange the following words to make sentences.',
            'c-a-b. A sentence.'),
        'c-a-b. A sentence.',
      );
    });
  });

  group('Information Transfer whole tables', () {
    test('each type:table item is a separate whole question', () {
      final Map<dynamic, dynamic> passage = tablePassage();
      final List<InformationTransferGroup> groups =
          informationTransferGroups(9, passage);
      expect(groups.length, 2);
      expect(groups[0].wholeId, endsWith('-information-transfer'));
      expect(groups[1].wholeId, 'info-table-2');
      // 2 টেবিল + 1 summary = 3 effective item।
      expect(passageEffectiveTotal(passage, 9), 3);
      expect(passageSelectedCount(passage, 9, <String>{groups[1].wholeId}), 1);
      expect(
          passageSelectedCount(
              passage, 9, <String>{groups[0].wholeId, groups[1].wholeId}),
          2);

      final List<Question> wholes =
          informationTransferWholeQuestions(passage, 9, 'English 1st Paper');
      expect(wholes.length, 2);
      // Stem হুবহু: pipe column অক্ষত, '/' দিয়ে বদল নয়।
      expect(wholes[0].stem, contains('| Who/What | Event | When |'));
      expect(wholes[0].stem, isNot(contains('Who/What / Event')));
      expect(wholes[1].stem, contains('| (i) | Khan was born in ____ |'));
      expect(wholes[0].answer, '(i) 1976\n(ii) 2006');
      expect(wholes[0].chapter, contains('Information Transfer'));
    });

    test('legacy short rows group by sourceLabel', () {
      final Map<dynamic, dynamic> passage = <dynamic, dynamic>{
        'kind': 'unseen',
        'passage': 'A passage.',
        'questions': <Map<dynamic, dynamic>>[
          <String, dynamic>{
            'section': 'Q4',
            'type': 'short',
            'sourceLabel': 'Model Test 01, Q4 (unseen)',
            'stem': 'Salman Khan was born in 1976 — Place: (i) —',
            'answer': 'Louisiana',
          },
          <String, dynamic>{
            'section': 'Q4',
            'type': 'short',
            'sourceLabel': 'Model Test 01, Q4 (unseen)',
            'stem': "Khan's father (ii) — Barishal",
            'answer': 'was from',
          },
          <String, dynamic>{
            'section': 'Q4',
            'type': 'short',
            'sourceLabel': 'Model Test 02, Q4 (unseen)',
            'stem': 'Jamal Nazrul Islam was brought up (i) —',
            'answer': 'in Kolkata',
          },
          <String, dynamic>{
            'section': 'Q5',
            'type': 'short',
            'stem': 'Write a summary.',
            'answer': 'Summary.',
          },
        ],
      };
      final List<InformationTransferGroup> groups =
          informationTransferGroups(9, passage);
      expect(groups.length, 2);
      expect(groups[0].items.length, 2);
      expect(groups[1].items.length, 1);
      expect(passageEffectiveTotal(passage, 9), 3);
      final List<Question> wholes =
          informationTransferWholeQuestions(passage, 9, 'English 1st Paper');
      expect(wholes[0].stem, contains('| (i) |'));
      expect(wholes[0].stem, contains('____'));
      expect(wholes[0].stem, isNot(contains('Jamal')));
      expect(wholes[1].stem, contains('Jamal'));
    });

    test('pipe table parses up to 7 columns, not 8', () {
      String table(int cols) {
        final String head =
            '| ${List<String>.generate(cols, (int i) => 'H$i').join(' | ')} |';
        final String sep =
            '|${List<String>.filled(cols, '---').join('|')}|';
        final String row =
            '| ${List<String>.generate(cols, (int i) => 'c$i').join(' | ')} |';
        return '$head\n$sep\n$row';
      }

      expect(parsePipeTable(table(6))?.rows.first.length, 6);
      expect(parsePipeTable(table(7))?.rows.first.length, 7);
      expect(parsePipeTable(table(8)), isNull);
      expect(
        parsePipeTable('Complete the table. Who | Event | When | Where '
                '| Why | How | Result; A | B | C | D | E | F | G; '
                'H | I | J | K | L | M | N')
            ?.rows
            .first
            .length,
        7,
      );
    });

    test('board instruction wording, once in paper', () {
      expect(
        englishSlotInstruction(
            'Unseen Passage · Information Transfer', 'Information Transfer'),
        'Complete the table below with information from the passage.',
      );
      expect(
        canonicalChapterInstruction('Q4 · Information Transfer'),
        'Complete the table below with information from the passage.',
      );
      final Question q = informationTransferWholeQuestions(
              tablePassage(), 9, 'English 1st Paper')
          .first;
      final List<List<List<PaperBlock>>> pages =
          paperFlowPaginate(<Question>[q], PaperFormat());
      final String allText = <String>[
        for (final List<List<PaperBlock>> page in pages)
          for (final List<PaperBlock> column in page)
            for (final PaperBlock block in column) block.text,
      ].join('\n');
      expect('Complete the table below'.allMatches(allText).length, 1);
      expect(allText, contains('| Who/What | Event | When |'));
    });

    test('sample 7-column information table stays a table', () {
      const String sample = '4. Complete the table below with '
          'information from the passage. (1x5=5)\n'
          '| Who | What | Event | When | Where | Why | Result |\n'
          '|---|---|---|---|---|---|---|\n'
          '| Khan | teacher | born | (i) ____ | USA | study | fame |';
      final List<SampleBlock> blocks = parseSampleBlocks(sample);
      expect(
        blocks.any((SampleBlock b) =>
            (b.rows?.isNotEmpty ?? false) && b.rows!.first.length == 7),
        isTrue,
      );
    });

    testWidgets('Practice/Make: one checkbox and answer per table',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: PassageReadingScreen(
          classNo: 9,
          subject: 'English 1st Paper',
          passage: tablePassage(),
          makeMode: true,
        ),
      ));
      await tester.pump();
      // Passage + সব প্রশ্ন ২টা, প্রতি টেবিলে ১টা করে ২টা,
      // summary প্রশ্নের ১টা = মোট ৫টা।
      expect(find.byType(Checkbox), findsNWidgets(5));
      // ২ টেবিল + summary প্রশ্ন = ৩টা AnswerToggle।
      expect(find.byType(AnswerToggle), findsNWidgets(3));
      expect(find.textContaining('Who/What'), findsWidgets);
    });
  });

  group('Build 175 Matching + all non-passage English sections', () {
    const String sscMatching =
        'Match the parts of sentences given in columns A, B and C to '
        'write five complete sentences.\n'
        'Column A:\n'
        '(a) Patriotism is a great virtue\n'
        '(b) It is such a virtue\n'
        '(c) Patriotism inspires us\n'
        '(d) So, we all should encourage our children\n'
        '(e) Radio and television should telecast programmes\n'
        'Column B:\n'
        '(i) to be ready to fight against\n'
        '(ii) to be patriot and to be devoted\n'
        '(iii) that inspire children to prepare\n'
        '(iv) without which we cannot\n'
        "(v) for which a citizen doesn't hesitate\n"
        'Column C:\n'
        '(i) themselves to work for the country.\n'
        '(ii) all oppressions that can hinder our progress.\n'
        '(iii) dream of a developed nation.\n'
        '(iv) to their respective duties and responsibilities.\n'
        '(v) to shed the last drop of his blood.';

    test('SSC Matching instruction columns mention is not a heading', () {
      final MatchingColumns? m = parseMatchingColumns(sscMatching);
      expect(m, isNotNull);
      expect(m!.columns.length, 3);
      expect(m.columns.every((List<String> c) => c.length == 5), isTrue);
      expect(m.columns[0].first, startsWith('(a) Patriotism'));
      expect(m.columns[2].last, contains('last drop'));
      expect(m.intro, contains('columns A, B and C'));
    });

    testWidgets('SSC Matching renders 3-column table in Make/Practice',
        (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: SizedBox(width: 360, child: MathText(sscMatching))))));
      expect(find.byType(Table), findsOneWidget);
      expect(find.text('Column A'), findsOneWidget);
      expect(find.text('Column B'), findsOneWidget);
      expect(find.text('Column C'), findsOneWidget);
    });

    test('matching tail rearranging story does not enter table', () {
      final MatchingColumns? m = parseMatchingColumns(
          '$sscMatching\n'
          'Rearrange the following sentences in a coherent order.\n'
          '(a) He lost his father. (b) He was fond of music.');
      expect(m, isNotNull);
      expect(m!.columns[2].last, contains('last drop'));
      expect(m.columns.expand((List<String> c) => c).join(' '),
          isNot(contains('lost his father')));
    });

    test('substitution Column 1/2/3 semicolon form becomes table', () {
      final MatchingColumns? m = parseMatchingColumns(
          'Make five meaningful sentences from the following '
          'substitution table.\n'
          'Column 1: Good friends; Real friends; Trust and honesty; '
          'Friendship; A true friend always\n'
          'Column 2: make; is; stands; are; share\n'
          'Column 3: the foundation of a strong friendship.; '
          'by your side.; every moment special.; laughter.; a bond.');
      expect(m, isNotNull);
      expect(m!.columns.length, 3);
      expect(m.columns.every((List<String> c) => c.length == 5), isTrue);
      expect(m.headers, <String>['Column 1', 'Column 2', 'Column 3']);
      expect(m.columns[0].first, 'Good friends');
    });

    test('substitution slash cells with one missing item still table', () {
      final PipeTable? t = parsePipeTable(
          'Make five sentences from the following substitution table. '
          '1×5=5\n'
          '| Water / It / We / We also | cook / is / drink / is found / '
          'need | our food with water. / a liquid substance. / water '
          'and quench our thirst. / in seas and rivers. / water for '
          'washing. |');
      expect(t, isNotNull);
      expect(t!.rows.length, 5);
      expect(t.rows.first.length, 3);
    });

    test('OCR item labels and garbled marks repaired at root', () {
      final String out = normalizeEnglishStem(
          'Add tag questions to the statements below: 1x85\n'
          '(a) Our teacher is affectionate, —?\n'
          '(b) She has joined recently, —?\n'
          '(6), She never scolds her students, —?\n'
          '(@)_ Each of her students loves her, —?\n'
          '(©) None of her students dislikes her, —?',
          subject: 'English 1st Paper',
          chapter: 'Tag Questions');
      expect(out, isNot(contains('1x85')));
      expect(out, contains('(c) She never scolds'));
      expect(out, contains('(d) Each of her students'));
      expect(out, contains('(e) None of her students'));
    });

    test('slots match sample marks order for Class 6-HSC both papers', () {
      for (final int c in <int>[6, 7, 8, 9, 11]) {
        for (final String paper in <String>['1st', '2nd']) {
          final String subject = 'English $paper Paper';
          final List<EnglishPatternSlot> slots =
              englishPatternSlots(c, subject);
          final List<SampleMarkRow> marks = englishSampleMarks(c, paper);
          expect(slots.length, marks.length,
              reason: 'class $c $paper slot count');
          for (int i = 0; i < slots.length; i++) {
            expect(slots[i].q, 'Q${marks[i].q}',
                reason: 'class $c $paper slot $i q');
            expect(slots[i].marks, marks[i].marks.toDouble(),
                reason: 'class $c $paper slot $i marks');
          }
          expect(
              slots.fold<double>(
                  0, (double a, EnglishPatternSlot s) => a + s.marks),
              marks.fold<int>(0, (int a, SampleMarkRow m) => a + m.marks),
              reason: 'class $c $paper total');
        }
      }
    });

    test('every non-passage slot has an instruction for paper heading',
        () {
      for (final int c in <int>[6, 7, 8, 9, 11]) {
        for (final String paper in <String>['1st', '2nd']) {
          for (final EnglishPatternSlot slot
              in englishPatternSlots(c, 'English $paper Paper')) {
            expect(slot.instruction, isNotEmpty,
                reason: 'class $c $paper ${slot.q} ${slot.label}');
          }
        }
      }
    });

    test('subject count from taxonomy, not only local cache', () {
      Store.instance.setChapterTaxonomy(
          9, 'English 1st Paper', <String, int>{'Matching': 21, 'Poems': 70});
      expect(Store.instance.subjectTaxonomyTotal(9, 'English 1st Paper'), 91);
    });
  });

  group('Poems pack kind=poem', () {
    test('poem slots per class, questions not filtered', () {
      expect(passagePatternSlots(6, false, poem: true), <String>['Q10 · Poems']);
      expect(passagePatternSlots(8, false, poem: true), <String>['Q10 · Poems']);
      expect(passagePatternSlots(9, false, poem: true), <String>['Q8 · Poems']);
      expect(passagePatternSlots(11, false, poem: true),
          <String>['Q11 · Theme of Poem']);
      expect(
          passageQuestionSlot(9, false,
              <dynamic, dynamic>{'section': 'Q8', 'type': 'short'},
              poem: true),
          'Q8 · Poems');
      expect(
          passageQuestionSlot(11, false,
              <dynamic, dynamic>{'section': 'Q11', 'type': 'short'},
              poem: true),
          'Q11 · Theme of Poem');
      expect(passageIsPoem(<dynamic, dynamic>{'kind': 'poem'}), isTrue);
    });

    testWidgets('Poems box third row, poem list, Poem heading',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Map<dynamic, dynamic> poem = <dynamic, dynamic>{
        'id': 'poem1',
        'kind': 'poem',
        'title': "Let's Play - Kate Greenaway",
        'chapter': 'Answering Questions from Poems',
        'passage': 'School is over,\nOh, what fun!',
        'banglaMeaning': 'বিদ্যালয় ছুটি হলো',
        'wordMeanings': <Map<String, String>>[
          <String, String>{'word': 'fun', 'meaning': 'মজা'},
        ],
        'questions': <Map<dynamic, dynamic>>[
          <dynamic, dynamic>{
            'id': 'poem1-q1',
            'section': 'Q10',
            'type': 'short',
            'stem': 'How do the children feel?',
            'options': <String>[],
            'answer': 'Happy.',
          },
        ],
      };
      await tester.pumpWidget(MaterialApp(
        home: PassagePackScreen(
          classNo: 6,
          subject: 'English 1st Paper',
          passages: <Map<dynamic, dynamic>>[poem],
          makeMode: true,
        ),
      ));
      await tester.pump();
      expect(find.text('Seen Passage'), findsOneWidget);
      expect(find.text('Unseen Passage'), findsOneWidget);
      expect(find.text('Poems'), findsOneWidget);
      await tester.tap(find.text('Poems'));
      await tester.pump();
      expect(find.textContaining("Let's Play"), findsOneWidget);
      await tester.tap(find.textContaining("Let's Play"));
      await tester.pumpAndSettle();
      expect(find.text('Poem'), findsWidgets);
      expect(find.text('Passage'), findsNothing);
      expect(find.textContaining('Poem প্রশ্নপত্রে যাবে'), findsOneWidget);
      expect(find.textContaining('Q10 · Poems'), findsWidgets);
    });
  });
}
