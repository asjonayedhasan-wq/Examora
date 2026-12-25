import 'dart:io';

import 'package:examelia/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Round -o (akter, ২০২৬-১২-২৫ screenshot): Seen/Unseen PERR,
// Cloze section item-এ প্রশ্ন না আসা, offline cache warning।
void main() {
  EnglishTopic topic(String title) => englishSectionsFor(9, 'English 1st Paper')
      .expand((EnglishSection e) => e.topics)
      .firstWhere((EnglishTopic t) => t.title == title);

  test('ssc cloze/written topics resolve to imported chapter aliases', () {
    const List<String> chapters = <String>[
      'Poems (Q.8)',
      'Stories (Q.9)',
      'Matching (Q.6)',
      'Rearranging (Q.7)',
      'Cloze Test with Clues',
      'Cloze Test without Clues',
      'Writing Test',
    ];
    expect(resolveEnglishTopicChapter(topic('Matching'), chapters),
        'Matching (Q.6)');
    expect(resolveEnglishTopicChapter(topic('Rearrangement'), chapters),
        'Rearranging (Q.7)');
    expect(
        resolveEnglishTopicChapter(
            topic('Fill in the Blanks with Clues'), chapters),
        'Cloze Test with Clues');
    expect(
        resolveEnglishTopicChapter(
            topic('Fill in the Blanks without Clues'), chapters),
        'Cloze Test without Clues');
    expect(
        resolveEnglishTopicChapter(
            topic('Answering Questions from Poems'), chapters),
        'Poems (Q.8)');
    expect(
        resolveEnglishTopicChapter(
            topic('Answering Questions from Stories'), chapters),
        'Stories (Q.9)');
  });

  test('every english section topic all levels has a chapter filter', () {
    for (final (int, String) cs in <(int, String)>[
      (6, 'English 1st Paper'),
      (6, 'English 2nd Paper'),
      (7, 'English 2nd Paper'),
      (8, 'English 2nd Paper'),
      (9, 'English 1st Paper'),
      (9, 'English 2nd Paper'),
      (11, 'English 1st Paper'),
      (11, 'English 2nd Paper'),
      (13, 'English'),
    ]) {
      for (final EnglishSection sec in englishSectionsFor(cs.$1, cs.$2)) {
        for (final EnglishTopic t in sec.topics) {
          expect(t.chapterFilter.trim(), isNotEmpty,
              reason: '${cs.$1} ${cs.$2} ${t.title}');
          expect(
              resolveEnglishTopicChapter(t, const <String>[]).trim(),
              isNotEmpty,
              reason: '${cs.$1} ${cs.$2} ${t.title}');
        }
      }
    }
  });

  test('passage error codes are specific, not generic PERR', () {
    expect(passagePackErrorInfo(StateError('DL-HTTP-404')).$1, 'P404');
    expect(passagePackErrorInfo(StateError('DL-PARSE')).$1, 'PPARSE');
    expect(
        passagePackErrorInfo(const FormatException('bad json')).$1, 'PPARSE');
    expect(passagePackErrorInfo(StateError('DL-SAVE-Quota')).$1, 'PSAVE');
    expect(passagePackErrorInfo(Exception('cache save failed')).$1, 'PSAVE');
    expect(passagePackErrorInfo(StateError('DL-NET')).$1, 'PNET');
  });

  test('passage cache is pack file, not big prefs string; no duplicate error',
      () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    expect(screens.contains('readDownloadedPackFile(_destName)'), isTrue);
    expect(screens.contains("throw Exception('cache save failed')"), isFalse);
    expect(screens.contains('Offline cache সেভ হয়নি'), isTrue);
    final String store = File('lib/store.dart').readAsStringSync();
    expect(store.contains("remote_cache_v1.json"), isTrue);
  });
}
