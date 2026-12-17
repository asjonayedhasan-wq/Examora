// প্রশ্নপত্র PDF download — A4 পৃষ্ঠা, header (editable fields থেকে),
// কালো লেখা, বোর্ড প্রশ্নে শুধু বোর্ডের নাম + সাল, পৃষ্ঠা নম্বর।
//
// বাংলা লেখা ঠিকমতো আসার জন্য পৃষ্ঠাগুলো Flutter দিয়েই render
// করে ছবি বানিয়ে PDF-এ বসানো হয় (pdf package-এর নিজের text
// দিয়ে বাংলা ি-কার/যুক্তাক্ষর ভুল আসে — যাচাই করা)। তাই PDF-এর
// লেখা select করা যাবে না, কিন্তু print একদম ঠিক আসবে, আর
// গণিতের stacked ভগ্নাংশও app-এর মতোই দেখাবে।
// Web-এ ফাইল download হয়, mobile-এ share/save sheet আসে।

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'math_text.dart';
import 'store.dart';

Future<Map<String, String>> _loadHeader() async {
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
  };
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  for (final String k in header.keys.toList()) {
    final String? v = prefs.getString('examelia_header_$k');
    final bool? show = prefs.getBool('examelia_header_show_$k');
    if (v != null && v.isNotEmpty) header[k] = v;
    // A4 preview-তে লুকানো লাইন PDF-এও আসবে না।
    if (show == false) header[k] = '';
    if (show == null && (k == 'date' || k == 'instructions')) {
      header[k] = ''; // preview-র default-এর মতোই
    }
  }
  return header;
}

/// প্রশ্নপত্রের ফরম্যাট (Word-এর মতো): ফন্ট সাইজ, লাইন স্পেসিং, কলাম,
/// অপশন সাজানো, মার্জিন, পৃষ্ঠা নম্বর, ওয়াটারমার্ক ইত্যাদি।
/// A4 preview আর PDF — দুই জায়গাতেই একই ফরম্যাট খাটে; ফোনে সেভ থাকে।
class PaperFormat {
  PaperFormat({
    this.fontLevel = 1,
    this.lineLevel = 1,
    this.marginLevel = 1,
    this.columns = 1,
    this.optionsPerRow = 2,
    this.pageNumber = true,
    this.boldStem = false,
    this.boardTag = true,
    this.watermark = '',
  });

  int fontLevel; // 0 ছোট, 1 মাঝারি, 2 বড়
  int lineLevel; // 0 ঘন, 1 স্বাভাবিক, 2 ফাঁকা
  int marginLevel; // 0 কম, 1 স্বাভাবিক, 2 বেশি
  int columns; // 1 বা 2
  int optionsPerRow; // 4, 2 বা 1
  bool pageNumber;
  bool boldStem;
  bool boardTag;
  String watermark;

  static const List<double> _fonts = <double>[12.5, 14.5, 16.5];
  static const List<double> _lines = <double>[1.3, 1.5, 1.8];
  static const List<double> _pdfMargins = <double>[34, 56, 84];
  static const List<double> _previewMargins = <double>[24, 40, 60];

  double get fontSize => _fonts[fontLevel.clamp(0, 2)];
  double get optionFontSize => fontSize - 1;
  double get lineHeight => _lines[lineLevel.clamp(0, 2)];
  double get pdfMargin => _pdfMargins[marginLevel.clamp(0, 2)];
  double get previewMargin => _previewMargins[marginLevel.clamp(0, 2)];

  /// ২ কলামে ৪টা অপশন এক সারিতে ঠিকমতো আঁটে না — তাই ২টা ধরা হয়।
  int get effectiveOptionsPerRow =>
      (columns == 2 && optionsPerRow == 4) ? 2 : optionsPerRow;

  /// এক পৃষ্ঠায় কত লেখা আঁটবে তার আনুমানিক গুণক (১.০ = আগের মতো)।
  double get capacityFactor {
    const List<double> fontF = <double>[1.18, 1.0, 0.86];
    const List<double> lineF = <double>[1.15, 1.0, 0.85];
    const List<double> marginF = <double>[1.08, 1.0, 0.9];
    final int per = effectiveOptionsPerRow;
    final double optF = per == 4 ? 1.1 : (per == 1 ? 0.88 : 1.0);
    final double colF = columns == 2 ? 1.6 : 1.0;
    return fontF[fontLevel.clamp(0, 2)] *
        lineF[lineLevel.clamp(0, 2)] *
        marginF[marginLevel.clamp(0, 2)] *
        optF *
        colF;
  }

