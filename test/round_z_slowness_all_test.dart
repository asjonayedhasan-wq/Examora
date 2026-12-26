import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String read(String p) => File(p).readAsStringSync();

void main() {
  test('marker z', () {
    expect(read('lib/theme.dart'), contains('build 2026.12.26-z'));
  });
  test('practice one fetch, real RPC limit, delayed prefetch', () {
    final String a = read('lib/auth_service.dart');
    final String s = read('lib/screens.dart');
    expect(a, contains("'p_limit': limit"));
    expect(s, isNot(contains('limit: 5')));
    expect(s, contains('Timer(const Duration(seconds: 2)'));
  });
  test('passage words closed, local card, cacheExtent', () {
    final String s = read('lib/screens.dart');
    expect(s, contains('bool _showWords = false'));
    expect(s, contains('cacheExtent: 900'));
    expect(s, contains('StatefulBuilder'));
  });
  test('self pool first, live cleanup parallel', () {
    final String s = read('lib/screens.dart');
    expect(s, contains('chapterNeedsDownload'));
    expect(s, contains('unawaited(_liveCleanup' 'Expired())'));
  });
  test('throttle debounce pdf wait', () {
    expect(read('lib/download_engine.dart'), contains('_lastProgressNotify'));
    expect(read('lib/store.dart'), contains('_selectionSaveTimer'));
    expect(read('lib/store.dart'), contains('_settingsSaveTimer'));
    expect(
        read('lib/paper_pdf.dart'), isNot(contains('hasNetFigure ? 900 : 60')));
  });
}
