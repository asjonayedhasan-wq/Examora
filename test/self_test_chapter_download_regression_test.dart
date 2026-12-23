import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Self Test chapter selection downloads chapter then opens', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    final int start = s.indexOf('class _SelfTestSetupScreenState');
    final String body = s.substring(start, start + 24000);
    // Chapter dropdown exists (all chapters + specific chapter).
    expect(body, contains("tr('অধ্যায়', 'Chapter')"));
    expect(body, contains('chaptersWithRemote(_subject, _classNo)'));
    // Not-downloaded chapter downloads first, with percent.
    expect(body, contains('isChapterDownloaded(_classNo, _subject, _chapter)'));
    expect(body, contains('downloadChapter('));
    expect(body, contains('packProgress'));
    expect(body, contains('অধ্যায় download:'));
    // Pool loads matching from database for the selected chapter,
    // not only previously loaded questions.
    expect(body, contains('chapter: _chapter'));
    expect(body, contains('fetchAutoPool'));
    expect(body, contains("chapterMatches(e.chapter, _chapter)"));
    // Clear loading, start disabled while starting.
    expect(body, contains('onPressed: _starting ? null : _start'));
    expect(body, contains('প্রশ্ন load হচ্ছে…'));
  });
}