  static Future<PaperFormat> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return PaperFormat(
      fontLevel: prefs.getInt('examelia_fmt_font') ?? 1,
      lineLevel: prefs.getInt('examelia_fmt_line') ?? 1,
      marginLevel: prefs.getInt('examelia_fmt_margin') ?? 1,
      columns: prefs.getInt('examelia_fmt_columns') ?? 1,
      optionsPerRow: prefs.getInt('examelia_fmt_opts') ?? 2,
      pageNumber: prefs.getBool('examelia_fmt_pageno') ?? true,
      boldStem: prefs.getBool('examelia_fmt_bold') ?? false,
      boardTag: prefs.getBool('examelia_fmt_boardtag') ?? true,
      watermark: prefs.getString('examelia_fmt_watermark') ?? '',
    );
  }

  Future<void> save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt('examelia_fmt_font', fontLevel);
    await prefs.setInt('examelia_fmt_line', lineLevel);
    await prefs.setInt('examelia_fmt_margin', marginLevel);
    await prefs.setInt('examelia_fmt_columns', columns);
    await prefs.setInt('examelia_fmt_opts', optionsPerRow);
    await prefs.setBool('examelia_fmt_pageno', pageNumber);
    await prefs.setBool('examelia_fmt_bold', boldStem);
    await prefs.setBool('examelia_fmt_boardtag', boardTag);
    await prefs.setString('examelia_fmt_watermark', watermark);
  }
}

/// একটা প্রশ্নের আনুমানিক "ওজন" — পৃষ্ঠা ও কলাম ভাগ করার জন্য।
int paperQuestionCost(Question q, {bool withAnswer = false}) {
  int cost = q.stem.length + 60;
  for (final String o in q.options) {
    cost += o.length + 12;
  }
  if (withAnswer && q.answer.isNotEmpty) cost += q.answer.length + 20;
  return cost;
}

/// ওয়াটারমার্ক (হালকা কোনাকুনি লেখা)।
Widget paperWatermark(String text) {
  return IgnorePointer(
    child: Center(
      child: Transform.rotate(
        angle: -0.6,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 64,
            fontWeight: FontWeight.w800,
            color: Colors.black.withValues(alpha: 0.07),
          ),
        ),
      ),
    ),
  );
}

/// ফরম্যাট অনুযায়ী একটা প্রশ্ন (preview আর PDF দুটোই এটা ব্যবহার করে)।
Widget paperQuestionWidget({
  required int number,
  required Question q,
  required PaperFormat f,
  required double width,
  bool showOptions = true,
  bool showAnswer = false,
}) {
  final List<String> letters = optionLetters();
  final int per = f.effectiveOptionsPerRow;
  const double gap = 14;
  final double optWidth = ((width - gap * (per - 1)) / per) - 0.5;
  return Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: MathText(
                '${numStr(number)}. ${q.stem}',
                style: TextStyle(
                  fontSize: f.fontSize,
                  color: Colors.black,
                  height: f.lineHeight,
                  fontWeight: f.boldStem ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ),
            if (f.boardTag && q.source == 'board' && q.board.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  q.year.isEmpty
                      ? boardTitle(q.board)
                      : '${boardTitle(q.board)} · ${q.year}',
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ),
          ],
        ),
        if (showOptions && q.options.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Wrap(
            spacing: gap,
            runSpacing: 4,
            children: List<Widget>.generate(
              q.options.length,
              (int j) => SizedBox(
                width: optWidth,
                child: MathText(
                  '${j < letters.length ? letters[j] : numStr(j + 1)}. ${q.options[j]}',
                  style: TextStyle(
                      fontSize: f.optionFontSize,
                      color: Colors.black,
                      height: f.lineHeight - 0.1),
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
                    fontSize: f.optionFontSize,
                    color: Colors.black,
                    fontWeight: FontWeight.w600)),
          ),
      ],
    ),
  );
}

/// এক পৃষ্ঠার প্রশ্নগুলো ১ বা ২ কলামে সাজায়।
/// [numbers] — page-এর প্রতিটা প্রশ্নের ক্রমিক নম্বর।
Widget paperPageBody({
  required List<Question> page,
  required List<int> numbers,
  required PaperFormat f,
  bool showOptions = true,
  bool showAnswer = false,
}) {
  return LayoutBuilder(
    builder: (BuildContext context, BoxConstraints c) {
      final double w = c.maxWidth;
      if (f.columns != 2 || page.length < 2) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List<Widget>.generate(
            page.length,
            (int i) => paperQuestionWidget(
              number: numbers[i],
              q: page[i],
              f: f,
              width: w,
              showOptions: showOptions,
              showAnswer: showAnswer,
            ),
          ),
        );
      }
      // দুই কলাম: ওজন ধরে প্রায় সমান ভাগে ভাগ।
      final List<int> costs = page
          .map((Question q) => paperQuestionCost(q, withAnswer: showAnswer))
          .toList();
      final int total = costs.fold(0, (int a, int b) => a + b);
      int running = 0;
      int split = 1;
      for (int i = 0; i < costs.length - 1; i++) {
        running += costs[i];
        split = i + 1;
        if (running >= total / 2) break;
      }
      const double colGap = 26;
      final double colW = (w - colGap) / 2;
      Widget col(int from, int to) => SizedBox(
            width: colW,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List<Widget>.generate(
                to - from,
                (int k) => paperQuestionWidget(
                  number: numbers[from + k],
                  q: page[from + k],
                  f: f,
                  width: colW,
                  showOptions: showOptions,
                  showAnswer: showAnswer,
                ),
              ),
            ),
          );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          col(0, split),
          const SizedBox(width: colGap),
          col(split, page.length),
        ],
      );
    },
  );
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
}) async {
  final Map<String, String> header = await _loadHeader();
  final PaperFormat format = await PaperFormat.load();
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _PaperPdfScreen(
        title: title,
        questions: questions,
        header: header,
        format: format,
        includeAnswers: includeAnswers,
        answerKeyOnly: answerKeyOnly,
      ),
    ),
  );
}

