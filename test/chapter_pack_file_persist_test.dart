import 'dart:convert';
import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// akter, ২০২৬-১২-২৫ screenshot: HSC Higher Math অধ্যায়ে
// 'Questions arrived (1347/1347) but could not be saved on the
// phone' — পুরো বিষয়ের সব প্রশ্ন একটা বিশাল SharedPreferences
// string-এ লিখতে গিয়ে ব্যর্থ। এখন শুধু অধ্যায়ের প্রশ্ন+উত্তর
// আলাদা pack file-এ, লিখে পড়ে সংখ্যা মিললেই সফল।
Question _q(int i, String type, {String chapter = 'অধ্যায় ৪'}) {
  return Question(
    id: 'hm-$type-$i',
    classNo: 11,
    division: 'বিজ্ঞান',
    subject: 'উচ্চতর গণিত ১ম পত্র',
    chapter: chapter,
    source: 'textbook',
    type: type,
    stem:
        'ax² + bx + c = 0 সমীকরণের ক্ষেত্রে একটি মূল অপরটির কতগুণ? প্রশ্ন নম্বর $i, বিস্তারিত উদ্দীপকসহ।',
    options: type == 'mcq'
        ? const <String>['m', '1 + m', '1 - m', 'm - 1']
        : const <String>[],
    answer: type == 'mcq' ? 'ক' : 'পূর্ণ সমাধান $i: ক) … খ) … গ) … ঘ) …',
    sourceLabel: 'অসীম কুমার সাহা',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('examelia_pack_test');
    // path_provider-এর app support directory = temp dir।
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => tmp.path,
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Store.instance.packWriteOverride = null;
    Store.instance.language = 'bn';
    await Store.instance
        .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
  });

  tearDown(() async {
    Store.instance.packWriteOverride = null;
    questionPageFetcherOverride = null;
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('1347 প্রশ্নের অধ্যায় file-এ সেভ + পড়ে যাচাই + restart-এ ফেরত',
      () async {
    final List<Question> pack = <Question>[
      for (int i = 1; i <= 1000; i++) _q(i, 'mcq'),
      for (int i = 1; i <= 300; i++) _q(i, 'cq'),
      for (int i = 1; i <= 47; i++) _q(i, 'short'),
    ];
    expect(pack.length, 1347);
    await Store.instance
        .applyRemoteQuestions(pack, <String>{}, persist: false);

    final (bool ok, String code, int stored) =
        await Store.instance.persistChapterPack(
      11,
      'উচ্চতর গণিত ১ম পত্র',
      'অধ্যায় ৪',
      pack,
      expectedTotal: 1347,
    );
    expect(ok, isTrue, reason: code);
    expect(stored, 1347);
    expect(
        Store.instance
            .chapterPackStoredCount(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪'),
        1347);

    // File সত্যিই আছে, আকার যুক্তিসংগত (prefs XML নয়)।
    final Directory dir = Directory('${tmp.path}/examelia_packs');
    final List<File> files = dir
        .listSync()
        .whereType<File>()
        .where((File f) => f.path.endsWith('.json'))
        .toList();
    expect(files.length, 1);
    final int bytes = await files.first.length();
    // ignore: avoid_print
    print('1347-question chapter pack file: $bytes bytes');
    expect(bytes, greaterThan(100 * 1024));
    expect(bytes, lessThan(8 * 1024 * 1024));

    // SharedPreferences-এ বিশাল pack string নেই।
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String k in prefs.getKeys()) {
      final Object? v = prefs.get(k);
      if (v is String) expect(v.length, lessThan(64 * 1024), reason: k);
    }

    final bool marked = await Store.instance
        .markChapterDownloaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪');
    expect(marked, isTrue);

    // Restart অনুকরণ: memory ফাঁকা, file থেকে ফিরবে।
    await Store.instance
        .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
    expect(
        Store.instance
            .chapterQuestionCount(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪'),
        0);
    final int loaded = await Store.instance
        .ensureChapterPackLoaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪');
    expect(loaded, 1347);
    // CQ filter + page 2 offline হিসাব (local তালিকা থেকে)।
    final List<Question> cq = Store.instance
        .questionsForSubject(11, 'উচ্চতর গণিত ১ম পত্র')
        .where((Question q) => q.type == 'cq')
        .toList();
    expect(cq.length, 300);
    expect(cq.sublist(25, 50).first.id, 'hm-cq-26');
    // উত্তরও file-এ ছিল।
    expect(cq.first.answer, contains('পূর্ণ সমাধান'));
  });

  test('persist ব্যর্থ হলে সৎ code, marker নয়, count নয়', () async {
    final List<Question> pack = <Question>[
      for (int i = 1; i <= 60; i++) _q(i, 'mcq', chapter: 'অধ্যায় ৯'),
    ];
    await Store.instance
        .applyRemoteQuestions(pack, <String>{}, persist: false);
    Store.instance.packWriteOverride =
        (String name, String contents) async =>
            (false, 'DL-SAVE-FileSystem13');
    final (bool ok, String code, int stored) =
        await Store.instance.persistChapterPack(
      11,
      'উচ্চতর গণিত ১ম পত্র',
      'অধ্যায় ৯',
      pack,
      expectedTotal: 60,
    );
    expect(ok, isFalse);
    expect(code, 'DL-SAVE-FileSystem13');
    expect(stored, 0);
    expect(
        Store.instance
            .isChapterDownloaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৯'),
        isFalse);
    expect(
        Store.instance
            .chapterPackStoredCount(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৯'),
        0);

    // জায়গা সত্যিই শেষ হলেই NOSPACE code আসবে।
    Store.instance.packWriteOverride =
        (String name, String contents) async => (false, 'DL-SAVE-NOSPACE');
    final (bool ok2, String code2, int _) =
        await Store.instance.persistChapterPack(
      11,
      'উচ্চতর গণিত ১ম পত্র',
      'অধ্যায় ৯',
      pack,
      expectedTotal: 60,
    );
    expect(ok2, isFalse);
    expect(code2, 'DL-SAVE-NOSPACE');
  });

  test('পুরনো prefs subject pack file-এ উঠে বিশাল string মুছে যায়',
      () async {
    final List<Question> pack = <Question>[
      for (int i = 1; i <= 80; i++)
        Question(
          id: 'old-$i',
          classNo: 9,
          division: 'সাধারণ',
          subject: 'গণিত',
          chapter: 'অধ্যায় ১',
          source: 'textbook',
          type: 'mcq',
          stem: 'পুরনো প্রশ্ন $i',
          options: const <String>['১', '২', '৩', '৪'],
          answer: 'ক',
        ),
    ];
    final String oldKey = 'examelia_pack_cache_v2_9|গণিত';
    SharedPreferences.setMockInitialValues(<String, Object>{
      oldKey: jsonEncode(<String, dynamic>{
        'questions': pack.map((Question q) => q.toJson()).toList(),
        'tombstones': <String>[],
      }),
      'examelia_pack_cache_index_v2': jsonEncode(<String>['9|গণিত']),
    });
    await Store.instance
        .applyRemoteQuestions(pack, <String>{}, persist: false);
    final bool ok = await Store.instance
        .mergeRemotePack(pack, <String>{}, subjectPack: true);
    expect(ok, isTrue);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(oldKey), isNull,
        reason: 'পুরনো বিশাল prefs pack string মুছে যাবে');
    final Directory dir = Directory('${tmp.path}/examelia_packs');
    expect(
        dir
            .listSync()
            .whereType<File>()
            .any((File f) => f.path.contains('sub_')),
        isTrue);
  });

  testWidgets('file থেকে ওঠা অধ্যায়: server fail হলেও CQ filter + page 2',
      (WidgetTester tester) async {
    final List<Question> pack = <Question>[
      for (int i = 1; i <= 25; i++)
        Question(
          id: 'wf-mcq-$i',
          classNo: 9,
          division: 'সাধারণ',
          subject: 'গণিত',
          chapter: 'অধ্যায় ১',
          source: 'textbook',
          type: 'mcq',
          stem: 'MCQ প্রশ্ন $i',
          options: const <String>['১', '২', '৩', '৪'],
          answer: 'ক',
        ),
      for (int i = 1; i <= 35; i++)
        Question(
          id: 'wf-cq-$i',
          classNo: 9,
          division: 'সাধারণ',
          subject: 'গণিত',
          chapter: 'অধ্যায় ১',
          source: 'textbook',
          type: 'cq',
          stem: 'CQ প্রশ্ন $i',
          options: const <String>[],
          answer: 'উত্তর $i',
        ),
    ];
    // Isolate compute widget fake zone-এ শেষ হয় না:
    // setup আসল async-এ (runAsync)।
    late bool ok;
    late String code;
    late int stored;
    await tester.runAsync(() async {
      await Store.instance
          .applyRemoteQuestions(pack, <String>{}, persist: false);
      (ok, code, stored) = await Store.instance
          .persistChapterPack(9, 'গণিত', 'অধ্যায় ১', pack,
              expectedTotal: 60);
      await Store.instance.markChapterDownloaded(9, 'গণিত', 'অধ্যায় ১');
    });
    expect(ok, isTrue, reason: code);
    expect(stored, 60);
    // Restart: memory ফাঁকা, file থেকে lazy load (screen
    // খোলার পথেই ensureChapterPackLoaded ডাকে; widget
    // fake zone-এ isolate compute আটকে যায় বলে এখানে
    // আগেই একই call-এ তুলে নেওয়া হলো)।
    late int loadedCount;
    await tester.runAsync(() async {
      await Store.instance
          .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
      loadedCount =
          await Store.instance.ensureChapterPackLoaded(9, 'গণিত', 'অধ্যায় ১');
    });
    expect(loadedCount, 60);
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
    await tester.pump(const Duration(milliseconds: 300));
    List<String> visibleIds() => tester
        .widgetList<QuestionCard>(find.byType(QuestionCard))
        .map((QuestionCard c) => c.question.id)
        .toList();
    expect(find.textContaining('download করা ✓ · ৬০টি প্রশ্ন'), findsOneWidget);
    expect(visibleIds(), contains('wf-mcq-1'));
    expect(find.textContaining('প্রশ্ন load হয়নি'), findsNothing);

    await tester.tap(find.widgetWithText(OutlinedButton, '২'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(visibleIds(), contains('wf-cq-1'));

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
    expect(visibleIds().every((String id) => id.startsWith('wf-cq-')), isTrue);
    await tester.tap(find.widgetWithText(OutlinedButton, '২'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(visibleIds(), contains('wf-cq-26'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('streaming download: batch append, 1347, perf মাপা', () async {
    final Stopwatch total = Stopwatch()..start();
    final String tmpName = await Store.instance.beginChapterPackStream(
        11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৫');
    int made = 0;
    // Page batch ধরে: একসঙ্গে সব প্রশ্ন memory-তে নয়।
    while (made < 1347) {
      final int n = math.min(100, 1347 - made);
      final List<Question> batch = <Question>[
        for (int i = 1; i <= n; i++)
          _q(made + i, made + i <= 1000 ? 'mcq' : 'cq',
              chapter: 'অধ্যায় ৫'),
      ];
      // id আলাদা রাখতে prefix বদলানো দরকার নেই: _q id-তে
      // type+নম্বর আছে, mcq/cq নম্বর overlap হলেও type আলাদা।
      await Store.instance.appendChapterPackStream(tmpName, batch);
      made += n;
    }
    final (bool ok, String code, int stored) =
        await Store.instance.finishChapterPackStream(
      tmpName,
      11,
      'উচ্চতর গণিত ১ম পত্র',
      'অধ্যায় ৫',
      expectedTotal: 1347,
    );
    total.stop();
    expect(ok, isTrue, reason: code);
    expect(stored, 1347);
    // ignore: avoid_print
    print('stream write+readback 1347: ${total.elapsedMilliseconds} ms');

    final Stopwatch loadSw = Stopwatch()..start();
    final int loaded = await Store.instance
        .ensureChapterPackLoaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৫');
    loadSw.stop();
    expect(loaded, 1347);
    // ignore: avoid_print
    print('lazy load+decode 1347: ${loadSw.elapsedMilliseconds} ms');

    final Stopwatch filterSw = Stopwatch()..start();
    final List<Question> cq = Store.instance
        .questionsForSubject(11, 'উচ্চতর গণিত ১ম পত্র')
        .where((Question q) => q.type == 'cq')
        .toList();
    final List<Question> page2 = cq.skip(25).take(25).toList();
    filterSw.stop();
    expect(cq.length, 347);
    expect(page2.length, 25);
    // ignore: avoid_print
    print('filter+page slice 1347: ${filterSw.elapsedMilliseconds} ms');
    expect(filterSw.elapsedMilliseconds, lessThan(1000));
  });

  test('subtitle contrast: White/Dark/AMOLED-এ muted পড়া যায়', () {
    double lum(Color c) {
      double f(double v) =>
          v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4) as double;
      return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    }

    double ratio(Color a, Color b) {
      final double la = lum(a);
      final double lb = lum(b);
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final AppPalette pal in <AppPalette>[
      kWhitePalette,
      kDarkPalette,
      kAmoledPalette,
    ]) {
      expect(ratio(pal.muted, pal.appBar), greaterThan(4.5),
          reason: 'muted vs appBar');
      expect(ratio(pal.ink, pal.appBar), greaterThan(7),
          reason: 'ink vs appBar');
      expect(ratio(pal.muted, pal.bg), greaterThan(4.5),
          reason: 'muted vs bg');
    }
    final String screens = File('lib/screens.dart').readAsStringSync();
    expect(screens, isNot(contains('Colors.white70')));
    expect(screens, contains('color: kMuted'));
  });

  test('periodic cell mass round figure (source)', () {
    final String src = File('lib/periodic_table.dart').readAsStringSync();
    expect(src, contains('_cellMassLabel'));
    expect(src, contains("return '35.5'"));
    expect(src, contains("return '63.5'"));
    expect(src, contains('e.mass.round()'));
    // Detail popup-এ পূর্ণ decimal আগের মতোই।
    expect(src, contains('_massLabel(e.mass)'));
  });

  test('web conditional + error code (source)', () {
    final String store = File('lib/store.dart').readAsStringSync();
    final String screens = File('lib/screens.dart').readAsStringSync();
    final String auth = File('lib/auth_service.dart').readAsStringSync();
    expect(store, contains("if (dart.library.io) 'pack_file_io.dart'"));
    expect(File('lib/pack_file_stub.dart').existsSync(), isTrue);
    expect(File('lib/pack_file_io.dart').existsSync(), isTrue);
    expect(screens, isNot(contains('জায়গা খালি')));
    expect(screens, isNot(contains('storage is full')));
    expect(screens, isNot(contains('free some space and retry.\')')));
    expect(auth, contains('beginChapterPackStream'));
    expect(auth, contains('appendChapterPackStream'));
    // Login logic এই round-এ ছোঁয়া হয়নি: download function-ই শুধু।
    expect(auth, contains("PackDownloadException('save'"));
  });
}
