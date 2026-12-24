import 'dart:io';

import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = File('lib/store.dart').readAsStringSync();
  final screens = File('lib/screens.dart').readAsStringSync();
  final paper = File('lib/paper_pdf.dart').readAsStringSync();
  final auth = File('lib/auth_service.dart').readAsStringSync();

  test('settings secure file first, stale prefs never overwrite', () {
    expect(store, contains('examelia_settings_secure_v1'));
    expect(store, contains('await _writeSettingsSecure();'));
    expect(store,
        contains('(_settingsLoaded || _settingsDirty) ? null'));
    expect(store, contains('saveHomeCounts'));
  });

  test('formula download retries with cache-bust, anon key', () {
    expect(auth, contains('attempt < 3'));
    expect(auth, contains('cacheBust: attempt > 0'));
    expect(auth, contains('Bearer \$kSupabaseAnonKey'));
  });

  test('OMR layout bounded height (Expanded) + 30/page', () {
    expect(paper, contains('Expanded(child: _omrWidget(page, startSerial))'));
    expect(paper, contains('const int perPage = 30'));
  });

  test('count-up once per session only', () {
    expect(screens, contains('_sessionCountUpDone'));
  });

  testWidgets('count-up does not repeat on remount (scroll back)',
      (tester) async {
    Widget app(int v) => MaterialApp(
          home: Scaffold(
            body: AnimatedCountText(v,
                style: const TextStyle(fontSize: 17)),
          ),
        );
    await tester.pumpWidget(app(173659));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 2));
    // Remount like ListView scroll down/up: exact total at once.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpWidget(app(173659));
    await tester.pump();
    expect(find.text('১৭৩৬৫৯'), findsOneWidget);
  });

  testWidgets('OMR PDF actually generates and saves (30, Bangla)',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Uint8List? savedBytes;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('examelia/downloads'),
      (call) async {
        if (call.method == 'savePdf') {
          savedBytes =
              (call.arguments as Map)['bytes'] as Uint8List;
          return '/Downloads/Examelia/OMR-omr.pdf';
        }
        return null;
      },
    );
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        ctx = context;
        return const Scaffold(body: Text('home'));
      }),
    ));
    final future = downloadPaperPdf(
      ctx,
      title: 'OMR',
      questions: const [],
      omr: true,
      omrOptions: const OmrOptions(count: 30),
    );
    for (int i = 0; i < 60 && savedBytes == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
    }
    await future.timeout(const Duration(seconds: 5), onTimeout: () {});
    await tester.pump();
    expect(savedBytes, isNotNull,
        reason: 'OMR PDF bytes must reach savePdf');
    expect(String.fromCharCodes(savedBytes!.take(4)), '%PDF');
    expect(savedBytes!.length, greaterThan(10000));
  });
}
