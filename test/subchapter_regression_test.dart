import 'dart:convert';
import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/data.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Question _q(String id, {String subChapter = '', String chapter = 'অধ্যায় ৮'}) {
  return Question(
    id: id,
    classNo: 9,
    division: 'সাধারণ',
    subject: 'গণিত',
    chapter: chapter,
    source: 'textbook',
    type: 'mcq',
    stem: 'প্রশ্ন $id',
    options: const <String>['১', '২', '৩', '৪'],
    answer: 'ক',
    subChapter: subChapter,
  );
}

void main() {
  group('sub-chapter canonical form', () {
    test('book notations normalize to 8.1 style', () {
      expect(normalizeSubChapter('৮.১'), '8.1');
      expect(normalizeSubChapter('অনুশীলনী ৮.১'), '8.1');
      expect(normalizeSubChapter('Exercise 8.2'), '8.2');
      expect(normalizeSubChapter('8-3'), '8.3');
      expect(normalizeSubChapter('8B'), '8.2');
      expect(normalizeSubChapter('8C'), '8.3');
      expect(normalizeSubChapter(''), '');
      expect(normalizeSubChapter('সাধারণ'), '');
      expect(normalizeSubChapter('general'), '');
      expect(normalizeSubChapter(null), '');
    });

    test('label shows Bangla numerals, sort is numeric', () {
      expect(subChapterLabel('8.1'), '৮.১');
      expect(subChapterLabel('8.10', english: true), '8.10');
      expect(mergeSubChapterOptions(
          <String>['8.10', '৮.২'], <String>['8.1', '8.2', '']),
          <String>['8.1', '8.2', '8.10']);
    });

    test('matches: all / specific / general-only', () {
      expect(subChapterMatches('8.1', ''), isTrue);
      expect(subChapterMatches('', ''), isTrue);
      expect(subChapterMatches('8.1', '8.1'), isTrue);
      expect(subChapterMatches('8.2', '8.1'), isFalse);
      expect(subChapterMatches('', '8.1'), isFalse);
      expect(subChapterMatches('', kSubChapterGeneral), isTrue);
      expect(subChapterMatches('8.1', kSubChapterGeneral), isFalse);
    });

    test('scope is math + higher math only', () {
      expect(subChapterScope(6, 'গণিত'), isTrue);
      expect(subChapterScope(8, 'গণিত'), isTrue);
      expect(subChapterScope(5, 'গণিত'), isFalse);
      expect(subChapterScope(9, 'গণিত'), isTrue);
      expect(subChapterScope(9, 'উচ্চতর গণিত'), isTrue);
      expect(subChapterScope(11, 'উচ্চতর গণিত ১ম পত্র'), isTrue);
      expect(subChapterScope(11, 'উচ্চতর গণিত ২য় পত্র'), isTrue);
      expect(subChapterScope(11, 'Higher Mathematics 1st Paper'), isTrue);
      expect(subChapterScope(9, 'পদার্থবিজ্ঞান'), isFalse);
      expect(subChapterScope(11, 'রসায়ন ১ম পত্র'), isFalse);
      expect(subChapterScope(13, 'উচ্চতর গণিত'), isFalse);
    });
  });

  group('question model + import + row', () {
    test('toJson/fromJson roundtrip, sub_chapter key accepted', () {
      final Question q = _q('a', subChapter: '8.1');
      expect(q.toJson()['subChapter'], '8.1');
      expect(Question.fromJson(q.toJson()).subChapter, '8.1');
      final Map<String, dynamic> imported = <String, dynamic>{
        ..._q('b').toJson(),
        'sub_chapter': 'অনুশীলনী ৮.২',
      };
      expect(Question.fromJson(imported).subChapter, '8.2');
      // Untagged: no key in cache JSON (size), default ''.
      expect(_q('c').toJson().containsKey('subChapter'), isFalse);
      expect(Question.fromJson(_q('c').toJson()).subChapter, '');
    });

    test('copyWith preserves subChapter', () {
      final Question q = _q('a', subChapter: '8.1');
      expect(q.copyWith(options: <String>['x']).subChapter, '8.1');
      expect(q.copyWith(stem: 'নতুন').subChapter, '8.1');
    });

    test('questionToRow includes sub_chapter only when tagged', () {
      final AuthController auth = AuthController.instance;
      expect(auth.questionToRow(_q('a', subChapter: '8.1'))['sub_chapter'],
          '8.1');
      expect(auth.questionToRow(_q('b')).containsKey('sub_chapter'), isFalse);
    });

    test('pre-SQL error detectors', () {
      expect(
          isSubChapterColumnMissingError(
              "PostgrestException(message: Could not find the 'sub_chapter' column, code: PGRST204)"),
          isTrue);
      expect(isSubChapterColumnMissingError('socket timeout'), isFalse);
      expect(
          isSubChapterRpcMissingError(
              'Could not find the function public.examelia_question_page(p_sub_chapter) PGRST202'),
          isTrue);
      expect(isSubChapterRpcMissingError('statement timeout'), isFalse);
    });
  });

  test('store derives sub-chapters from tagged questions, cached', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final Store store = Store.instance;
    await store.applyRemoteQuestions(
      <Question>[
        _q('s1', subChapter: '8.2'),
        _q('s2', subChapter: '8.1'),
        _q('s3'),
        _q('s4', subChapter: '9.1', chapter: 'অধ্যায় ৯'),
      ],
      <String>{},
      persist: false,
    );
    expect(store.subChaptersFor(9, 'গণিত', 'অধ্যায় ৮'),
        <String>['8.1', '8.2']);
    expect(store.subChaptersFor(9, 'গণিত', ''), isEmpty);
    expect(store.subChaptersFor(9, 'পদার্থবিজ্ঞান', 'অধ্যায় ৮'), isEmpty);
  });

  test('made set saves in app and saved set delete works', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final Store store = Store.instance;
    final bool ok = await store.addSet(QuestionSet(
      id: 'subchapter-test-set',
      name: 'উপ-অধ্যায় টেস্ট সেট',
      questionIds: const <String>['s1', 's2'],
      createdAt: 2,
    ));
    expect(ok, isTrue);
    expect(store.sets.any((QuestionSet s) => s.id == 'subchapter-test-set'),
        isTrue);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<dynamic> saved =
        jsonDecode(prefs.getString('examelia_sets_v1') ?? '[]')
            as List<dynamic>;
    expect(
        saved.any((dynamic e) =>
            (e as Map)['id'] == 'subchapter-test-set'),
        isTrue);
    await store.deleteSet('subchapter-test-set');
    expect(store.sets.any((QuestionSet s) => s.id == 'subchapter-test-set'),
        isFalse);
    expect(store.deletedSetIds.contains('subchapter-test-set'), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final List<dynamic> after =
        jsonDecode(prefs.getString('examelia_sets_v1') ?? '[]')
            as List<dynamic>;
    expect(
        after.any((dynamic e) =>
            (e as Map)['id'] == 'subchapter-test-set'),
        isFalse);
  });

  testWidgets('sub-chapter chips: all, ৮.১, ৮.২, সাধারণ; empty hides',
      (WidgetTester tester) async {
    String selected = 'unset';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SubChapterChips(
          options: const <String>['8.1', '8.2'],
          selected: '',
          onSelected: (String v) => selected = v,
        ),
      ),
    ));
    expect(find.text('সব উপ-অধ্যায়'), findsOneWidget);
    expect(find.text('৮.১'), findsOneWidget);
    expect(find.text('৮.২'), findsOneWidget);
    expect(find.text('সাধারণ'), findsOneWidget);
    await tester.tap(find.text('৮.১'));
    expect(selected, '8.1');
    await tester.tap(find.text('সাধারণ'));
    expect(selected, kSubChapterGeneral);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SubChapterChips(
          options: <String>[],
          selected: '',
          onSelected: _noop,
        ),
      ),
    ));
    expect(find.byType(ChoiceChip), findsNothing);
  });

  group('numeric stepper', () {
    test('parseCountInput accepts Bangla digits and clamps', () {
      expect(parseCountInput('২৫', min: 0, max: 100), 25);
      expect(parseCountInput('25', min: 0, max: 100), 25);
      expect(parseCountInput('999', min: 0, max: 100), 100);
      expect(parseCountInput('0', min: 1, max: 300), 1);
      expect(parseCountInput('', min: 0, max: 100), isNull);
      expect(parseCountInput('abc', min: 0, max: 100), isNull);
    });

    testWidgets('tap number, type with numeric keyboard, +/- stay',
        (WidgetTester tester) async {
      int value = 10;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) =>
                NumericStepper(
              value: value,
              min: 0,
              max: 100,
              onChanged: (int v) => setState(() => value = v),
            ),
          ),
        ),
      ));
      // +/- tap still works.
      await tester.tap(find.byIcon(Icons.add_circle_outline));
      await tester.pump();
      expect(value, 11);
      await tester.tap(find.byIcon(Icons.remove_circle_outline));
      await tester.pump();
      expect(value, 10);
      // Tap the number: numeric keyboard field appears.
      await tester.tap(find.text('১০'));
      await tester.pump();
      expect(find.byType(TextField), findsOneWidget);
      final TextField field =
          tester.widget<TextField>(find.byType(TextField));
      expect(field.keyboardType, TextInputType.number);
      await tester.enterText(find.byType(TextField), '২৫');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(value, 25);
      // Over-max clamps.
      await tester.tap(find.text('২৫'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(value, 100);
    });

    testWidgets('long-press +/- repeats while held, stops at bounds',
        (WidgetTester tester) async {
      int value = 10;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) =>
                NumericStepper(
              value: value,
              min: 0,
              max: 100,
              onChanged: (int v) => setState(() => value = v),
            ),
          ),
        ),
      ));
      final TestGesture plus =
          await tester.startGesture(tester.getCenter(
              find.byIcon(Icons.add_circle_outline)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 500));
      final int held = value;
      expect(held, greaterThan(11));
      await plus.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(value, held); // released: no more increase

      final TestGesture minus =
          await tester.startGesture(tester.getCenter(
              find.byIcon(Icons.remove_circle_outline)));
      await tester.pump(const Duration(milliseconds: 600));
      for (int i = 0; i < 40 && value > 0; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(value, 0); // down to 0, never below
      await minus.up();
      await tester.pump(const Duration(milliseconds: 300));
      expect(value, 0);
    });
  });

  test('fallback wiring + SQL present in source', () {
    final String auth = File('lib/auth_service.dart').readAsStringSync();
    expect(auth, contains("'p_sub_chapter': subChapter"));
    expect(auth, contains("PackDownloadException('subchapter')"));
    expect(auth, contains('isSubChapterColumnMissingError'));
    final String screens = File('lib/screens.dart').readAsStringSync();
    // QuestionScreen (panel + list), Auto, Self Test, Formula.
    expect('SubChapterChips('.allMatches(screens).length,
        greaterThanOrEqualTo(6));
    expect('NumericStepper('.allMatches(screens).length,
        greaterThanOrEqualTo(4));
    final String sql =
        File('supabase/examelia-subchapter-run-once.sql').readAsStringSync();
    expect(sql, contains('add column if not exists sub_chapter'));
    expect(sql, contains("p_sub_chapter text default ''"));
    expect(sql, contains("'__general__'"));
  });
}

void _noop(String _) {}
