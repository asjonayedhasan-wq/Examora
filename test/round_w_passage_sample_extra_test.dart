import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/screens.dart';

void main() {
  test('Q1 MCQ sample count a b c, Q2 answering same', () {
    expect(passageSampleCount(9, 'MCQ', 'Q1'), 7); // SSC
    expect(passageSampleCount(6, 'MCQ', 'Q1'), 7);
    expect(passageSampleCount(11, 'MCQ', 'Q1'), 5); // HSC
    expect(passageSampleCount(9, 'Short Answer', 'Q2'), 5);
    expect(passageSampleCount(11, 'Short Answer', 'Q1'), 5);
    expect(passageSampleCount(3, 'MCQ', 'Q1'), 0); // Class 1-5 no fold
    expect(passageItemLabel(0), '(a)');
    expect(passageItemLabel(2), '(c)');
    expect(passageItemLabel(26), '(aa)');
    expect(passageGroupHeading(9, 'MCQ', 'Q1'), 'Q1 · MCQ');
    expect(passageGroupHeading(9, 'Short Answer', 'Q2'),
        'Q2 · Answering Questions');
    expect(passageGroupHeading(11, 'Short Answer', 'Q1'),
        'Q1 · Answering Questions');
  });

  testWidgets('extra MCQ and answering stay folded until tapped',
      (tester) async {
    tester.view.physicalSize = const Size(800, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final passage = <String, dynamic>{
      'chapter': 'Unit 1',
      'lesson': 'Lesson 1',
      'passage': 'A short passage for testing.',
      'meaning': 'পরীক্ষার অর্থ।',
      'questions': <Map<String, dynamic>>[
        for (int i = 1; i <= 10; i++)
          <String, dynamic>{
            'type': 'mcq',
            'section': 'Q1',
            'stem': 'MCQ stem $i',
            'options': <String>['one', 'two', 'three', 'four'],
            'answer': 'one',
          },
        for (int i = 1; i <= 8; i++)
          <String, dynamic>{
            'type': 'short',
            'section': 'Q2',
            'stem': 'Answering stem $i',
            'answer': 'Answer $i',
          },
      ],
    };
    await tester.pumpWidget(MaterialApp(
      home: PassageReadingScreen(
        classNo: 9,
        subject: 'English 1st Paper',
        passage: passage,
        makeMode: false,
      ),
    ));
    await tester.pump();
    // Sample count first: MCQ (a)-(g), answering (a)-(e).
    expect(find.textContaining('(a) MCQ stem 1'), findsOneWidget);
    expect(find.textContaining('(g) MCQ stem 7'), findsOneWidget);
    expect(find.textContaining('MCQ stem 8'), findsNothing);
    expect(find.textContaining('(e) Answering stem 5'), findsOneWidget);
    expect(find.textContaining('Answering stem 6'), findsNothing);
    expect(find.textContaining('Extra Q1 · MCQ'), findsOneWidget);
    expect(find.textContaining('Extra Q2 · Answering Questions'),
        findsOneWidget);

    await tester.tap(find.textContaining('Extra Q1 · MCQ'));
    await tester.pump();
    expect(find.textContaining('(h) MCQ stem 8'), findsOneWidget);
    expect(find.textContaining('(j) MCQ stem 10'), findsOneWidget);

    await tester.tap(find.textContaining('Extra Q2 · Answering Questions'));
    await tester.pump();
    expect(find.textContaining('(f) Answering stem 6'), findsOneWidget);
    expect(find.textContaining('(h) Answering stem 8'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
