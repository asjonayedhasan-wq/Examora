// প্রশ্নপত্র PDF download — A4 পৃষ্ঠা, header (editable fields থেকে),
// কালো লেখা, বোর্ড প্রশ্নে শুধু বোর্ডের নাম + সাল, পৃষ্ঠা নম্বর।
//
// বাংলা লেখা ঠিকমতো আসার জন্য পৃষ্ঠাগুলো Flutter দিয়েই render
// করে ছবি বানিয়ে PDF-এ বসানো হয় (pdf package-এর নিজের text
// দিয়ে বাংলা ি-কার/যুক্তাক্ষর ভুল আসে — যাচাই করা)। তাই PDF-এর
// লেখা select করা যাবে না, কিন্তু print একদম ঠিক আসবে, আর
// গণিতের stacked ভগ্নাংশও app-এর মতোই দেখাবে।
// Web-এ ফাইল download হয়, mobile-এ share/save sheet আসে।

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

import 'i18n.dart';
import 'math_text.dart';
import 'store.dart';

/// প্রশ্নপত্রের page setup: ফন্ট, লাইন, কলাম, অপশন, মার্জিন ইত্যাদি।
/// Watermark সবসময় Examelia (default ON) — বদলানো যায় শুধু
/// Settings থেকে (Store.watermarkEnabled), এখানে/কাগজে নয়।
class PaperFormat {
  int fontLevel = 1; // 0 ছোট 1 মাঝারি 2 বড়
  int lineLevel = 1;
  int columns = 2; // default ২ কলাম (১/২/৩/৪ বাছাই করা যায়)
  bool columnLine = true; // কলামের মাঝখানে খাড়া দাগ (Word-এর মতো on/off)
  String pageSize = 'A4'; // A4 (default) / A5 / Letter / Legal
  int optionsPerRow = 2;
  int marginLevel = 1;
  bool boldStem = false;
  bool pageNumber = true;
  bool boardTag = true;

  String get watermark => Store.instance.watermarkEnabled ? 'Examelia' : '';
  set watermark(String v) {} // কাগজ থেকে বদলানো যায় না (Settings-only)

  double get fontSize => <double>[13, 14.5, 16][fontLevel.clamp(0, 2)];
  double get lineHeight => <double>[1.35, 1.5, 1.7][lineLevel.clamp(0, 2)];
  double get previewMargin => <double>[34, 48, 64][marginLevel.clamp(0, 2)];
  PdfPageFormat get pdfFormat => switch (pageSize) {
        'A5' => PdfPageFormat.a5,
        'Letter' => PdfPageFormat.letter,
        'Legal' => PdfPageFormat.legal,
        _ => PdfPageFormat.a4,
      };
  double get previewWidth => pdfFormat.width * 794 / PdfPageFormat.a4.width;
  double get previewHeight => pdfFormat.height * 1123 / PdfPageFormat.a4.height;
  double get capacityFactor =>
      (pdfFormat.width * pdfFormat.height) /
      (PdfPageFormat.a4.width * PdfPageFormat.a4.height) *
      <double>[1.0, 1.25, 1.4, 1.5][columns.clamp(1, 4) - 1] *
      <double>[1.18, 1.0, 0.82][fontLevel.clamp(0, 2)] *
      <double>[1.1, 1.0, 0.88][lineLevel.clamp(0, 2)];

