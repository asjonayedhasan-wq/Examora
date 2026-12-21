import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Regression guard: cache/internet থাকা সত্ত্বেও 'প্রশ্ন আসেনি'
// banner যেন আর না আসে।
void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String store = File('lib/store.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();

  test('refresh waits for cache load before deciding error', () {
    expect(auth, contains('await Store.instance.load()'));
    expect(store, contains('Future<void> load() => _loadJob'));
  });

  test('exact-count failure never aborts question fetch', () {
    expect(auth, isNot(contains('if (Store.instance.remoteCount == 0) rethrow')));
  });

  test('banner removed entirely, pull-down refresh stays', () {
    // akter ২০২৬-১২-২১: 'প্রশ্ন আসেনি Refresh চাপো' banner আর নয়।
    expect(screens, isNot(contains('প্রশ্ন আসেনি')));
    expect(auth, isNot(contains("'প্রশ্ন আসেনি। Refresh চাপো।'")));
    expect(screens, contains('RefreshIndicator('));
    expect(auth, contains('Store.instance.questions.isNotEmpty'));
    // 'নতুন প্রশ্ন যোগ হলে...' text-ও নয়; pill শুধু সত্যি নতুন থাকলে।
    expect(screens, isNot(contains('যোগ হলে এখানে চাপ দাও')));
    expect(screens, contains('if (AuthController.instance.hasNewQuestions)'));
    expect(auth, contains('hasNewQuestions = total > seen'));
    expect(screens, contains('checkNewQuestions()'));
  });

  test('subject download complete persists, percent popup everywhere', () {
    final String store = File('lib/store.dart').readAsStringSync();
    expect(store, contains('isSubjectDownloaded'));
    expect(store, contains('examelia_pack_complete_v1'));
    expect(auth, contains('packProgress'));
    expect(auth, contains('final bool markComplete = chapter.isEmpty && complete;'));
    expect(screens, contains('LinearProgressIndicator'));
    expect(screens, contains('isSubjectDownloaded(classNo, sub)'));
    expect(screens, contains('বিষয়টা download করা নেই'));
  });

  test('persisted cache string stays small enough for startup', () {
    expect(store, contains('8 * 1024 * 1024'));
  });
}
