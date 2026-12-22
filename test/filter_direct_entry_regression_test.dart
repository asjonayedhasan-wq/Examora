import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('সরাসরি অধ্যায়ে ঢোকা (akter Class Five গণিত ২০২৬-১২-২২)', () {
    test('সাধারণ অধ্যায় নাম database-এর পূর্ণ নামের সঙ্গে মেলে', () {
      // cache ফাঁকা থাকলে তালিকায় 'অধ্যায় ১', database-এ
      // 'অধ্যায় ১: গুণ ও ভাগ' — হুবহু মিলে ফাঁকা দেখাত।
      expect(chapterMatches('অধ্যায় ১: গুণ ও ভাগ', 'অধ্যায় ১'), isTrue);
      expect(chapterMatches('অধ্যায় ১', 'অধ্যায় ১: গুণ ও ভাগ'), isTrue);
      expect(chapterMatches('অধ্যায় ১: গুণ ও ভাগ', 'অধ্যায় ১: গুণ ও ভাগ'),
          isTrue);
      expect(chapterMatches('যেকোনো অধ্যায়', ''), isTrue);
    });

    test('অধ্যায় ১ আর অধ্যায় ১০ আলাদা থাকে', () {
      expect(
          chapterMatches('অধ্যায় ১০: উপাত্ত বিন্যস্তকরণ', 'অধ্যায় ১'), isFalse);
      expect(chapterMatches('অধ্যায় ২: গাণিতিক বাক্য', 'অধ্যায় ১'), isFalse);
      expect(chapterMatches('অধ্যায় ১১', 'অধ্যায় ১'), isFalse);
    });

    test('server regex একই সীমানা নিয়ম মানে', () {
      final RegExp re = RegExp(chapterFilterRegex('অধ্যায় ১'));
      expect(re.hasMatch('অধ্যায় ১: গুণ ও ভাগ'), isTrue);
      expect(re.hasMatch('অধ্যায় ১'), isTrue);
      expect(re.hasMatch('অধ্যায় ১০: উপাত্ত'), isFalse);
      expect(genericChapterPrefix('অধ্যায় ১: গুণ ও ভাগ'), 'অধ্যায় ১');
      expect(genericChapterPrefix('অধ্যায় ১'), isNull);
    });

    test('default source-এ book/general থাকে, প্রশ্ন লুকিয়ে থাকে না', () {
      // HSC/Admission-এর বড় অংশ source='book', পুরনো row
      // 'general' — default filter-এ না থাকলে সেগুলো কখনোই
      // আসত না (cache থেকে dynamic source আসার সুযোগও নেই)।
      for (final int c in <int>[1, 5, 8, 9, 11, 13]) {
        expect(sourcesForClass(c), contains('book'), reason: 'class $c');
        expect(sourcesForClass(c), contains('general'), reason: 'class $c');
      }
      expect(sourcesForSubject(11, 'উচ্চতর গণিত ২য় পত্র'), contains('book'));
      expect(sourceNames['book'], isNotNull);
    });

    test('পুরনো RPC অধ্যায়ে ০ দিলে direct query আবার দেখে', () {
      final String src = File('lib/auth_service.dart').readAsStringSync();
      expect(src, contains('total == 0 && chapter.isNotEmpty'));
      expect(src, contains('chapterFilterRegex(chapter)'));
      expect(src, contains('chapterFilterRegex(chapterFilter)'));
      final String sql =
          File('supabase/examelia-pagination-run-once.sql').readAsStringSync();
      expect(sql, contains('starts_with(q.chapter, p_chapter)'));
    });

    test('local filter-ও chapterMatches ব্যবহার করে', () {
      final String src = File('lib/screens.dart').readAsStringSync();
      expect(src, contains('chapterMatches(e.chapter, _chapter)'));
      expect(src, isNot(contains('e.chapter != _chapter')));
    });
  });
}