  static Future<PaperFormat> load() async {
    final PaperFormat f = PaperFormat();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString('examelia_paper_format_v1');
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> j = jsonDecode(raw) as Map<String, dynamic>;
        f.fontLevel = (j['fontLevel'] as num?)?.toInt() ?? 1;
        f.lineLevel = (j['lineLevel'] as num?)?.toInt() ?? 1;
        f.columns = (j['columnsV2'] == true
                ? ((j['columns'] as num?)?.toInt() ?? 2)
                : 2)
            .clamp(1, 4); // পুরনো সেভ থাকলেও default ২ কলাম
        f.columnLine = j['columnLine'] != false;
        f.pageSize = (j['pageSize'] as String?) ?? 'A4';
        f.optionsPerRow = (j['optionsPerRow'] as num?)?.toInt() ?? 2;
        f.marginLevel = (j['marginLevel'] as num?)?.toInt() ?? 1;
        f.boldStem = j['boldStem'] == true;
        f.pageNumber = j['pageNumber'] != false;
        f.boardTag = j['boardTag'] != false;
      }
    } catch (_) {}
    return f;
  }

  Future<void> save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'examelia_paper_format_v1',
      jsonEncode(<String, dynamic>{
        'fontLevel': fontLevel,
        'lineLevel': lineLevel,
        'columns': columns,
        'columnsV2': true,
        'columnLine': columnLine,
        'pageSize': pageSize,
        'optionsPerRow': optionsPerRow,
        'marginLevel': marginLevel,
        'boldStem': boldStem,
        'pageNumber': pageNumber,
        'boardTag': boardTag,
      }),
    );
  }
}

/// Word-এর fit-page-এর মতো: পুরো A4 পেজটা (794x1123 অনুপাত)
/// screen-এর ভেতরে zoom-out করে বসে, কোনো অংশ কাটা পড়ে না।
double paperPreviewScale({
  required double viewportWidth,
  required double viewportHeight,
  required PaperFormat format,
  double zoom = 1,
}) {
  if (viewportWidth <= 0 || viewportHeight <= 0) return zoom;
  final double fit = math.min(
    (viewportWidth - 24) / format.previewWidth,
    (viewportHeight - 24) / format.previewHeight,
  );
  return fit.clamp(0.05, 2.0) * zoom;
}

/// কাগজের মাঝখানে হালকা Examelia watermark।
Widget paperWatermark(String text) {
  return Center(
    child: Transform.rotate(
      angle: -0.42,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 72,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF0E7569).withValues(alpha: 0.08),
          letterSpacing: 4,
        ),
      ),
    ),
  );
}

int paperQuestionCost(Question q, {bool withAnswer = false}) {
  int cost = q.stem.length + 60;
  for (final String o in q.options) {
    cost += o.length + 12;
  }
  if (withAnswer && q.answer.isNotEmpty) cost += q.answer.length + 20;
  return cost;
}

/// প্রশ্নপত্রে উত্তর কখনো নয়: stem-এর ভেতরে ঢুকে থাকা
/// 'উত্তর: ...' অংশ ও OCR-এর � চিহ্ন কাগজে দেখানো হয় না
/// (উত্তর শুধু আলাদা উত্তরমালায়)।
/// CQ-র marks bracket বাদ: ক. ... [১]  খ. ... [২]  [১+২+৩+৪]
/// Math interval [0, 1] থাকবে (comma আছে বলে মিলবে না)।
String stripCqMarks(String stem) {
  return stem
      .replaceAll(RegExp(r'\s*\[[০-৯0-9]+(?:\s*[+×x]\s*[০-৯0-9]+)*\]'), '')
      .replaceAll(RegExp(r'\s*\[নম্বর[^\]]*\]'), '');
}

/// SSC/HSC stem-এর ভেতরে থাকা বাড়তি board tag বাদ:
/// [রা. বো. ১৯], [ঢাকা বোর্ড ২০১৯], [Rajshahi Board 2019]।
/// Board+year label আলাদা ডানদিকে থাকেই। Math interval [0, 1]
/// বা অর্থপূর্ণ অন্য bracket এতে মুছবে না।
String stripEmbeddedBoardTag(String stem, int classNo) {
  if (classNo < 9 || classNo > 12) return stem;
  String out = stem.replaceAll(
    RegExp(
      r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
      caseSensitive: false,
    ),
    '',
  );
  out = out.replaceAll(
    RegExp(
      r'\s*[-—–]\s*[^\n]{0,32}?(?:বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*$',
      caseSensitive: false,
    ),
    '',
  );
  return out.replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
}

String cleanPaperStem(String stem, {int classNo = 0}) {
  String s =
      stripEmbeddedBoardTag(stripCqMarks(stem.replaceAll('�', '')), classNo);
  final RegExp ans = RegExp(r'\s*(নমুনা\s*)?উত্তর\s*[:ঃ].*$', dotAll: true);
  s = s.replaceAll(ans, '');
  return s.trim();
}

