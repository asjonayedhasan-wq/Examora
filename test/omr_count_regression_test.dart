import 'dart:io';

import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';

Question q(String type) => Question(
      id: type,
      classNo: 11,
      division: '',
      subject: '',
      chapter: '',
      source: 'general',
      type: type,
      stem: '',
      options: const <String>['a', 'b', 'c', 'd'],
    );

void main() {
  test('paper OMR count is actual MCQ count, not stuck at 30', () {
    final List<Question> paper = <Question>[
      for (int i = 0; i < 37; i++) q('mcq'),
      q('cq'),
      q('short'),
    ];
    expect(omrPaperMcqCount(paper), 37);
    expect(omrPaperMcqCount(<Question>[q('MCQ'), q(' mcq ')]), 2);
  });

  test('OMR count editable, Bangla digits work', () {
    expect(parseOmrCount('37'), 37);
    expect(parseOmrCount('৩৭'), 37);
    expect(parseOmrCount('', fallback: 37), 37);
    expect(parseOmrCount('0'), 1);
  });

  test('dialog count not disabled and always passed through', () {
    final String src = File('lib/screens.dart').readAsStringSync();
    expect(src, isNot(contains('enabled: fixedCount == null')));
    expect(src, contains('count: n,'));
    expect(src, isNot(contains('count: paperQuestions == null ? n : null')));
  });
}
