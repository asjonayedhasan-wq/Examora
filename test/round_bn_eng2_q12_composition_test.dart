import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

const String stem = "Write a composition on 'Wonders of Modern Science'.";
const String answer = 'Wonders of Modern Science\n\nModern science has changed our life.';

Question q(String id, String s, {String source = 'board'}) => Question(
    id: id, classNo: 9, division: '', subject: 'English 2nd Paper',
    chapter: 'Composition', type: 'short', stem: s,
    options: const <String>[], answer: answer,
    board: source == 'board' ? 'ঢাকা' : '',
    year: source == 'board' ? '2025' : '', source: source);

void main() {
  test('marker bn', () => expect(kBuildMarker, 'build 2026.12.27-bn'));
  test('Q12 slot marks20 whole total100 sample instruction', () {
    final slots = englishPatternSlots(9, 'English 2nd Paper');
    final q12 = slots.firstWhere((s) => s.q == 'Q12');
    expect(q12.marks, 20); expect(q12.count, 1); expect(q12.wholeTable, isTrue);
    expect(q12.instruction, canonicalChapterInstruction('Composition'));
    expect(practiceInstructionFor('Composition', [q('x', stem)]), q12.instruction);
    expect(slots.fold<double>(0, (a, s) => a + s.marks), 100);
    final row = englishSampleMarks(9, '2nd').firstWhere((r) => r.q == '12');
    expect(row.marks, 20); expect(row.item, contains('Composition'));
  });
  test('normalize leaks marks board, topic intact', () {
    const dirty = 'Part B: Composition (40 marks)\n11. Write an application.\n'
        "12. $stem 20 [Dhaka Board-2025]";
    final n = normalizeEnglishStem(dirty, subject: 'English 2nd Paper', chapter: 'Composition');
    expect(n, contains('Wonders of Modern Science'));
    expect(n.toLowerCase(), isNot(contains('application')));
    expect(n, isNot(contains('Board'))); expect(n, isNot(startsWith('12')));
  });
  test('slot lookup and source tags', () {
    final e = englishPatternSlotFor(classNo: 9, subject: 'English 2nd Paper',
        chapter: 'Composition', stem: stem);
    expect(e?.q, 'Q12');
    expect(questionSourceTag(q('a', stem)), contains('2025'));
    expect(questionSourceTag(q('b', stem, source: 'extra')), 'Extra');
    expect(paperSourceTag(q('b', stem, source: 'school'), PaperFormat()), 'Extra');
  });
  test('paper heading marks20 board dedupe', () {
    final blocks = paperFlowPaginate([q('a', stem), q('b', stem)], PaperFormat())
        .expand((p) => p).expand((c) => c).toList();
    final heads = blocks.where((b) => b.text.contains('composition on the following')).toList();
    expect(heads.length, 1); expect(heads.first.marks, '20');
    expect(heads.first.boardTag, contains('2025'));
    expect(blocks.where((b) => b.text.contains('Wonders')).length, 1);
  });
}
