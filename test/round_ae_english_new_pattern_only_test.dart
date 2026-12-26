import 'package:examelia/data.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> titles(int c, String s) => <String>[
      for (final EnglishSection sec in englishSectionsFor(c, s))
        for (final EnglishTopic t in sec.topics) '${t.marks} ${t.title}',
    ];

void main() {
  test('SSC 1st: shudhu Q6-Q11, old pattern nei', () {
    final List<String> t = titles(9, 'English 1st Paper');
    expect(t.length, 6);
    expect(t.first, contains('Q6'));
    expect(t.last, contains('Q11'));
    expect(t.join(' '), isNot(contains('Cloze')));
    expect(t.join(' '), isNot(contains('Letter')));
    expect(t.join(' '), isNot(contains('Graph')));
  });

  test('SSC 2nd: Q1-Q12 order, Substitution Q2', () {
    final List<String> t = titles(9, 'English 2nd Paper');
    expect(t.length, 12);
    expect(t[1], contains('Substitution Table'));
    expect(t.join(' '), isNot(contains('Narration')));
    expect(t.join(' '), isNot(contains('Matching')));
    // Purono Cloze-with-Clues proshno Q1 slot-ei ashe.
    final List<String> ch = englishPatternChapters(9, 'English 2nd Paper',
        <String>['Cloze Test with Clues', 'Cloze Test without Clues', 'Substitution Table']);
    expect(ch.first, 'Cloze Test with Clues');
    expect(ch, contains('Substitution Table'));
    expect(ch, isNot(contains('Cloze Test without Clues')));
  });

  test('HSC 1st: Flow Chart Q2, Summary Q3, Writing Q7-Q11', () {
    final List<String> t = titles(11, 'English 1st Paper');
    expect(t.length, 10);
    expect(t[0], contains('Flow Chart'));
    expect(t[1], contains('Summary'));
    expect(t[4], contains('Rearranging'));
    expect(t.join(' '), isNot(contains('Report')));
    expect(t.join(' '), isNot(contains('Appreciating')));
    final List<String> ch = englishPatternChapters(11, 'English 1st Paper',
        <String>['Q2: Flow Chart', 'Q3: Summary Writing', 'Part B: Cloze Test with Clues', 'Part B: Cloze Test without Clues']);
    expect(ch.take(4).toList(), <String>[
      'Q2: Flow Chart',
      'Q3: Summary Writing',
      'Part B: Cloze Test with Clues',
      'Part B: Cloze Test without Clues',
    ]);
  });

  test('HSC 2nd: shudhu Q1-Q16, Admission nei; Admission class 13-e thake',
      () {
    final List<String> t = titles(11, 'English 2nd Paper');
    expect(t.length, 16);
    expect(t.join(' '), isNot(contains('Admission')));
    expect(titles(13, 'English').join(' '), contains('Parts of Speech'));
  });

  test('Class 6-8 English sample pattern (build 171)', () {
    expect(titles(6, 'English 2nd Paper'), isNotEmpty);
    expect(englishPatternChapters(6, 'English 2nd Paper', <String>[]),
        isNotEmpty);
  });
}
