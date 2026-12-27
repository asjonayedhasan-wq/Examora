import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q4 Changing Sentences (akter, 2026-12-27-bf):
// board format (a)-(j) 1x10=10, whole item, heading marks 10
// once far right, board+year once. Total root: Q1 10 + Q3 10
// (আগে ভুল 5+5, total 90) -> Grammar 60 + Writing 40 = 100।
const String body = '(a) He is honest. (Make it negative)\n'
    '(b) Very few cities are as big as Dhaka. (Use comparative)\n'
    '(c) He did the work. (Make it passive)\n'
    '(d) What a nice bird it is! (Make it assertive)\n'
    '(e) He is too weak to walk. (Use so...that)\n'
    '(f) Unless you study, you will fail. (Use if)\n'
    '(g) He went to market. (Make it interrogative)\n'
    '(h) He is poor but honest. (Make it complex)\n'
    '(i) Dhaka is the biggest city. (Use positive)\n'
    '(j) He works hard to shine. (Make it compound)';
const String stem = '4. Change the following sentences according to '
    'directions. 1×10=10 [Dhaka Board-2025]\n$body';
const String answer = '(a) He is not dishonest.';

Question q(String id, String s) => Question(
    id: id,
    classNo: 9,
    division: '',
    subject: 'English 2nd Paper',
    chapter: 'Changing Sentences',
    type: 'short',
    stem: s,
    options: const <String>[],
    answer: answer,
    board: 'ঢাকা',
    year: '2025',
    source: 'board');

void main() {
  test('marker bg', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });

  test('Q4 slot marks 10 whole item canonical instruction', () {
    final EnglishPatternSlot q4 = englishPatternSlots(9, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q4');
    expect(q4.marks, 10);
    expect(q4.count, 1);
    expect(q4.wholeTable, isTrue);
    expect(q4.instruction,
        'Change the following sentences according to directions.');
    expect(canonicalChapterInstruction('Changing Sentences'), q4.instruction);
    expect(practiceInstructionFor('Changing Sentences', <Question>[q('x', stem)]),
        q4.instruction);
  });

  test('English2 total 100 root: Q1 10 Q3 10', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 2nd Paper');
    expect(slots.map((EnglishPatternSlot s) => s.marks).toList(),
        <double>[10, 5, 10, 10, 5, 5, 5, 5, 5, 10, 10, 20]);
    expect(
        slots.fold<double>(
            0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    final List<SampleMarkRow> rows = englishSampleMarks(9, '2nd');
    expect(rows.fold<int>(0, (int a, SampleMarkRow r) => a + r.marks), 100);
    // HSC regression: Q5 Right Form 5-ই।
    final SampleMarkRow hsc = englishSampleMarks(11, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '5');
    expect(hsc.marks, 5);
  });

  test('normalize: no source/marks/board in stem, body intact', () {
    final String n = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper', chapter: 'Changing Sentences');
    expect(n, contains('according to directions'));
    expect(n, isNot(contains('1×10')));
    expect(n, isNot(contains('Dhaka Board')));
    expect(n, contains('(j) He works hard'));
  });

  test('paper heading marks 10 board once', () {
    final List<PaperBlock> blocks = paperFlowPaginate(
            <Question>[q('a', stem)], PaperFormat())
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();
    final PaperBlock head = blocks.firstWhere(
        (PaperBlock b) => b.text.contains('according to directions'));
    expect(head.marks, '10');
    expect(head.text, isNot(contains('1×10')));
  });
}
