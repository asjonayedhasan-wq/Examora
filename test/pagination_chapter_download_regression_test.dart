import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pagination 25/page (daricomma ধাঁচে)', () {
    test('একবারে ২৫টা, মোট থেকে পেজ সংখ্যা', () {
      expect(kQuestionsPerPage, 25);
      expect(questionPageCount(0), 1);
      expect(questionPageCount(25), 1);
      expect(questionPageCount(26), 2);
      // daricomma HSC HM1 অধ্যায় ১: মোট ১২২০ -> ৪৯ পেজ।
      expect(questionPageCount(1220), 49);
    });

    test('পেজ clamp: সীমার বাইরে গেলে শেষ/প্রথম পেজ', () {
      expect(clampQuestionPage(0, 1220), 1);
      expect(clampQuestionPage(999, 1220), 49);
      expect(clampQuestionPage(3, 1220), 3);
    });

    test('নম্বর পেজ সারি: 1..7 … শেষ ধরনের ellipsis', () {
      expect(paginationWindow(1, 5), <int?>[1, 2, 3, 4, 5]);
      final List<int?> w = paginationWindow(1, 49);
      expect(w.first, 1);
      expect(w.last, 49);
      expect(w.contains(null), isTrue);
      final List<int?> mid = paginationWindow(25, 49);
      expect(mid.contains(25), isTrue);
      expect(mid.first, 1);
      expect(mid.last, 49);
    });
  });

  group('chapter download, subject download নয়', () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    final String authScreens = File('lib/auth_screens.dart').readAsStringSync();
    final String author = File('lib/author_screens.dart').readAsStringSync();
    final String auth = File('lib/auth_service.dart').readAsStringSync();

    test('user-facing কোথাও পুরো বিষয় download নেই', () {
      expect(screens.contains('.downloadPack('), isFalse);
      expect(authScreens.contains('.downloadPack('), isFalse);
      expect(screens.contains('বিষয়টা download'), isFalse);
      expect(screens.contains('সব প্রশ্ন download'), isFalse);
      // পরিচালনায় পুরনো subject pack tile নেই।
      expect(author.contains('প্রশ্ন pack বানাও'), isFalse);
      expect(author.contains('generateQuestionPacks'), isFalse);
    });

    test('বিষয়/অধ্যায় খুলতে download popup নেই', () {
      // openSubject/openChapter সরাসরি navigate করে।
      expect(screens.contains('Future<void> openSubject'), isTrue);
      final int i = screens.indexOf('Future<void> openSubject');
      final String openSubject = screens.substring(i, i + 700);
      expect(openSubject.contains('showPackDownloading'), isFalse);
      final int j = screens.indexOf('void openChapter');
      final String openChapter = screens.substring(j, j + 900);
      expect(openChapter.contains('showPackDownloading'), isFalse);
    });

    test('অধ্যায় download বাটন তালিকার ওপরে, percentসহ', () {
      expect(screens.contains('_chapterDownloadBar()'), isTrue);
      expect(screens.contains('অধ্যায় download'), isTrue);
      expect(screens.contains('downloadChapter('), isTrue);
      // percent progress bar download-এর সময়।
      expect(screens.contains('packProgress'), isTrue);
      // অধ্যায় download-এ পুরো বিষয়ের pack file টানা হয় না।
      expect(auth.contains('if (chapter.isEmpty) {'), isTrue);
    });

    test('pagination UI: আগের/পরের/নম্বর, Page/Go নেই, append নয়', () {
      expect(screens.contains('_paginationBar()'), isTrue);
      // এক লাইনের preview ধাঁচে আগের/পরের শুধু < > তীর।
      expect(screens.contains("pageBtn('<'"), isTrue);
      expect(screens.contains("pageBtn('>'"), isTrue);
      // Page/Go input সরানো (akter, ২০২৬-১২-২৪)।
      expect(screens.contains("child: const Text('Go')"), isFalse);
      expect(screens.contains('fetchQuestionPage('), isTrue);
      // পুরনো append বাটন প্রশ্নের তালিকায় নেই (অন্য screen-এ
      // থাকতে পারে, QuestionScreen অংশে নয়)।
      final int q = screens.indexOf('class _QuestionScreenState');
      final int end = screens.indexOf('class QuestionCard', q);
      final String qScreen = screens.substring(q, end);
      expect(qScreen.contains('আরো প্রশ্ন দেখাও'), isFalse);
      expect(qScreen.contains('_visibleCount'), isFalse);
    });

    test('filter বদলালে পেজ ১, selection পেজ পেরিয়েও থাকে', () {
      expect(screens.contains('_filterSig != _loadedSig'), isTrue);
      expect(screens.contains('_page = 1;'), isTrue);
      // Selection Store-এ id ধরে, পেজ বদলালে মুছে না।
      expect(screens.contains('clearSelected('), isTrue);
      final int q = screens.indexOf('class _QuestionScreenState');
      final int end = screens.indexOf('class QuestionCard', q);
      final String qScreen = screens.substring(q, end);
      expect(qScreen.contains('_goToPage'), isTrue);
      final int go = qScreen.indexOf('void _goToPage');
      expect(
          qScreen.substring(go, go + 400).contains('clearSelected'), isFalse);
    });

    test('chapter marker key স্থির, offline অধ্যায় চেনা যায়', () {
      expect(Store.chapterCacheKey(11, 'উচ্চতর গণিত ২য় পত্র', 'অধ্যায় ১'),
          '11|উচ্চতর গণিত ২য় পত্র|অধ্যায় ১');
      expect(Store.chapterCacheKey(12, 'রসায়ন ১ম পত্র', 'অধ্যায় ২'),
          '11|রসায়ন ১ম পত্র|অধ্যায় ২');
    });

    test('background পুরো-বিষয় download বন্ধ', () {
      expect(auth.contains('void maybeRefreshPack'), isTrue);
      expect(auth.contains('void prefetchClass'), isTrue);
      final int i = auth.indexOf('void maybeRefreshPack');
      expect(auth.substring(i, i + 500).contains('downloadPack'), isFalse);
    });

    test('session মেয়াদ-শেষ fix আগের মতোই আছে', () {
      expect(auth.contains('packSessionUsable'), isTrue);
      expect(auth.contains('isExpired'), isTrue);
    });
  });
}
