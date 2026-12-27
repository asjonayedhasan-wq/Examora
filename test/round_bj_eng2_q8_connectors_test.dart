import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q8 Connectors (akter, 2026-12-27-bj):
// board format (a)-(e) 1x5=5, whole item, heading marks 5
// once far right, board+year once, merged leak cut.
const String body = 'Honesty is the best policy. (a) — a man is honest, '
    'he is respected by all. (b) — he may be poor, he is happy. '
    '(c) — a dishonest man is hated by all. (d) — we should be honest '
    'in every sphere of life. (e) — honesty brings peace in mind.';
const String stem = '8. Complete the passage using suitable connectors. '
    '1×5=5 [Dhaka Board-2025]\n$body';
const String answer = '(a) If; (b) Though; (c) But; (d) So; (e) Moreover.';

Question q(String id, String s) => Question(
    id: id,
    classNo: 9,
    division: '',
    subject: 'English 2nd Paper',
    chapter: 'Connectors',
    type: 'short',
    stem: s,
    options: const <String>[],
    answer: answer,
    board: 'ঢাকা',
    year: '2025',
    source: 'board');

void main() {
  test('marker bj', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });

  test('Q8 slot marks 5 whole item canonical total 100 sample', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 2nd Paper');
    final EnglishPatternSlot q8 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q8');
    expect(q8.marks, 5);
    expect(q8.count, 1);
    expect(q8.wholeTable, isTrue);
    expect(q8.instruction, 'Complete the passage using suitable connectors.');
    expect(canonicalChapterInstruction('Connectors'), q8.instruction);
    expect(practiceInstructionFor('Connectors', <Question>[q('x', stem)]),
        q8.instruction);
    expect(slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    final SampleMarkRow row = englishSampleMarks(9, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '8');
    expect(row.marks, 5);
    expect(row.item, contains('1×5'));
  });

  test('normalize: no source/marks/board, gaps intact', () {
    final String n = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper', chapter: 'Connectors');
    expect(n, startsWith('Complete the passage using suitable connectors.'));
    expect(n, isNot(contains('1×5')));
    expect(n, isNot(contains('Board')));
    expect(n, isNot(startsWith('8.')));
    expect(n, contains('(e) — honesty'));
    final QuestionInstruction? split = splitQuestionInstruction(n);
    expect(split, isNotNull);
    expect(split!.body, startsWith('Honesty is'));
  });

  test('merged leak both sides cut, passage intact', () {
    const String merged = '7. Fill in the gaps with appropriate '
        'prepositions. 1×5=5\nCorruption is (a) — curse.\n'
        '$stem\n'
        '9. Rewrite the following text using capital letters and '
        'punctuation marks. once there was a king';
    final String n = normalizeEnglishStem(merged,
        subject: 'English 2nd Paper', chapter: 'Connectors');
    expect(n, contains('Honesty is'));
    expect(n, contains('(e) — honesty'));
    expect(n.toLowerCase(), isNot(contains('preposition')));
    expect(n.toLowerCase(), isNot(contains('punctuation')));
  });

  test('paper heading marks 5 board once dedupe', () {
    final List<PaperBlock> blocks = paperFlowPaginate(
            <Question>[q('a', stem), q('b', stem)], PaperFormat())
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();
    final List<PaperBlock> heads = blocks
        .where((PaperBlock b) => b.text.contains('suitable connectors'))
        .toList();
    expect(heads.length, 1);
    expect(heads.first.marks, '5');
    expect(heads.first.text, isNot(contains('1×5')));
    final List<PaperBlock> mains =
        blocks.where((PaperBlock b) => b.text.contains('Honesty is')).toList();
    expect(mains.length, 1);
  });
}
