import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/i18n.dart';
import 'package:examelia/main.dart' show WebZoomCentre, webPinchScale;
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';

void main() {
  test('HSC Bangla 1st/2nd separate, marks total 100 each', () {
    expect(banglaSamplePaper(11, 'বাংলা ১ম পত্র'), '1st');
    expect(banglaSamplePaper(11, 'বাংলা ২য় পত্র'), '2nd');
    expect(banglaSamplePaper(9, 'বাংলা ১ম পত্র'), isNull);
    expect(sampleKindFor(11, 'বাংলা ১ম পত্র'), 'bangla');
    expect(sampleKindFor(11, 'English 1st Paper'), 'english');
    int total(String paper) => banglaSampleMarks(paper)
        .fold<int>(0, (int a, SampleMarkRow r) => a + r.marks);
    expect(total('1st'), 100);
    expect(total('2nd'), 100);
    expect(samplePackPath('bangla', 11, '1st'),
        'samples/11/bangla-1st-paper.json');
    expect(samplePackPath('bangla', 11, '2nd'),
        'samples/11/bangla-2nd-paper.json');
    // English path unchanged (old packs still load).
    expect(samplePackPath('english', 11, '1st'),
        'samples/11/english-1st-paper.json');
  });

  test('option letters follow subject language, not UI', () {
    // Bangla UI is the default in tests (language bn).
    // English MCQ option Roman i ii iii iv (sub-number a b c-র সঙ্গে
    // মিল এড়াতে, akter 2026-12-26); অন্য English-letter বিষয়ে a b c d।
    expect(optionLettersForSubject('English 1st Paper'),
        <String>['i', 'ii', 'iii', 'iv', 'v']);
    expect(optionLettersForSubject('English 2nd Paper'),
        <String>['i', 'ii', 'iii', 'iv', 'v']);
    expect(optionLettersForSubject('English'),
        <String>['i', 'ii', 'iii', 'iv', 'v']);
    expect(optionLettersForSubject('ইংরেজি ১ম পত্র'),
        <String>['i', 'ii', 'iii', 'iv', 'v']);
    expect(optionLettersForSubject('বাংলা ১ম পত্র'),
        <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ']);
    expect(optionLettersForSubject('গণিত'), <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ']);
    expect(optionLettersForSubject('ICT'), <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ']);
    expect(optionLettersForSubject('Chemistry 1st Paper'),
        <String>['a', 'b', 'c', 'd', 'e']);
    // Live Exam old data without subject: question text decides.
    expect(
        optionLettersForSubject('',
            sampleText: 'Choose the correct answer from the alternatives'),
        <String>['a', 'b', 'c', 'd', 'e']);
    expect(
        optionLettersForSubject('',
            sampleText: 'নিচের কোনটি সঠিক উত্তর বেছে নাও'),
        <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ']);
    // Stored single-letter answer shown in subject letters.
    expect(displayOptionAnswer('গ', 'English 1st Paper'), 'iii.');
    expect(displayOptionAnswer('b', 'English 1st Paper'), 'ii.');
    expect(displayOptionAnswer('ii', 'English 2nd Paper'), 'ii.');
    expect(displayOptionAnswer('b', 'বাংলা ১ম পত্র'), 'খ');
    expect(displayOptionAnswer('Sylhet', 'English 1st Paper'), 'Sylhet');
  });

  testWidgets('Bangla entry card only on HSC Bangla, marks table first',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(children: <Widget>[
          EnglishSampleEntryCard(classNo: 11, subject: 'বাংলা ১ম পত্র'),
          EnglishSampleEntryCard(classNo: 11, subject: 'বাংলা ২য় পত্র'),
          EnglishSampleEntryCard(classNo: 9, subject: 'বাংলা ১ম পত্র'),
          EnglishSampleEntryCard(classNo: 11, subject: 'রসায়ন ১ম পত্র'),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('বাংলা ১ম পত্র'), findsOneWidget);
    expect(find.text('বাংলা ২য় পত্র'), findsOneWidget);
    await tester.tap(find.text('বাংলা ১ম পত্র'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Marks table first, 3 columns, then sample below.
    expect(find.text('নম্বর বণ্টন'), findsOneWidget);
    expect(find.text('প্রশ্ন নং'), findsOneWidget);
    expect(find.text('বিষয়'), findsOneWidget);
    expect(find.text('নম্বর'), findsOneWidget);
    expect(find.textContaining('গদ্য'), findsWidgets);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('বোর্ড প্রশ্ন'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fullscreen reading font persists and ignores global scale',
      (tester) async {
    Store.instance.readingFontSize = 22;
    Store.instance.fontScale = 1.63; // Extra large global
    addTearDown(() {
      Store.instance.readingFontSize = 19;
      Store.instance.fontScale = 1.15;
    });
    await tester.pumpWidget(const MaterialApp(
      home: PassageFullscreenReadingScreen(
        title: 'Passage',
        passage: 'A short passage for reading.',
        meaning: 'বাংলা অর্থ।',
        words: <(String, String)>[],
        labels: <String>[],
      ),
    ));
    await tester.pump();
    final SelectableText passage =
        tester.widget(find.byType(SelectableText).first);
    expect(passage.style?.fontSize, 22);
    expect(passage.style?.fontFamilyFallback,
        containsAll(<String>['SolaimanLipi', 'HindSiliguri']));
    // Global scale must not multiply the chosen size.
    final MediaQuery mq = tester.widget(find
        .ancestor(
            of: find.byType(SelectableText).first,
            matching: find.byType(MediaQuery))
        .first);
    expect(mq.data.textScaler.scale(22), 22);
    await tester.tap(find.byIcon(Icons.text_increase));
    await tester.pump();
    expect(Store.instance.readingFontSize, 23);
    final SelectableText grown =
        tester.widget(find.byType(SelectableText).first);
    expect(grown.style?.fontSize, 23);
    expect(tester.takeException(), isNull);
  });

  test('pinch scale: ratio only, clamped, zoom in and out work', () {
    expect(
        webPinchScale(startScale: 1, startDistance: 100, currentDistance: 200),
        2);
    expect(
        webPinchScale(startScale: 1, startDistance: 200, currentDistance: 100),
        0.5);
    expect(
        webPinchScale(
            startScale: 2, startDistance: 100, currentDistance: 1000),
        3);
    expect(
        webPinchScale(startScale: 1.5, startDistance: 0, currentDistance: 10),
        1.5);
  });

  testWidgets('web pinch zoom centred, no pan translation', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: WebZoomCentre(
        background: Color(0xFFF4F8F5),
        enabled: true,
        child: Scaffold(body: Center(child: Text('content'))),
      ),
    ));
    await tester.pump();
    Transform transform() => tester.widget(find.byType(Transform).first);
    expect(transform().transform.storage[0], 1);
    // Two fingers apart: zoom in around centre.
    final TestGesture g1 = await tester.startGesture(const Offset(350, 300));
    final TestGesture g2 = await tester.startGesture(const Offset(450, 300));
    await g1.moveTo(const Offset(250, 300));
    await g2.moveTo(const Offset(550, 300));
    await tester.pump();
    expect(transform().transform.storage[0], greaterThan(1.5));
    // No pan drift: translation stays exactly zero.
    expect(transform().transform.storage[12], 0);
    expect(transform().transform.storage[13], 0);
    expect(transform().alignment, Alignment.center);
    await g1.up();
    await g2.up();
    await tester.pump();
    // Single-finger drag must not move/zoom content.
    final double scaleBefore = transform().transform.storage[0];
    final TestGesture drag =
        await tester.startGesture(const Offset(400, 300));
    await drag.moveTo(const Offset(100, 100));
    await tester.pump();
    expect(transform().transform.storage[0], scaleBefore);
    expect(transform().transform.storage[12], 0);
    expect(transform().transform.storage[13], 0);
    await drag.up();
    expect(tester.takeException(), isNull);
  });
}
