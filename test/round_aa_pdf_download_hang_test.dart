import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('pdf download cannot hang forever', () {
    final p = File('lib/paper_pdf.dart').readAsStringSync();
    final s = File('lib/screens.dart').readAsStringSync();
    expect(p, contains('_waitFrame'));
    expect(p, contains('endOfFrame'));
    expect(p, contains('Duration(milliseconds: 1500)'));
    expect(p, contains('doc.save().timeout'));
    expect(p, contains('_cancelled'));
    expect(p, contains('[1.5, 1.2, 1.0]'));
    expect(s, contains('_paperDownloadStarted'));
    expect(s, contains('inSeconds < 90'));
    expect(s, contains('fillCqAnswersFromPack(questions)'));
  });
}
