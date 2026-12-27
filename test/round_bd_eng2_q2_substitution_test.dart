import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q2 Substitution Table (akter,
// 2026-12-27-bd): board format হুবহু 3 column, marks 5
// একবার, board+year ডানদিকে একবার, পুরো টেবিল এক item।
const String stem =
    'Make five sentences using parts of sentences from each column of the table below.\n'
    'Column 1: The Taj; It; Emperor Shahjahan\n'
    'Column 2: built; be; stands; is built\n'
    'Column 3: it as a tomb for his wife.; on a strong base.; at Agra in India.; made of fine white marbles.; one of the most beautiful building in the world.';

void main() {
  test('marker bd', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });
  test('Q2 slot marks 5 whole table', () {
    final EnglishPatternSlot q2 = englishPatternSlots(9, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q2');
    expect(q2.marks, 5);
    expect(q2.count, 1);
    expect(q2.wholeTable, isTrue);
    expect(canonicalChapterInstruction('Substitution Table'),
        startsWith('Make five sentences'));
  });
  test('parser: exact 3 columns, headers Column 1/2/3', () {
    final MatchingColumns? m = parseMatchingColumns(stem);
    expect(m, isNotNull);
    expect(m!.columns.length, 3);
    expect(m.headers, <String>['Column 1', 'Column 2', 'Column 3']);
    expect(m.columns[0].first, 'The Taj');
    expect(m.columns[2].length, 5);
  });
  test('paper heading marks 5 board once', () {
    final Question q = Question(
        id: 'ssc-eng2-board-dhaka-2025-q2',
        classNo: 9,
        division: '',
        subject: 'English 2nd Paper',
        chapter: 'Substitution Table',
        type: 'short',
        stem: stem,
        options: const <String>[],
        answer: '(a) Emperor Shahjahan built it as a tomb for his wife.',
        board: 'ঢাকা',
        year: '2025',
        source: 'board');
    final List<PaperBlock> blocks =
        paperFlowPaginate(<Question>[q], PaperFormat())
            .expand((List<List<PaperBlock>> p) => p)
            .expand((List<PaperBlock> c) => c)
            .toList();
    final PaperBlock head = blocks.firstWhere(
        (PaperBlock b) => b.kind == 'heading' && b.text.contains('Make five'));
    expect(head.marks, '5');
    expect(head.boardTag, contains('2025'));
  });
}
