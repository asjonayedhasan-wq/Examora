import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/theme.dart';

Map<dynamic, dynamic> pq(String section, String stem,
        {String type = 'short', List<String> options = const <String>[]}) =>
    <dynamic, dynamic>{
      'section': section,
      'type': type,
      'stem': stem,
      'options': options,
      'answer': 'x',
    };

Map<dynamic, dynamic> seenPassage({bool withQ3 = true, bool leaked = false}) =>
    <dynamic, dynamic>{
      'id': 'seen-au',
      'kind': 'seen',
      'chapter': 'Unit 2',
      'lesson': 'Lesson 1',
      'title': 'A Prose Lesson',
      'passage': 'A seen prose passage about a village school and its '
          'students who study together every morning in the library.',
      'questions': <Map<dynamic, dynamic>>[
        if (leaked) pq('Q9', 'Story question leaked into seen?'),
        for (int i = 0; i < 7; i++)
          pq('Q1', 'MCQ $i?', type: 'mcq', options: const ['a', 'b']),
        for (int i = 0; i < 5; i++) pq('Q2', 'Short $i?'),
        if (withQ3) pq('Q.3', 'Fill in each gap. Text (a) — (b) — end.'),
        if (leaked) pq('Q8', 'Poem question leaked into seen?'),
      ],
    };

Map<dynamic, dynamic> poemEntry(
        String id, String unit, String lesson, String title,
        {String kind = 'poem'}) =>
    <dynamic, dynamic>{
      'id': id,
      'kind': kind,
      'chapter': unit,
      'lesson': lesson,
      'title': title,
      'passage': 'Poem lines for $title.\nSecond line of the poem.',
      'questions': <Map<dynamic, dynamic>>[
        for (int i = 0; i < 7; i++) pq('Q8', 'Poem question $i on $title?'),
      ],
    };

