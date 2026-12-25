import 'dart:io';
import 'dart:typed_data';

import 'package:examelia/paper_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('OMR Download builds vector PDF directly, never captures screen', () {
    final String paper = File('lib/paper_pdf.dart').readAsStringSync();
    final int start = paper.indexOf('Future<void> _startOmrDownload()');
    final int capture = paper.indexOf('Future<void> _capturePaperPdf()');
    expect(start, greaterThan(0));
    expect(capture, greaterThan(start));
    // Download tap -> vector bytes -> savePdfBytes (mobile) /
    // ready-button + downloadBytesWeb (web). No screenshot step.
    final String body = paper.substring(start, capture);
    expect(body, contains('buildOmrPdfBytes'));
    expect(body, contains('savePdfBytes'));
    expect(body, contains('downloadBytesWeb'));
    expect(body, contains('_readyBytes'));
    expect(body, isNot(contains('toImage')));
    expect(body, isNot(contains('RenderRepaintBoundary')));
    expect(body, isNot(contains('MethodChannel')));
    expect(body, isNot(contains('_capturePaperPdf()')));
    // Even if some entry reaches the paper capture path, OMR is
    // diverted to the vector builder before any capture happens.
    final String guard = paper.substring(capture, capture + 320);
    expect(guard, contains('if (widget.omr)'));
    expect(guard, contains('_downloadOmrVector()'));
    expect(paper.indexOf('_downloadOmrVector()'),
        lessThan(paper.indexOf('.toImage(pixelRatio:')));
  });

  test('all OMR entries share showOmrGenerate, toggles unchanged', () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    // Home (always on) + paper + saved-set entries.
    expect('showOmrGenerate(context'.allMatches(screens).length,
        greaterThanOrEqualTo(3));
    expect(screens, contains('Store.instance.omrInPaper'));
    expect(screens, contains('Store.instance.omrInSavedSet'));
  });

  test('buildOmrPdfBytes produces valid PDF bytes (30 and 37)', () async {
    for (final int count in <int>[30, 37]) {
      final Uint8List bytes = await buildOmrPdfBytes(
        options: OmrOptions(count: count),
        numbers: List<int>.generate(count, (int i) => i + 1),
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      expect(String.fromCharCodes(bytes.skip(bytes.length - 6)).trim(),
          endsWith('%%EOF'));
      expect(bytes.length, greaterThan(5000));
    }
    final Uint8List en = await buildOmrPdfBytes(
      options: const OmrOptions(count: 37, english: true),
      numbers: List<int>.generate(37, (int i) => i + 1),
    );
    expect(String.fromCharCodes(en.take(4)), '%PDF');
    expect(en.length, greaterThan(5000));
  });
}
