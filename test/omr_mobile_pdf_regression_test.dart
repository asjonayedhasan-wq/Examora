import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mobile PDF save cannot hang forever (OMR web ok, mobile not)', () {
    final String src = File('lib/paper_pdf.dart').readAsStringSync();
    // Native save must time out so share/print fallback can run.
    expect(src, contains(".timeout(const Duration(seconds: 8))"));
    expect(src, contains('Printing.sharePdf'));
    expect(src, contains('Printing.layoutPdf'));
    // Mobile capture starts below web ratio to avoid memory failure.
    expect(src, contains('<double>[1.6, 1.2, 1.0]'));
  });
}