Widget paperQuestionWidget(int serial, Question q, PaperFormat f,
    {bool showAnswer = false, bool answerOnly = false}) {
  final List<String> letters = optionLetters();
  final double optW = f.columns >= 3
      ? 105
      : f.columns == 2
          ? 150
          : (f.optionsPerRow >= 4 ? 150 : (f.optionsPerRow == 2 ? 300 : 620));
  return Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // প্রশ্ন number-এর একই line থেকে শুরু (১. প্রশ্ন...) — আলাদা
        // ফাঁকা number line নেই, পৃষ্ঠা বাঁচে। Board+year ডানদিকে একই
        // line-এ বসলে বসবে, জায়গা না হলে পরের line-এ ডানদিকে।
        // CQ-তে উদ্দীপক number-এর পরেই, ক/খ/গ/ঘ প্রতিটা নতুন line-এ
        // (formatCqStem MathText-এর ভেতরে করে)।
        LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
          // Admission-এ board ঘরে বিশ্ববিদ্যালয়: "বোর্ড" যোগ হবে না।
          final String detail = q.classNo == 13
              ? q.board
              : q.source == 'board' && q.board.isNotEmpty
                  ? boardTitle(q.board)
                  : q.institution.isNotEmpty
                      ? q.institution
                      : q.sourceLabel;
          final String sourceName = q.classNo == 13 || q.source == 'board'
              ? detail
              : detail.isEmpty
                  ? sourceLabelOf(q.source)
                  : '${sourceLabelOf(q.source)} · $detail';
          final String tag = f.boardTag && sourceName.isNotEmpty
              ? (q.year.isEmpty ? sourceName : '$sourceName · ${q.year}')
              : '';
          final TextStyle tagStyle =
              const TextStyle(fontSize: 11, color: Colors.black54);
          final TextPainter tp = TextPainter(
            text: TextSpan(text: tag, style: tagStyle),
            textDirection: TextDirection.ltr,
          )..layout();
          final bool tagFits = tag.isNotEmpty && tp.width <= c.maxWidth * 0.38;
          final Widget stem = MathText(
            cleanPaperStem(q.stem, classNo: q.classNo),
            style: TextStyle(
              fontSize: f.fontSize,
              color: Colors.black,
              height: f.lineHeight,
              fontWeight: f.boldStem ? FontWeight.w700 : FontWeight.w400,
            ),
          );
          final Widget row = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${numStr(serial)}. ',
                style: TextStyle(
                  fontSize: f.fontSize,
                  color: Colors.black,
                  height: f.lineHeight,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Expanded(child: stem),
              if (tagFits) ...<Widget>[
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(tag, textAlign: TextAlign.right, style: tagStyle),
                ),
              ],
            ],
          );
          if (tag.isEmpty || tagFits) return row;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              row,
              Text(tag, textAlign: TextAlign.right, style: tagStyle),
            ],
          );
        }),
        if (!answerOnly && q.options.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: List<Widget>.generate(
              q.options.length,
              (int j) => SizedBox(
                width: optW,
                child: MathText(
                  '${j < letters.length ? letters[j] : numStr(j + 1)}. ${q.options[j]}',
                  style: TextStyle(
                      fontSize: f.fontSize - 1,
                      color: Colors.black,
                      height: f.lineHeight),
                ),
              ),
            ),
          ),
        ],
        if (showAnswer && q.answer.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: MathText('${tr('উত্তর', 'Answer')}: ${q.answer}',
                style: TextStyle(
                    fontSize: f.fontSize - 1,
                    color: Colors.black,
                    fontWeight: FontWeight.w600,
                    height: f.lineHeight)),
          ),
      ],
    ),
  );
}

