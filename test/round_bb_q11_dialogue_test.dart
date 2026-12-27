import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/theme.dart';

void main() {
  test('marker bb', () {
    expect(kBuildMarker, 'build 2026.12.27-bc');
  });
  test('SSC Q11 Dialogue slot marks 15', () {
    final slots = englishPatternSlots(9, 'English 1st Paper');
    final q11 = slots.firstWhere((s) => s.q == 'Q11');
    expect(q11.marks, 15);
    expect(slots.fold<double>(0, (a, s) => a + s.marks), 100);
  });
  test('email contamination removed, dialogue kept', () {
    final s = normalizeEnglishStem(
        'Write an e-mail to your friend about your preparation.\n'
        '11. Write a dialogue between you and your friend about '
        'the importance of reading newspaper. [Dhaka Board-2024] 15',
        subject: 'English 1st Paper',
        chapter: 'Dialogue');
    expect(s, startsWith('Write a dialogue between'));
    expect(s.toLowerCase(), isNot(contains('e-mail')));
    expect(s, isNot(contains('Board')));
    expect(s.trim(), endsWith('newspaper.'));
  });
  test('marks prefix and label removed', () {
    final s = normalizeEnglishStem(
        '15 Write a dialogue between a doctor and a patient.',
        subject: 'English 1st Paper',
        chapter: 'Dialogue');
    expect(s, 'Write a dialogue between a doctor and a patient.');
  });
  test('paragraph leak after dialogue removed', () {
    final s = normalizeEnglishStem(
        'Write a dialogue between two friends about a picnic.\n'
        'Write a paragraph on Your School.',
        subject: 'English 1st Paper',
        chapter: 'Dialogue');
    expect(s, 'Write a dialogue between two friends about a picnic.');
  });
}
