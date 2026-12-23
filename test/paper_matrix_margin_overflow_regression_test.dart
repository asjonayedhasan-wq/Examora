import 'dart:io';

import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart' show chapterDownloadState;
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String spanText(InlineSpan s) {
  if (s is TextSpan) {
    return (s.text ?? '') + (s.children ?? <InlineSpan>[]).map(spanText).join();
  }
  if (s is WidgetSpan) return '<${widgetText(s.child)}>';
  return '';
}

String widgetText(Widget w) {
  if (w is RichText) return spanText(w.text);
  if (w is Text) return w.data ?? '';
  if (w is Column) return w.children.map(widgetText).join('|');
  if (w is Center) return widgetText(w.child!);
  if (w is Padding) return widgetText(w.child!);
  if (w is IntrinsicWidth) return widgetText(w.child!);
  if (w is IntrinsicHeight) return widgetText(w.child!);
  if (w is Container) return w.child == null ? '-' : widgetText(w.child!);
  if (w is Row) return w.children.map(widgetText).join();
  if (w is Transform) return widgetText(w.child!);
  if (w is FittedBox) return widgetText(w.child!);
  return w.runtimeType.toString();
}

String render(String t) =>
    mathSpans(t, const TextStyle(fontSize: 16)).map(spanText).join();

Question cq(int i, String stem) => Question(
      id: 'hm$i',
      classNo: 11,
      division: 'বিজ্ঞান',
      subject: 'উচ্চতর গণিত ১ম পত্র',
      chapter: 'অধ্যায় ১',
      source: 'board',
      type: 'cq',
      stem: stem,
      options: const <String>[],
      answer: '',
      board: 'ঢাকা',
      year: '2025',
    );