/// এক পৃষ্ঠার প্রশ্নগুলো ১/২/৩/৪ কলামে সাজায় (Word-এর মতো)।
/// columnLine চালু থাকলে কলামের মাঝখানে খাড়া দাগ আসে।
/// Preview, PDF, print — সব একই widget, তাই সব জায়গায় একই রকম।
Widget paperPageBody({
  required List<Question> page,
  required List<int> numbers,
  required PaperFormat f,
  bool showAnswer = false,
  bool answerOnly = false,
  List<int>? answerNumbers,
}) {
  Widget one(int i) => paperQuestionWidget(
        answerNumbers != null ? answerNumbers[i] : numbers[i],
        page[i],
        f,
        showAnswer: showAnswer,
        answerOnly: answerOnly,
      );
  final int cols = f.columns.clamp(1, 4);
  if (cols == 1 || page.length < 2) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List<Widget>.generate(page.length, one),
    );
  }
  // কলাম প্রশ্ন-সংখ্যা দিয়ে নয়, মোট দৈর্ঘ্য (cost) দিয়ে ভাগ:
  // নাহলে এক কলাম উপচে পড়ে, অন্য কলাম ফাঁকা থাকে।
  final List<int> costs =
      page.map((Question q) => paperQuestionCost(q)).toList();
  final int totalCost = costs.fold(0, (int a, int b) => a + b);
  final int target = (totalCost / cols).ceil();
  final List<(int, int)> ranges = <(int, int)>[];
  int rangeStart = 0;
  int acc = 0;
  for (int i = 0; i < page.length; i++) {
    if (ranges.length < cols - 1 && i > rangeStart && acc + costs[i] > target) {
      ranges.add((rangeStart, i));
      rangeStart = i;
      acc = 0;
    }
    acc += costs[i];
  }
  ranges.add((rangeStart, page.length));
  final List<Widget> children = <Widget>[];
  for (int c = 0; c < ranges.length; c++) {
    final int start = ranges[c].$1;
    final int end = ranges[c].$2;
    children.add(Expanded(
        child: Container(
      padding: EdgeInsets.only(left: c == 0 ? 0 : 11, right: 11),
      decoration: f.columnLine && c < ranges.length - 1
          ? const BoxDecoration(
              border:
                  Border(right: BorderSide(color: Color(0xFF9E9E9E), width: 1)))
          : null,
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children:
              List<Widget>.generate(end - start, (int i) => one(start + i))),
    )));
  }
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: children,
  );
}

/// Preview আর PDF একই pagination — একই capacity, একই cost।
List<List<Question>> paperPaginate(List<Question> questions, PaperFormat format,
    {bool withAnswers = false}) {
  final List<List<Question>> pages = <List<Question>>[];
  List<Question> cur = <Question>[];
  int used = 0;
  // Header শুধু প্রথম পৃষ্ঠায় জায়গা নেয়, তাই প্রথম পৃষ্ঠার
  // capacity কম; নাহলে নিচের প্রশ্ন/footer কেটে যেত।
  final int capacity = (1850 * format.capacityFactor).round();
  final int firstCapacity = (capacity * 0.8).round();
  for (final Question q in questions) {
    final int cost = paperQuestionCost(q, withAnswer: withAnswers);
    final int cap = pages.isEmpty ? firstCapacity : capacity;
    if (cur.isNotEmpty && used + cost > cap) {
      pages.add(cur);
      cur = <Question>[];
      used = 0;
    }
    cur.add(q);
    used += cost;
  }
  if (cur.isNotEmpty || pages.isEmpty) pages.add(cur);
  return pages;
}

/// Header-এর বিষয়/শ্রেণি/পূর্ণমান প্রশ্ন থেকেই — ভুল default নয়।
Map<String, String> paperHeaderDefaults(List<Question> questions) {
  if (questions.isEmpty) return <String, String>{};
  final Question q = questions.first;
  final bool sameSubject =
      questions.every((Question e) => e.subject == q.subject);
  int marks = 0;
  for (final Question e in questions) {
    marks += e.type == 'cq'
        ? 10
        : e.type == 'short'
            ? 2
            : 1;
  }
  return <String, String>{
    if (sameSubject) 'subject': '${tr('বিষয়', 'Subject')}: ${q.subject}',
    'classLine': '${tr('শ্রেণি', 'Class')}: ${classLabel(q.classNo)}',
    'marks': '${tr('পূর্ণমান', 'Full marks')}: ${numStr(marks)}',
  };
}

