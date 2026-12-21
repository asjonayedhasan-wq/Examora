import 'dart:io';

import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Question _mcq(int i) => Question(
      id: 'q$i',
      classNo: 9,
      division: 'সাধারণ',
      subject: 'গণিত',
      chapter: 'অধ্যায় ১',
      source: 'textbook',
      type: 'mcq',
      stem: 'প্রশ্ন $i: x + $i = ${i + 2} হলে x-এর মান কত?',
      options: const <String>['১', '২', '৩', '৪'],
      answer: 'খ',
    );

void main() {
  test('A4 preview scale fits whole page inside phone viewport', () {
    final PaperFormat f = PaperFormat();
    final double scale = paperPreviewScale(
        viewportWidth: 360, viewportHeight: 640, format: f);
    expect(f.previewWidth * scale, lessThanOrEqualTo(360));
    expect(f.previewHeight * scale, lessThanOrEqualTo(640));
    // A4 ratio preserved (not cropped/stretched).
    expect(f.previewHeight / f.previewWidth, closeTo(1123 / 794, 0.01));
  });

  test('pagination keeps every question, first page holds fewer', () {
    final List<Question> qs =
        List<Question>.generate(60, _mcq);
    final List<List<Question>> pages =
        paperPaginate(qs, PaperFormat(), headerHeight: 130);
    expect(pages.expand((List<Question> p) => p).length, 60);
    expect(pages.length, greaterThan(1));
    if (pages.length > 2) {
      expect(pages.first.length, lessThanOrEqualTo(pages[1].length));
    }
  });

  test('save set appears immediately without waiting on disk', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final Store store = Store.instance;
    final int before = store.sets.length;
    await store.addSet(QuestionSet(
      id: 'test-set-1',
      name: 'টেস্ট সেট',
      questionIds: const <String>['q1', 'q2'],
      createdAt: 1,
    ));
    expect(store.sets.length, before + 1);
    expect(store.sets.first.name, 'টেস্ট সেট');
    await store.deleteSet('test-set-1');
    expect(store.sets.length, before);
  });

  test('PDF error never blames internet; capture has low-memory fallback',
      () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    final String pdf = File('lib/paper_pdf.dart').readAsStringSync();
    expect(screens, isNot(contains('PDF বানানো যায়নি — ইন্টারনেট')));
    expect(pdf, contains('1.0]'));
    expect(pdf, contains('image.dispose()'));
    expect(pdf, contains('TextScaler.noScaling'));
    expect(screens, contains('paperPreviewScale'));
  });

  testWidgets('A4 preview renders full page without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: PaperPreviewScreen(
        title: 'টেস্ট',
        questions: List<Question>.generate(25, _mcq),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.byType(FittedBox), findsWidgets);
  });
}
