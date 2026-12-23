import 'package:examelia/store.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Question mcq() => Question(
      id: 'q1',
      classNo: 9,
      division: 'বিজ্ঞান',
      subject: 'রসায়ন',
      chapter: 'অধ্যায় ১',
      source: 'board',
      type: 'mcq',
      stem: 'কোনটি সঠিক?',
      options: const <String>['এক', 'দুই', 'তিন', 'চার'],
      answer: 'ক',
      board: 'dhaka',
      year: '2026',
    );

void main() {
  test('normal লেখা সামান্য গাঢ়, Bold পুরোপুরি bold', () {
    final PaperFormat f = PaperFormat();
    expect(paperStemStyle(f).fontWeight, FontWeight.w500);
    expect(paperOptionStyle(f).fontWeight, FontWeight.w500);
    f.boldStem = true;
    expect(paperStemStyle(f).fontWeight, FontWeight.w700);
  });

  test('Italic/Underline toggle default বন্ধ, চালু হলে style-এ আসে', () {
    final PaperFormat f = PaperFormat();
    expect(f.italicStem, isFalse);
    expect(f.underlineStem, isFalse);
    f.italicStem = true;
    f.underlineStem = true;
    expect(paperStemStyle(f).fontStyle, FontStyle.italic);
    expect(paperStemStyle(f).decoration, TextDecoration.underline);
    expect(paperOptionStyle(f).fontStyle, FontStyle.italic);
  });

  test('বোর্ড দেখাও default চালু, বন্ধ করলে label নেই', () {
    final PaperFormat f = PaperFormat();
    expect(f.boardTag, isTrue);
    expect(paperSourceTag(mcq(), f), isNotEmpty);
    f.boardTag = false;
    expect(paperSourceTag(mcq(), f), isEmpty);
  });

  test('B/I/U চিহ্ন: নির্দিষ্ট অংশই বদলায়, গুণের * নয়', () {
    final List<MarkupSegment> segs =
        markupSegments('সাধারণ **গাঢ়** আর *বাঁকা* আর __দাগ__ শেষ');
    expect(segs.where((MarkupSegment e) => e.bold).single.text, 'গাঢ়');
    expect(segs.where((MarkupSegment e) => e.italic).single.text, 'বাঁকা');
    expect(segs.where((MarkupSegment e) => e.underline).single.text, 'দাগ');
    expect(
        markupSegments('2*3*4').map((MarkupSegment e) => e.text).join(),
        '2*3*4');
    expect(
        markupSegments('a*b*c').map((MarkupSegment e) => e.text).join(),
        'a*b*c');
  });

  testWidgets('MCQ অপশনে বৃত্তের ভেতরে ক খ গ ঘ, ফোঁটা-স্টাইল নয়',
      (WidgetTester tester) async {
    final PaperFormat f = PaperFormat();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 360, child: paperQuestionWidget(1, mcq(), f)),
      ),
    ));
    for (final String letter in <String>['ক', 'খ', 'গ', 'ঘ']) {
      expect(find.text(letter), findsOneWidget);
      expect(find.textContaining('$letter.'), findsNothing);
    }
    final List<Container> circles = tester
        .widgetList<Container>(find.byType(Container))
        .where((Container c) =>
            c.decoration is BoxDecoration &&
            (c.decoration! as BoxDecoration).shape == BoxShape.circle)
        .toList();
    expect(circles.length, 4);
  });

  testWidgets('বোর্ড বন্ধ করলে paper widget-এ board label নেই',
      (WidgetTester tester) async {
    final PaperFormat f = PaperFormat()..boardTag = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 360, child: paperBlockWidget(
            paperQuestionBlocks(mcq(), 0, f).first, f)),
      ),
    ));
    expect(find.textContaining('2026'), findsNothing);
  });
}