class _PaperPdfScreen extends StatefulWidget {
  const _PaperPdfScreen({
    required this.title,
    required this.questions,
    required this.header,
    required this.format,
    required this.includeAnswers,
    required this.answerKeyOnly,
  });
  final String title;
  final List<Question> questions;
  final Map<String, String> header;
  final PaperFormat format;
  final bool includeAnswers;
  final bool answerKeyOnly;

  @override
  State<_PaperPdfScreen> createState() => _PaperPdfScreenState();
}

class _PaperPdfScreenState extends State<_PaperPdfScreen> {
  final List<GlobalKey> _pageKeys = <GlobalKey>[];
  bool _working = true;
  String? _error;

  List<Question> get _list => widget.answerKeyOnly
      ? widget.questions.where((Question q) => q.answer.isNotEmpty).toList()
      : widget.questions;

  /// A4 পৃষ্ঠা অনুযায়ী ভাগ (preview-র মতোই, একটু কম ধারণক্ষমতা
  /// যাতে পৃষ্ঠা উপচে না পড়ে)।
  List<List<Question>> get _pages {
    final List<List<Question>> pages = <List<Question>>[];
    List<Question> cur = <Question>[];
    int used = 0;
    final int capacity = (2050 * widget.format.capacityFactor).round();
    for (final Question q in _list) {
      final int cost = paperQuestionCost(q,
          withAnswer: widget.includeAnswers || widget.answerKeyOnly);
      if (cur.isNotEmpty && used + cost > capacity) {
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
  }

  Future<void> _capture() async {
    try {
      // সব পৃষ্ঠা render হওয়ার সময় দাও।
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final pw.Document doc = pw.Document(title: widget.title);
      for (final GlobalKey key in _pageKeys) {
        final RenderRepaintBoundary boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final ui.Image image = await boundary.toImage(pixelRatio: 2.6);
        final ByteData? data =
            await image.toByteData(format: ui.ImageByteFormat.png);
        final Uint8List png = data!.buffer.asUint8List();
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (pw.Context context) => pw.Image(
              pw.MemoryImage(png),
              width: PdfPageFormat.a4.width,
              height: PdfPageFormat.a4.height,
              fit: pw.BoxFit.contain,
            ),
          ),
        );
      }
      final Uint8List bytes = await doc.save();
      final String filename = _fileName(widget.title, widget.answerKeyOnly);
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
              style: black.copyWith(fontStyle: FontStyle.italic)),
          const SizedBox(height: 6),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<List<Question>> pages = _pages;
    while (_pageKeys.length < pages.length) {
      _pageKeys.add(GlobalKey());
    }
    int serial = 0;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: <Widget>[
          // পৃষ্ঠাগুলো আসল A4 অনুপাতে (794x1123) render হয়,
          // তারপর ছবি তুলে PDF-এ বসে। ছোট screen-এ scale হয়ে
          // দেখালেও ছবি পূর্ণ মাপেই ওঠে।
          SingleChildScrollView(
            child: Column(
              children: List<Widget>.generate(pages.length, (int pi) {
                final List<Question> page = pages[pi];
                final int startSerial = serial;
                serial += page.length;
                return FittedBox(
                  fit: BoxFit.scaleDown,
                  child: RepaintBoundary(
                    key: _pageKeys[pi],
                    child: Container(
                      width: 794,
                      height: 1123,
                      color: Colors.white,
                      padding: EdgeInsets.fromLTRB(
                          widget.format.pdfMargin, 48, widget.format.pdfMargin, 40),
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          if (widget.format.watermark.trim().isNotEmpty)
                            Positioned.fill(
                                child: paperWatermark(
                                    widget.format.watermark.trim())),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              if (pi == 0) _headerWidget(),
                              if (page.isEmpty)
                                Text(
                                  tr('এই সেটের কোনো প্রশ্নের উত্তর বইয়ে দেওয়া নেই।',
                                      'No answers are given in the book for this set’s questions.'),
                                  style: const TextStyle(color: Colors.black),
                                ),
                              paperPageBody(
                                page: page,
                                numbers: List<int>.generate(
                                  page.length,
                                  (int i) => widget.answerKeyOnly
                                      ? widget.questions.indexOf(page[i]) + 1
                                      : startSerial + i + 1,
                                ),
                                f: widget.format,
                                showOptions: !widget.answerKeyOnly,
                                showAnswer: widget.includeAnswers ||
                                    widget.answerKeyOnly,
                              ),
                              const Spacer(),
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
                );
              }),
            ),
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
                          Text(tr('PDF তৈরি হচ্ছে…', 'Making the PDF…')),
                        ] else ...<Widget>[
                          Text(_error!),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(tr('ঠিক আছে', 'OK')),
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
