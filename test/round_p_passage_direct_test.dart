import 'dart:io';
import 'package:examelia/data.dart';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('specific passage errors', () {
    expect(passagePackErrorInfo(StateError('DL-TRUNCATED-10/99')).$1, 'PTRUNC');
    expect(passagePackErrorInfo(StateError('DL-PLATFORM-x')).$1, 'PPLAT');
    expect(passagePackErrorInfo(StateError('DL-FAILED')).$1, 'PFAIL');
    expect(passagePackErrorInfo(StateError('DL-HTTP-404')).$1, 'P404');
    expect(passagePackErrorInfo(Exception('weird-thing')).$1, contains('weird'));
  });
  test('passage open bypasses engine and prefs-first', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    final int i = s.indexOf('Future<String> _downloadDirect');
    expect(i, greaterThan(0));
    final String seg = s.substring(i, i + 6000);
    expect(seg.contains('DL-TRUNCATED'), isTrue);
    expect(seg.contains('downloadPassagePack'), isFalse);
    expect(s.contains('Duration(milliseconds: 600), progress.dispose'), isTrue);
  });
}
