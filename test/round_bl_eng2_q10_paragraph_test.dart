import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q10 Paragraph (akter, 2026.12.27-bl):
// board format title only, marks 10 heading once far right,
// board+year once, sub-questions/leak cut, sample answer.
const String stem =
    "10. Write a paragraph on 'A Tea Stall'. 10 [Dhaka Board-2025]";
const String answer = 'A tea stall is a small shop where tea is sold.';

Question q(String id, String s) => Question(
    id: id,
    classNo: 9,
    division: '',
    subject: 'English 2nd Paper',
    chapter: 'Paragraph',
    type: 'short',
    stem: s,
    options: const <String>[],
    answer: answer,
    board: 'ঢাকা',
    year: '2025',
    source: 'board');

void main() {
  test('marker bl', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });

  test('Q10 slot marks 10 whole item canonical total 100 sample', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 2nd Paper');
    final EnglishPatternSlot q10 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q10');
    expect(q10.marks, 10);
    expect(q10.count, 1);
    expect(q10.wholeTable, isTrue);
    expect(q10.instruction, 'Write a paragraph on the following topic.');
    expect(canonicalChapterInstruction('Paragraph'), q10.instruction);
    expect(practiceInstructionFor('Paragraph', <Question>[q('x', stem)]),
        q10.instruction);
    expect(
        slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    final SampleMarkRow row = englishSampleMarks(9, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '10');
    expect(row.marks, 10);
    expect(row.item, contains('Paragraph'));
  });

  test('normalize: title only, no source/marks/board', () {
    final String n = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper', chapter: 'Paragraph');
    expect(n, "Write a paragraph on 'A Tea Stall'.");
    expect(n, isNot(contains('Board')));
    expect(n, isNot(startsWith('10.')));
  });

  test('sub-questions and Q11 leak cut, title intact', () {
    const String merged = 'Part B: Composition (40 marks)\n'
        "10. Write a paragraph on 'Our School Library' by answering "
        'the following questions:\n'
        '(a) Where is it situated?\n'
        '(b) How many books are there?\n'
        '11. Write an application to the headmaster.';
    final String n = normalizeEnglishStem(merged,
        subject: 'English 2nd Paper', chapter: 'Paragraph');
    expect(n, contains('Our School Library'));
    expect(n, isNot(contains('situated')));
    expect(n.toLowerCase(), isNot(contains('application')));
    expect(n.toLowerCase(), isNot(contains('composition')));
  });

  test('paper heading marks 10 dedupe', () {
    final List<PaperBlock> blocks = paperFlowPaginate(
            <Question>[q('a', stem), q('b', stem)], PaperFormat())
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();
    final List<PaperBlock> heads = blocks
        .where((PaperBlock b) =>
            b.text.contains('Write a paragraph on the following topic'))
        .toList();
    expect(heads.length, 1);
    expect(heads.first.marks, '10');
    final List<PaperBlock> mains = blocks
        .where((PaperBlock b) => b.text.contains('A Tea Stall'))
        .toList();
    expect(mains.length, 1);
    expect(mains.first.text, isNot(contains('Board')));
  });
}
