import 'dart:io';
import 'dart:math';

import 'package:examelia/auth_service.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter, ২০২৬-১২-২২): Auto প্রশ্নে app crash/hang
// করত। কারণ: (১) pool cache-এ merge হলে প্রতিবার পুরো তালিকা
// rebuild + পুরো বিষয় encode/persist হতো, (২) type/পেজ
// sequential fetch-এ server ধীর হলে spinner অনন্তকাল, (৩) ফাঁকা
// বিষয় তালিকায় Dropdown value assertion crash, (৪) error হলে
// _generating আটকে থাকত (try/finally ছিল না)।
Question _q(String id, String type, {String stem = '', String source = 'board'}) {
  return Question(
    id: id,
    classNo: 11,
    division: 'বিজ্ঞান',
    subject: 'উচ্চতর গণিত ২য় পত্র',
    chapter: 'অধ্যায় ১',
    source: source,
    type: type,
    stem: stem.isEmpty ? 'প্রশ্ন $id' : stem,
    options: const <String>['ক', 'খ', 'গ', 'ঘ'],
  );
}

void main() {
  group('autoPickQuestions বড় pool-এও নিরাপদ', () {
    test('HM2 আকারের pool (৯ হাজার) থেকে ঠিক সংখ্যা, duplicate নয়', () {
      final List<Question> pool = <Question>[
        for (int i = 0; i < 6000; i++) _q('m$i', 'mcq'),
        for (int i = 0; i < 2000; i++) _q('c$i', 'cq'),
        for (int i = 0; i < 979; i++) _q('s$i', 'short'),
      ];
      final Stopwatch sw = Stopwatch()..start();
      final List<Question> out = autoPickQuestions(
        pool: pool,
        counts: const <String, int>{'mcq': 25, 'cq': 5, 'short': 10},
        accept: (Question q) => true,
        random: Random(42),
      );
      sw.stop();
      expect(out.length, 40);
      expect(out.map((Question q) => q.id).toSet().length, 40);
      expect(out.where((Question q) => q.type == 'mcq').length, 25);
      expect(out.where((Question q) => q.type == 'cq').length, 5);
      expect(out.where((Question q) => q.type == 'short').length, 10);
      // Main thread-এ বসে থাকার মতো কাজ নয়।
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });

    test('count pool-এর চেয়ে বেশি চাইলে যা আছে তাই, crash নয়', () {
      final List<Question> out = autoPickQuestions(
        pool: <Question>[_q('a', 'mcq'), _q('b', 'mcq')],
        counts: const <String, int>{'mcq': 100, 'cq': 100, 'short': 100},
        accept: (Question q) => true,
        random: Random(1),
      );
      expect(out.length, 2);
    });

    test('খালি pool / সব reject হলে খালি ফলাফল', () {
      expect(
        autoPickQuestions(
          pool: const <Question>[],
          counts: const <String, int>{'mcq': 10},
          accept: (Question q) => true,
        ),
        isEmpty,
      );
      expect(
        autoPickQuestions(
          pool: <Question>[_q('a', 'mcq')],
          counts: const <String, int>{'mcq': 10},
          accept: (Question q) => false,
        ),
        isEmpty,
      );
    });

    test('একই id আর একই stem দুইবার নয়, multi-source filter থাকে', () {
      final List<Question> pool = <Question>[
        _q('a', 'mcq', stem: 'একই প্রশ্ন', source: 'board'),
        _q('a', 'mcq', stem: 'একই প্রশ্ন', source: 'board'),
        _q('b', 'mcq', stem: 'একই প্রশ্ন', source: 'textbook'),
        _q('c', 'mcq', stem: 'অন্য প্রশ্ন', source: 'extra'),
        _q('d', 'mcq', stem: 'আরেক প্রশ্ন', source: 'school'),
      ];
      final List<Question> out = autoPickQuestions(
        pool: pool,
        counts: const <String, int>{'mcq': 10},
        accept: (Question q) =>
            autoSourcesMatch(<String>{'board', 'textbook'}, q.source),
        random: Random(7),
      );
      expect(out.length, 1);
      expect(out.first.stem, 'একই প্রশ্ন');
    });
  });

  group('safeDropdownValue crash বন্ধ করে', () {
    test('ফাঁকা তালিকায় null, value না থাকলে প্রথমটা', () {
      expect(safeDropdownValue('গণিত', const <String>[]), isNull);
      expect(safeDropdownValue('গণিত', const <String>['বাংলা', 'English']),
          'বাংলা');
      expect(safeDropdownValue('বাংলা', const <String>['বাংলা', 'English']),
          'বাংলা');
    });
  });

  group('autoPoolPages সীমিত পেজ', () {
    test('বড় বিষয়েও সর্বোচ্চ ৬ পেজ, আলাদা পেজ, প্রথম পেজসহ', () {
      final List<int> pages =
          AuthController.autoPoolPages(8979, 100, 123456);
      expect(pages.length, lessThanOrEqualTo(6));
      expect(pages.toSet().length, pages.length);
      expect(pages.first, 1);
      expect(pages.every((int p) => p >= 1 && p <= 360), isTrue);
    });

    test('ছোট বিষয়/এক পেজে শুধু প্রথম পেজ, infinite loop নয়', () {
      expect(AuthController.autoPoolPages(10, 10, 5), <int>[1]);
      expect(AuthController.autoPoolPages(0, 10, 5), <int>[1]);
      final List<int> two = AuthController.autoPoolPages(30, 100, 3);
      expect(two.toSet().length, two.length);
      expect(two.length, lessThanOrEqualTo(2));
    });
  });

  group('Auto flow-এর hang/crash পথ বন্ধ', () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    final String auth = File('lib/auth_service.dart').readAsStringSync();

    test('fetchAutoPool pool merge/persist করে না, parallel + timeout', () {
      final int i = auth.indexOf('Future<List<Question>> fetchAutoPool');
      expect(i, greaterThan(0));
      final String body = auth.substring(i, auth.indexOf('\n  Set<String> _defaultPageSources', i));
      expect(body.contains('mergeRemotePack('), isFalse);
      expect(body.contains('Future.wait'), isTrue);
      expect(body.contains('Duration(seconds: 25)'), isTrue);
      expect(body.contains('notifyListeners'), isFalse);
    });

    test('generate-এ try/finally আর বাতিল বাটন আছে', () {
      final int i = screens.indexOf('Future<void> _generate()');
      final String body = screens.substring(i, i + 6000);
      expect(body.contains('} finally {'), isTrue);
      expect(body.contains('_generating = false'), isTrue);
      expect(screens.contains('_cancelGenerate'), isTrue);
      expect(screens.contains('বাতিল করো'), isTrue);
      // Raw error user-কে দেখানো হয় না।
      expect(body.contains('catch (_)'), isTrue);
    });

    test('Auto/Self Test dropdown ফাঁকা তালিকায় crash করে না', () {
      expect(screens.contains('safeDropdownValue(_subject, subs)'), isTrue);
      expect(screens.contains('এই ক্লাস/বিভাগে এখনো বিষয় নেই'), isTrue);
      final int self = screens.indexOf('class _SelfTestSetupScreenState');
      final String selfBody = screens.substring(self, self + 9000);
      expect(selfBody.contains('subs.first'), isFalse);
      expect(selfBody.contains('_starting'), isTrue);
    });

    test('multi-source, অধ্যায় download, ২৫/পেজ আগের মতোই', () {
      expect(screens.contains('autoSourcesMatch(sources, q.source)'), isTrue);
      expect(screens.contains('downloadChapter('), isTrue);
      expect(kQuestionsPerPage, 25);
    });
  });
}
