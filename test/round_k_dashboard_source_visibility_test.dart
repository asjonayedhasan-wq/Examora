import 'dart:io';

import 'package:examelia/data.dart';
import 'package:examelia/screens.dart'
    show autoSourceChipDisabled, autoSourceOptionsFor;
import 'package:flutter_test/flutter_test.dart';

// akter ২০২৬-১২-২৫: ক্লাস ১-৮ dashboard-এ School সারি নয়,
// source filter-এ School/College disabled; English 1st
// (SSC/HSC/Admission) dashboard/filter-এ Textbook option-ই নয়।
void main() {
  test('class 1-8 school/college dashboard hidden, filter disabled', () {
    for (int c = 1; c <= 8; c++) {
      expect(dashboardSourceHidden(c, 'বাংলা', 'school'), isTrue);
      expect(dashboardSourceHidden(c, 'English', 'college'), isTrue);
      expect(sourceFilterDisabled(c, 'school'), isTrue);
      expect(sourceFilterDisabled(c, 'college'), isTrue);
      expect(dashboardSourceHidden(c, 'বাংলা', 'textbook'), isFalse);
      expect(dashboardSourceHidden(c, 'বাংলা', 'extra'), isFalse);
      expect(sourceFilterDisabled(c, 'textbook'), isFalse);
    }
    expect(dashboardSourceHidden(9, 'গণিত', 'school'), isFalse);
    expect(sourceFilterDisabled(9, 'school'), isFalse);
    expect(autoSourceChipDisabled(6, 'school_college'), isTrue);
    expect(autoSourceChipDisabled(9, 'school_college'), isFalse);
  });

  test('english 1st SSC/HSC/Admission textbook absent everywhere', () {
    for (final int c in <int>[9, 11, 13]) {
      expect(isEnglishFirstPaperSubject(c, 'English 1st Paper'), isTrue);
      for (final String src in <String>['textbook', 'book', 'general']) {
        expect(dashboardSourceHidden(c, 'English 1st Paper', src), isTrue);
      }
      expect(dashboardSourceHidden(c, 'English 1st Paper', 'board'), isFalse);
      expect(
          autoSourceOptionsFor(c, subject: 'English 1st Paper')
              .map((e) => e.$1),
          isNot(contains('textbook')));
      expect(sourcesForSubject(c, 'English 1st Paper'),
          isNot(contains('textbook')));
    }
    // অন্য বিষয়/স্তর অপরিবর্তিত।
    expect(dashboardSourceHidden(9, 'গণিত', 'textbook'), isFalse);
    expect(isEnglishFirstPaperSubject(8, 'English 1st Paper'), isFalse);
    expect(autoSourceOptionsFor(9, subject: 'গণিত').map((e) => e.$1),
        contains('textbook'));
  });

  test('dashboard and filter wiring present, marker -k', () {
    final String author = File('lib/author_screens.dart').readAsStringSync();
    final String screens = File('lib/screens.dart').readAsStringSync();
    expect(author, contains('dashboardSourceHidden(classNo, subject, source)'));
    expect(author,
        contains('dashboardSourceHidden(classNo, r.subject, r.source)'));
    expect(screens, contains('disabled: sourceFilterDisabled(_classNo, src)'));
    expect(screens, contains('all.removeWhere'));
    expect(File('lib/theme.dart').readAsStringSync(),
        contains('build 2026.12.25-k'));
    // Web periodic cell: Column layout, লেখা গায়ে লাগে না।
    final String periodic =
        File('lib/periodic_table.dart').readAsStringSync();
    final int cellStart = periodic.indexOf('Widget _cellWidget');
    final String cell = periodic.substring(cellStart, cellStart + 3500);
    expect(cell, contains('Column('));
    expect(cell, contains('Expanded('));
    expect(cell, isNot(contains('Positioned.fill')));
    // Cell বড়, placeholder dim, tap-এ centre, perf cache।
    expect(periodic, contains('fitCell * 1.3'));
    expect(periodic, contains('? 0.8'));
    expect(periodic, contains(': 0.14'));
    expect(periodic, contains('_centreOn(raw)'));
    expect(periodic, contains('transformationController: _viewCtl'));
    expect(periodic, contains('_cachedTableSig'));
    expect(periodic, contains('final List<_El> shown'));
  });
}
