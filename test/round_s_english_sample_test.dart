import 'package:flutter_test/flutter_test.dart';
// ignore: avoid_relative_lib_imports
import '../lib/english_sample.dart';

void main() {
  test('1st/2nd separate, totals', () {
    expect(englishSamplePaper(6, 'English 1st Paper'), '1st');
    expect(englishSamplePaper(6, 'English 2nd Paper'), '2nd');
    expect(englishSamplePaper(13, 'English'), 'admission');
    expect(englishSamplePaper(5, 'English'), isNull);
    int total(int c, String p) => englishSampleMarks(c, p)
        .fold<int>(0, (int a, SampleMarkRow r) => a + r.marks);
    expect(total(6, '1st'), 100);
    expect(total(8, '2nd'), 50);
    expect(total(9, '1st'), 100);
    expect(total(9, '2nd'), 100);
    expect(total(11, '1st'), 100);
    expect(total(11, '2nd'), 100);
    expect(englishSamplePackPath(9, '1st'),
        'samples/9/english-1st-paper.json');
    expect(englishSamplePackPath(9, '2nd'),
        'samples/9/english-2nd-paper.json');
  });
}
