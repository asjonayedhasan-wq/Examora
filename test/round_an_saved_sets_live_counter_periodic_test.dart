// Round -an (akter, ২০২৬-১২-২৬):
// A) সেভ করা সেট ফোনের storage থেকে সঙ্গে সঙ্গে (internet
//    ছাড়া), সেটের প্রশ্নের নিজস্ব local cache, account push
//    retry + অবস্থা দেখা যায়, optionOrder optional column।
// B) Live Exam floating counter: উত্তর দিয়েছ/বাকি, সবসময়
//    ওপরে, প্রতি উত্তরে সঙ্গে সঙ্গে বদলায়।
// C) Periodic cell + PDF: পারমাণবিক সংখ্যা ও ভর সংখ্যা
//    হুবহু এক font size (decimal ভরেও), overflow নয়।
import 'dart:convert';
import 'dart:io';

import 'package:examelia/periodic_table.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Question _q(String id) => Question(
      id: id,
      classNo: 9,
      division: 'বিজ্ঞান',
      subject: 'রসায়ন',
      chapter: 'অধ্যায় ১',
      source: 'board',
      type: 'mcq',
      stem: 'প্রশ্ন $id',
      options: const <String>['ক অপশন', 'খ অপশন', 'গ অপশন', 'ঘ অপশন'],
      answer: 'ক',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('examelia_an_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => tmp.path,
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Store.instance.language = 'bn';
    Store.instance.sets = <QuestionSet>[];
    Store.instance.deletedSetIds.clear();
    Store.instance.resetSavedSetsLoadForTest();
    await Store.instance
        .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  group('A) saved sets local-first', () {
    test('loadSetsFast: ফোনের storage থেকে সেট, deleted বাদ, optionOrder থাকে',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'examelia_sets_v1': jsonEncode(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'set-1',
            'name': 'রসায়ন সেট',
            'questionIds': <String>['q1', 'q2'],
            'createdAt': 1766700000000,
            'optionOrder': <String, List<int>>{
              'q1': <int>[2, 0, 1, 3],
            },
          },
          <String, dynamic>{
            'id': 'set-deleted',
            'name': 'মুছে ফেলা',
            'questionIds': <String>['q9'],
            'createdAt': 1766700000001,
          },
        ]),
        'examelia_deleted_sets_v1': <String>['set-deleted'],
      });
      await Store.instance.loadSetsFast();
      expect(Store.instance.setsLoaded, isTrue);
      expect(Store.instance.sets.length, 1);
      expect(Store.instance.sets.single.id, 'set-1');
      expect(Store.instance.sets.single.questionIds, <String>['q1', 'q2']);
      expect(Store.instance.sets.single.optionOrder['q1'], <int>[2, 0, 1, 3]);
    });

    test('সেটের প্রশ্ন local cache থেকে পুরোটা ফেরত (internet ছাড়া)',
        () async {
      final Store store = Store.instance;
      await store.applyRemoteQuestions(
          <Question>[_q('q1'), _q('q2'), _q('q3')], <String>{},
          persist: false);
      store.sets = <QuestionSet>[
        QuestionSet(
          id: 'set-1',
          name: 'সেট',
          questionIds: <String>['q1', 'q2', 'q3'],
          createdAt: 1766700000000,
        ),
      ];
      await store.persistSavedSetQuestionsNow();
      // App restart-এর মতো: memory ফাঁকা, শুধু local cache।
      await store
          .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
      store.resetSavedSetsLoadForTest();
      expect(store.questionsOfSet(store.sets.single), isEmpty);
      await store.ensureSavedSetQuestionsLoaded();
      expect(store.questionsOfSet(store.sets.single).length, 3);
      expect(store.missingInSet(store.sets.single), 0);
    });

    test('root wiring: main/auth/screens', () {
      final String main = File('lib/main.dart').readAsStringSync();
      final String auth = File('lib/auth_service.dart').readAsStringSync();
      final String screens = File('lib/screens.dart').readAsStringSync();
      final String store = File('lib/store.dart').readAsStringSync();
      // প্রথম frame-এর আগেই local সেট load।
      expect(main, contains('loadSetsFast()'));
      // _loadInner-এ সবার আগে, বড় cache decode-এর আগে।
      expect(store.indexOf('await loadSetsFast();'),
          lessThan(store.indexOf('_decodeRemoteCache, remoteRaw')));
      // Push fail: retry + অবস্থা, নীরব নয়।
      expect(auth, contains('_schedulePushRetry'));
      expect(auth, contains('setPushFailed = true'));
      expect(screens, contains('setPushFailed'));
      // optionOrder: column থাকলে যায়, না থাকলে ছাড়াই —
      // SQL না চালালেও push/pull আটকায় না।
      expect(auth, contains("'option_order'"));
      expect(auth, contains('_optionOrderColMissing = true'));
      // সেট খুললে local আগে await, তারপর server।
      expect(auth, contains('ensureSavedSetQuestionsLoaded()'));
      expect(screens, contains('_loadingQuestions'));
      expect(screens, contains('openSavedSetPractice'));
      // Deleted-set startup load আগের round-এরটাই আছে।
      expect(
          store, contains("prefs.getStringList('examelia_deleted_sets_v1')"));
    });
  });

  group('B) Live Exam floating counter', () {
    testWidgets('উত্তর দিয়েছ/বাকি সবসময় ওপরে, প্রতি উত্তরে বদলায়',
        (WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: LiveExamScreen(data: <String, dynamic>{
          'code': 'TEST1',
          'title': 'Live Test',
          'end_at': DateTime.now()
              .add(const Duration(minutes: 30))
              .toUtc()
              .toIso8601String(),
          'questions': <Map<String, dynamic>>[
            <String, dynamic>{
              'i': 0,
              'type': 'mcq',
              'stem': 'প্রথম প্রশ্ন?',
              'options': <String>['এক', 'দুই'],
              'subject': 'রসায়ন',
            },
            <String, dynamic>{
              'i': 1,
              'type': 'mcq',
              'stem': 'দ্বিতীয় প্রশ্ন?',
              'options': <String>['তিন', 'চার'],
              'subject': 'রসায়ন',
            },
            <String, dynamic>{
              'i': 2,
              'type': 'short',
              'stem': 'সংক্ষিপ্ত প্রশ্ন?',
              'options': <String>[],
              'subject': 'রসায়ন',
            },
          ],
        }),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('উত্তর দিয়েছ ০টি · বাকি ৩টি'), findsOneWidget);

      // Option MathText (rich text) — rich finder লাগে।
      await tester.tap(find.text('এক', findRichText: true));
      await tester.pump();
      expect(find.text('উত্তর দিয়েছ ১টি · বাকি ২টি'), findsOneWidget);

      await tester.scrollUntilVisible(find.byType(TextField), 200);
      await tester.pump();
      // Counter scroll-এর পরেও ওপরে ভেসে আছে।
      expect(find.text('উত্তর দিয়েছ ১টি · বাকি ২টি'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'আমার উত্তর');
      await tester.pump();
      expect(find.text('উত্তর দিয়েছ ২টি · বাকি ১টি'), findsOneWidget);

      // লেখা মুছে ফেললে counter আবার কমে।
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.text('উত্তর দিয়েছ ১টি · বাকি ২টি'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('C) periodic corner numbers same size', () {
    test('সব z + সবচেয়ে লম্বা mass label: এক মাপেই cell-এ বসে', () {
      const List<String> masses = <String>[
        '1',
        '56',
        '207',
        '294',
        '35.5',
        '63.5',
        '55.85',
        '101.07',
        '190.23',
        '1.008',
        '55.845',
        '294.123',
      ];
      for (final double cell in <double>[20, 28, 40, 56, 96]) {
        final double pad = (cell * 0.07).clamp(2.0, 6.0);
        final double avail = ((cell - 4) - pad * 3) / 2;
        for (int z = 1; z <= 118; z++) {
          for (final String mass in masses) {
            final double size = periodicCornerFontSize(
                cell: cell, pad: pad, zLabel: '$z', massLabel: mass);
            for (final String label in <String>['$z', mass]) {
              final TextPainter painter = TextPainter(
                text: TextSpan(
                  text: label,
                  style: TextStyle(
                      fontSize: size, height: 1, fontWeight: FontWeight.w700),
                ),
                textDirection: TextDirection.ltr,
                maxLines: 1,
              )..layout();
              expect(painter.width, lessThanOrEqualTo(avail + 0.5),
                  reason: 'cell=$cell z=$z mass=$mass label=$label');
            }
          }
        }
      }
      // Decimal ভরে মাপ base-এর চেয়ে ছোট হলেও দুটোর জন্যই
      // একটাই মাপ ফেরত আসে (আলাদা FittedBox নয়)।
      final double fe = periodicCornerFontSize(
          cell: 40, pad: 2.8, zLabel: '26', massLabel: '55.85');
      expect(fe, lessThan(40 * 0.16));
      expect(
          periodicCornerFontSize(
              cell: 40, pad: 2.8, zLabel: '26', massLabel: '56'),
          greaterThan(fe));
    });

    test('PDF corner: এক মাপ, লম্বা decimal-এ ছোট, overflow নয়', () {
      expect(periodicPdfCornerFontSize(zLabel: '118', massLabel: '294'), 7);
      final double fe =
          periodicPdfCornerFontSize(zLabel: '26', massLabel: '55.85');
      expect(fe, lessThan(7));
      // আনুমানিক প্রস্থ cell-এর অর্ধেকে বসে।
      double units(String t) => t.codeUnits
          .fold(0.0, (double a, int c) => a + (c == 46 ? 0.32 : 0.62));
      for (final String mass in <String>['55.85', '101.07', '294.123']) {
        final double size =
            periodicPdfCornerFontSize(zLabel: '118', massLabel: mass);
        expect(units(mass) * size, lessThanOrEqualTo(16 + 0.01));
        expect(units('118') * size, lessThanOrEqualTo(16 + 0.01));
      }
      final String src = File('lib/periodic_table.dart').readAsStringSync();
      expect(src, contains('periodicPdfCornerFontSize('));
      expect(src, contains('periodicCornerFontSize('));
    });

    testWidgets('cell-এ z ও mass হুবহু এক font size (Fe/Cl/Og)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: PeriodicTableScreen()));
      await tester.pump();

      void checkCell(int z, String mass) {
        final Finder cell = find.byKey(ValueKey<String>('periodic-cell-$z'));
        final Text zText = tester
            .widget<Text>(find.descendant(of: cell, matching: find.text('$z')));
        final Text massText = tester
            .widget<Text>(find.descendant(of: cell, matching: find.text(mass)));
        expect(zText.style!.fontSize, massText.style!.fontSize,
            reason: 'z=$z mass=$mass');
        expect(
            tester
                .getSize(find.descendant(of: cell, matching: find.text('$z')))
                .height,
            closeTo(
                tester
                    .getSize(
                        find.descendant(of: cell, matching: find.text(mass)))
                    .height,
                0.6));
      }

      checkCell(26, '56'); // Fe
      checkCell(17, '35.5'); // Cl decimal
      checkCell(29, '63.5'); // Cu decimal
      checkCell(118, '294'); // Og সবচেয়ে বড়
      expect(tester.takeException(), isNull);
    });
  });

  test('marker -ao', () {
    expect(File('lib/theme.dart').readAsStringSync(),
        contains('build 2026.12.26-ao'));
  });
}
