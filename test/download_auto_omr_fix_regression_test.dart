import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String paper = File('lib/paper_pdf.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();

  test('chapter download tries exact, generic, regex, then RPC', () {
    final int direct = auth.indexOf('directChapter(mode)');
    final int rpc = auth.indexOf("callPackRpc(withSubChapter:");
    expect(direct, greaterThan(0));
    expect(rpc, greaterThan(direct));
    expect(auth, contains("'exact',"));
    expect(auth, contains("'regex',"));
  });

  test('Auto pool waits long enough for slow server pages', () {
    expect(auth, contains('timeout(const Duration(seconds: 35))'));
    expect(screens, contains('fetchAutoPool('));
    expect(screens, contains('expandSourcesForServer(sources)'));
  });

  test('OMR download builds vector PDF, no screenshot capture', () {
    final int start = paper.indexOf('Future<void> _startOmrDownload()');
    final String body = paper.substring(start, start + 1600);
    expect(body, contains('buildOmrPdfBytes'));
    expect(body, isNot(contains('_capture()')));
    expect(body, isNot(contains('toImage')));
  });

  test('OMR entries all use showOmrGenerate, toggles unchanged', () {
    expect('showOmrGenerate(context'.allMatches(screens).length,
        greaterThanOrEqualTo(3));
    expect(screens, contains('Store.instance.omrInPaper'));
    expect(screens, contains('Store.instance.omrInSavedSet'));
  });
}
