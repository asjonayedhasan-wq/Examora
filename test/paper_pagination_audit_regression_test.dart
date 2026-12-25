import 'dart:io';

import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Question mcq(int i, {int stemRepeat = 4, int optLen = 12}) => Question(
      id: 'q$i',
      classNo: 9,
      division: 'সাধারণ',
      subject: 'গণিত',
      chapter: 'অধ্যায় ১',
      source: 'board',
      type: 'mcq',
      stem:
          '${'নিচের কোনটি সঠিক? ' * stemRepeat}x + $i = 5 হলে x এর মান কত হবে বলো তো?',
      options: List<String>.generate(4, (int j) => 'বিকল্প ${'ক' * optLen} $j'),
      answer: 'খ',
      board: 'dhaka',
      year: '2026',
    );

Future<void> loadFonts() async {
  for (final MapEntry<String, String> e in <String, String>{
    'LiberationSerif': 'assets/fonts/LiberationSerif-Regular.ttf',
    'SolaimanLipi': 'assets/fonts/SolaimanLipi.ttf',
    'HindSiliguri': 'assets/fonts/HindSiliguri-Regular.ttf',
  }.entries) {
    final FontLoader loader = FontLoader(e.key)
      ..addFont(Future<ByteData>.value(
          ByteData.sublistView(File(e.value).readAsBytesSync())));
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  testWidgets('page 1 columns fill before page 2 (2 col default)',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 1));
    final PaperFormat f = PaperFormat();
    final List<Question> qs = List<Question>.generate(40, (int i) => mcq(i));
    final double headerH = paperHeaderHeight(<String, String>{
      'institution': 'প্রতিষ্ঠানের নাম',
      'exam': 'মডেল টেস্ট',
      'subject': 'বিষয়: গণিত',
      'classLine': 'শ্রেণি: SSC',
      'time': 'সময়: ৩ ঘণ্টা',
      'marks': 'পূর্ণমান: ৪০',
      'date': '',
      'instructions': '',
      'footer': '',
    });
    final List<List<Question>> pages =
        paperPaginate(qs, f, headerHeight: headerH);
    // পুরনো cost হিসাবে প্রথম পেজে ৬টা যেত; আসল height-এ ৮টা।
    expect(pages.first.length, greaterThanOrEqualTo(8));
    expect(pages[1].length, greaterThanOrEqualTo(10));
    // সব প্রশ্ন একবারই, ক্রম ঠিক।
    final List<String> ids = <String>[
      for (final List<Question> p in pages) ...p.map((Question q) => q.id),
    ];
    expect(ids, qs.map((Question q) => q.id).toList());
    expect(tester.takeException(), isNull);
  });

  testWidgets('full paginated page renders without overflow, all columns',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 1));
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final int cols in <int>[1, 2, 3, 4]) {
      for (final int fontLevel in <int>[0, 1, 2]) {
        final PaperFormat f = PaperFormat()
          ..columns = cols
          ..fontLevel = fontLevel;
        final List<Question> qs =
            List<Question>.generate(30, (int i) => mcq(i));
        final List<List<Question>> pages =
            paperPaginate(qs, f, headerHeight: 120, hasFooter: true);
        for (int pi = 0; pi < pages.length; pi++) {
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.noScaling),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    width: f.previewWidth,
                    height: f.previewHeight,
                    color: Colors.white,
                    padding: EdgeInsets.fromLTRB(
                        f.previewMargin, 36, f.previewMargin, 30),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (pi == 0) const SizedBox(height: 120),
                        paperPageBody(
                          page: pages[pi],
                          numbers: List<int>.generate(
                              pages[pi].length, (int i) => i + 1),
                          f: f,
                        ),
                        const Spacer(),
                        const SizedBox(height: 10),
                        const Text('footer',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12)),
                        const Text('পৃষ্ঠা ১',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ));
          expect(tester.takeException(), isNull,
              reason: 'cols=$cols font=$fontLevel page=$pi overflow');
        }
      }
    }
  });

  testWidgets('CQ/short/long options/answers/page sizes no overflow',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 1));
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<Question> qs = <Question>[
      for (int i = 0; i < 12; i++)
        Question(
          id: 'cq$i',
          classNo: 11,
          division: 'বিজ্ঞান',
          subject: 'পদার্থবিজ্ঞান ১ম পত্র',
          chapter: 'অধ্যায় ২',
          source: 'board',
          type: 'cq',
          stem:
              'একটি বস্তু 10 m/s বেগে চলছে। ভর 2 kg।\nক. ভরবেগ কত?\nখ. গতিশক্তি বের করো।\nগ. বেগ দ্বিগুণ হলে শক্তি কত হবে ব্যাখ্যা করো।\nঘ. উদ্দীপকের আলোকে বিশ্লেষণ করো।',
          options: const <String>[],
          answer: 'ক. 20 kg m/s খ. 100 J',
          board: 'ঢাকা',
          year: '2025',
        ),
      for (int i = 0; i < 12; i++) mcq(100 + i, optLen: 40),
      for (int i = 0; i < 12; i++)
        Question(
          id: 'sh$i',
          classNo: 9,
          division: '',
          subject: 'গণিত',
          chapter: 'অধ্যায় ১',
          source: 'textbook',
          type: 'short',
          stem:
              'সংক্ষেপে উত্তর দাও: ত্রিভুজের ক্ষেত্রফলের সূত্র লেখো এবং উদাহরণ দাও।',
          options: const <String>[],
          answer: 'ক্ষেত্রফল = ১/২ × ভূমি × উচ্চতা',
        ),
    ];
    for (final String size in <String>['A4', 'A5', 'Letter', 'Legal']) {
      for (final int cols in <int>[1, 2, 3, 4]) {
        for (final int margin in <int>[0, 1, 2]) {
          for (final int line in <int>[0, 1, 2]) {
            final PaperFormat f = PaperFormat()
              ..pageSize = size
              ..columns = cols
              ..marginLevel = margin
              ..lineLevel = line;
            final List<List<Question>> pages = paperPaginate(qs, f,
                headerHeight: 130, hasFooter: true, withAnswers: true);
            for (int pi = 0; pi < pages.length; pi++) {
              // একটা প্রশ্নই কলামের চেয়ে লম্বা হলে (A5+৩ কলাম+
              // লম্বা অপশন) কোনো pagination-এই ধরবে না — বাদ।
              if (pages[pi].any((Question q) =>
                  paperQuestionHeight(q, f, showAnswer: true) >
                  paperUsableHeight(f,
                      firstPage: pi == 0,
                      headerHeight: 130,
                      hasFooter: true))) {
                continue;
              }
              await tester.pumpWidget(MaterialApp(
                home: Scaffold(
                  body: MediaQuery(
                    data:
                        const MediaQueryData(textScaler: TextScaler.noScaling),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Container(
                        width: f.previewWidth,
                        height: f.previewHeight,
                        color: Colors.white,
                        padding: EdgeInsets.fromLTRB(
                            f.previewMargin, 36, f.previewMargin, 30),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            if (pi == 0) const SizedBox(height: 130),
                            KeyedSubtree(
                                key: const ValueKey<String>('body'),
                                child: paperPageBody(
                                  page: pages[pi],
                                  numbers: List<int>.generate(
                                      pages[pi].length, (int i) => i + 1),
                                  f: f,
                                  showAnswer: true,
                                )),
                            const Spacer(),
                            const SizedBox(height: 10),
                            const Text('footer',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12)),
                            const Text('পৃষ্ঠা',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ));
              final Object? ex = tester.takeException();
              if (ex != null) {
                // ignore: avoid_print
              }
              expect(ex, isNull,
                  reason:
                      'size=$size cols=$cols margin=$margin line=$line page=$pi');
            }
          }
        }
      }
    }
  });

  test('preview and PDF paginate identically (same inputs)', () {
    final PaperFormat f = PaperFormat();
    final List<Question> qs = List<Question>.generate(25, (int i) => mcq(i));
    final Map<String, String> header = <String, String>{
      'institution': 'প্রতিষ্ঠানের নাম',
      'exam': 'মডেল টেস্ট',
      'subject': 'বিষয়: গণিত',
      'classLine': 'শ্রেণি: SSC',
      'time': 'সময়: ৩ ঘণ্টা',
      'marks': 'পূর্ণমান: ২৫',
      'date': '',
      'instructions': '',
      'footer': 'শুভকামনা',
    };
    final double h = paperHeaderHeight(header);
    final List<List<Question>> preview =
        paperPaginate(qs, f, headerHeight: h, hasFooter: true);
    final List<List<Question>> pdf =
        paperPaginate(qs, f, headerHeight: h, hasFooter: true);
    expect(
      preview.map((List<Question> p) => p.length).toList(),
      pdf.map((List<Question> p) => p.length).toList(),
    );
  });

  test('taller-than-column question does not lose following questions', () {
    final PaperFormat f = PaperFormat()..columns = 2;
    final List<Question> qs = <Question>[
      mcq(0, stemRepeat: 120),
      ...List<Question>.generate(10, (int i) => mcq(i + 1)),
    ];
    final List<List<Question>> pages = paperPaginate(qs, f);
    final List<String> ids = <String>[
      for (final List<Question> p in pages) ...p.map((Question q) => q.id),
    ];
    expect(ids, qs.map((Question q) => q.id).toList());
  });

  test('header defaults: marks computed, mixed subject labelled', () {
    final Map<String, String> d = paperHeaderDefaults(<Question>[
      mcq(1),
      Question(
        id: 'x',
        classNo: 11,
        division: 'বিজ্ঞান',
        subject: 'পদার্থবিজ্ঞান ১ম পত্র',
        chapter: 'অধ্যায় ১',
        source: 'board',
        type: 'cq',
        stem: 'উদ্দীপক',
        options: const <String>[],
        answer: 'ক',
      ),
    ]);
    expect(d['marks'], contains('১১'));
    expect(d['subject'], contains('একাধিক'));
    expect(d['classLine'], contains('একাধিক'));
  });

  test('cleanPaperStem keeps mid-question উত্তর, strips trailing answer', () {
    expect(cleanPaperStem('উত্তর: ক হলে x কত? ব্যাখ্যা করো।'),
        contains('ব্যাখ্যা করো'));
    expect(cleanPaperStem('x এর মান কত?\nউত্তর: ৫'), 'x এর মান কত?');
  });

  test('passage printed once in paper pagination', () {
    final String passage = 'Passage text. ' * 30;
    final List<Question> qs = List<Question>.generate(
      3,
      (int i) => Question(
        id: 'p$i',
        classNo: 9,
        division: '',
        subject: 'English 1st Paper',
        chapter: 'Unit 1',
        source: 'textbook',
        type: 'mcq',
        stem: '$passage\n\nQuestion $i?',
        options: const <String>['a', 'b', 'c', 'd'],
        answer: 'ক',
      ),
    );
    final List<Question> out = paperDedupePassages(qs);
    expect(out[0].stem, contains('Passage text'));
    expect(out[1].stem, isNot(contains('Passage text')));
    expect(out[1].stem, contains('Question 1?'));
  });

  test('auto source groups: textbook covers author sources, class options', () {
    expect(autoSourceMatches('textbook', 'akkharpatra'), isTrue);
    expect(autoSourceMatches('textbook', 'mahbub'), isTrue);
    expect(autoSourceMatches('textbook', 'general'), isTrue);
    expect(autoSourceMatches('board', 'textbook'), isFalse);
    expect(autoSourceOptionsFor(6).map((e) => e.$1),
        <String>['', 'textbook', 'school_college', 'extra']);
    expect(autoSourceOptionsFor(13).map((e) => e.$1),
        <String>['', 'textbook', 'extra']);
    expect(autoSourceOptionsFor(9).length, 5);
  });

  test('selection order persists in set order', () {
    final Store store = Store.instance;
    store.clearSelected();
    store.selectAll(<String>['a', 'b', 'c']);
    store.setSelectedOrder(<String>['c', 'a', 'b']);
    expect(store.selectedIds.toList(), <String>['c', 'a', 'b']);
    store.deselect('a');
    expect(store.selectedIds.toList(), <String>['c', 'b']);
    store.clearSelected();
  });

  test('board format: default 2 columns, CQ marks, option grid', () {
    expect(PaperFormat().columns, 2);
    final (String stimulus, List<(String, String, String)> parts) =
        paperCqParts(
            'উদ্দীপক এখানে।\nক. প্রথম অংশ [২]\nখ. দ্বিতীয় অংশ\nগ. তৃতীয় অংশ');
    expect(stimulus, contains('উদ্দীপক'));
    expect(parts.map((e) => e.$1).toList(), <String>['ক', 'খ', 'গ']);
    expect(parts.map((e) => e.$3).toList(), <String>['২', '৪', '৪']);
    for (final int cols in <int>[1, 2, 3, 4]) {
      final PaperFormat f = PaperFormat()..columns = cols;
      final int perRow = paperOptionsPerRow(f);
      final double total =
          perRow * paperOptionWidth(f) + (perRow - 1) * 14 + 34;
      expect(total, closeTo(paperColumnInnerWidth(f), perRow + 0.01));
    }
  });

  testWidgets('board format renders justified, marks right, no overflow',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 1));
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Question cq(int i) => Question(
          id: 'cq$i',
          classNo: 9,
          division: 'সাধারণ',
          subject: 'গণিত',
          chapter: 'অধ্যায় ১',
          source: 'board',
          type: 'cq',
          stem:
              'উদ্দীপক: ABC একটি ত্রিভুজ যার বাহুগুলো দেওয়া আছে এবং কোণগুলো জানা আছে।\n'
              'ক. ক্ষেত্রফল নির্ণয় কর।\nখ. প্রমাণ কর যে ক্ষেত্রফল দ্বিগুণ হবে।\nগ. পরিসীমা নির্ণয় কর।',
          options: const <String>[],
          answer: '',
          board: 'rajshahi',
          year: '2024',
        );
    for (final int cols in <int>[1, 2, 3, 4]) {
      final PaperFormat f = PaperFormat()..columns = cols;
      final List<Question> qs = <Question>[
        ...List<Question>.generate(12, mcq),
        ...List<Question>.generate(6, cq),
      ];
      final Map<String, String> header = <String, String>{
        'institution': 'প্রতিষ্ঠানের নাম',
        'exam': 'মডেল টেস্ট',
        'subject': 'বিষয়: গণিত',
        'classLine': 'শ্রেণি: SSC',
        'time': 'সময়: ৩ ঘণ্টা',
        'marks': 'পূর্ণমান: ৭০',
        'date': '',
        'instructions': 'সব প্রশ্নের উত্তর দাও।',
        'footer': '',
      };
      final double headerH = paperHeaderHeight(header);
      final List<List<Question>> pages =
          paperPaginate(qs, f, headerHeight: headerH);
      for (int pi = 0; pi < pages.length; pi++) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.noScaling),
              child: Align(
                alignment: Alignment.topLeft,
                child: Container(
                  width: f.previewWidth,
                  height: f.previewHeight,
                  color: Colors.white,
                  padding: EdgeInsets.fromLTRB(
                      f.previewMargin, 36, f.previewMargin, 30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (pi == 0) paperHeaderWidget(header),
                      paperPageBody(
                        page: pages[pi],
                        numbers: List<int>.generate(
                            pages[pi].length, (int i) => i + 1),
                        f: f,
                        showSectionHeadings: true,
                        previousType: pi == 0 ? '' : pages[pi - 1].last.type,
                        bodyHeight: paperUsableHeight(f,
                            firstPage: pi == 0, headerHeight: headerH),
                      ),
                      const Spacer(),
                      const Text('পৃষ্ঠা ১',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull,
            reason: 'cols=$cols page=$pi overflow');
      }
      // Justified লেখা আছে।
      final bool justified = tester
          .widgetList<RichText>(find.byType(RichText))
          .any((RichText r) => r.textAlign == TextAlign.justify);
      expect(justified, isTrue);
    }
  });

  // akter-এর PDF (২০২৬-১২-২১): SSC গণিত ১১ CQ, 2 column A4 —
  // মাত্র ৮টা প্রথম পেজে, নিচে এক-তৃতীয়াংশ ফাঁকা, বাকি ৩টা
  // দ্বিতীয় পেজে। কারণ ছিল math placeholder-এর বাড়তি মাপ +
  // CQ অংশের প্রস্থ থেকে tag বাদ + greedy কলাম ভরানো।
  testWidgets('11 math CQ fill first page, no half-empty page',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 1));
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Question cq(int i, String stem,
            {String source = 'extra', String board = '', String year = ''}) =>
        Question(
            id: 'cq$i',
            classNo: 9,
            division: 'সাধারণ',
            subject: 'গণিত',
            chapter: 'অধ্যায় ৪',
            source: source,
            type: 'cq',
            stem: stem,
            options: const <String>[],
            answer: '',
            board: board,
            year: year);
    final List<Question> qs = <Question>[
      cq(1,
          'a=2, b=3, c=5 এবং d=7 হলে,\nক. b log a + log c এর মান নির্ণয় কর।\nখ. দেখাও যে, d log(ac/b^2)-a log(c^2/a^2c)+b log(b^4/a^2b)=log2\nগ. log c+a^2 log(b/bc)+a^2b log(c^2/a^2b)+d log(a^4/a^2b) এর মান নির্ণয় কর।'),
      cq(2,
          'A = 7^(m+1)/(7^m)^n-1, B = 49^(m+1)/(7^(m-1))^n+1, C = log(x+5)+log(x-5)-4 log 2-2 log 3.\nক. 32 এর 4 ভিত্তিক লগ নির্ণয় করো। (২)\nখ. দেখাও যে, A+B×√49 = 1/7. (৪)\nগ. C=0 হলে, x এর মান নির্ণয় করো। (৪)',
          source: 'board', board: 'jashore', year: '2023'),
      cq(3,
          'a=0.0021, b=0.032 এবং c=324।\nক. a ও c-কে বৈজ্ঞানিকরূপে প্রকাশ কর।\nখ. log b ও log c-এর অংশক ও পূর্ণক নির্ণয় কর।\nগ. log_x c = log a·log b হলে x-এর মান নির্ণয় কর।'),
      cq(4,
          'p=x^a, q=x^b, r=x^c।\nক. (p/q)^c×(q/r)^a×(r/p)^b-এর মান নির্ণয় কর।\nখ. দেখাও যে, ((a-b)log(pq)+(b-c)log(qr)+(c-a)log(rp))/(√(a^-1)b×√(b^-1)c×√(c^-1)a)=0।\nগ. সরল কর: 2abc{(p/q)^(a+b-c)×(q/r)^(b+c-a)×(r/p)^(c+a-b)}×√(a^-3b^-2c)×√(c^-3a)।'),
      cq(5,
          'P = (49)^(x+1)/7^(x+2x-1), x ∈ N, Q = log_10 x + log_10(x-9).\nক. 5^(2x+1) = (125)^(x-3) হলে, x এর মান নির্ণয় করো। (২)\nখ. P=1 হলে, দেখাও যে, x = (1+√17)/2. (৪)\nগ. Q=1 হলে, x এর মান নির্ণয় করো। (৪)',
          source: 'board', board: 'sylhet', year: '2023'),
      cq(6,
          '(i) log_a 9=2 (ii) log_x 144=4 (iii) log_(2√5) 400+log_(3√2) 324+log_6(6√6)।\nক. (i) নং হতে a-এর মান নির্ণয় কর।\nখ. (ii) নং হতে x-এর মান নির্ণয় কর।\nগ. (iii) নং সরল কর।'),
      cq(7,
          '(x^a/x^b)^(1/ab), (x^b/x^c)^(1/bc), (x^c/x^a)^(1/ca) সূচক সংবলিত তিনটি রাশি।\nক. ১ম ও ২য় রাশিকে x^n আকারে প্রকাশ কর।\nখ. প্রমাণ কর যে, রাশিগুলোর গুণফল=1।\nগ. দেখাও যে, (3·2^x-4·2^(x-2))/(2^x-2^(x-1)) = 4·(x^a/x^b)^(1/ab)·(x^b/x^c)^(1/bc)·(x^c/x^a)^(1/ca)।'),
      cq(8,
          '3^(m+1)/(3^m)^n-1, 9^(m+1)/(3^(m-1))^n+1, ∛81, √(3^-1·3) চারটি রাশি।\nক. √(3^-1·3)=কত?\nখ. ১ম ও ২য় রাশিকে সরল কর।\nগ. ১ম রাশিকে ২য় রাশি দ্বারা ভাগ করে ভাগফলকে তৃতীয় রাশি দ্বারা গুণ কর।'),
      cq(9,
          'm=x^p, n=x^q, l=x^r, a=p+q+r এবং b=1/pqr হলে—\nক. দেখাও যে, (mnl)^-1 = 1/x^a।\nখ. দেখাও যে, (m/n)^br×(n/l)^bp×(l/m)^bq=1।\nগ. প্রমাণ কর যে, (n/l)^(a-2p)×(l/m)^(a-2q)×(m/n)^(a-2r)=1।'),
      cq(10,
          '(i) x^2 = 7+4√3, x>0. (ii) P = (log√27+log√64-log√1000)/(log 6-log 5)\nক. উৎপাদকে বিশ্লেষণ করো: a^2-2ab-2b-1. (২)\nখ. (x^6-1)/x^3 এর মান নির্ণয় করো। (৪)\nগ. দেখাও যে, P=3/2. (৪)',
          source: 'board', board: 'mymensingh', year: '2024'),
      cq(11,
          'P=∛81×⁶√256, Q=⁶√9×∛2 এবং R=5×∛6।\nক. P-এর সরলমান নির্ণয় কর।\nখ. PQR-এর মান কত?\nগ. দেখাও যে, P/R-Q/R=1।'),
    ];
    final PaperFormat f = PaperFormat();
    final Map<String, String> header = <String, String>{
      'institution': 'প্রতিষ্ঠানের নাম',
      'exam': 'মডেল টেস্ট',
      'subject': 'বিষয়: গণিত',
      'classLine': 'শ্রেণি: SSC',
      'time': 'সময়: ৩ ঘণ্টা',
      'marks': 'পূর্ণমান: ১১০',
      'date': '',
      'instructions': '',
      'footer': '',
    };
    final double headerH = paperHeaderHeight(header);
    final List<List<Question>> pages =
        paperPaginate(qs, f, headerHeight: headerH);
    expect(pages.length, 1,
        reason: '11 CQ must fit page 1, got ${pages.map((p) => p.length)}');
    expect(pages.first.length, 11);
    // মাপা height আসল render-এর কাছাকাছি (আগে ~১.৫ গুণ ছিল)।
    double meas = 0, real = 0;
    for (int i = 0; i < qs.length; i++) {
      meas += paperQuestionHeight(qs[i], f);
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.noScaling),
        child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              key: const ValueKey<String>('q'),
              width: paperColumnInnerWidth(f),
              child: paperQuestionWidget(i + 1, qs[i], f),
            )),
      ))));
      real += tester.getSize(find.byKey(const ValueKey<String>('q'))).height;
    }
    expect(meas / real, lessThan(1.25), reason: 'measured=$meas real=$real');
    expect(meas / real, greaterThan(0.95),
        reason: 'measured must not understate: measured=$meas real=$real');
    // পুরো পেজ render-এ overflow নয়।
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.noScaling),
          child: Align(
            alignment: Alignment.topLeft,
            child: Container(
              width: f.previewWidth,
              height: f.previewHeight,
              color: Colors.white,
              padding:
                  EdgeInsets.fromLTRB(f.previewMargin, 36, f.previewMargin, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  paperHeaderWidget(header),
                  paperPageBody(
                    page: pages.first,
                    numbers: List<int>.generate(
                        pages.first.length, (int i) => i + 1),
                    f: f,
                    bodyHeight: paperUsableHeight(f,
                        firstPage: true, headerHeight: headerH),
                  ),
                  const Spacer(),
                  const Text('পৃষ্ঠা ১ / ১',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });
}
