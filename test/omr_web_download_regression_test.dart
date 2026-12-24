import 'dart:io';
import 'dart:typed_data';

import 'package:examelia/paper_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('OMR vector PDF builds without screen capture (30 + 37)', () async {
    for (final int count in <int>[30, 37]) {
      final Uint8List bytes = await buildOmrPdfBytes(
        options: OmrOptions(count: count),
        numbers: List<int>.generate(count, (int i) => i + 1),
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      expect(bytes.length, greaterThan(5000));
    }
    final Uint8List en = await buildOmrPdfBytes(
      options: const OmrOptions(count: 30, english: true),
      numbers: List<int>.generate(30, (int i) => i + 1),
    );
    expect(String.fromCharCodes(en.take(4)), '%PDF');
  });

  test('web OMR ready button + vector fallback', () {
    final String paper = File('lib/paper_pdf.dart').readAsStringSync();
    expect(paper, contains('_readyBytes'));
    expect(paper, contains('buildOmrPdfBytes'));
    expect(paper, contains('await savePdfBytes'));
  });

  test('web Home has app download card, mobile does not', () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    expect(screens, contains('if (kIsWeb)'));
    expect(screens, contains('showAppDownload(context)'));
    expect(screens, contains('app-arm64-v8a-release.apk'));
    expect(screens, contains('app-armeabi-v7a-release.apk'));
  });
}
