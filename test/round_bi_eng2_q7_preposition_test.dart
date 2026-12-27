import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q7 Prepositions (akter, 2026-12-27-bi):
// board format (a)-(e) 1x5=5, whole item, heading marks 5
// once far right, board+year once, merged leak cut.
const String body = 'Corruption is a curse for a nation. It is a great '
    'hindrance (a) — the development. For corrupt people, a nation will '
    'surely sink (b) — oblivion. The common people have no respect '
    '(c) — them. They are devoid (d) — honesty. Morality does not have '
    'any effect (e) — them.';
const String stem = '7. Fill in the gaps with appropriate prepositions. '
    '1×5=5 [Dhaka Board-2025]\n$body';
const String answer = '(a) to; (b) into; (c) for; (d) of; (e) on.';

Question q(String id, String s) => Question(
    id: id,
    classNo: 9,
    division: '',
    subject: 'English 2nd Paper',
    chapter: 'Preposition',
    type: 'short',
    stem: s,
    options: const <String>[],
    answer: answer,
    board: 'ঢাকা',
    year: '2025',
    source: 'board');

void main() {
  test('marker bi', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });

  test('Q7 slot marks 5 whole item canonical total 100 sample', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 2nd Paper');
    final EnglishPatternSlot q7 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q7');
    expect(q7.marks, 5);
    expect(q7.count, 1);
    expect(q7.wholeTable, isTrue);
    expect(q7.instruction, 'Fill in the gaps with appropriate prepositions.');
    expect(canonicalChapterInstruction('Preposition'), q7.instruction);
    expect(practiceInstructionFor('Preposition', <Question>[q('x', stem)]),
        q7.instruction);
    expect(slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    final SampleMarkRow row = englishSampleMarks(9, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '7');
    expect(row.marks, 5);
    expect(row.item, contains('1×5'));
  });

  test('normalize: no source/marks/board, gaps intact', () {
    final String n = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper', chapter: 'Preposition');
    expect(n, startsWith('Fill in the gaps with appropriate prepositions.'));
    expect(n, isNot(contains('1×5')));
    expect(n, isNot(contains('Board')));
    expect(n, isNot(startsWith('7.')));
    expect(n, contains('(e) — them'));
    final QuestionInstruction? split = splitQuestionInstruction(n);
    expect(split, isNotNull);
    expect(split!.body, startsWith('Corruption is'));
  });

  test('merged leak both sides cut, passage intact', () {
    const String merged = '6. Complete the text adding suffixes, prefixes '
        'or both with the root words given in the parenthesis: 0.5×10=5\n'
        'Knowledge (a) — (light) our mind.\n'
        '$stem\n'
        '8. Complete the passage using suitable connectors. '
        'Honesty is (a) — best policy.';
    final String n = normalizeEnglishStem(merged,
        subject: 'English 2nd Paper', chapter: 'Preposition');
    expect(n, contains('Corruption is'));
    expect(n, contains('(e) — them'));
    expect(n.toLowerCase(), isNot(contains('suffix')));
    expect(n.toLowerCase(), isNot(contains('connector')));
  });

  test('paper heading marks 5 board once dedupe', () {
    final List<PaperBlock> blocks = paperFlowPaginate(
            <Question>[q('a', stem), q('b', stem)], PaperFormat())
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();
    final List<PaperBlock> heads = blocks
        .where((PaperBlock b) => b.text.contains('appropriate prepositions'))
        .toList();
    expect(heads.length, 1);
    expect(heads.first.marks, '5');
    expect(heads.first.text, isNot(contains('1×5')));
    final List<PaperBlock> mains =
        blocks.where((PaperBlock b) => b.text.contains('Corruption is')).toList();
    expect(mains.length, 1);
  });
}