Future<Map<String, String>> _loadHeader(
    [List<Question> questions = const <Question>[]]) async {
  final Map<String, String> header = <String, String>{
    'institution': tr('প্রতিষ্ঠানের নাম', 'Institution name'),
    'exam': tr('মডেল টেস্ট', 'Model Test'),
    'subject': tr('বিষয়: গণিত', 'Subject: Math'),
    'classLine': tr('শ্রেণি: SSC', 'Class: SSC'),
    'time': tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours'),
    'marks': tr('পূর্ণমান: ১০০', 'Full marks: 100'),
    'date': tr('তারিখ: ', 'Date: '),
    'instructions': tr('নির্দেশনা: সব প্রশ্নের উত্তর দাও।',
        'Instructions: Answer all questions.'),
    'footer': '',
  };
  header.addAll(paperHeaderDefaults(questions));
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  for (final String k in header.keys.toList()) {
    final String? v = prefs.getString('examelia_header_$k');
    final bool? show = prefs.getBool('examelia_header_show_$k');
    // বিষয়/শ্রেণি সবসময় এই paper-এর প্রশ্ন থেকে (পুরনো সেভ করা
    // ভুল default যেন অন্য বিষয়ের paper-এ না ছাপে)।
    if ((k == 'subject' || k == 'classLine') && questions.isNotEmpty) {
      // header-এ default বসানোই আছে
    } else if (v != null && (v.isNotEmpty || k == 'footer')) {
      header[k] = v;
    }
    // A4 preview-তে লুকানো লাইন PDF-এও আসবে না।
    if (show == false) header[k] = '';
    if (show == null && (k == 'date' || k == 'instructions')) {
      header[k] = ''; // preview-র default-এর মতোই
    }
  }
  return header;
}

String _fileName(String title, bool answerKeyOnly) {
  String base = title.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  if (base.isEmpty) base = 'Examelia';
  return answerKeyOnly ? '$base-uttarmala.pdf' : '$base.pdf';
}

/// PDF বানিয়ে download/share করে। [answerKeyOnly] হলে শুধু
/// উত্তরমালা, [includeAnswers] হলে প্রশ্নের নিচে উত্তরসহ।
Future<void> downloadPaperPdf(
  BuildContext context, {
  required String title,
  required List<Question> questions,
  bool includeAnswers = false,
  bool answerKeyOnly = false,
  bool printMode = false,
  bool omr = false,
  String setLabel = '',
}) async {
  final Map<String, String> header = await _loadHeader(questions);
  final PaperFormat format = await PaperFormat.load();
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _PaperPdfScreen(
        title: title,
        questions: questions,
        header: header,
        includeAnswers: includeAnswers,
        answerKeyOnly: answerKeyOnly,
        format: format,
        printMode: printMode,
        omr: omr,
        setLabel: setLabel,
      ),
    ),
  );
}

class _PaperPdfScreen extends StatefulWidget {
  const _PaperPdfScreen({
    required this.title,
    required this.questions,
    required this.header,
    required this.includeAnswers,
    required this.answerKeyOnly,
    required this.format,
    this.printMode = false,
    this.omr = false,
    this.setLabel = '',
  });
  final String title;
  final List<Question> questions;
  final Map<String, String> header;
  final bool includeAnswers;
  final bool answerKeyOnly;
  final PaperFormat format;
  final bool printMode;
  final bool omr;
  final String setLabel;

  @override
  State<_PaperPdfScreen> createState() => _PaperPdfScreenState();
}

class _PaperPdfScreenState extends State<_PaperPdfScreen> {
  final GlobalKey _pageKey = GlobalKey();

  /// এখন কোন পৃষ্ঠা render হচ্ছে — একে একে সব পৃষ্ঠা screen-এ
  /// এনে ছবি তোলা হয়। আগে সব পৃষ্ঠা scroll-এর ভেতরে ছিল,
  /// screen-এর বাইরের পৃষ্ঠা paint হতো না, তাই শুধু প্রথম
  /// পৃষ্ঠাই PDF-এ save হতো।
  int _capturePage = 0;
  bool _working = true;
  String? _error;

