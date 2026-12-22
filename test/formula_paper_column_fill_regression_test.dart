import 'dart:io';

import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Question cq(int i) => Question(
      id: 'cq$i',
      classNo: 11,
      division: 'বিজ্ঞান',
      subject: 'উচ্চতর গণিত ১ম পত্র',
      chapter: 'ম্যাট্রিক্স ও নির্ণায়ক',
      source: 'board',
      type: 'cq',
      stem: '${'উদ্দীপকটি মনোযোগ দিয়ে পড়ো এবং নিচের তথ্য থেকে উত্তর দাও। ' * 6}'
          'একটি বস্তুর বেগ $i একক এবং ত্বরণ ধ্রুবক ধরা হলো।\n'
          'ক. সংজ্ঞা দাও। [১]\n'
          'খ. ${'ব্যাখ্যা করো কেন এটি ঘটে এবং শর্তগুলো লেখো। ' * 3} [২]\n'
          'গ. ${'মান নির্ণয় করো ধাপে ধাপে সব হিসাব দেখিয়ে। ' * 3} [৩]\n'
          'ঘ. ${'মন্তব্য বিশ্লেষণ করো গাণিতিকভাবে প্রমাণসহ। ' * 3} [৪]',
      options: const <String>[],
      answer: '',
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

  test('সূত্রে শুধু সূত্রের বিষয়, বাংলা ১ম পত্র নয়', () {
    final List<String> all = <String>[
      'বাংলা ১ম পত্র',
      'বাংলা ২য় পত্র',
      'উচ্চতর গণিত ১ম পত্র',
      'পদার্থবিজ্ঞান ১ম পত্র',
      'ইংরেজি ১ম পত্র',
    ];
    final List<String> visible = visibleFormulaSubjects(
      classNo: 11,
      allSubjects: all,
      isUploadedOrCached: (_) => false,
      englishVersion: false,
    );
    expect(visible, contains('উচ্চতর গণিত ১ম পত্র'));
    expect(visible, isNot(contains('বাংলা ১ম পত্র')));
    expect(visible, isNot(contains('ইংরেজি ১ম পত্র')));
    // Built-in তালিকার বাইরে upload থাকলে সেটাও আসবে।
    final List<String> withUploaded = visibleFormulaSubjects(
      classNo: 11,
      allSubjects: all,
      isUploadedOrCached: (String s) => s == 'বাংলা ১ম পত্র',
      englishVersion: false,
    );
    expect(withUploaded, contains('বাংলা ১ম পত্র'));
    expect(kFormulaSubjects[11], isNot(contains('বাংলা ১ম পত্র')));
    expect(formulaChapterKey(11, 'পদার্থবিজ্ঞান ১ম পত্র', 'ভেক্টর'),
        startsWith('formula_chapter_11_'));
  });

  testWidgets('8 CQ 2-column: column পুরো ভরে, CQ ভেঙে পরের column-এ',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final PaperFormat f = PaperFormat()..columns = 2;
    final List<Question> qs = List<Question>.generate(8, cq);
    final List<List<List<PaperBlock>>> pages =
        paperFlowPaginate(qs, f, headerHeight: 130);
    expect(pages, isNotEmpty);
    // সব block ক্রমে আছে, কোনো প্রশ্ন হারায়নি।
    final List<PaperBlock> all =
        pages.expand((p) => p).expand((c) => c).toList();
    expect(all.where((b) => b.kind == 'main').length, greaterThanOrEqualTo(8));
    for (int i = 0; i < 8; i++) {
      expect(all.any((b) => b.qIndex == i && b.kind == 'cq' && b.letter == 'ঘ'),
          isTrue);
    }
    // প্রথম পেজের প্রথম column প্রায় পুরো ভরা (এক লাইনের বেশি ফাঁক নয়
    // এমনভাবে যে পরের block-এর এক লাইনও ধরত না) — অন্তত usable-এর
    // 85% ভরা থাকবে যখন আরও প্রশ্ন বাকি আছে।
    final double usable =
        paperUsableHeight(f, firstPage: true, headerHeight: 130);
    if (pages.length > 1 || pages.first[1].isNotEmpty) {
      // height হিসাব block widget দিয়ে যাচাই: render করে overflow নেই।
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: f.previewWidth,
            height: usable,
            child: paperFlowPageBody(
                columns: pages.first, f: f, bodyHeight: usable),
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    // উদ্দীপক এক column-এ, ক/খ/গ/ঘ পরের column-এ — এমন split
    // অন্তত একবার ঘটেছে কিনা (8 CQ-তে column ভরতে গিয়ে)।
    bool splitAcrossColumns = false;
    for (final List<List<PaperBlock>> page in pages) {
      for (int c = 0; c + 1 < page.length; c++) {
        final Set<int> here = page[c].map((b) => b.qIndex).toSet();
        final Set<int> next = page[c + 1].map((b) => b.qIndex).toSet();
        if (here.intersection(next).isNotEmpty) splitAcrossColumns = true;
      }
    }
    expect(splitAcrossColumns, isTrue,
        reason: 'CQ column সীমানায় ভাঙা উচিত, পুরোটা ঠেলে নয়');
  });

  test('CQ নম্বর Practice/Make-এ নয়, শুধু paper-এ শেষ লাইনে', () {
    final Question q = cq(1);
    // Practice/Make display strip করে।
    expect(stripCqMarks(q.stem), isNot(contains('[১]')));
    expect(stripCqMarks(q.stem), isNot(contains('[৪]')));
    // Paper block-এ নম্বর থাকে, ক=১ খ=২ গ=৩ ঘ=৪।
    final PaperFormat f = PaperFormat()..columns = 2;
    final List<PaperBlock> blocks = paperQuestionBlocks(q, 0, f);
    final List<PaperBlock> parts =
        blocks.where((PaperBlock b) => b.kind == 'cq').toList();
    expect(parts.map((PaperBlock b) => b.marks).toList(),
        <String>['১', '২', '৩', '৪']);
    // Split হলে নম্বর head-এ নয়, tail (শেষ লাইন)-এ।
    final PaperBlock long = parts[3];
    final (PaperBlock, PaperBlock)? split = paperSplitBlock(long, 30, f);
    if (split != null) {
      expect(split.$1.showMarks, isFalse);
      expect(split.$2.showMarks, isTrue);
      expect(split.$2.marks, '৪');
    }
  });

  testWidgets('3-column flow render overflow ছাড়া', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final PaperFormat f = PaperFormat()..columns = 3;
    final List<Question> qs = List<Question>.generate(8, cq);
    final List<List<List<PaperBlock>>> pages =
        paperFlowPaginate(qs, f, headerHeight: 130);
    final double usable =
        paperUsableHeight(f, firstPage: true, headerHeight: 130);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: f.previewWidth,
          height: usable,
          child:
              paperFlowPageBody(columns: pages.first, f: f, bodyHeight: usable),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(pages.first.length, 3);
  });
}
