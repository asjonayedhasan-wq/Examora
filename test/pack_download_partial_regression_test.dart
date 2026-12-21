import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter, ২০২৬-১২-২২, উচ্চতর গণিত): subject
// download percent দেখিয়ে মাঝপথে ভাঙলে ভেতরে ফাঁকা থাকত,
// আবার download চাইত। কারণ: page জমিয়ে শেষে একবার merge —
// এক page fail হলেই জমানো সব ফেলে দেওয়া হতো। এখন আংশিক
// save + resume cursor + ছোট page retry, complete marker
// শুধু সত্যিই শেষ হলেই।
void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();

  test('partial download is saved, not discarded on page failure', () {
    // মাঝপথে flush: merge + disk save, complete marker ছাড়া।
    expect(auth, contains('flushCollected(markComplete: false)'));
    expect(auth, contains('sincePersist >= 1600'));
    // Fail হলে throw নয়: যা এসেছে save করে ফেরত।
    expect(auth, contains('failed = true;'));
    expect(auth, contains('_packFailAt'));
    // পুরনো আচরণ (শেষে একবার merge, প্রথম page persist ছাড়া)
    // ফিরে আসবে না।
    expect(auth, isNot(contains('hadCached')));
    expect(auth, contains('int pageSize = 400;'));
  });

  test('download resumes from cursor with smaller pages on timeout', () {
    expect(auth, contains('_packCursorKey'));
    expect(auth, contains('_savePackCursor'));
    expect(auth, contains('int pageSize = 400;'));
    expect(auth, contains('pageSize = pageSize ~/ 2'));
    // Cache-এ প্রশ্ন না থাকলে cursor বিশ্বাস নয়।
    expect(auth, contains('hasSubjectQuestions(classNo, subject)'));
  });

  test('complete marker only when truly finished, all name variants', () {
    expect(auth, contains('final bool markComplete = chapter.isEmpty && complete;'));
    expect(auth, contains('flushCollected(markComplete: markComplete)'));
    // সব subject-name variant-এর key-তে marker।
    expect(auth, contains('Store.subjectCacheKey(q.classNo, q.subject)'));
    // Stamp শুধু complete হলেই।
    expect(auth, contains('if (!markComplete || alreadyFetched + fetched == 0)'));
  });

  test('subject and chapter show same state, no popup loop after failure',
      () {
    expect(auth, contains('bool packRecentlyFailed'));
    // Subject tile আর chapter — দুই জায়গাতেই একই নিয়ম।
    expect('packRecentlyFailed(classNo, sub)'.allMatches(screens).length,
        greaterThanOrEqualTo(1));
    expect(
        'packRecentlyFailed(classNo, subject)'.allMatches(screens).length,
        greaterThanOrEqualTo(1));
    expect(screens, contains('isSubjectDownloaded(classNo, subject)'));
  });

  test('prefetch resumes partial subjects instead of skipping them', () {
    expect(auth, contains('isSubjectDownloaded(classNo, sub)) continue;'));
  });
}
