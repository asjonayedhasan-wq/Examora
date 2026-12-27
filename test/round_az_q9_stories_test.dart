import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/screens.dart';

void main() {
  test('SSC Q9 Stories slot: 8 questions any five marks 10', () {
    final slots = englishPatternSlots(9, 'English 1st Paper');
    final q9 = slots.firstWhere((s) => s.q == 'Q9');
    expect(q9.marks, 10);
    expect(q9.count, 8);
    expect(q9.effectiveAnswerCount, 5);
    expect(q9.perItemMarks, 2);
    expect(q9.instruction,
        'Answer the following questions (any five) from the stories of your text book:');
  });
  test('stories sample count 8', () {
    expect(passageSampleCount(9, 'Q9 · Stories', 'Q9'), 8);
  });
  test('Q8 poems count 8 any five', () {
    final slots = englishPatternSlots(9, 'English 1st Paper');
    final q8 = slots.firstWhere((s) => s.q == 'Q8');
    expect(q8.count, 8);
    expect(q8.effectiveAnswerCount, 5);
    expect(q8.marks, 10);
  });
}
