import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q6 Suffix/Prefix (akter, 2026-12-27-bh):
// board format (a)-(j) 0.5x10=5, whole item, heading marks 5
// once far right, board+year once, merged leak cut.
const String body = 'Customs are social habits. A (a) — (custom) practice '
    'may become (b) — (habit) and (c) — (use) in daily life. It gives '
    '(d) — (know) and (e) — (happy) to people. Such (f) — (behave) '
    'makes society (g) — (peace) and (h) — (strength) its unity. '
    'Children learn (i) — (respect) from their (j) — (teach).';
const String stem = '8. Complete the text adding suffixes, prefixes or '
    'both with the root words given in the parentheses: 0.5×10=5 '
    '[Dhaka Board-2025]\n$body';
const String answer = '(a) customary; (b) habitual; (c) useful; '
    '(d) knowledge; (e) happiness; (f) behaviour; (g) peaceful; '
    '(h) strengthens; (i) respect; (j) teachers.';

Question q(String id, String s) => Question(
    id: id,
    classNo: 9,
    division: '',
    subject: 'English 2nd Paper',
    chapter: 'Suffixes and Prefixes',
    type: 'short',
    stem: s,
    options: const <String>[],
    answer: answer,
    board: 'ঢাকা',
    year: '2025',
    source: 'board');

void main() {
  test('marker bh', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });

  test('Q6 slot marks 5 whole item canonical total 100 sample', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 2nd Paper');
    final EnglishPatternSlot q6 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q6');
    expect(q6.marks, 5);
    expect(q6.count, 1);
    expect(q6.wholeTable, isTrue);
    expect(q6.instruction,
        'Complete the text adding suffixes, prefixes or both with the root words given in the parentheses.');
    expect(canonicalChapterInstruction('Suffixes and Prefixes'),
        q6.instruction);
    expect(
        practiceInstructionFor('Suffixes and Prefixes', <Question>[q('x', stem)]),
        q6.instruction);
    expect(slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    final SampleMarkRow row = englishSampleMarks(9, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '6');
    expect(row.marks, 5);
    expect(row.item, contains('0.5×10'));
    expect(row.item, isNot(contains('1×5')));
  });

  test('normalize: no source/marks/board, lead-in and gaps intact', () {
    final String n = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper', chapter: 'Suffixes and Prefixes');
    expect(n, startsWith('Complete the text adding suffixes'));
    expect(n, isNot(contains('0.5')));
    expect(n, isNot(contains('Board')));
    expect(n, isNot(startsWith('8.')));
    expect(n, contains('Customs are social habits.'));
    expect(n, contains('(j) — (teach)'));
    final QuestionInstruction? split = splitQuestionInstruction(n);
    expect(split, isNotNull);
    expect(split!.body, startsWith('Customs are'));
  });

  test('merged leak both sides cut, passage intact', () {
    const String merged = '6. Change the following sentences according '
        'to directions. (a) He is honest.\n'
        '9. Make tag questions of these statements: (a) He is honest, —?\n'
        '$stem\n'
        '10. Complete the passage using suitable connectors. '
        'Honesty is (a) — best policy.';
    final String n = normalizeEnglishStem(merged,
        subject: 'English 2nd Paper', chapter: 'Suffixes and Prefixes');
    expect(n, contains('Customs are'));
    expect(n, contains('(j) — (teach)'));
    expect(n.toLowerCase(), isNot(contains('tag questions')));
    expect(n.toLowerCase(), isNot(contains('connector')));
    expect(n.toLowerCase(), isNot(contains('changing')));
  });

  test('paper heading marks 5 board once dedupe', () {
    final List<PaperBlock> blocks = paperFlowPaginate(
            <Question>[q('a', stem), q('b', stem)], PaperFormat())
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();
    final List<PaperBlock> heads = blocks
        .where((PaperBlock b) => b.text.contains('adding suffixes'))
        .toList();
    expect(heads.length, 1);
    expect(heads.first.marks, '5');
    expect(heads.first.text, isNot(contains('0.5')));
  });
}
