import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/screens.dart';

void main() {
  test('SSC Q8 Poems slot marks 10 any five of seven', () {
    final slots = englishPatternSlots(9, 'English 1st Paper');
    final q8 = slots.firstWhere((s) => s.q == 'Q8');
    expect(q8.marks, 10);
    expect(q8.count, 8);
    expect(q8.effectiveAnswerCount, 5);
    expect(q8.perItemMarks, 2);
  });
  test('poem sample count 8', () {
    expect(passageSampleCount(9, 'Q8 · Poems', 'Q8'), 8);
  });
  test('poem standard select picks 8', () {
    final passage = <String, dynamic>{
      'kind': 'poem', 'title': 'Books', 'passage': 'x',
      'questions': [for (int i = 0; i < 10; i++)
        {'id': 'p$i', 'section': 'Q8', 'type': 'short', 'stem': 'Q$i?'}],
    };
    final (idx, _) = standardPassageSelectPlan(9, passage);
    expect(idx.length, 8);
  });
}