// akter-এর screenshot-এর (২০২৬-১২-২৩) প্রশ্নগুলোর আকার হুবহু।
List<Question> screenshotQuestions() => <Question>[
      cq(1,
          'A = |[4, 2]; [3, 5]|; B = [[6]; [1]] এবং X = [[x]; [y]]।\nক. p এর মান কত হলে [[p - 2, 3]; [4, 5]] একটি ব্যতিক্রমী বর্গ ম্যাট্রিক্স হবে?\nখ. উদ্দীপকের আলোকে, A^2 - 5A + 6I নির্ণয় কর, যেখানে I = |[1, 0]; [0, 1]|।\nগ. উদ্দীপকের আলোকে AX = B হলে ক্রেমার পদ্ধতিতে x, y নির্ণয় কর।'),
      cq(2,
          'B = |[3, 5, 2]; [4, -3, -4]; [6, 1, -1]|।\nক. B + 3I ম্যাট্রিক্সটির মুখ্য কর্ণের উপাদানগুলির গুণফল নির্ণয় কর।\nখ. দেখাও যে, 2B13 + 8B21 - 2B32 + 4B22 = 0 যেখানে Bij হচ্ছে |B| এর (i, j) তম ভুক্তির সহগুণক।\nগ. AB = BA = I3 হলে A এর মান নির্ণয় কর।'),
      cq(3,
          'A = |[a, a + 1]; [-a + 1, -a]|, B = |[2, 1, 3]; [1, 0, 2]; [3, 4, -5]|, X = [[x]; [y]; [z]] এবং C = [[4]; [0]; [2]]।\nক. a = 5 হলে দেখাও যে, A একটি অভেদঘাতি ম্যাট্রিক্স।\nখ. B^T এর বিপরীত ম্যাট্রিক্স নির্ণয় কর।\nগ. BX = C হলে, ক্রেমারের সূত্র ব্যবহার করে সমাধান কর।'),
      cq(4,
          'দৃশ্যকল্প-১: x/5 + 3y/10 + z/10 = x/4 + y/4 = 3y/7 + 4z/7 = 1 দৃশ্যকল্প-২: Δ = |(s-x)^2, x^2, x^2; y^2, (s-y)^2, y^2; z^2, z^2, (s-z)^2|\nক. দেখাও যে, A = [[2, 1], [-2, -1]] একটি সমঘাতি ম্যাট্রিক্স।\nখ. দৃশ্যকল্প-১ এ বর্ণিত সমীকরণ জোটটি ক্রেমারের নিয়মে সমাধান কর।\nগ. দৃশ্যকল্প-২ এ, যদি s = x + y + z হয়, তবে প্রমাণ কর যে, Δ = 2xyzs^3'),
      cq(5,
          'P = |[3, -2, 2]; [-1, 6, 4]; [5, -3, 1]|, Q = |[1, 5, 4]; [-2, -3, -4]; [-1, 2, 3]|।\nক. P + Q ম্যাট্রিক্সের ট্রেস নির্ণয় কর।\nখ. |adjQ| নির্ণয় কর।\nগ. প্রমাণ কর যে, Q^tP^t = (PQ)^t।'),
      cq(6,
          'A = [[p, p+1, p+1], [p+1, p, p+1], [p+1, p+1, p]]\nক. বিস্তার না করে |1 2 3; 4 5 6; 6 7 8| এর মান নির্ণয় কর।\nখ. উদ্দীপকের আলোকে A^2 - 7A - 8I3 নির্ণয় কর; যখন p = 2\nগ. AX = B হলে নির্ণায়কের সাহায্যে X নির্ণয় কর; যেখানে p = 1, B = [[1]; [2]; [3]]'),
      cq(7,
          'A = |[4, -1]; [15, -4]|, B = |[1, 1, 2]; [-1, 0, 3]; [0, 1, 1]| এবং Q = |[1, l^2, 1 + l^3]; [m, m^2, 1 + m^3]; [n, n^2, 1 + n^3]| তিনটি ম্যাট্রিক্স।\nক. দেখাও যে, A একটি অভেদসম (involutory) ম্যাট্রিক্স।\nখ. B^-1 নির্ণয় কর।\nগ. |Q| = 0 হলে দেখাও যে, lmn + 1 = 0; যেখানে l, m, n অসমান।'),
      cq(8,
          'ক. |a1, b1, c1; a2, b2, c2; a3, b3, c3| নির্ণায়কের (1, 1), (1, 2), (1, 3)তম সহগুণক যথাক্রমে A1, B1, C1 হলে দেখাও যে, a3A1 + b3B1 + c3C1 = 0।\nখ. 4 × 4 আকারের বাস্তব স্কেলার ম্যাট্রিক্স B-এর কর্ণের উপাদানগুলোর গুণফল 9 হলে, |(√3I - B)^4|-এর মান কত?\nগ. সমাধান কর: |x - 2, 2x - 3, 3x - 4; x - 4, 2x - 9, 3x - 16; x - 8, 2x - 27, 3x - 64| = 0'),
      cq(9,
          'A = |[3, 2, 3]; [4, 2, 1]; [2, 1, -2]|, B = |[2, 10, 3]; [3, 8, 2]; [1, 8, 1]|, C = |[a, 12, 6]; [b, 10, 3]; [3, 9, -1]|, X = [[x]; [y]; [z]], D = [[5]; [10]; [15]]।\nক. A + B = C হলে a, b এর মান নির্ণয় কর।\nখ. B^-1 নির্ণয় কর।\nগ. নির্ণায়কের সাহায্যে AX = D এর সমাধান কর।'),
      cq(10,
          'A = [[a + b, b + c, (a + b)x + (b + c)y]; [b, c, bx + cy]; [ax + by, bx + cy, 0]]।\nক. |[m + 4, 6]; [4, m + 2]| একটি ব্যতিক্রমী ম্যাট্রিক্স হলে, m এর মান নির্ণয় কর।\nখ. উদ্দীপকে x = y = a = b = 1 এবং c = 2 হলে, f(A) নির্ণয় কর। যেখানে, f(x) = 2x^2 - 5x + 6।\nগ. দেখাও যে, |A| = (ab - c^2) + (ac - b^2)y^2 = 0।'),
      cq(11,
          'দৃশ্যকল্প-১: D = |(b + c)^2, a^2 + 1, 1; (c + a)^2, b^2 + 1, 1; (a + b)^2, c^2 + 1, 1| দৃশ্যকল্প-২: 2x + y - z = 10, 3x + 2y + 2z = 1, 5x + 4y + 3z = 4।\nক. দৃশ্যকল্প-১ এর D নির্ণয় কর।\nখ. দৃশ্যকল্প-২ এর সমীকরণ জোটটি ক্রেমারের নিয়মে সমাধান কর।\nগ. প্রমাণ কর যে, D = 0।'),
    ];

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

  test('bracket-row matrix notation renders as matrix, never raw', () {
    for (final String t in <String>[
      'B = [[6]; [1]]',
      'X = [[x]; [y]; [z]]',
      '[[p - 2, 3]; [4, 5]]',
      'A = [[2, 1], [-2, -1]]',
      'A = [[p, p+1, p+1], [p+1, p, p+1], [p+1, p+1, p]]',
      'A = [[a + b, b + c, (a + b)x + (b + c)y]; [b, c, bx + cy]; [ax + by, bx + cy, 0]]',
      '|[4, 2]; [3, 5]|',
      '[a, b; c, d]',
      '[a b; c d]',
      '|a b; c d|',
    ]) {
      final String r = render(t);
      expect(r, isNot(contains('[[')), reason: t);
      expect(r, isNot(contains(';')), reason: t);
      expect(r, contains('<'), reason: 'matrix widget: $t');
    }
    // Interval / plain list matrix নয়।
    expect(render('[0, 1]'), contains('[0, 1]'));
    expect(render('Δ = 2xyzs^3'), isNot(contains('^')));
    expect(render('Δ = 2xyzs^3'), contains('<3>'));
  });

  test('margin default 0.5 inch all sides, custom persists', () async {
    final PaperFormat f = PaperFormat();
    expect(f.marginTop, 0.5);
    expect(f.marginBottom, 0.5);
    expect(f.marginLeft, 0.5);
    expect(f.marginRight, 0.5);
    expect(f.pagePadding.left, closeTo(48, 0.5));
    expect(f.pagePadding.top, closeTo(48, 0.5));

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final PaperFormat custom = PaperFormat()
      ..marginLevel = 3
      ..marginTopIn = 0.6
      ..marginBottomIn = 0.7
      ..marginLeftIn = 0.8
      ..marginRightIn = 0.9;
    await custom.save();
    final PaperFormat loaded = await PaperFormat.load();
    expect(loaded.customMargin, isTrue);
    expect(loaded.marginTop, 0.6);
    expect(loaded.marginBottom, 0.7);
    expect(loaded.marginLeft, 0.8);
    expect(loaded.marginRight, 0.9);
    // Custom margin pagination-এও ধরে: জায়গা কমে।
    expect(
        paperUsableHeight(loaded, firstPage: false),
        lessThan(paperUsableHeight(f, firstPage: false)));
    expect(paperColumnInnerWidth(loaded),
        lessThan(paperColumnInnerWidth(f)));
    // কিনারায় কখনো নয়: 0 দিলেও 0.2 inch থাকে।
    final PaperFormat zero = PaperFormat()
      ..marginLevel = 3
      ..marginLeftIn = 0;
    expect(zero.marginLeft, 0.2);
  });

  test('paper format regression: bold/italic/underline/board/circle', () {
    final PaperFormat f = PaperFormat();
    expect(paperStemStyle(f).fontWeight, paperNormalWeight);
    f.boldStem = true;
    expect(paperStemStyle(f).fontWeight, paperBoldWeight);
    f.italicStem = true;
    f.underlineStem = true;
    expect(paperStemStyle(f).fontStyle, FontStyle.italic);
    expect(paperStemStyle(f).decoration, TextDecoration.underline);
    expect(paperSourceTag(cq(1, 'x'), f), isNotEmpty);
    f.boardTag = false;
    expect(paperSourceTag(cq(1, 'x'), f), isEmpty);
  });

  test('custom line spacing + tap spacing persist and paginate', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final PaperFormat f = PaperFormat()
      ..lineLevel = 3
      ..lineSpacingCustom = 1.8;
    expect(f.lineHeight, 1.8);
    await f.save();
    final PaperFormat loaded = await PaperFormat.load();
    expect(loaded.customLineSpacing, isTrue);
    expect(loaded.lineHeight, 1.8);

    await savePaperSpacing(<String, List<double>>{
      'hm1': <double>[20, 30],
      'hm2': <double>[0, 0],
    });
    final Map<String, List<double>> spacing = await loadPaperSpacing();
    expect(spacing['hm1'], <double>[20, 30]);
    expect(spacing.containsKey('hm2'), isFalse);

    final List<List<List<PaperBlock>>> pages = paperFlowPaginate(
        screenshotQuestions(), PaperFormat(),
        headerHeight: 130, spacing: spacing);
    final PaperBlock first = pages.first.first.first;
    expect(first.spaceBefore, 20);
    // Spacing থাকলেও কোনো block হারায় না।
    final Set<int> serials = <int>{
      for (final List<List<PaperBlock>> page in pages)
        for (final List<PaperBlock> col in page)
          for (final PaperBlock b in col) b.serial,
    };
    expect(serials.length, 11);
  });

  test('download prompt state wording cases', () {
    expect(
        chapterDownloadState(
            downloaded: false, serverTotal: 100, localCount: 0),
        'new');
    expect(
        chapterDownloadState(
            downloaded: true, serverTotal: 100, localCount: 90),
        'update');
    expect(
        chapterDownloadState(
            downloaded: true, serverTotal: 100, localCount: 100),
        '');
    expect(
        chapterDownloadState(
            downloaded: true, serverTotal: 0, localCount: 90),
        '');
  });

  testWidgets(
      'screenshot paper: no column overflow, Q10/Q11 flow to next page',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final PaperFormat f = PaperFormat();
    final Map<String, String> header = <String, String>{
      'institution': 'Examelia Second hard copy',
      'exam': 'Tutoria 5',
      'subject': 'বিষয়: উচ্চতর গণিত ১ম পত্র',
      'classLine': 'শ্রেণি: HSC',
      'time': 'সময়: ৩০ মিনিট',
      'marks': 'পূর্ণমান: ১১০',
      'date': '',
      'instructions': '',
      'footer': '',
    };
    final List<Question> qs = screenshotQuestions();
    final List<List<List<PaperBlock>>> pages = paperFlowPaginate(qs, f,
        headerHeight: paperHeaderHeight(header), hasFooter: false);
    // সব প্রশ্ন আছে, কোনো block-এ অর্ধেক matrix নেই।
    final Set<int> serials = <int>{};
    for (final List<List<PaperBlock>> page in pages) {
      for (final List<PaperBlock> col in page) {
        for (final PaperBlock b in col) {
          serials.add(b.serial);
          int depth = 0;
          for (final int u in b.text.codeUnits) {
            final String c = String.fromCharCode(u);
            if (c == '(' || c == '[' || c == '{') depth++;
            if (c == ')' || c == ']' || c == '}') depth--;
          }
          expect(depth, 0, reason: 'split inside matrix: ${b.text}');
        }
      }
    }
    expect(serials, <int>{1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11});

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
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(child: paperWatermark('Examelia')),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (pi == 0) paperHeaderWidget(header),
                        paperFlowPageBody(
                          columns: pages[pi],
                          f: f,
                          bodyHeight: paperUsableHeight(f,
                              firstPage: pi == 0,
                              headerHeight: paperHeaderHeight(header)),
                        ),
                        const Spacer(),
                        const SizedBox(height: 10),
                        const Text('পৃষ্ঠা',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull,
          reason: 'page $pi overflow (screenshot bug)');
    }
  });

  testWidgets('matrix-heavy paper at every column count, no overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final int cols in <int>[1, 2, 3, 4]) {
      for (final int margin in <int>[0, 1, 2, 3]) {
        final PaperFormat f = PaperFormat()
          ..columns = cols
          ..marginLevel = margin
          ..marginTopIn = 0.6
          ..marginBottomIn = 0.6
          ..marginLeftIn = 0.6
          ..marginRightIn = 0.6;
        final List<List<List<PaperBlock>>> pages =
            paperFlowPaginate(screenshotQuestions(), f, headerHeight: 130);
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
                        if (pi == 0) const SizedBox(height: 130),
                        paperFlowPageBody(
                          columns: pages[pi],
                          f: f,
                          bodyHeight: paperUsableHeight(f,
                              firstPage: pi == 0, headerHeight: 130),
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
              reason: 'cols=$cols margin=$margin page=$pi');
        }
      }
    }
  });
}
