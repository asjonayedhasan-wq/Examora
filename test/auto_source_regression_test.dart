import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter, ২০২৬-১২-২১): Auto প্রশ্ন বানানোর আগে source
// বাছা যাবে — সব / বোর্ড / টেক্সটবুক / স্কুল-কলেজ / এক্সট্রা — আর
// generate শুধু বাছা source থেকেই হবে। সকালে শুধু source tag ছিল,
// selector ছিল না; এই test সেটা আবার হারাতে দেবে না।
void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();

  test('Auto source options exist: all/board/textbook/school-college/extra',
      () {
    expect(screens, contains('autoSourceOptions'));
    expect(screens, contains("('', 'সব source', 'All sources')"));
    expect(screens, contains("('board', 'বোর্ড প্রশ্ন', 'Board')"));
    expect(screens, contains("('textbook', 'টেক্সটবুক প্রশ্ন', 'Textbook')"));
    expect(screens,
        contains("('school_college', 'স্কুল/কলেজ প্রশ্ন', 'School/College')"));
    expect(screens, contains("('extra', 'এক্সট্রা প্রশ্ন', 'Extra')"));
  });

  test('school_college matches school and college only', () {
    expect(screens, contains("selected == 'school_college'"));
    expect(screens,
        contains("questionSource == 'school' || questionSource == 'college'"));
    expect(screens, contains('if (selected.isEmpty) return true;'));
    expect(screens, contains('return questionSource == selected;'));
  });

  test('Auto generate filters by chosen source before picking', () {
    expect(screens, contains("Set<String> _sources = <String>{''};"));
    expect(screens, contains('if (!autoSourcesMatch(_sources, q.source))'));
    expect(screens, contains('if (!autoSourcesMatch(sources, q.source))'));
    // Selector UI generate বাটনের আগেই থাকে।
    final int selectorAt =
        screens.indexOf("tr('কোন source থেকে প্রশ্ন বানাবা'");
    final int generateAt = screens.indexOf("tr('প্রশ্ন বানাও', 'Make questions')");
    expect(selectorAt, greaterThan(0));
    expect(generateAt, greaterThan(selectorAt));
  });

  test('+Auto dialog also offers source choice and filters pool', () {
    expect(screens, contains("tr('কোন source থেকে যোগ করবা'"));
    expect(screens, contains('if (!autoSourcesMatch(sources, q.source))'));
  });

  test('source tag still shown on generated question cards', () {
    expect(screens, contains('questionSourceTag(q)'));
    expect(screens, contains('String questionSourceTag(Question q)'));
  });

  test('ANR lazy list preserved in Auto screen', () {
    expect(screens, contains('SliverList.builder('));
    expect(screens, contains('cacheExtent: 250'));
  });
}
