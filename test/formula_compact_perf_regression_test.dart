import 'dart:io';

import 'package:examelia/data.dart'
    show chaptersFor, compareChapterNames, sortChapterNames;
import 'package:examelia/screens.dart'
    show homeCountToShow, nextQuestionBarsVisible;
import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Regression guard (akter, ২০২৬-১২-২৪):
// ১) সূত্রে ঢোকা ধীর — cache-first, session list, lazy card।
// ২) প্রশ্নের screen compact — ওপরের bar scroll-এ লুকায়,
//    নিচে ছোট pagination, Page/Go নেই।
// ৩) Home হিসাব ০ → ছোট → বড় নয় — শেষ হিসাব cache থেকে।
// ৪) পেজের প্রশ্ন merge-এ পুরো cache rebuild নয়।
void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String store = File('lib/store.dart').readAsStringSync();

  group('প্রশ্নের ওপরের bar auto-hide', () {
    test('প্রথমে/ওপরে থাকলে দেখা যাবে', () {
      expect(
          nextQuestionBarsVisible(
              visible: true, offset: 0, accumulatedDelta: 0),
          isTrue);
      expect(
          nextQuestionBarsVisible(
              visible: false, offset: 4, accumulatedDelta: 100),
          isTrue);
    });

    test('নিচে পড়তে scroll করলে লুকাবে, ছোট নড়াচড়ায় নয়', () {
      expect(
          nextQuestionBarsVisible(
              visible: true, offset: 300, accumulatedDelta: 20),
          isTrue);
      expect(
          nextQuestionBarsVisible(
              visible: true, offset: 300, accumulatedDelta: 60),
          isFalse);
    });

    test('ওপরে scroll করলে ফিরবে', () {
      expect(
          nextQuestionBarsVisible(
              visible: false, offset: 300, accumulatedDelta: -10),
          isFalse);
      expect(
          nextQuestionBarsVisible(
              visible: false, offset: 300, accumulatedDelta: -40),
          isTrue);
    });

    test('bar শুধু নিজে rebuild হয়, তালিকা নয়; pagination ছোট, Go নেই', () {
      expect(screens, contains('ValueNotifier<bool> _barsVisible'));
      expect(screens, contains('AnimatedSize('));
      expect(screens, contains('nextQuestionBarsVisible('));
      expect(screens.contains("const Text('Go')"), isFalse);
      expect(screens.contains('_pageJumpCtl'), isFalse);
      final int i = screens.indexOf('Widget _paginationBar()');
      final String bar = screens.substring(i, i + 2600);
      expect(bar, contains('minimumSize: const Size(28, 32)'));
      expect(bar, contains('SafeArea('));
      expect(bar, contains('paginationWindow(_page, totalPages'));
    });
  });

  group('সূত্র cache-first', () {
    test('বিষয় খুলতে cache আগে, download পেছনে/শুধু cache না থাকলে', () {
      expect(screens, contains('_sessionPacks'));
      expect(screens, contains('_sessionListLoaded'));
      expect(screens, contains('_refreshPackInBackground'));
      expect(screens, contains('_savePackCache'));
      // Cache থাকলে সরাসরি খুলবে — network অপেক্ষা নয়।
      final int i = screens.indexOf('Future<void> _openSubject');
      final String open = screens.substring(i, i + 1600);
      expect(open.indexOf('_open(subject, cached)'),
          lessThan(open.indexOf('downloadFormulaPack')));
    });

    test('অধ্যায়ের card lazy builder-এ, ৩০টা একবারে নয়', () {
      final int i = screens.indexOf('class _FormulaChapterScreenState');
      final String chapter = screens.substring(i, i + 9000);
      expect(chapter, contains('ListView.builder('));
      expect(chapter, contains('_subOptionsCache'));
      expect(chapter, contains('_filteredCache'));
    });
  });

  group('Home হিসাব cache', () {
    test('fresh > cache > local; কিছুই না থাকলে placeholder (null)', () {
      expect(homeCountToShow(fresh: 166623, cached: 100, localFallback: 5),
          166623);
      expect(homeCountToShow(fresh: null, cached: 166623, localFallback: 5),
          166623);
      expect(homeCountToShow(fresh: null, cached: null, localFallback: 5), 5);
      expect(homeCountToShow(fresh: null, cached: null, localFallback: null),
          isNull);
    });

    test('শেষ হিসাব ফোনে persist হয়, ০ placeholder নয়', () {
      expect(screens, contains('examelia_home_counts_v1'));
      expect(screens, contains('_loadCachedCounts'));
      expect(screens, contains('_persistCounts'));
      expect(screens, contains("n == null ? '…'"));
    });
  });

  group('ছোট pack merge-এ পুরো rebuild নয়', () {
    Question q(String id, String subject, String chapter,
            {String stem = 'stem'}) =>
        Question(
          id: id,
          classNo: 9,
          division: 'বিজ্ঞান',
          subject: subject,
          chapter: chapter,
          source: 'board',
          type: 'mcq',
          stem: stem,
          options: const <String>['ক', 'খ', 'গ', 'ঘ'],
        );

    test('incremental merge-এর index/count পুরো rebuild-এর সমান', () async {
      final Store s = Store.instance;
      await s.applyRemoteQuestions(
        <Question>[
          q('a1', 'গণিত', 'অধ্যায় ১'),
          q('a2', 'গণিত', 'অধ্যায় ১'),
          q('b1', 'পদার্থবিজ্ঞান', 'অধ্যায় ২'),
        ],
        const <String>{},
        persist: false,
      );
      // পেজের মতো ছোট pack: একটা বদল (অধ্যায় বদলেছে), একটা নতুন।
      await s.mergeRemotePack(
        <Question>[
          q('a2', 'গণিত', 'অধ্যায় ৩', stem: 'বদলানো'),
          q('c1', 'রসায়ন', 'অধ্যায় ১'),
        ],
        s.tombstoneIds,
        persist: false,
      );
      expect(s.questions.length, 4);
      expect(s.questionsForSubject(9, 'গণিত').length, 2);
      expect(
          s
              .questionsForSubject(9, 'গণিত')
              .firstWhere((Question e) => e.id == 'a2')
              .chapter,
          'অধ্যায় ৩');
      expect(s.subjectCount, 3);
      // অধ্যায়: গণিত|১, গণিত|৩, পদার্থ|২, রসায়ন|১ = ৪।
      expect(s.chapterCount, 4);
      final int groupTotal =
          s.groupCounts.values.fold<int>(0, (int a, int b) => a + b);
      expect(groupTotal, 4);

      // একই data পুরো rebuild-এ দিলে একই হিসাব থাকবে।
      await s.applyRemoteQuestions(
        List<Question>.of(s.questions),
        const <String>{},
        persist: false,
      );
      expect(s.questions.length, 4);
      expect(s.subjectCount, 3);
      expect(s.chapterCount, 4);
      expect(s.groupCounts.values.fold<int>(0, (int a, int b) => a + b), 4);
    });

    test('পেজ merge subject pack persist করে না', () {
      expect(store, contains('canIncremental'));
      expect(store, contains('_mergeIncremental(pack)'));
      final int i = screens.indexOf('result.questions.isNotEmpty');
      final String merge = screens.substring(i, i + 700);
      expect(merge.contains('subjectPack: true'), isFalse);
    });
  });

  group('অধ্যায়ের স্বাভাবিক ক্রম', () {
    test('ক্লাস ৬ গণিত: ১-এর পর ৮,৭,৬… নয়, ১,২,৩…', () {
      expect(
        sortChapterNames(<String>[
          'অধ্যায় ১: স্বাভাবিক সংখ্যা',
          'অধ্যায় ৮',
          'অধ্যায় ৭',
          'অধ্যায় ৬',
          'অধ্যায় ৫',
          'অধ্যায় ৪',
          'অধ্যায় ৩',
          'অধ্যায় ২',
          'অধ্যায় ১০',
          'অধ্যায় ৯',
        ]),
        <String>[
          'অধ্যায় ১: স্বাভাবিক সংখ্যা',
          'অধ্যায় ২',
          'অধ্যায় ৩',
          'অধ্যায় ৪',
          'অধ্যায় ৫',
          'অধ্যায় ৬',
          'অধ্যায় ৭',
          'অধ্যায় ৮',
          'অধ্যায় ৯',
          'অধ্যায় ১০',
        ],
      );
    });

    test('Unit/Lesson/English digit, 10 সবার পরে', () {
      expect(
        sortChapterNames(<String>[
          'Unit 10',
          'Unit 2',
          'Unit 1: Greetings',
          'Lesson 10',
          'Lesson 2',
        ]),
        <String>[
          'Unit 1: Greetings',
          'Unit 2',
          'Lesson 2',
          'Unit 10',
          'Lesson 10',
        ],
      );
    });

    test('উপ-অধ্যায় ৮.১ < ৮.২ < ৮.১০, অধ্যায় ৮ তার আগে', () {
      expect(
        sortChapterNames(<String>[
          'অনুশীলনী ৮.১০',
          'অনুশীলনী ৮.২',
          'অধ্যায় ৮',
          'অনুশীলনী ৮.১',
          'অধ্যায় ৯',
        ]),
        <String>[
          'অধ্যায় ৮',
          'অনুশীলনী ৮.১',
          'অনুশীলনী ৮.২',
          'অনুশীলনী ৮.১০',
          'অধ্যায় ৯',
        ],
      );
      expect(compareChapterNames('Chapter 2', 'অধ্যায় ১০'), lessThan(0));
      expect(compareChapterNames('৮ম অধ্যায়', 'অধ্যায় ৭'), greaterThan(0));
    });

    test('নম্বর-ছাড়া অধ্যায় বইয়ের ক্রমেই, নম্বরওয়ালাদের পরে', () {
      expect(
        sortChapterNames(
            <String>['অপরিচিতা', 'অধ্যায় ২', 'বিলাসী', 'অধ্যায় ১']),
        <String>['অধ্যায় ১', 'অধ্যায় ২', 'অপরিচিতা', 'বিলাসী'],
      );
    });

    test('জানা অধ্যায় তালিকা (chaptersFor) ক্রমে থাকে', () {
      final List<String> chapters = chaptersFor('গণিত', 9);
      expect(chapters, sortChapterNames(chapters));
      expect(chapters.first, contains('১'));
    });

    test('সব surface একই comparator ব্যবহার করে', () {
      // Practice/Make/Auto/Self Test/Live (Auto দিয়ে) —
      // chaptersWithRemote; সূত্র — _sortFormulaChapters;
      // dashboard — author facet; Passage — Unit/Lesson।
      expect(store, contains('sortChapterNames(out)'));
      expect(screens, contains('_sortFormulaChapters'));
      expect(screens, contains('sortChapterNames(byChapter.keys)'));
      final String author = File('lib/author_screens.dart').readAsStringSync();
      expect(author, contains('sortChapterNames(counts.keys)'));
    });
  });

  group('সেটে যোগ / সেট মার্জ', () {
    test('mergedSetQuestionIds: ক্রম থাকে, duplicate নয়', () {
      expect(
        mergedSetQuestionIds(
            <String>['q1', 'q2', 'q3', 'q4'], <String>['q5', 'q2', 'q6']),
        <String>['q1', 'q2', 'q3', 'q4', 'q5', 'q6'],
      );
    });

    test('৪.১-এর ৪টা + ৪.২-এর ৪টা = একই সেটে মোট ৮টা, persist হয়', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final Store s = Store.instance;
      await s.addSet(QuestionSet(
        id: 'merge-test-set',
        name: 'SSC অধ্যায় ৪',
        questionIds: <String>['a1', 'a2', 'a3', 'a4'],
        createdAt: 1,
        optionOrder: <String, List<int>>{
          'a1': <int>[1, 0, 2, 3],
        },
      ));
      final (bool ok, int added) = await s.addQuestionsToSet(
        'merge-test-set',
        <String>['b1', 'b2', 'b3', 'b4', 'a2'],
        optionOrder: <String, List<int>>{
          'a1': <int>[3, 2, 1, 0],
          'b1': <int>[2, 0, 1, 3],
        },
      );
      expect(ok, isTrue);
      expect(added, 4);
      final QuestionSet merged =
          s.sets.firstWhere((QuestionSet e) => e.id == 'merge-test-set');
      expect(merged.questionIds.length, 8);
      expect(merged.questionIds.sublist(4), <String>['b1', 'b2', 'b3', 'b4']);
      // আগের অপশন ক্রম বদলায়নি, নতুনটারটা এসেছে।
      expect(merged.optionOrder['a1'], <int>[1, 0, 2, 3]);
      expect(merged.optionOrder['b1'], <int>[2, 0, 1, 3]);
      // Disk-এও সেভ: prefs-এ ৮টা id-ই আছে।
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String saved = prefs.getString('examelia_sets_v1') ?? '';
      expect(saved.contains('b4'), isTrue);
      await s.deleteSet('merge-test-set');
    });

    test('UI: Make/Auto-তে সেটে যোগ, My Sets-এ মার্জ', () {
      expect(screens, contains('আগের সেটে যোগ করো'));
      expect(screens, contains('সেট মার্জ করো'));
      expect(screens, contains('pickSavedSet'));
      expect(store, contains('addQuestionsToSet'));
    });
  });
}
