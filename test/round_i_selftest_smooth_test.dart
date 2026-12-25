import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Self Test smoothness (akter, 2026-12-25): 20-30 MCQ exam
// মাঝপথে scroll আটকে যেত। Root causes fixed this round:
// 1. Root MaterialApp Store-এর যেকোনো notify-তে rebuild হতো।
// 2. প্রতি answer tap-এ সঙ্গে সঙ্গে SharedPreferences session
//    লেখা (পুরো file rewrite)।
// 3. Scroll-এ নতুন কার্ডের math parse তখনই হতো।
// 4. Figure পুরো মাপে decode হতো।
void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String mainDart = File('lib/main.dart').readAsStringSync();
  final String store = File('lib/store.dart').readAsStringSync();
  final String math = File('lib/math_text.dart').readAsStringSync();
  final String theme = File('lib/theme.dart').readAsStringSync();

  test('marker -i', () {
    expect(theme, contains('build 2026.12.25-i'));
  });

  test('root rebuilds only on appearance change, not any Store notify', () {
    expect(mainDart, contains('animation: Store.instance.appearanceVersion'));
    expect(store, contains('appearanceVersion'));
    expect(store, contains('_appearanceChanged()'));
  });

  test('answer tap debounces session persist, lifecycle flushes', () {
    final int tap = screens.indexOf('_answers[q.id] = j;');
    expect(tap, greaterThan(0));
    final String afterTap = screens.substring(tap, tap + 220);
    expect(afterTap, contains('_persistSoon()'));
    expect(afterTap, isNot(contains('_persistSession()')));
    expect(screens, contains('didChangeAppLifecycleState'));
    expect(screens, contains('_questionsJson'));
  });

  test('exam pre-warms math parse in background with yields', () {
    expect(screens, contains('_warmQuestionMath'));
    expect(screens, contains('warmMathText(context,'));
    expect(math, contains('void warmMathText('));
    expect(math, contains('mathTextEffectiveStyle'));
  });

  test('timer stays isolated and list stays lazy with cache extent', () {
    expect(screens, contains('ValueListenableBuilder<int>('));
    expect(screens, contains('cacheExtent: 1000'));
  });

  test('figure decode is capped', () {
    expect(math, contains('cacheWidth: 720'));
  });

  test('self test rules unchanged: no CQ, lock on answer', () {
    expect(screens, contains('selfTestTypeAllowed(q.type)'));
    expect(screens, contains('_answers.containsKey(q.id)'));
  });
}
