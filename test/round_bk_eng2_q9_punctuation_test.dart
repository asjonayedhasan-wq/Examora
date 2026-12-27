import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q9 Punctuation (akter, 2026.12.27-bl):
// board format 0.5x10=5, whole text, heading marks 5 once
// far right, board+year once, Part B leak cut.
const String body = 'what is the time by your watch he said its half '
    'past nine i replied i must go to school he said';
const String stem = '9. Use capitals and punctuation marks where '
    'necessary in the following text: 0.5×10=5 [Dhaka Board-2025]\n$body';
const String answer = '"What is the time by your watch?" he said.';

Question q(String id, String s) => Question(
    id: id,
    classNo: 9,
    division: '',
    subject: 'English 2nd Paper',
    chapter: 'Punctuation and Capitalization',
    type: 'short',
    stem: s,
    options: const <String>[],
    answer: answer,
    board: 'ঢাকা',
    year: '2025',
    source: 'board');

void main() {
  test('marker bk', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });

  test('Q9 slot marks 5 whole item canonical total 100 sample', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 2nd Paper');
    final EnglishPatternSlot q9 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q9');
    expect(q9.marks, 5);
    expect(q9.count, 1);
    expect(q9.wholeTable, isTrue);
    expect(q9.instruction,
        'Use capitals and punctuation marks where necessary in the following text:');
    expect(canonicalChapterInstruction('Punctuation and Capitalization'),
        q9.instruction);
    expect(
        practiceInstructionFor(
            'Punctuation and Capitalization', <Question>[q('x', stem)]),
        q9.instruction);
    expect(slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    final SampleMarkRow row = englishSampleMarks(9, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '9');
    expect(row.marks, 5);
    expect(row.item, contains('0.5×10'));
  });

  test('normalize: no source/marks/board, text intact', () {
    final String n = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper',
        chapter: 'Punctuation and Capitalization');
    expect(n, startsWith('Use capitals and punctuation marks'));
    expect(n, isNot(contains('0.5')));
    expect(n, isNot(contains('Board')));
    expect(n, isNot(startsWith('9.')));
    expect(n, contains('what is the time'));
  });

  test('merged leak both sides cut, text intact', () {
    const String merged = '8. Complete the passage using suitable '
        'connectors. 1×5=5\nHonesty is (a) — best policy.\n'
        '$stem\n'
        'Part B: Composition (40 marks)\n'
        '10. Write a paragraph on a tea stall.';
    final String n = normalizeEnglishStem(merged,
        subject: 'English 2nd Paper',
        chapter: 'Punctuation and Capitalization');
    expect(n, contains('what is the time'));
    expect(n.toLowerCase(), isNot(contains('connector')));
    expect(n.toLowerCase(), isNot(contains('composition')));
    expect(n.toLowerCase(), isNot(contains('paragraph')));
  });

  test('paper heading marks 5 dedupe', () {
    final List<PaperBlock> blocks = paperFlowPaginate(
            <Question>[q('a', stem), q('b', stem)], PaperFormat())
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();
    final List<PaperBlock> heads = blocks
        .where((PaperBlock b) => b.text.contains('punctuation marks'))
        .toList();
    expect(heads.length, 1);
    expect(heads.first.marks, '5');
    expect(heads.first.text, isNot(contains('0.5')));
    final List<PaperBlock> mains = blocks
        .where((PaperBlock b) => b.text.contains('what is the time'))
        .toList();
    expect(mains.length, 1);
  });
}
