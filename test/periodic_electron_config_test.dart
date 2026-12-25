import 'package:examelia/periodic_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Display string থেকে electron গোনা: noble core-এর Z +
// প্রতিটি subshell-এর superscript সংখ্যা।
int _electronSum(String config) {
  const Map<String, int> coreZ = <String, int>{
    'He': 2,
    'Ne': 10,
    'Ar': 18,
    'Kr': 36,
    'Xe': 54,
    'Rn': 86,
  };
  const String sup = '⁰¹²³⁴⁵⁶⁷⁸⁹';
  int sum = 0;
  for (final String part in config.split(' ')) {
    if (part.startsWith('[')) {
      sum += coreZ[part.substring(1, part.length - 1)]!;
      continue;
    }
    // যেমন '3d⁶', '4f¹⁴' — শেষের superscript অংশটাই সংখ্যা।
    final String digits = part
        .substring(2)
        .split('')
        .map((String ch) => '${sup.indexOf(ch)}')
        .join();
    expect(digits, isNot(contains('-1')),
        reason: 'bad superscript in "$config"');
    sum += int.parse(digits);
  }
  return sum;
}

void main() {
  test('all 118 electron configurations present, sum == Z', () {
    expect(periodicElementCount, 118);
    for (int z = 1; z <= 118; z++) {
      final String config = electronConfiguration(z);
      expect(config, isNotEmpty, reason: 'Z=$z');
      expect(_electronSum(config), z, reason: 'Z=$z: $config');
    }
  });

  test('spot-check exact configurations (incl. exceptions)', () {
    expect(electronConfiguration(1), '1s¹'); // H
    expect(electronConfiguration(2), '1s²'); // He
    expect(electronConfiguration(26), '[Ar] 3d⁶ 4s²'); // Fe
    expect(electronConfiguration(24), '[Ar] 3d⁵ 4s¹'); // Cr
    expect(electronConfiguration(29), '[Ar] 3d¹⁰ 4s¹'); // Cu
    expect(electronConfiguration(41), '[Kr] 4d⁴ 5s¹'); // Nb
    expect(electronConfiguration(42), '[Kr] 4d⁵ 5s¹'); // Mo
    expect(electronConfiguration(44), '[Kr] 4d⁷ 5s¹'); // Ru
    expect(electronConfiguration(45), '[Kr] 4d⁸ 5s¹'); // Rh
    expect(electronConfiguration(46), '[Kr] 4d¹⁰'); // Pd
    expect(electronConfiguration(47), '[Kr] 4d¹⁰ 5s¹'); // Ag
    expect(electronConfiguration(57), '[Xe] 5d¹ 6s²'); // La
    expect(electronConfiguration(58), '[Xe] 4f¹ 5d¹ 6s²'); // Ce
    expect(electronConfiguration(64), '[Xe] 4f⁷ 5d¹ 6s²'); // Gd
    expect(electronConfiguration(78), '[Xe] 4f¹⁴ 5d⁹ 6s¹'); // Pt
    expect(electronConfiguration(79), '[Xe] 4f¹⁴ 5d¹⁰ 6s¹'); // Au
    expect(electronConfiguration(89), '[Rn] 6d¹ 7s²'); // Ac
    expect(electronConfiguration(90), '[Rn] 6d² 7s²'); // Th
    expect(electronConfiguration(91), '[Rn] 5f² 6d¹ 7s²'); // Pa
    expect(electronConfiguration(92), '[Rn] 5f³ 6d¹ 7s²'); // U
    expect(electronConfiguration(93), '[Rn] 5f⁴ 6d¹ 7s²'); // Np
    expect(electronConfiguration(96), '[Rn] 5f⁷ 6d¹ 7s²'); // Cm
    expect(electronConfiguration(103), '[Rn] 5f¹⁴ 7s² 7p¹'); // Lr
    expect(electronConfiguration(118), '[Rn] 5f¹⁴ 6d¹⁰ 7s² 7p⁶'); // Og
  });

  testWidgets('View elements list + detail show electron configuration',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: PeriodicTableScreen()));
    await tester.pump();

    await tester.tap(find.text('মৌল দেখা'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Fe');
    await tester.pump();

    // List row-তেই বিন্যাস (subtitle-এর দ্বিতীয় লাইন)।
    expect(find.textContaining('[Ar] 3d⁶ 4s²'), findsOneWidget);

    await tester.tap(find.textContaining('[Ar] 3d⁶ 4s²'));
    await tester.pumpAndSettle();

    // Detail (bottom sheet)-এ label + বিন্যাস।
    expect(find.text('ইলেকট্রন বিন্যাস'), findsOneWidget);
    expect(find.text('[Ar] 3d⁶ 4s²'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('longest configuration (Og) fits small phone detail',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: PeriodicTableScreen()));
    await tester.pump();

    await tester.tap(find.text('মৌল দেখা'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '118');
    await tester.pump();
    await tester.tap(find.textContaining('[Rn] 5f¹⁴ 6d¹⁰ 7s² 7p⁶'));
    await tester.pumpAndSettle();

    expect(find.text('ইলেকট্রন বিন্যাস'), findsOneWidget);
    expect(find.text('[Rn] 5f¹⁴ 6d¹⁰ 7s² 7p⁶'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
