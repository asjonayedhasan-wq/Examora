import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q5 Tag Questions (akter, 2026-12-27-bg):
// board format (a)-(e) 1x5=5, whole item, heading marks 5
// once far right, board+year once, merged whole-paper leak cut.
const String body = '(a) Everybody wants a better life, —?\n'
    '(b) Life seldom comes without hard work, —?\n'
    '(c) We have to work for this, —?\n'
    '(d) Most of us can hardly do the job, —?\n'
    "(e) Life isn't a bed of roses, —?";
const String stem = '9. Make tag questions of these statements: '
    '1×5=5 [Dhaka Board-2025]\n$body';
const String answer = "(a) Everybody wants a better life, don't they?";

Question q(String id, String s) => Question(
    id: id,
    classNo: 9,
    division: '',
    subject: 'English 2nd Paper',
    chapter: 'Tag Questions',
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

  test('Q5 slot marks 5 whole item canonical instruction total 100', () {
    final EnglishPatternSlot q5 = englishPatternSlots(9, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q5');
    expect(q5.marks, 5);
    expect(q5.count, 1);
    expect(q5.wholeTable, isTrue);
    expect(q5.instruction, 'Make tag questions of the following sentences.');
    expect(canonicalChapterInstruction('Tag Questions'), q5.instruction);
    expect(practiceInstructionFor('Tag Questions', <Question>[q('x', stem)]),
        q5.instruction);
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 2nd Paper');
    expect(slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    final SampleMarkRow row = englishSampleMarks(9, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '5');
    expect(row.marks, 5);
  });

  test('normalize: no source/marks/board, body intact split ok', () {
    final String n = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper', chapter: 'Tag Questions');
    expect(n, startsWith('Make tag questions of the following sentences.'));
    expect(n, isNot(contains('1×5')));
    expect(n, isNot(contains('Board')));
    expect(n, contains('(e) Life'));
    final QuestionInstruction? split = splitQuestionInstruction(n);
    expect(split, isNotNull);
    expect(split!.body, startsWith('(a)'));
  });

  test('merged whole-paper leak cut both sides', () {
    const String merged = '3. Read the text and fill in the gaps with the '
        'correct form of verbs. (a) — (go)\n'
        '6. Change the following sentences according to directions. '
        '(a) He is honest.\n'
        '9. Add tag questions to the statements below: 1×5=5\n$body\n'
        '10. Complete the passage using suitable connectors. '
        'Honesty is (a) — best policy.';
    final String n = normalizeEnglishStem(merged,
        subject: 'English 2nd Paper', chapter: 'Tag Questions');
    expect(n, contains('(a) Everybody'));
    expect(n, contains('(e) Life'));
    expect(n.toLowerCase(), isNot(contains('right form')));
    expect(n.toLowerCase(), isNot(contains('changing')));
    expect(n.toLowerCase(), isNot(contains('connector')));
  });

  test('paper heading marks 5 board once dedupe', () {
    final List<PaperBlock> blocks = paperFlowPaginate(
            <Question>[q('a', stem), q('b', stem)], PaperFormat())
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();
    final List<PaperBlock> heads = blocks
        .where((PaperBlock b) => b.text.contains('Make tag questions'))
        .toList();
    expect(heads.length, 1);
    expect(heads.first.marks, '5');
    expect(heads.first.text, isNot(contains('1×5')));
  });
}
