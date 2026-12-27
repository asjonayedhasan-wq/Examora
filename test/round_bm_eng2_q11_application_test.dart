import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

const String stem =
    'Suppose, you are a student of class ten. Write an application to the Headmaster for a debating club.';
const String answer = '15 April 2025\nTo\nThe Headmaster\nSubject: Application for a debating club.\nSir,\nBody.\nYours obediently,\nA student';

Question q(String id, String s, {String source = 'board', String chapter = 'Formal Letter'}) =>
    Question(id: id, classNo: 9, division: '', subject: 'English 2nd Paper',
        chapter: chapter, type: 'short', stem: s, options: const <String>[],
        answer: answer, board: source == 'board' ? 'ঢাকা' : '', year: source == 'board' ? '2025' : '',
        source: source);

void main() {
  test('marker bm', () => expect(kBuildMarker, 'build 2026.12.27-bn'));
  test('Q11 slot marks10 whole total100 sample instruction', () {
    final slots = englishPatternSlots(9, 'English 2nd Paper');
    final q11 = slots.firstWhere((s) => s.q == 'Q11');
    expect(q11.marks, 10); expect(q11.count, 1); expect(q11.wholeTable, isTrue);
    expect(q11.instruction, canonicalChapterInstruction('Formal Letter'));
    expect(practiceInstructionFor('Formal Letter', [q('x', stem)]), q11.instruction);
    expect(slots.fold<double>(0, (a, s) => a + s.marks), 100);
    final row = englishSampleMarks(9, '2nd').firstWhere((r) => r.q == '11');
    expect(row.marks, 10); expect(row.item, contains('Application'));
  });
  test('normalize leaks marks board, class ten intact', () {
    const dirty = 'Part B: Composition (40 marks)\n10. Write a paragraph on X.\n'
        '11. $stem 10 [Dhaka Board-2025]\n12. Write a composition on Y.';
    final n = normalizeEnglishStem(dirty, subject: 'English 2nd Paper', chapter: 'Formal Letter');
    expect(n, contains('class ten')); expect(n, contains('debating club'));
    expect(n.toLowerCase(), isNot(contains('composition')));
    expect(n, isNot(contains('Board'))); expect(n, isNot(startsWith('11')));
  });
  test('email stem slots Q11, composition leaves', () {
    final e = englishPatternSlotFor(classNo: 9, subject: 'English 2nd Paper',
        chapter: 'Formal Letter', stem: 'Write an e-mail to your friend.');
    expect(e?.q, 'Q11');
    final c = englishPatternSlotFor(classNo: 9, subject: 'English 2nd Paper',
        chapter: 'Formal Letter', stem: 'Write a composition on My Hobby.');
    expect(c?.q, isNot('Q11'));
  });
  test('source tags board vs Extra', () {
    expect(questionSourceTag(q('a', stem)), contains('2025'));
    expect(questionSourceTag(q('b', stem, source: 'extra')), 'Extra');
    expect(paperSourceTag(q('b', stem, source: 'school'), PaperFormat()), 'Extra');
  });
  test('paper heading marks10 dedupe', () {
    final blocks = paperFlowPaginate([q('a', stem), q('b', stem)], PaperFormat())
        .expand((p) => p).expand((c) => c).toList();
    final heads = blocks.where((b) => b.text.contains('application/formal letter')).toList();
    expect(heads.length, 1); expect(heads.first.marks, '10');
    expect(blocks.where((b) => b.text.contains('debating club')).length, 1);
  });
}
