import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/data.dart';
import 'package:examelia/store.dart';

void main() {
  test('Q4 extra empty column and duplicate row removed', () {
    const text = 'Complete the table below with information from the passage.\n'
        '| No. | Information |  |\n|---|---|---|\n'
        '| (i) | Salman Khan was born in 1976 — Place: (i) ____ |  |\n'
        '| (iv) | (iv) ____ recognized Khan in 2012 |  |\n'
        '| (iv) | (iv) ____ recognized Khan in 2012 |  |\n'
        '| (v) | He was recognized as (v) ____ |  |';
    final t = parsePipeTable(text);
    expect(t, isNotNull);
    expect(t!.rows.first, ['No.', 'Information']);
    expect(t.rows.length, 4); // header + i + iv + v
    expect(t.rows.every((r) => r.length == 2), isTrue);
  });

  test('Q4 separator wider than header makes no empty column', () {
    const text = '| No. | Information |\n|---|---|---|\n'
        '| (i) | a ____ |\n| (ii) | b ____ |';
    final t = parsePipeTable(text);
    expect(t!.rows.first.length, 2);
    expect(t.rows[1], ['(i)', 'a ____']);
  });

  test('Q4 slot marks 5 once, order before Summary', () {
    final slots = englishPatternSlots(9, 'English 1st Paper');
    final q4 = slots.where((s) => s.q == 'Q4').toList();
    final q5 = slots.where((s) => s.q == 'Q5').toList();
    expect(q4.length, 1);
    expect(q4.first.marks, 5);
    expect(q4.first.wholeTable, isTrue);
    expect(slots.indexOf(q4.first) < slots.indexOf(q5.first), isTrue);
  });

  test('Q4 leading/trailing empty cells make no merged cell', () {
    const text = '| No. | Information |\n|---|---|\n'
        '|  | (i) | a ____ |\n| (ii) | b ____ |  |';
    final t = parsePipeTable(text);
    expect(t, isNotNull);
    expect(t!.rows.every((r) => r.length == 2), isTrue);
    expect(t.rows.expand((r) => r).any((c) => c.contains('|')), isFalse);
  });

  test('Q4 paper heading carries marks 5', () {
    final q = Question(
      id: 'q4-test',
      classNo: 9,
      division: '',
      subject: 'English 1st Paper',
      chapter: 'Q4 · Information Transfer',
      source: 'board',
      type: 'table',
      stem: 'Complete the table below with information from the passage.\n'
          '| No. | Information |\n|---|---|\n| (i) | a ____ |',
      options: const [],
      board: 'Dhaka Board',
      year: '2024',
    );
    final pages = paperFlowPaginate([q], PaperFormat());
    final blocks = pages.expand((p) => p).expand((c) => c).toList();
    final heading = blocks
        .where((b) =>
            b.kind == 'heading' && b.text.contains('Complete the table'))
        .toList();
    expect(heading, isNotEmpty);
    expect(heading.first.marks, '5');
  });
}