  List<Question> get _list => widget.answerKeyOnly
      ? widget.questions.where((Question q) => q.answer.isNotEmpty).toList()
      : widget.questions;

  /// A4 পৃষ্ঠা অনুযায়ী ভাগ (preview-র মতোই, একটু কম ধারণক্ষমতা
  /// যাতে পৃষ্ঠা উপচে না পড়ে)।
  late final List<List<Question>> _pages = _computePages();
  List<List<Question>> _computePages() {
    if (widget.omr) {
      final List<Question> mcqs =
          widget.questions.where((Question q) => q.options.isNotEmpty).toList();
      final List<List<Question>> omrPages = <List<Question>>[];
      for (int i = 0; i < mcqs.length; i += 50) {
        omrPages
            .add(mcqs.sublist(i, i + 50 > mcqs.length ? mcqs.length : i + 50));
      }
      return omrPages.isEmpty ? <List<Question>>[<Question>[]] : omrPages;
    }
    return paperPaginate(_list, widget.format,
        withAnswers: widget.includeAnswers || widget.answerKeyOnly);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
  }

  Future<void> _capture() async {
    try {
      final pw.Document doc = pw.Document(title: widget.title);
      final int totalPages = _pages.length;
      for (int pi = 0; pi < totalPages; pi++) {
        if (!mounted) return;
        setState(() => _capturePage = pi);
        // এই পৃষ্ঠা paint হওয়া পর্যন্ত অপেক্ষা করো।
        await WidgetsBinding.instance.endOfFrame;
        // Network figure থাকলে load হওয়ার সময় দাও (offline-এ
        // errorBuilder ফাঁকা রাখবে, PDF আটকাবে না)।
        final bool hasNetFigure =
            _pages[pi].any((Question q) => q.stem.contains('[figure:http'));
        await Future<void>.delayed(
            Duration(milliseconds: hasNetFigure ? 900 : 60));
        await WidgetsBinding.instance.endOfFrame;
        final RenderRepaintBoundary boundary = _pageKey.currentContext!
            .findRenderObject()! as RenderRepaintBoundary;
        // পুরনো ফোনে 2.6x capture-এ memory শেষ হয়ে PDF fail হতো
        // (internet-এর দোষ নয়, PDF পুরোপুরি offline/local)।
        // 2.0x-এ print পরিষ্কার থাকে; fail হলে ধাপে ধাপে কমিয়ে
        // আবার চেষ্টা হয়, যাতে PDF যেভাবেই হোক তৈরি হয়।
        Uint8List? png;
        Object? lastError;
        final List<double> ratios = totalPages > 12
            ? <double>[1.3, 1.0]
            : totalPages > 6
                ? <double>[1.6, 1.2, 1.0]
                : <double>[2.0, 1.5, 1.0];
        for (final double ratio in ratios) {
          try {
            final ui.Image image = await boundary.toImage(pixelRatio: ratio);
            try {
              final ByteData? data =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              if (data == null) throw StateError('png-null');
              png = data.buffer.asUint8List();
            } finally {
              image.dispose();
            }
            break;
          } catch (e) {
            lastError = e;
            png = null;
            await Future<void>.delayed(const Duration(milliseconds: 120));
          }
        }
        if (png == null) throw lastError ?? StateError('capture-failed');
        final Uint8List pngBytes = png;
        doc.addPage(
          pw.Page(
            pageFormat: widget.format.pdfFormat,
            margin: pw.EdgeInsets.zero,
            build: (pw.Context context) => pw.Image(
              pw.MemoryImage(pngBytes),
              width: widget.format.pdfFormat.width,
              height: widget.format.pdfFormat.height,
              fit: pw.BoxFit.contain,
            ),
          ),
        );
      }
      final Uint8List bytes = await doc.save();
      final String filename = widget.omr
          ? '${_fileName(widget.title, false).replaceAll('.pdf', '')}-omr.pdf'
          : _fileName(widget.title, widget.answerKeyOnly);
      if (widget.printMode) {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: filename);
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (kIsWeb) {
        // Web-এ সরাসরি download হয়।
        await Printing.sharePdf(bytes: bytes, filename: filename);
        if (mounted) Navigator.of(context).pop();
        return;
      }
      // Mobile: share sheet নয় — সরাসরি Downloads/Examelia
      // folder-এ save (folder অ্যাপ নিজেই বানায়, Android 10+
      // MediaStore দিয়ে; পুরনো ফোনে app-এর Examelia folder-এ)।
      String? savedPath;
      try {
        savedPath = await const MethodChannel('examelia/downloads')
            .invokeMethod<String>('savePdf', <String, dynamic>{
          'bytes': bytes,
          'filename': filename,
        });
      } catch (_) {
        savedPath = null;
      }
      if (!mounted) return;
      if (savedPath == null || savedPath.isEmpty) {
        // কোনো কারণে save না হলে আগের share sheet-ই fallback।
        await Printing.sharePdf(bytes: bytes, filename: filename);
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final String path = savedPath;
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          icon: const Icon(Icons.download_done, size: 36),
          title: Text(tr('Download হয়ে গেছে ✓', 'Downloaded ✓')),
          content: Text(
            tr('সেভ হয়েছে:\n$path', 'Saved to:\n$path'),
            style: const TextStyle(height: 1.45),
          ),
          actions: <Widget>[
            TextButton.icon(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await Printing.sharePdf(bytes: bytes, filename: filename);
              },
              icon: const Icon(Icons.share_outlined),
              label: Text(tr('Share করো', 'Share')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(tr('ঠিক আছে', 'OK')),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = tr('PDF বানানো যায়নি — আবার চেষ্টা করো',
              'Could not make the PDF — please try again');
        });
      }
    }
  }

