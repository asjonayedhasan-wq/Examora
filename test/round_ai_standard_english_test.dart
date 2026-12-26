import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';

void main() {
  test('SSC/HSC English standard slots total 100 in pattern order', () {
    for (final (int c, String s) in <(int, String)>[
      (9, 'English 1st Paper'),
      (9, 'English 2nd Paper'),
      (11, 'English 1st Paper'),
      (11, 'English 2nd Paper'),
    ]) {
      final List<StandardEnglishSlot> slots = standardEnglishSlots(c, s);
      expect(slots.fold<int>(0, (int a, StandardEnglishSlot e) => a + e.marks),
          100,
          reason: '$c $s');
      expect(slots.first.q, 'Q1');
    }
    expect(
        standardEnglishSlots(9, 'English 1st Paper')
            .map((StandardEnglishSlot e) => e.q)
            .toList(),
        <String>[
          'Q1','Q2','Q3','Q4','Q5','Q6','Q7','Q8','Q9','Q10','Q11'
        ]);
    expect(
        standardEnglishSlots(11, 'English 1st Paper')
            .where((StandardEnglishSlot e) => e.q == 'Q2')
            .length,
        1);
    expect(isStandardEnglishAuto(9, 'গণিত'), isFalse);
  });

  test('paper standard slot marks counted once', () {
    Question q(String id, String chapter) => Question(
          id: id,
          classNo: 9,
          division: '',
          subject: 'English 1st Paper',
          chapter: chapter,
          source: 'board',
          type: 'short',
          stem: 'Question $id',
          options: const <String>[],
        );
    final Map<String, String> h = paperHeaderDefaults(<Question>[
      q('1', 'Q1 · Seen Passage MCQ [7]'),
      q('2', 'Q1 · Seen Passage MCQ'),
      q('3', 'Q10 · Completing Story [15]'),
    ]);
    expect(h['marks'], contains('১৭')); // 2 MCQ×1 + story 15 (real marks)
    expect(paperStandardSlot(q('x', 'Q7 · Paragraph [10]'))?.$3, '10');
  });
}
