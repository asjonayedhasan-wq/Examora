import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();
  final int liveStart = screens.indexOf('class _LiveExamScreenState');
  final String live = screens.substring(liveStart, liveStart + 30000);

  test('Live MCQ tap debounces persist, no immediate prefs write', () {
    expect(live.contains('_answers[i] = j;'), isTrue);
    final int tap = live.indexOf('_answers[i] = j;');
    expect(live.substring(tap, tap + 200).contains('_persistSoon()'), isTrue);
    expect(live.contains('Duration(milliseconds: 700)'), isTrue);
  });

  test('Live session data encoded once, lifecycle flush keeps answers', () {
    expect(live.contains('late final String _dataJson'), isTrue);
    expect(live.contains('didChangeAppLifecycleState'), isTrue);
    expect(live.contains('WidgetsBindingObserver'), isTrue);
  });

  test('Live timer isolated and list lazy with warm math', () {
    expect(live.contains('ValueListenableBuilder<int>'), isTrue);
    expect(live.contains('ListView.builder'), isTrue);
    expect(live.contains('cacheExtent: 1000'), isTrue);
    expect(live.contains('_warmLiveMath'), isTrue);
  });

  test('marker -j', () {
    expect(File('lib/theme.dart').readAsStringSync(),
        contains('build 2026.12.25-l'));
  });
}