  Widget _headerWidget() {
    final Map<String, String> h = widget.header;
    const TextStyle black = TextStyle(color: Colors.black);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (h['institution']!.isNotEmpty)
          Text(h['institution']!,
              textAlign: TextAlign.center,
              style: black.copyWith(fontSize: 19, fontWeight: FontWeight.w800)),
        if (widget.setLabel.isNotEmpty)
          Text(widget.setLabel,
              textAlign: TextAlign.center,
              style: black.copyWith(fontSize: 14, fontWeight: FontWeight.w800)),
        if (h['exam']!.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(
              widget.answerKeyOnly
                  ? '${h['exam']} · ${tr('উত্তরমালা', 'Answer key')}'
                  : h['exam']!,
              textAlign: TextAlign.center,
              style: black.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(h['subject']!, style: black),
            Text(h['classLine']!, style: black),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(h['time']!, style: black),
            Text(h['marks']!, style: black),
          ],
        ),
        if (h['date']!.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(h['date']!, style: black),
          ),
        const Divider(color: Colors.black, thickness: 1.2),
        if (h['instructions']!.isNotEmpty && !widget.answerKeyOnly) ...<Widget>[
          Text(h['instructions']!,
              style: black.copyWith(fontStyle: FontStyle.normal)),
          const SizedBox(height: 6),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _omrWidget(List<Question> page, int startSerial) {
    // Mixed paper-এ OMR নম্বর = প্রশ্নপত্রের আসল নম্বর (MCQ-র ক্রম নয়)।
    final List<int> numbers =
        page.map((Question q) => widget.questions.indexOf(q) + 1).toList();
    final List<String> letters = optionLetters();
    Widget bubble(String t) => Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.black54, width: 1.2),
          ),
          child: Text(t, style: const TextStyle(fontSize: 13)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(tr('OMR উত্তরপত্র', 'OMR answer sheet'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 14),
        Row(children: <Widget>[
          Expanded(child: Text('${tr('নাম', 'Name')}: ______________________')),
          const SizedBox(width: 24),
          Expanded(child: Text('${tr('রোল', 'Roll')}: ____________')),
          const SizedBox(width: 24),
          Text(
              '${tr('সেট', 'Set')}: ${widget.setLabel.isEmpty ? '____' : widget.setLabel}'),
        ]),
        const SizedBox(height: 8),
        Text(
            tr('সঠিক উত্তরের বৃত্তটি কলম দিয়ে পুরোপুরি ভরাট করো।',
                'Fill the correct bubble completely with a pen.'),
            style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 26,
          runSpacing: 12,
          children: List<Widget>.generate(page.length, (int i) {
            final int opts = page[i].options.length.clamp(2, 5);
            return SizedBox(
              width: 300,
              child: Row(children: <Widget>[
                SizedBox(
                    width: 38,
                    child: Text('${numStr(numbers[i])}.',
                        style: const TextStyle(fontWeight: FontWeight.w700))),
                for (int j = 0; j < opts; j++) ...<Widget>[
                  bubble(j < letters.length ? letters[j] : '${j + 1}'),
                  const SizedBox(width: 8),
                ],
              ]),
            );
          }),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<List<Question>> pages = _pages;
    final int pi = _capturePage.clamp(0, pages.length - 1);
    int serial = 0;
    for (int i = 0; i < pi; i++) {
      serial += pages[i].length;
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: <Widget>[
          // পৃষ্ঠাগুলো আসল A4 অনুপাতে (794x1123) render হয়,
          // তারপর ছবি তুলে PDF-এ বসে। ছোট screen-এ scale হয়ে
          // দেখালেও ছবি পূর্ণ মাপেই ওঠে।
          Center(
            child: Builder(builder: (BuildContext context) {
              final List<Question> page = pages[pi];
              final int startSerial = serial;
              return FittedBox(
                fit: BoxFit.scaleDown,
                child: MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.noScaling),
                  child: RepaintBoundary(
                    key: _pageKey,
                    child: Container(
                      key: ValueKey<int>(pi),
                      width: widget.format.previewWidth,
                      height: widget.format.previewHeight,
                      color: Colors.white,
                      padding: EdgeInsets.fromLTRB(
                          widget.format.previewMargin + 8,
                          48,
                          widget.format.previewMargin + 8,
                          40),
                      child: Stack(
                        children: <Widget>[
                          if (widget.format.watermark.isNotEmpty)
                            Positioned.fill(
                                child: paperWatermark(widget.format.watermark)),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              if (pi == 0 && !widget.omr) _headerWidget(),
                              if (page.isEmpty)
                                Text(
                                  tr('এই সেটের কোনো প্রশ্নের উত্তর বইয়ে দেওয়া নেই।',
                                      'No answers are given in the book for this set’s questions.'),
                                  style: const TextStyle(color: Colors.black),
                                ),
                              if (widget.omr)
                                _omrWidget(page, startSerial)
                              else
                                paperPageBody(
                                  page: page,
                                  numbers: List<int>.generate(page.length,
                                      (int i) => startSerial + i + 1),
                                  f: widget.format,
                                  showAnswer: widget.includeAnswers ||
                                      widget.answerKeyOnly,
                                  answerOnly: widget.answerKeyOnly,
                                  answerNumbers: widget.answerKeyOnly
                                      ? page
                                          .map((Question q) =>
                                              widget.questions.indexOf(q) + 1)
                                          .toList()
                                      : null,
                                ),
                              const Spacer(),
                              if (!widget.omr &&
                                  (widget.header['footer'] ?? '').isNotEmpty)
                                Text(widget.header['footer']!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 12, color: Colors.black)),
                              if (widget.format.pageNumber)
                                Text(
                                  tr('পৃষ্ঠা ${numStr(pi + 1)} / ${numStr(pages.length)}',
                                      'Page ${numStr(pi + 1)} / ${numStr(pages.length)}'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 11, color: Colors.black54),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          if (_working || _error != null)
            Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (_working) ...<Widget>[
                          const CircularProgressIndicator(),
                          const SizedBox(height: 14),
                          Text(tr(
                              'PDF তৈরি হচ্ছে… পৃষ্ঠা ${numStr(_capturePage + 1)}/${numStr(_pages.length)}',
                              'Making the PDF… page ${_capturePage + 1}/${_pages.length}')),
                        ] else ...<Widget>[
                          Text(_error!),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: Text(tr('বন্ধ করো', 'Close')),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _working = true;
                                    _error = null;
                                    _capturePage = 0;
                                  });
                                  WidgetsBinding.instance
                                      .addPostFrameCallback((_) => _capture());
                                },
                                child: Text(tr('আবার চেষ্টা করো', 'Try again')),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
