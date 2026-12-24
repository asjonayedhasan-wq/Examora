import 'dart:io';

import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart' show SettingsScreen;
import 'package:examelia/store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// akter-এর screenshot (২০২৬-১২-২৪): উত্তরমালার পৃষ্ঠায় ডানদিকের
// কলামের determinant ডান কিনারায় কেটে গেছে, নিচেও margin নেই —
// লেখা কলাম/পেজ ছাড়িয়ে গেছে, পরের কলাম/পেজে যায়নি।
Question cqAnswer(int i) => Question(
      id: 'ak$i',
      classNo: 11,
      division: 'বিজ্ঞান',
      subject: 'উচ্চতর গণিত ১ম পত্র',
      chapter: 'অধ্যায় ১',
      source: 'board',
      type: 'cq',
      stem: 'উদ্দীপক $i: A = |[x, y, z]; [x^2, y^2, z^2]; [x^3, y^3, z^3]|।\n'
          'ক. নির্ণায়কটির মান নির্ণয় কর।\n'
          'খ. উদ্দীপক অনুসারে সমাধান কর।\n'
          'গ. প্রমাণ কর যে মানটি শূন্য নয়।',
      options: const <String>[],
      answer: 'ক) বামপক্ষ = |x, y, z; x^2, y^2, z^2; x^3, y^3, z^3| '
          '= |x, x^2, x^3 - 1; y, y^2, y^3 - 1; z, z^2, z^3 - 1| '
          '[১ম, ২য় ও ৩য় সারিকে যথাক্রমে ১ম, ২য় ও ৩য় কলামে স্থাপন করে] '
          '= |x, x^2, x^3; y, y^2, y^3; z, z^2, z^3| '
          '- |x, x^2, 1; y, y^2, 1; z, z^2, 1| '
          '= xyz|1, x, x^2; 1, y, y^2; 1, z, z^2| '
          '[২য় নির্ণায়কে ১ম ও ২য় কলাম স্থান বিনিময় করার পর ১ম ও ২য় '
          'কলাম স্থান বিনিময় করা হয়েছে] '
          '= (xyz - 1)|1, x, x^2; 1, y, y^2; 1, z, z^2| '
          '= (xyz - 1)|0, x - y, x^2 - y^2; 0, y - z, y^2 - z^2; '
          '1, z, z^2| [r1\' = r1 - r2 এবং r2\' = r2 - r3 প্রয়োগ করে] '
          '= (xyz - 1)(x - y)(y - z)(z - x)(x + y + z)। '
          'খ) উদ্দীপক অনুসারে PR = [[3]; [5]; [2]] হলে নির্ণায়ক '
          'পদ্ধতিতে x, y ও z এর মান নির্ণয় কর। '
          'D = |-1, 2, -2; 3, 2, 4; 5, 3, 1| = -1(2 - 12) - 2(3 - 20) '
          '- 2(9 - 10) = 10 + 34 + 2 = 46। '
          'Dx = |3, 2, -2; 5, 2, 4; 2, 3, 1| = 3(2 - 12) - 2(5 - 8) '
          '- 2(15 - 4) = -30 + 6 - 22 = -46। '
          'Dy = |-1, 3, -2; 3, 5, 4; 5, 2, 1| = -1(5 - 8) - 3(3 - 20) '
          '- 2(6 - 25) = 3 + 51 + 38 = 92। '
          'Dz = |-1, 2, 3; 3, 2, 5; 5, 3, 2| = -1(4 - 15) - 2(6 - 25) '
          '+ 3(9 - 10) = 11 + 38 - 3 = 46। '
          'সুতরাং x = Dx/D = -46/46 = -1, y = Dy/D = 92/46 = 2 এবং '
          'z = Dz/D = 46/46 = 1। '
          'গ) বামপক্ষ = |l + u, m + u, n + u; l + v, m + v, n + v; '
          'l^2, m^2, n^2| = (l - m)(m - n)(n - l)(u - v) [প্রমাণিত]। '
          'আবার D = |1/5, 1, 1; 1, 3/4, 1; 1/3, 1, 2/3| হলে '
          'মান = (1/5)(1/2 - 1) - (2/3 - 1/3) + (1 - 1/4) '
          '= -1/10 - 1/3 + 3/4 = (-6 - 20 + 45)/60 = 19/60।',
      board: 'ঢাকা',
      year: '2023',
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

  test('answer key margin: default 0.5 inch all sides, never below', () {
    // Paper-এ কম/custom ছোট margin বাছলেও উত্তরমালায় সবদিকে
    // কমপক্ষে 0.5 inch (akter, ২০২৬-১২-২৪)।
    final PaperFormat small = PaperFormat()..marginLevel = 0;
    final PaperFormat ak = paperAnswerKeyFormat(small);
    expect(ak.marginTop, 0.5);
    expect(ak.marginBottom, 0.5);
    expect(ak.marginLeft, 0.5);
    expect(ak.marginRight, 0.5);
    expect(ak.pagePadding.left, closeTo(48, 0.5));
    expect(ak.pagePadding.bottom, closeTo(48, 0.5));
    // মূল format বদলায় না (paper-এর বাছাই paper-এই থাকে)।
    expect(small.marginLevel, 0);

    final PaperFormat custom = PaperFormat()
      ..marginLevel = 3
      ..marginTopIn = 0.2
      ..marginBottomIn = 0.3
      ..marginLeftIn = 0.8
      ..marginRightIn = 0.4;
    final PaperFormat akCustom = paperAnswerKeyFormat(custom);
    expect(akCustom.marginTop, 0.5);
    expect(akCustom.marginBottom, 0.5);
    expect(akCustom.marginLeft, 0.8); // বড় বাছাই থাকবে
    expect(akCustom.marginRight, 0.5);

    // Default format-এও ঠিক 0.5।
    final PaperFormat def = paperAnswerKeyFormat(PaperFormat());
    expect(def.marginTop, 0.5);
    expect(def.marginBottom, 0.5);
    expect(def.marginLeft, 0.5);
    expect(def.marginRight, 0.5);
  });

  testWidgets(
      'answer key: long determinant answers flow to next column/page, '
      'no cut at right/bottom', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // সবচেয়ে খারাপ অবস্থা: paper-এ কম margin + বড় font বাছা।
    final PaperFormat base = PaperFormat()
      ..marginLevel = 0
      ..fontLevel = 2;
    final PaperFormat f = paperAnswerKeyFormat(base);
    final List<Question> qs = <Question>[
      for (int i = 1; i <= 8; i++) cqAnswer(i),
    ];
    final Map<String, String> header = <String, String>{
      'institution': 'Examelia',
      'exam': 'Tutoria 5',
      'subject': 'বিষয়: উচ্চতর গণিত ১ম পত্র',
      'classLine': 'শ্রেণি: HSC',
      'time': 'সময়: ৩০ মিনিট',
      'marks': 'পূর্ণমান: ৮০',
      'date': '',
      'instructions': '',
      'footer': '',
    };
    final double headerH =
        paperHeaderHeight(header, answerKeyOnly: true);
    final List<List<List<PaperBlock>>> pages = paperFlowPaginate(qs, f,
        withAnswers: true,
        answerOnly: true,
        headerHeight: headerH,
        hasFooter: false);
    // সব প্রশ্নের উত্তর আছে, কোনোটা হারায়নি।
    final Set<int> serials = <int>{
      for (final List<List<PaperBlock>> page in pages)
        for (final List<PaperBlock> col in page)
          for (final PaperBlock b in col) b.serial,
    };
    expect(serials.length, 8);
    expect(pages.length, greaterThan(1),
        reason: 'লম্বা উত্তর পরের পেজে যাবে, কেটে যাবে না');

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
                padding: f.pagePadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (pi == 0)
                      paperHeaderWidget(header, answerKeyOnly: true),
                    paperFlowPageBody(
                      columns: pages[pi],
                      f: f,
                      answerOnly: true,
                      bodyHeight: paperUsableHeight(f,
                          firstPage: pi == 0, headerHeight: headerH),
                    ),
                    const Spacer(),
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
      expect(tester.takeException(), isNull,
          reason: 'answer key page $pi overflow (screenshot bug)');
    }
  });

  test('answer key board name toggle persists + applies to format',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final Store store = Store.instance;
    await store.setAnswerKeyBoardName(false);
    expect(store.answerKeyBoardName, isFalse);
    // উত্তরমালার format-এ board tag বন্ধ, paper format অপরিবর্তিত।
    final PaperFormat paper = PaperFormat();
    expect(paperAnswerKeyFormat(paper).boardTag, isFalse);
    expect(paper.boardTag, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('examelia_answer_key_board_v1'), isFalse);
    await store.setAnswerKeyBoardName(true);
    expect(paperAnswerKeyFormat(paper).boardTag, isTrue);
  });

  testWidgets('settings categories: Exam Settings has board name toggle',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    // Category-গুলো আছে।
    expect(find.textContaining('Exam Settings'), findsWidgets);
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    await tester.tap(find.textContaining('Exam Settings').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('বোর্ডের নাম'), findsWidgets);
    expect(find.byType(SwitchListTile), findsWidgets);
    // আগের item-ও আছে (header/watermark)।
    expect(find.textContaining('watermark'), findsWidgets);
  });

  test('OMR visibility: paper/saved-set default OFF, toggles persist',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final Store store = Store.instance;
    // Default বন্ধ (Home-এর OMR-এ toggle-ই নেই, সবসময় চালু)।
    expect(store.omrInPaper, isFalse);
    expect(store.omrInSavedSet, isFalse);
    await store.setOmrInPaper(true);
    await store.setOmrInSavedSet(true);
    expect(store.omrInPaper, isTrue);
    expect(store.omrInSavedSet, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('examelia_omr_in_paper_v1'), isTrue);
    expect(prefs.getBool('examelia_omr_in_saved_set_v1'), isTrue);
    // পরের test/ব্যবহারের জন্য আবার default অবস্থায় ফেরত।
    await store.setOmrInPaper(false);
    await store.setOmrInSavedSet(false);
  });
}