void main() {
  test('build marker av', () {
    expect(kBuildMarker, 'build 2026.12.27-ax');
  });

  group('poem detection', () {
    test('kind=poem 7 SSC lessons incl Solitude are poems', () {
      final List<Map<dynamic, dynamic>> poems = <Map<dynamic, dynamic>>[
        poemEntry('ssc-eng1-u1-l3', 'Unit 1', 'Lesson 3', 'O Me O Life'),
        poemEntry('ssc-eng1-u11-l1', 'Unit 11', 'Lesson 1', 'Poem One'),
        poemEntry('ssc-eng1-u11-l2', 'Unit 11', 'Lesson 2', 'Poem Two'),
        poemEntry('ssc-eng1-u11-l3', 'Unit 11', 'Lesson 3', 'Poem Three'),
        poemEntry('ssc-eng1-u11-l4', 'Unit 11', 'Lesson 4', 'Poem Four'),
        poemEntry('ssc-eng1-u11-l5', 'Unit 11', 'Lesson 5', 'Poem Five'),
        poemEntry('ssc-eng1-u13-l2', 'Unit 13', 'Lesson 2', 'Solitude'),
      ];
      for (final Map<dynamic, dynamic> p in poems) {
        expect(passageIsPoem(p), isTrue, reason: '${p['id']}');
      }
    });

    test('generic: kind=seen poem title/chapter/Q8-majority detected', () {
      expect(
          passageIsPoem(poemEntry('x1', 'Unit 1', 'Lesson 3', 'O Me! O Life!',
              kind: 'seen')),
          isTrue);
      expect(
          passageIsPoem(<dynamic, dynamic>{
            'kind': 'seen',
            'chapter': 'Unit 11: Poems',
            'lesson': 'Lesson 1',
            'title': 'Some Lines',
            'passage': 'lines',
            'questions': <Map<dynamic, dynamic>>[],
          }),
          isTrue);
      expect(
          passageIsPoem(<dynamic, dynamic>{
            'kind': '',
            'chapter': 'Unit 5',
            'lesson': 'Lesson 2',
            'title': 'Untitled Lines',
            'passage': 'lines',
            'questions': <Map<dynamic, dynamic>>[
              pq('Q8', 'What is the theme?'),
              pq('Q8', 'Who is the speaker?'),
              pq('Q1', 'MCQ?', type: 'mcq', options: const ['a', 'b']),
            ],
          }),
          isTrue);
    });

    test('normal seen prose and explicit unseen are not poems', () {
      expect(passageIsPoem(seenPassage()), isFalse);
      expect(
          passageIsPoem(<dynamic, dynamic>{
            'kind': 'unseen',
            'title': 'A Poem About Rivers',
            'passage': 'unseen text',
            'questions': <Map<dynamic, dynamic>>[],
          }),
          isFalse);
    });

    test('parser keeps kind=poem for SSC pack', () {
      final String json = jsonEncode(<String, dynamic>{
        'passages': <Map<dynamic, dynamic>>[
          poemEntry('ssc-eng1-u13-l2', 'Unit 13', 'Lesson 2', 'Solitude'),
          seenPassage(),
        ],
      });
      final List<Map<dynamic, dynamic>> parsed = parsePassagesJson(json);
      expect(parsed.length, 2);
      expect(
          parsed.firstWhere((Map<dynamic, dynamic> p) =>
              p['id'] == 'ssc-eng1-u13-l2')['kind'],
          'poem');
      expect(passageIsPoem(parsed.first), isTrue);
    });
  });

  testWidgets('Seen list excludes poem lessons, Poems box keeps all 7 (Q8)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: PassagePackScreen(
        classNo: 9,
        subject: 'English 1st Paper',
        makeMode: true,
        passages: <Map<dynamic, dynamic>>[
          seenPassage(),
          poemEntry('ssc-eng1-u1-l3', 'Unit 1', 'Lesson 3', 'O Me O Life'),
          poemEntry('ssc-eng1-u11-l1', 'Unit 11', 'Lesson 1', 'Poem One'),
          poemEntry('ssc-eng1-u11-l2', 'Unit 11', 'Lesson 2', 'Poem Two'),
          poemEntry('ssc-eng1-u11-l3', 'Unit 11', 'Lesson 3', 'Poem Three'),
          poemEntry('ssc-eng1-u11-l4', 'Unit 11', 'Lesson 4', 'Poem Four'),
          poemEntry('ssc-eng1-u11-l5', 'Unit 11', 'Lesson 5', 'Poem Five'),
          poemEntry('ssc-eng1-u13-l2', 'Unit 13', 'Lesson 2', 'Solitude'),
        ],
      ),
    ));
    await tester.pump();
    // Seen-এ শুধু prose chapter; poem chapter (11/13) নয়।
    expect(find.text('Chapter 2'), findsOneWidget);
    expect(find.text('১টি lesson'), findsOneWidget);
    expect(find.text('Chapter 11'), findsNothing);
    expect(find.text('Chapter 13'), findsNothing);
    expect(find.text('৭টি poem'), findsOneWidget);
    await tester.tap(find.text('Poems'));
    await tester.pump();
    expect(find.textContaining('O Me O Life'), findsOneWidget);
    expect(find.textContaining('Solitude'), findsOneWidget);
  });

  group('Standard select warning', () {
    test('missing Q3 warns in Bengali with count and section', () {
      final String? w =
          seenStandardSelectWarning(9, seenPassage(withQ3: false));
      expect(w, isNotNull);
      expect(w, contains('Standard select ১৩টির কম: ১২টি'));
      expect(w, contains('Q3'));
      expect(w, contains('missing'));
    });

    test('full 13, poem and unseen do not warn', () {
      expect(seenStandardSelectWarning(9, seenPassage()), isNull);
      expect(
          seenStandardSelectWarning(
              9, poemEntry('p', 'Unit 11', 'Lesson 1', 'Poem One')),
          isNull);
      expect(
          seenStandardSelectWarning(9, <dynamic, dynamic>{
            'kind': 'unseen',
            'passage': 'unseen',
            'questions': <Map<dynamic, dynamic>>[],
          }),
          isNull);
    });

    testWidgets('warning visible on opened Seen passage',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: PassageReadingScreen(
          classNo: 9,
          subject: 'English 1st Paper',
          passage: seenPassage(withQ3: false),
          makeMode: true,
        ),
      ));
      await tester.pump();
      expect(find.textContaining('Standard select ১৩টির কম: ১২টি'),
          findsOneWidget);
    });
  });

  group('list count matches opened content', () {
    test('effective total excludes leaked Q8/Q9, selected count too', () {
      final Map<dynamic, dynamic> p = seenPassage(leaked: true);
      // খুললে Q1 7 + Q2 5 + Q3 1 = 13টাই দেখা যায়।
      expect(passageEffectiveTotal(p, 9), 13);
      final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(p);
      final String text = p['passage'] as String;
      // Leaked Q9 (index 0, id-ছাড়া) select থাকলেও count নয়।
      expect(
          passageSelectedCount(
              p, 9, <String>{passageQuestionIdFor(qs[0], 9, text, 0)}),
          0);
      expect(
          passageSelectedCount(
              p, 9, <String>{passageQuestionIdFor(qs[1], 9, text, 1)}),
          1);
    });

    test('poem Q1/Q2-labelled questions count under Q8, plan picks 7', () {
      final Map<dynamic, dynamic> p = <dynamic, dynamic>{
        'id': 'ssc-eng1-u1-l3',
        'kind': 'poem',
        'chapter': 'Unit 1',
        'lesson': 'Lesson 3',
        'title': 'O Me O Life',
        'passage': 'O me! O life! of the questions of these recurring.',
        'questions': <Map<dynamic, dynamic>>[
          for (int i = 0; i < 4; i++)
            pq('Q1', 'Poem MCQ $i?', type: 'mcq', options: const ['a', 'b']),
          for (int i = 0; i < 5; i++) pq('Q2', 'Poem short $i?'),
          pq('Q9', 'Story leaked?'),
        ],
      };
      expect(
          passageQuestionSlot(9, false, passageQuestionsOf(p).first,
              poem: true),
          'Q8 · Poems');
      expect(passageEffectiveTotal(p, 9), 9);
      final (List<int> idx, bool info) = standardPassageSelectPlan(9, p);
      expect(info, isFalse);
      expect(idx.length, 7);
    });

    testWidgets('lesson count does not revert to 0 after selecting inside',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 3400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final Map<dynamic, dynamic> p = <dynamic, dynamic>{
        'kind': 'seen',
        'chapter': 'Unit 4',
        'lesson': 'Lesson 9',
        'title': 'Count Check Lesson',
        // Unique text: id-ছাড়া প্রশ্নের stable id এই text দিয়ে।
        'passage': 'Count check passage unique au round text about a '
            'river bank where students read books under a big tree.',
        'questions': <Map<dynamic, dynamic>>[
          // Leaked item আগে: filtered index বদলালেও select id
          // আসল index দিয়েই হতে হবে।
          pq('Q9', 'Leaked story first?'),
          for (int i = 0; i < 7; i++)
            pq('Q1', 'Count MCQ $i?', type: 'mcq', options: const ['a', 'b']),
          for (int i = 0; i < 5; i++) pq('Q2', 'Count short $i?'),
          pq('Q3', 'Fill in each gap. Count (a) — end.'),
        ],
      };
      await tester.pumpWidget(MaterialApp(
        home: PassageLessonScreen(
          classNo: 9,
          subject: 'English 1st Paper',
          chapter: 'Chapter 4',
          passages: <Map<dynamic, dynamic>>[p],
          makeMode: true,
        ),
      ));
      await tester.pump();
      expect(find.textContaining('০/১৩টি প্রশ্ন select করা'), findsOneWidget);
      await tester.tap(find.textContaining('Count Check Lesson'));
      await tester.pumpAndSettle();
      // Checkbox ক্রম: passage, Standard, তারপর প্রথম Q1 MCQ।
      await tester.tap(find.byType(Checkbox).at(2));
      await tester.pump();
      Navigator.of(tester.element(find.textContaining('Standard select')))
          .pop();
      await tester.pumpAndSettle();
      expect(find.textContaining('১/১৩টি প্রশ্ন select করা'), findsOneWidget);
    });
  });

  test('Q3 gap slot and Q4 Info Transfer before Q5 unchanged', () {
    expect(passagePatternSlots(9, false),
        <String>['Q1 · MCQ', 'Q2 · Answering Questions', 'Q3 · Gap Filling']);
    final List<String> unseen = passagePatternSlots(9, true);
    expect(unseen.indexOf('Q4 · Information Transfer'),
        lessThan(unseen.indexOf('Q5 · Summary')));
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 1st Paper');
    expect(slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q3').marks, 5);
    expect(slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q4').marks, 5);
    expect(slots.indexWhere((EnglishPatternSlot s) => s.q == 'Q4'),
        lessThan(slots.indexWhere((EnglishPatternSlot s) => s.q == 'Q5')));
  });
}
