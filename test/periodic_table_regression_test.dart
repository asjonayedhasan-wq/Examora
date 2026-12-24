import 'dart:io';

import 'package:examelia/periodic_table.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('periodic table has 118 elements, chemistry detection', () {
    expect(periodicElementCount, 118);
    expect(isChemistrySubject('রসায়ন ১ম পত্র'), isTrue);
    expect(isChemistrySubject('Chemistry'), isTrue);
    expect(isChemistrySubject('পদার্থবিজ্ঞান ১ম পত্র'), isFalse);
  });

  test('home and chemistry formula entries exist', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    expect(s, contains('PeriodicTableCard()'));
    expect(s, contains('isChemistrySubject(subject)'));
    expect(s, contains("import 'periodic_table.dart';"));
  });
}
