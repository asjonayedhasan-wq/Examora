import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formula card: pastel alternating, big formula, symbols below', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    final int i = s.indexOf('Widget _formulaCard(');
    final int j = s.indexOf('Future<void> _editFormula(', i);
    expect(i, greaterThanOrEqualTo(0));
    expect(j, greaterThan(i));
    final String card = s.substring(i, j);
    // ছবির pastel রঙ, index অনুযায়ী একটার পর একটা বদলায়।
    expect(card, contains('pastelLight'));
    expect(card, contains('index % pastelLight.length'));
    expect(card, contains('0xFFE9E7E4')); // ধূসর
    expect(card, contains('0xFFD8F4F8')); // আকাশি
    expect(card, contains('0xFFFFF6C4')); // হলুদ
    // Dark/AMOLED-এ গাঢ় রূপ।
    expect(card, contains('pastelDark'));
    // বড় সূত্র ওপরে মাঝখানে, অর্থ নিচে আলাদা লাইনে মাঝখানে।
    expect(card, contains('fontSize: 36'));
    expect(card, contains('fontSize: 18'));
    expect(card.indexOf('fontSize: 36'),
        lessThan(card.indexOf('fontSize: 18')));
    expect(card, contains('textAlign: TextAlign.center'));
    // ওপরে বাম কোণে নম্বর।
    expect(card, contains('numStr(index + 1)'));
    // আগের format-এর strip/chip/ভেতরের বাক্স আর নেই।
    expect(card, isNot(contains('LinearGradient')));
    expect(card, isNot(contains('BorderRadius.circular(99)')));
  });
}
