import 'dart:io';
import 'dart:typed_data';

import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Item 3 (akter, ২০২৬-১২-২৫): mobile Home OMR dialog-এ
// Generate চাপলে Home-এ ফিরে যেত — preview/download/error
// কিছুই নয়। কারণ ছিল preview push-এর আগে _loadHeader
// (prefs typed read) + PaperFormat.load await। এখন Generate
// synchronous preview push করে; ভুল type-এর
// examelia_header_* prefs থাকলেও preview খুলবেই।
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'Home OMR -> dialog -> Generate -> preview + Download icon, '
      'even with wrong-typed header prefs', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      // _loadHeader getString/getBool দিয়ে পড়লে throw করত।
      'examelia_header_institution': 123,
      'examelia_header_exam': true,
      'examelia_header_subject': 4.5,
      'examelia_header_show_institution': 'yes',
      'examelia_header_show_exam': 1,
      'examelia_paper_format_v1': 999,
    });
    Uint8List? savedBytes;
    String? savedName;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('examelia/downloads'),
      (MethodCall call) async {
        if (call.method == 'savePdf') {
          final Map<dynamic, dynamic> args =
              call.arguments as Map<dynamic, dynamic>;
          savedBytes = args['bytes'] as Uint8List;
          savedName = args['filename'] as String;
          return '/Downloads/Examelia/$savedName';
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('examelia/downloads'), null));
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HomeTab())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Home-এর OMR tile পর্যন্ত scroll করো (সবসময় চালু)।
    final Finder omrTile = find.text('OMR শিট');
    await tester.scrollUntilVisible(omrTile, 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pump();
    await tester.tap(omrTile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Dialog: marker + শুধু Generate বাটন।
    expect(find.text('OMR v2026.12.25'), findsOneWidget);
    expect(find.text('Generate'), findsOneWidget);
    await tester.tap(find.text('Generate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Preview খুলেছে, Download icon + button আছে, overflow নেই।
    expect(find.text('OMR শিট'), findsWidgets);
    expect(find.byIcon(Icons.download_outlined), findsWidgets);
    expect(find.text('Download করো'), findsOneWidget);
    expect(find.byType(FittedBox), findsWidgets);
    expect(tester.takeException(), isNull);

    // Download: vector PDF সরাসরি Downloads/Examelia-তে save,
    // সফল dialog-এর পরেও preview-তেই থাকে (silent pop নয়)।
    await tester.tap(find.text('Download করো'));
    for (int i = 0; i < 50 && savedBytes == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(savedBytes, isNotNull);
    expect(String.fromCharCodes(savedBytes!.take(4)), '%PDF');
    expect(savedName, contains('-omr-'));
    expect(find.text('Download হয়ে গেছে ✓'), findsOneWidget);
    await tester.tap(find.text('ঠিক আছে'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Download করো'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Pending timer/animation ঝুলিয়ে রেখো না।
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('preview fits narrow phone at large font scale',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        ),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => pushOmrPreview(
                  Navigator.of(context),
                  title: 'OMR',
                  omrOptions: const OmrOptions(
                    institution:
                        'A Very Long Institution Name That Keeps Going On',
                    examName: 'Half Yearly Examination 2026',
                    subject: 'Higher Mathematics',
                    count: 37,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byIcon(Icons.download_outlined), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('Generate path has zero awaits before preview push', () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    final int start = screens.indexOf('Future<void> showOmrGenerate(');
    final int end = screens.indexOf('class QuickActions', start);
    expect(start, greaterThan(0));
    expect(end, greaterThan(start));
    final String body = screens.substring(start, end);
    expect(body, contains('final NavigatorState navigator'));
    expect(body, contains('pushOmrPreview('));
    expect(body, contains('OMR v2026.12.25'));
    expect(body, contains('OMR-GEN-'));
    expect(body, isNot(contains('downloadPaperPdf(')));
    expect(body, isNot(contains('_loadHeader')));
    expect(body, isNot(contains('PaperFormat.load')));
    // Controllers disposed by dialog State.
    expect(body, contains('_institution.dispose()'));
    // Count is stepper-only 30/40/50 now (no text controller).
    expect(body, contains('snapOmrCount(widget.initialCount)'));
    expect(body, isNot(contains('_count.dispose()')));

    final String paper = File('lib/paper_pdf.dart').readAsStringSync();
    final int dl = paper.indexOf('Future<void> downloadPaperPdf(');
    final String dlBody = paper.substring(dl, dl + 900);
    // OMR branch pushes before any header/format await;
    // paper flow still loads header + format as before.
    expect(dlBody.indexOf('pushOmrPreview('),
        lessThan(dlBody.indexOf('await _loadHeader')));
    expect(dlBody, contains('await PaperFormat.load()'));
    // Download stage codes + finally reset.
    expect(paper, contains('OMR-PDF-'));
    expect(paper, contains('OMR-SAVE-'));
    expect(paper, contains('OMR-SHARE-'));
    expect(paper, contains('finally'));
  });

  test('buildOmrPdfBytes 30/37 valid PDF bytes', () async {
    for (final int count in <int>[30, 37]) {
      final Uint8List bytes = await buildOmrPdfBytes(
        options: OmrOptions(count: count),
        numbers: List<int>.generate(count, (int i) => i + 1),
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      expect(bytes.length, greaterThan(5000));
    }
  });
}
