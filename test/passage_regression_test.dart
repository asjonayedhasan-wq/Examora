import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Regression guard: English 1st (Class 6–HSC) passage —
// chapter > lesson (passage-only) > passage > meaning below >
// word meaning > MCQ/Short/Summary/Fill questions, board/school
// labels, file-storage download, Practice + Make দুই জায়গাতেই।
void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String auth = File('lib/auth_service.dart').readAsStringSync();

  test('entry for all English 1st classes 6-HSC, both modes', () {
    expect(auth, contains('bool isEnglishFirstPaper'));
    expect(auth, contains('<int>[6, 7, 8, 9, 11]'));
    expect(screens, contains('isEnglishFirstPaper(classNo, subject)'));
    expect(screens, contains('EnglishPassageEntry('));
    expect(screens, contains('makeMode: makeMode'));
  });

  test('chapter then lesson, passage-only lessons', () {
    expect(screens, contains('class PassagePackScreen'));
    expect(screens, contains('class PassageLessonScreen'));
    expect(screens, contains('_parsePassages(json).where(_hasPassageText)'));
    expect(screens, contains('passages.where(_hasPassageText)'));
    expect(screens, contains('_passageChapter'));
    expect(screens, contains('_passageLesson'));
    // "Unit 3: Lesson 1" chapter/lesson ভাগ হয়।
    expect(screens, contains("chapter.contains(':')"));
  });

  test('passage pack downloads from file storage like formulas', () {
    expect(auth, contains('passagePackPath'));
    expect(auth, contains('downloadPassagePack'));
    expect(auth, contains('_looksPassageJson'));
    expect(screens, contains('downloadPassagePack('));
    expect(screens, contains('passage_pack_'));
  });

  test('meaning below passage, word meaning after, then questions', () {
    final int passageAt = screens.indexOf("block('Passage', passageText");
    final int meaningAt = screens.indexOf('বাংলা অর্থ', passageAt);
    final int wordsAt = screens.indexOf('Word Meaning', meaningAt);
    expect(passageAt, greaterThan(-1));
    expect(meaningAt, greaterThan(passageAt));
    expect(wordsAt, greaterThan(meaningAt));
  });

  test('question groups and board/school labels', () {
    expect(screens, contains('_passageQuestionGroup'));
    expect(screens, contains("'Fill in the gaps'"));
    expect(screens, contains("'Summary'"));
    expect(screens, contains('_passageSourceLabels'));
    expect(screens, contains('_allPassageLabels'));
    expect(auth, contains("'sourceLabel'"));
    expect(auth, contains("'school'"));
    expect(auth, contains("'chapter': str"));
  });

  test('fullscreen reading mode: PDF-like page, wheel scroll, meaning hidden', () {
    expect(screens, contains('PassageFullscreenReadingScreen'));
    expect(screens, contains('Reading mode-এ পড়ো'));
    expect(screens, isNot(contains('InteractiveViewer'))); // wheel=scroll
    expect(screens, contains('Icons.text_increase'));
    expect(screens, contains('bool _showMeaning = false'));
    expect(screens, contains('TextAlign.justify'));
  });

  test('SSC marks distribution kept', () {
    expect(screens, contains("('Q1', 'Seen Passage · MCQ'"));
    expect(screens, contains('Part A Reading 70 + Part B Writing 30'));
  });
}
