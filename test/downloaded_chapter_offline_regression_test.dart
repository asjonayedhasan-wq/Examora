import 'dart:async';
import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Item 4 (akter, ২০২৬-১২-২৫): chapter download সফল হলেও
// offline-এ type filter (CQ) আর page 2+ চলত না — তালিকার
// local mode ছিল না, filter/page সবসময় server-এ যেত আর
// fail হলে পুরনো পেজই আটকে থাকত। এখন download করা অধ্যায়
// local-first: সব filter/page/search local pack থেকে, server
// refresh পেছনে, fail হলে নীরবে local-ই থাকে।
Question _q(int i, String type) {
  return Question(
    id: 'dl-$type-$i',
    classNo: 9,
    division: 'সাধারণ',
    subject: 'গণিত',
    chapter: 'অধ্যায় ১',
    source: 'textbook',
    type: type,
    stem: '${type.toUpperCase()} প্রশ্ন $i',
    options:
        type == 'mcq' ? const <String>['১', '২', '৩', '৪'] : const <String>[],
    answer: type == 'mcq' ? 'ক' : 'উত্তর $i',
  );
}

void main() {
  final List<Completer<QuestionPageResult>> pending =
      <Completer<QuestionPageResult>>[];
  int serverCalls = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Store.instance.language = 'bn';
    pending.clear();
    serverCalls = 0;
    // Server ঝুলে থাকে (offline/ধীর): local তালিকা তবু চলবে,
    // pagination-ও বন্ধ হবে না।
    questionPageFetcherOverride = ({
      required int classNo,
      required String division,
      required String subject,
      required String chapter,
      required Set<String> sources,
      required Set<String> types,
      required Set<String> boards,
      required String year,
      required String search,
      required int page,
      required String subChapter,
    }) {
      serverCalls++;
      final Completer<QuestionPageResult> c = Completer<QuestionPageResult>();
      pending.add(c);
      return c.future;
    };
    // ৬০ প্রশ্নের download করা অধ্যায়: ২৫ MCQ + ৩৫ CQ।
    await Store.instance.applyRemoteQuestions(
      <Question>[
        for (int i = 1; i <= 25; i++) _q(i, 'mcq'),
        for (int i = 1; i <= 35; i++) _q(i, 'cq'),
      ],
      <String>{},
      persist: false,
    );
    final (bool marked, String _) =
        await Store.instance.markChapterDownloaded(9, 'গণিত', 'অধ্যায় ১');
    expect(marked, isTrue);
    expect(Store.instance.chapterQuestionCount(9, 'গণিত', 'অধ্যায় ১'), 60);
  });

  tearDown(() {
    questionPageFetcherOverride = null;
    Store.instance.language = 'bn';
  });

  List<String> visibleIds(WidgetTester tester) => tester
      .widgetList<QuestionCard>(find.byType(QuestionCard))
      .map((QuestionCard c) => c.question.id)
      .toList();

  Future<void> failServer(WidgetTester tester) async {
    for (final Completer<QuestionPageResult> c in pending) {
      if (!c.isCompleted) {
        c.completeError(const PackDownloadException('network'));
      }
    }
    pending.clear();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets(
      'downloaded chapter offline: count bar, page 2, CQ filter + page 2, no error',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: QuestionScreen(
          classNo: 9,
          division: 'সাধারণ',
          subject: 'গণিত',
          chapter: 'অধ্যায় ১',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Download bar-এ count সবসময়, বাংলা সংখ্যায়।
    expect(find.textContaining('download করা ✓ · ৬০টি প্রশ্ন · offline চলবে'),
        findsOneWidget);
    expect(find.textContaining('মোট ৬০টি প্রশ্ন'), findsWidgets);
    expect(visibleIds(tester), contains('dl-mcq-1'));
    expect(visibleIds(tester), isNot(contains('dl-cq-1')));
    // Server ঝুলে থাকলেও error banner/spinner তালিকা আটকায় না।
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(serverCalls, greaterThan(0));

    // Page 2: pagination বন্ধ নয়, local slice ঠিক (২৬ নম্বর
    // থেকে CQ শুরু)।
    final Finder page2 = find.widgetWithText(OutlinedButton, '২');
    expect(page2, findsOneWidget);
    expect(tester.widget<OutlinedButton>(page2).onPressed, isNotNull);
    await tester.tap(page2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(visibleIds(tester), contains('dl-cq-1'));
    expect(visibleIds(tester), isNot(contains('dl-mcq-1')));
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);

    // Server fail হলেও local তালিকাই থাকে, error নয়।
    await failServer(tester);
    expect(visibleIds(tester), contains('dl-cq-1'));
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);
    expect(find.textContaining('আবার চেষ্টা করো'), findsNothing);

    // CQ filter offline-এই: শুধু CQ, মোট ৩৫।
    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.scrollUntilVisible(find.text('টাইপ'), 120,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('টাইপ'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('সৃজনশীল'), 120,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('সৃজনশীল'));
    await tester.pump();
    await tester.tap(find.text('প্রশ্ন দেখো'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.textContaining('মোট ৩৫টি প্রশ্ন'), findsWidgets);
    expect(visibleIds(tester), contains('dl-cq-1'));
    expect(visibleIds(tester).every((String id) => id.startsWith('dl-cq-')),
        isTrue);
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);

    // CQ-র page 2: ২৬তম CQ থেকে।
    await tester.tap(find.widgetWithText(OutlinedButton, '২'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(visibleIds(tester), contains('dl-cq-26'));
    expect(visibleIds(tester), isNot(contains('dl-cq-1')));
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);
    await failServer(tester);
    expect(visibleIds(tester), contains('dl-cq-26'));
    expect(tester.takeException(), isNull);

    // Timer (download popup) বন্ধ করে শেষ।
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('not downloaded but cached: server fail -> all pages offline',
      (WidgetTester tester) async {
    await Store.instance.unmarkChapterDownloaded(9, 'গণিত', 'অধ্যায় ১');
    questionPageFetcherOverride = ({
      required int classNo,
      required String division,
      required String subject,
      required String chapter,
      required Set<String> sources,
      required Set<String> types,
      required Set<String> boards,
      required String year,
      required String search,
      required int page,
      required String subChapter,
    }) async {
      serverCalls++;
      throw const PackDownloadException('network');
    };
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: QuestionScreen(
          classNo: 9,
          division: 'সাধারণ',
          subject: 'গণিত',
          chapter: 'অধ্যায় ১',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Stale server পেজ নয়: cache-এর ৬০টাই মোট, error banner নয়।
    expect(find.textContaining('মোট ৬০টি প্রশ্ন'), findsWidgets);
    expect(visibleIds(tester), contains('dl-mcq-1'));
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, '৩'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(visibleIds(tester), contains('dl-cq-26'));
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('downloaded + server success: background refresh replaces',
      (WidgetTester tester) async {
    questionPageFetcherOverride = ({
      required int classNo,
      required String division,
      required String subject,
      required String chapter,
      required Set<String> sources,
      required Set<String> types,
      required Set<String> boards,
      required String year,
      required String search,
      required int page,
      required String subChapter,
    }) async {
      serverCalls++;
      return QuestionPageResult(
        questions: <Question>[_q(99, 'mcq')],
        total: 61,
        page: page,
      );
    };
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: QuestionScreen(
          classNo: 9,
          division: 'সাধারণ',
          subject: 'গণিত',
          chapter: 'অধ্যায় ১',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // একই filter/page-এর server পেজ local-এর জায়গায় বসেছে।
    expect(visibleIds(tester), contains('dl-mcq-99'));
    expect(find.textContaining('মোট ৬১টি প্রশ্ন'), findsWidgets);
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    // Cache-persist debounce timer শেষ হতে দাও।
    await tester.pump(const Duration(seconds: 6));
  });

  test('partial/persist যাচাই + timeout chain + RPC retry (source)', () {
    final String auth = File('lib/auth_service.dart').readAsStringSync();
    final String store = File('lib/store.dart').readAsStringSync();
    final String screens = File('lib/screens.dart').readAsStringSync();
    // Marker-এর আগে recount বনাম server মোট, আংশিক হলে throw।
    expect(auth, contains("PackDownloadException('partial'"));
    expect(auth, contains("PackDownloadException('save'"));
    expect(auth, contains('chapterQuestionCount'));
    expect(store, contains('Future<bool> mergeRemotePack'));
    expect(store, contains('Future<bool> _persistSubjectPacks'));
    expect(store, contains('Future<(bool, String)> markChapterDownloaded'));
    // একবার fail-এ RPC পুরো session বন্ধ নয়।
    expect(auth, contains('_disableQuestionPageRpcBriefly'));
    expect(auth, isNot(contains('_questionPageRpcUsable = false')));
    // Timeout chain ছোট: RPC ১২s, direct count/rows ১০s।
    expect(auth, contains('seconds: 12'));
    expect(auth, contains('timeout: const Duration(seconds: 10)'));
    // Local-first + pagination loading-এ বন্ধ নয়।
    expect(screens, contains('_downloadedChapterLocal'));
    expect(screens, contains('_refreshDownloadedInBackground'));
    expect(screens, isNot(contains('target == null || _loadingPage')));
    // আংশিক বার্তা x/y সহ।
    expect(screens, contains('আংশিক download হয়েছে'));
  });
}
