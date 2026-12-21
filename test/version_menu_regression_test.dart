import 'dart:io';

import 'package:examelia/data.dart';
import 'package:examelia/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter, ২০২৬-১২-২২): English Version বই বাংলা
// বইয়ের সঙ্গে এক তালিকায় মিশে show করত। নিয়ম: ওপরে দুটো menu
// — বাংলা Version (default) আর English Version; এক version-এর
// তালিকায় অন্য version-এর বই থাকবে না। বাংলা/English পত্রের বই
// দুই version-এই একই, তাই দুই menu-তেই থাকবে।
void main() {
  const List<String> mixed = <String>[
    'বাংলা ১ম পত্র',
    'English 1st Paper',
    'উচ্চতর গণিত ১ম পত্র',
    'Higher Mathematics 1st Paper',
    'রসায়ন ১ম পত্র',
    'বাংলাদেশ ও বিশ্বপরিচয়',
  ];

  test('Bangla Version list has no English Version books', () {
    final List<String> bn =
        subjectsForVersion(mixed, englishVersion: false);
    expect(bn, contains('উচ্চতর গণিত ১ম পত্র'));
    expect(bn, contains('রসায়ন ১ম পত্র'));
    expect(bn, contains('বাংলাদেশ ও বিশ্বপরিচয়'));
    expect(bn, isNot(contains('Higher Mathematics 1st Paper')));
    expect(bn, isNot(contains('Chemistry 1st Paper')));
    // Common বই দুই menu-তেই।
    expect(bn, contains('বাংলা ১ম পত্র'));
    expect(bn, contains('English 1st Paper'));
  });

  test('English Version list has only English Version books', () {
    final List<String> en =
        subjectsForVersion(mixed, englishVersion: true);
    expect(en, contains('Higher Mathematics 1st Paper'));
    // তালিকায় না থাকলেও বাংলা বইয়ের English নাম আসবে।
    expect(en, contains('Chemistry 1st Paper'));
    expect(en, contains('Bangladesh and Global Studies'));
    expect(en, isNot(contains('উচ্চতর গণিত ১ম পত্র')));
    expect(en, isNot(contains('রসায়ন ১ম পত্র')));
    // Common বই দুই menu-তেই, duplicate নয়।
    expect(en.where((String s) => s == 'বাংলা ১ম পত্র').length, 1);
    expect(en, contains('English 1st Paper'));
  });

  test('unknown English-named subject is English Version only', () {
    expect(subjectInVersion('Higher Math 1st Paper', englishVersion: true),
        isTrue);
    expect(subjectInVersion('Higher Math 1st Paper', englishVersion: false),
        isFalse);
    expect(subjectInVersion('বাংলা ২য় পত্র', englishVersion: true), isTrue);
    expect(subjectInVersion('English 2nd Paper', englishVersion: false),
        isTrue);
  });

  test('counterpart switches the same book between versions', () {
    expect(
        versionCounterpart('উচ্চতর গণিত ১ম পত্র', englishVersion: true),
        'Higher Mathematics 1st Paper');
    expect(
        versionCounterpart('Higher Mathematics 1st Paper',
            englishVersion: false),
        'উচ্চতর গণিত ১ম পত্র');
    expect(versionCounterpart('English 1st Paper', englishVersion: true),
        'English 1st Paper');
  });

  testWidgets('VersionMenu shows both menus, Bangla default selectable',
      (WidgetTester tester) async {
    bool english = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) =>
              VersionMenu(
            englishVersion: english,
            onChanged: (bool v) => setState(() => english = v),
          ),
        ),
      ),
    ));
    expect(find.text('বাংলা Version'), findsOneWidget);
    expect(find.text('English Version'), findsOneWidget);
    await tester.tap(find.text('English Version'));
    await tester.pump();
    expect(english, isTrue);
    await tester.tap(find.text('বাংলা Version'));
    await tester.pump();
    expect(english, isFalse);
  });

  test('every subject surface uses the version menu', () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    final String author =
        File('lib/author_screens.dart').readAsStringSync();
    // SubjectScreen, filter, QuestionForm, Search, Auto, SelfTest,
    // Formula — প্রতিটায় VersionMenu।
    expect('VersionMenu('.allMatches(screens).length,
        greaterThanOrEqualTo(7));
    // পরিচালনা দুটো filter panel-এও।
    expect('VersionMenu('.allMatches(author).length, 2);
    expect(screens.contains('subjectsForVersion'), isTrue);
  });
}
