// প্রশ্নপত্র PDF download — A4 পৃষ্ঠা, header (editable fields থেকে),
// কালো লেখা, বোর্ড প্রশ্নে শুধু বোর্ডের নাম + সাল, পৃষ্ঠা নম্বর।
//
// বাংলা লেখা ঠিকমতো আসার জন্য পৃষ্ঠাগুলো Flutter দিয়েই render
// করে ছবি বানিয়ে PDF-এ বসানো হয় (pdf package-এর নিজের text
// দিয়ে বাংলা ি-কার/যুক্তাক্ষর ভুল আসে — যাচাই করা)। তাই PDF-এর
// লেখা select করা যাবে না, কিন্তু print একদম ঠিক আসবে, আর
// গণিতের stacked ভগ্নাংশও app-এর মতোই দেখাবে।
// Web-এ ফাইল download হয়, mobile-এ share/save sheet আসে।

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:barcode/barcode.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

import 'data.dart';
import 'i18n.dart';
import 'math_text.dart';
import 'store.dart';
import 'web_update_stub.dart'
    if (dart.library.js_interop) 'web_update_web.dart';

// eo slow: RegExp compile একবারই (প্রতি build/card/PDF-এ নয়)।
final RegExp _eoRe1 =
    RegExp(r'(?:^|\n)\s*(?:\((?:a|i)\)|a[.)])\s', caseSensitive: false);
final RegExp _eoRe2 = RegExp(r'(?:^|\n)\s*([কখগঘ])[.)]\s*');
final RegExp _eoRe3 = RegExp(r'(?:^|\n)\s*[কখগঘ][.)]\s');
final RegExp _eoRe4 = RegExp(r'(\d+)\s*ঘণ্টা(?:\s*(\d+)\s*মিনিট)?');
final RegExp _eoRe5 = RegExp(r'[.!?]["\x27)]?$');
final RegExp _eoRe6 = RegExp(r'[0-9]');
final RegExp _eoRe7 = RegExp(r'[0-9০-৯]+(?:\.[0-9]+)?');
final RegExp _eoRe8 = RegExp(r'[A-Za-z]{2,10}');
final RegExp _eoRe9 = RegExp(r'[\\/:*?"<>|\u0000-\u001F\u007F]');
final RegExp _eoRe10 = RegExp(r'[^.!?]+[.!?]?');
final RegExp _eoRe11 = RegExp(r'[^a-z ]');
final RegExp _eoRe12 = RegExp(r'[০-৯]');
final RegExp _eoRe13 = RegExp(r'\.+$');
final RegExp _eoRe14 = RegExp(r'\[([০-৯0-9]+)\]\s*$');
final RegExp _eoRe15 = RegExp(r'\\[a-zA-Z]+');
final RegExp _eoRe16 = RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}');
final RegExp _eoRe17 = RegExp(r'\bpoem\b|\bpoet\b|poetry');
final RegExp _eoRe18 = RegExp(r'\s*[✓✔☑✅]\s*$');
final RegExp _eoRe19 = RegExp(r'\s*\[[০-৯0-9]+(?:\s*[+×x]\s*[০-৯0-9]+)+\]\s*$');
final RegExp _eoRe20 = RegExp(r'\s*\[নম্বর[^\]]*\](?=\s*(?:\n|$))');
final RegExp _eoRe21 = RegExp(r'\s+');
final RegExp _eoRe22 = RegExp(r'\s+\*\s*$');
final RegExp _eoRe23 =
    RegExp(r'^(Q\d+)\s*·\s*(.*?)(?:\s*\[(\d+(?:\.\d+)?)\])?$');
final RegExp _eoRe24 =
    RegExp(r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])$', caseSensitive: false);
final RegExp _eoRe25 = RegExp(r'^(তারিখ|Date)\s*[:ঃ]\s*');
final RegExp _eoRe26 = RegExp(r'^[0-9\u09E6-\u09EF]+');
final RegExp _eoRe27 = RegExp(r'^[^:ঃ]*[:ঃ]\s*');
final RegExp _eoRe28 = RegExp(r'^[✓✔☑✅]\s*');
final RegExp _eoRe29 = RegExp(r'^\([a-nA-N]\)$');
final RegExp _eoRe30 = RegExp(r'^\.+|\.+$');
final RegExp _eoRe31 =
    RegExp(r'^\s*(?:\([a-lA-L]\)|\((?:i{1,3}|iv|v)\)|[কখগঘ][.)])\s');
final RegExp _eoMarksTrimRe = RegExp(r'\.?0+$');
final RegExp _ffRiskyBanglaRe =
    RegExp('[\u09BE-\u09CC\u09CD\u0981-\u0983\u09BC\u09D7]');

/// ed: ছবি-পৃষ্ঠার PDF save আলাদা isolate-এ। আগে
/// doc.save() main thread-এ চলত — বড় সূত্র/প্রশ্নপত্র PDF-এ
/// PNG embed+compress-এ screen জমে "Page Unresponsive"
/// হতো, timeout-ও sync কাজ থামাতে পারে না। এখন পৃষ্ঠার
/// PNG গুলো isolate-এ গিয়ে সেখানে Document তৈরি+save হয়;
/// UI/spinner চলতে থাকে। Web-এ isolate নেই (compute main
/// thread-ই) আর ছোট PDF-এ copy-র খরচ বাঁচাতে সরাসরি save।
/// Isolate ব্যর্থ হলে (timeout ছাড়া) main thread-এই আবার
/// চেষ্টা — PDF যেভাবেই হোক তৈরি হবে, আগের পথেই।
Future<Uint8List> _saveImagePdfIsolate(Map<String, dynamic> args) async {
  final List<Uint8List> pages =
      (args['pages'] as List<dynamic>).cast<Uint8List>();
  final double width = (args['width'] as num).toDouble();
  final double height = (args['height'] as num).toDouble();
  final List<dynamic> links =
      (args['links'] as List<dynamic>?) ?? <dynamic>[];
  final pw.Document doc = pw.Document(title: '${args['title'] ?? ''}');
  int _pi = 0;
  for (final Uint8List png in pages) {
    // ff H4: web/main thread-এ chunk-এ yield — একটানা
    // sync কাজে Page Unresponsive কমবে।
    if (++_pi % 3 == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    final List<dynamic> pageLinks =
        _pi - 1 < links.length ? links[_pi - 1] as List<dynamic> : <dynamic>[];
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat(width, height),
      margin: pw.EdgeInsets.zero,
      build: (pw.Context context) => pw.Stack(children: <pw.Widget>[
        pw.Image(pw.MemoryImage(png),
            width: width, height: height, fit: pw.BoxFit.contain),
        // hd: ছবি-পৃষ্ঠার ওপরে আসল clickable link (QR ও web link)।
        for (final dynamic l in pageLinks)
          pw.Positioned(
            left: ((l as Map)['x'] as num).toDouble(),
            top: (l['y'] as num).toDouble(),
            child: pw.UrlLink(
              destination: '${l['url']}',
              child: pw.SizedBox(
                  width: (l['w'] as num).toDouble(),
                  height: (l['h'] as num).toDouble()),
            ),
          ),
      ]),
    ));
  }
  return doc.save();
}

Future<Uint8List> buildImagePdfBytes({
  required String title,
  required List<Uint8List> pages,
  required double width,
  required double height,
  Duration timeout = const Duration(seconds: 60),
  List<List<Map<String, dynamic>>> links =
      const <List<Map<String, dynamic>>>[],
}) async {
  final Map<String, dynamic> args = <String, dynamic>{
    'title': title,
    'pages': pages,
    'width': width,
    'height': height,
    'links': links,
  };
  if (kIsWeb || pages.length <= 2) {
    return _saveImagePdfIsolate(args).timeout(timeout);
  }
  try {
    return await compute(_saveImagePdfIsolate, args).timeout(timeout);
  } on TimeoutException {
    // Isolate এখনো চলছে হতে পারে — main thread-এ আবার শুরু
    // করলে দ্বিগুণ চাপ, পুরনো ফোনে আরও খারাপ। Error-ই সৎ।
    rethrow;
  } catch (_) {
    return _saveImagePdfIsolate(args).timeout(timeout);
  }
}

/// প্রশ্নপত্রের page setup: ফন্ট, লাইন, কলাম, অপশন, মার্জিন ইত্যাদি।
/// Watermark সবসময় Examelia (default ON) — বদলানো যায় শুধু
/// Settings থেকে (Store.watermarkEnabled), এখানে/কাগজে নয়।
class PaperFormat {
  int fontLevel = 1; // 0 ছোট 1 মাঝারি 2 বড়
  int lineLevel = 1; // 0 ঘন 1 স্বাভাবিক 2 ফাঁকা 3 Custom (সংখ্যা)
  double lineSpacingCustom = 1.42;
  int columns = 2; // default ২ কলাম (১/২/৩/৪ বাছাই করা যায়)
  // fj audit: user নিজে column বেছেছে কিনা — font/margin
  // save থাকলেই English ১-কলাম default বন্ধ হবে না।
  bool columnsChosen = false;
  bool columnLine = true; // কলামের মাঝখানে খাড়া দাগ (Word-এর মতো on/off)
  String pageSize = 'A4'; // A4 (default) / A5 / Letter / Legal
  int optionsPerRow = 2;
  // Margin (inch): 0 কম 0.4, 1 স্বাভাবিক 0.5 (default, সবদিকে),
  // 2 বেশি 0.7, 3 Custom — Word-এর মতো top/bottom/left/right
  // আলাদা করে দেওয়া যায়। লেখা কখনো পেজের কিনারায় যাবে না।
  int marginLevel = 1;
  double marginTopIn = 0.5;
  double marginBottomIn = 0.5;
  double marginLeftIn = 0.5;
  double marginRightIn = 0.5;
  bool boldStem = false;
  bool italicStem = false;
  bool underlineStem = false;
  bool pageNumber = true;
  bool boardTag = true;

  String get watermark => Store.instance.watermarkEnabled ? 'Examelia' : '';
  set watermark(String v) {} // কাগজ থেকে বদলানো যায় না (Settings-only)

  double get fontSize => <double>[
        12.5,
        13.5,
        15
      ][fontLevel.clamp(0, 2)]; // বোর্ড প্রশ্নের মতো ঘন, পেজ ভরে
  bool get customLineSpacing => lineLevel == 3;
  double get lineHeight => customLineSpacing
      ? lineSpacingCustom.clamp(1.0, 2.5)
      : <double>[1.3, 1.42, 1.6][lineLevel.clamp(0, 2)];
  double get _presetMarginIn =>
      <double>[0.4, 0.5, 0.7][marginLevel.clamp(0, 2)];
  bool get customMargin => marginLevel == 3;
  double get marginTop =>
      customMargin ? marginTopIn.clamp(0.2, 2.0) : _presetMarginIn;
  double get marginBottom =>
      customMargin ? marginBottomIn.clamp(0.2, 2.0) : _presetMarginIn;
  double get marginLeft =>
      customMargin ? marginLeftIn.clamp(0.2, 2.0) : _presetMarginIn;
  double get marginRight =>
      customMargin ? marginRightIn.clamp(0.2, 2.0) : _presetMarginIn;
  // Preview-র px: 1 inch = 72pt, preview A4-তে 794px চওড়া
  // বলে 0.5 inch = 48px।
  double get _pxPerInch => 72 * previewWidth / pdfFormat.width;
  double get marginTopPx => marginTop * _pxPerInch;
  double get marginBottomPx => marginBottom * _pxPerInch;
  double get marginLeftPx => marginLeft * _pxPerInch;
  double get marginRightPx => marginRight * _pxPerInch;
  double get previewMargin => marginLeftPx;
  EdgeInsets get pagePadding => EdgeInsets.fromLTRB(
      marginLeftPx, marginTopPx, marginRightPx, marginBottomPx);
  PdfPageFormat get pdfFormat => switch (pageSize) {
        'A5' => PdfPageFormat.a5,
        'Letter' => PdfPageFormat.letter,
        'Legal' => PdfPageFormat.legal,
        _ => PdfPageFormat.a4,
      };
  double get previewWidth => pdfFormat.width * 794 / PdfPageFormat.a4.width;
  double get previewHeight => pdfFormat.height * 1123 / PdfPageFormat.a4.height;

  /// হুবহু কপি — উত্তরমালার মতো আলাদা format বানাতে মূল
  /// বাছাই না বদলে।
  PaperFormat copy() => PaperFormat()
    ..fontLevel = fontLevel
    ..lineLevel = lineLevel
    ..lineSpacingCustom = lineSpacingCustom
    ..columns = columns
    ..columnsChosen = columnsChosen
    ..columnLine = columnLine
    ..pageSize = pageSize
    ..optionsPerRow = optionsPerRow
    ..marginLevel = marginLevel
    ..marginTopIn = marginTopIn
    ..marginBottomIn = marginBottomIn
    ..marginLeftIn = marginLeftIn
    ..marginRightIn = marginRightIn
    ..boldStem = boldStem
    ..italicStem = italicStem
    ..underlineStem = underlineStem
    ..pageNumber = pageNumber
    ..boardTag = boardTag;

  static Future<PaperFormat> load() async {
    final PaperFormat f = PaperFormat();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString('examelia_paper_format_v1');
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> j = jsonDecode(raw) as Map<String, dynamic>;
        // eo: মান string আকারে থাকলে cast crash-এ পুরো
        // format default হয়ে যেত — সংখ্যা হিসেবে পড়ো,
        // প্রতিটা মান সীমার ভেতরেও রাখো।
        double numOf(Object? v, double fallback) {
          final double? d =
              v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
          return d != null && d.isFinite ? d : fallback;
        }

        f.fontLevel = numOf(j['fontLevel'], 1).toInt().clamp(0, 2);
        f.lineLevel = numOf(j['lineLevel'], 1).toInt().clamp(0, 3);
        f.lineSpacingCustom =
            numOf(j['lineSpacingCustom'], 1.42).clamp(1.0, 2.5);
        f.columns = (j['columnsV2'] == true ? numOf(j['columns'], 2) : 2)
            .toInt()
            .clamp(1, 4); // পুরনো সেভ থাকলেও default ২ কলাম
        f.columnsChosen = j['columnsChosen'] == true;
        f.columnLine = j['columnLine'] != false;
        final String savedPage = '${j['pageSize'] ?? 'A4'}';
        f.pageSize =
            const <String>{'A4', 'A5', 'Letter', 'Legal'}.contains(savedPage)
                ? savedPage
                : 'A4';
        f.optionsPerRow = numOf(j['optionsPerRow'], 2).toInt().clamp(1, 4);
        f.marginLevel = numOf(j['marginLevel'], 1).toInt().clamp(0, 3);
        f.marginTopIn = numOf(j['marginTopIn'], 0.5).clamp(0.2, 2.0);
        f.marginBottomIn = numOf(j['marginBottomIn'], 0.5).clamp(0.2, 2.0);
        f.marginLeftIn = numOf(j['marginLeftIn'], 0.5).clamp(0.2, 2.0);
        f.marginRightIn = numOf(j['marginRightIn'], 0.5).clamp(0.2, 2.0);
        f.boldStem = j['boldStem'] == true;
        f.italicStem = j['italicStem'] == true;
        f.underlineStem = j['underlineStem'] == true;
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
        'lineSpacingCustom': lineSpacingCustom,
        'columns': columns,
        'columnsV2': true,
        'columnsChosen': columnsChosen,
        'columnLine': columnLine,
        'pageSize': pageSize,
        'optionsPerRow': optionsPerRow,
        'marginLevel': marginLevel,
        'marginTopIn': marginTopIn,
        'marginBottomIn': marginBottomIn,
        'marginLeftIn': marginLeftIn,
        'marginRightIn': marginRightIn,
        'boldStem': boldStem,
        'italicStem': italicStem,
        'underlineStem': underlineStem,
        'pageNumber': pageNumber,
        'boardTag': boardTag,
      }),
    );
  }
}

/// Class 6–Intermediate English 1st/2nd paper A4-তে
/// default ১ কলাম (akter, 2026-12-28); অন্য subject আগের
/// default ২ কলাম। User format থেকে বদলাতে পারবে।
int paperDefaultColumns(List<Question> questions) {
  final List<Question> qs =
      questions.where((Question q) => q.type != 'passage').toList();
  if (qs.isEmpty) return 2;
  final bool english = qs.every((Question q) =>
      const <int>[6, 7, 8, 9, 11].contains(normalizeClassNo(q.classNo)) &&
      (isEnglishPaperSubject(q.classNo, q.subject) ||
          // eg audit: Class 6–8-এ বিষয় শুধু 'English' নামে
          // থাকলেও ১ কলাম (1st/2nd লেখা না থাকায় আগে
          // ২ কলাম হয়ে যেত)।
          (normalizeClassNo(q.classNo) >= 6 &&
              normalizeClassNo(q.classNo) <= 8 &&
              const <String>{
                'english',
                'ইংরেজি'
              }.contains(canonicalSubject(q.subject).trim().toLowerCase()))));
  return english ? 1 : 2;
}

/// উত্তরমালার format: margin সবদিকে কমপক্ষে 0.5 inch
/// (default-ও 0.5)। Paper-এ কম (0.4) বা custom ছোট margin
/// বাছা থাকলেও উত্তরমালায় লেখা কিনারায় যাবে না/কাটবে না —
/// screenshot-এ ডানদিক ও নিচে margin ছিল না (akter,
/// ২০২৬-১২-২৪)। বড় বাছাই (0.7/custom বড়) থাকবে। মূল
/// format বদলায় না।
PaperFormat paperAnswerKeyFormat(PaperFormat f) {
  final PaperFormat out = f.copy();
  if (out.customMargin) {
    out.marginTopIn = math.max(0.5, out.marginTopIn);
    out.marginBottomIn = math.max(0.5, out.marginBottomIn);
    out.marginLeftIn = math.max(0.5, out.marginLeftIn);
    out.marginRightIn = math.max(0.5, out.marginRightIn);
  } else if (out.marginLevel < 1) {
    out.marginLevel = 1; // স্বাভাবিক 0.5 inch সবদিকে
  }
  // উত্তরমালায় বোর্ডের নাম+সাল: Settings → Exam Settings-এর
  // toggle (default চালু)। Paper-এর board tag বাছাই বদলায় না।
  // যেকোনো একটা বন্ধ থাকলেই উত্তরমালা PDF-তে বোর্ড/সোর্স নয়:
  // paper-এর 'বোর্ড/সোর্স দেখাও' অথবা Settings-এর উত্তরমালা toggle।
  out.boardTag = f.boardTag && Store.instance.answerKeyBoardName;
  return out;
}

/// প্রশ্ন ধরে spacing (Word-এর paragraph spacing-এর মতো):
/// preview-তে প্রশ্নে tap করে আগের/পরের ফাঁক বদলানো যায়,
/// লেখা বদলায় না। Question id ধরে সেভ থাকে, PDF-ও একই পায়।
/// মান: [আগের ফাঁক, পরের ফাঁক] pt-তে (preview px-এই)।
const String paperSpacingPrefsKey = 'examelia_question_spacing_v1';

Future<Map<String, List<double>>> loadPaperSpacing() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance()
        .timeout(const Duration(seconds: 2));
    final String? raw = prefs.getString(paperSpacingPrefsKey);
    if (raw == null || raw.isEmpty) return <String, List<double>>{};
    final Map<String, dynamic> j = jsonDecode(raw) as Map<String, dynamic>;
    // eo: একটা entry-র মান সংখ্যা না হলে পুরো spacing
    // হারাত — ওই entry-টাই শুধু বাদ।
    double? spacingOf(Object? v) {
      final double? d = v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
      return d != null && d.isFinite ? d.clamp(0, 80).toDouble() : null;
    }

    final Map<String, List<double>> out = <String, List<double>>{};
    for (final MapEntry<String, dynamic> e in j.entries) {
      if (e.value is! List || (e.value as List).length < 2) continue;
      final double? a = spacingOf((e.value as List)[0]);
      final double? b = spacingOf((e.value as List)[1]);
      if (a != null && b != null) out[e.key] = <double>[a, b];
    }
    return out;
  } catch (_) {
    return <String, List<double>>{};
  }
}

Future<void> savePaperSpacing(Map<String, List<double>> spacing) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  // eo: ছোট list-এ index crash, NaN-এ jsonEncode crash,
  // আর অসীম entry জমে prefs বড় হতো — পরিষ্কার করে সেভ।
  final Map<String, List<double>> clean = <String, List<double>>{};
  for (final MapEntry<String, List<double>> e in spacing.entries) {
    if (clean.length >= 2000) break;
    if (e.value.length < 2) continue;
    final double a = e.value[0];
    final double b = e.value[1];
    if (!a.isFinite || !b.isFinite) continue;
    final double ca = a.clamp(0, 80).toDouble();
    final double cb = b.clamp(0, 80).toDouble();
    if (ca > 0 || cb > 0) clean[e.key] = <double>[ca, cb];
  }
  await prefs.setString(paperSpacingPrefsKey, jsonEncode(clean));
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
  // Default পুরো প্রস্থ জুড়ে (akter, build 173: height-fit-এ
  // A4 ছোট হয়ে মাঝখানে পড়ে থাকত, লেখা পড়া যেত না)।
  // লম্বায় scroll হবে; zoom বাটনে আরো বড়।
  final double fit = (viewportWidth - 24) / format.previewWidth;
  return fit.clamp(0.05, 1.6) * zoom;
}

/// কাগজের মাঝখানে Examelia watermark: print-এর পরেও
/// দেখা যায়, তবু হালকা — লেখা পড়তে বাধা নয়।
/// সব PDF-এর watermark গাঢ়ত্ব (akter, ২০২৬-১২-২৫ রাত:
/// ছাপায় আগেরটা প্রায় দেখা যেত না — আরেকটু গাঢ়, তবু
/// লেখা পড়তে বাধা নয়)। Preview/PDF/note/OMR/periodic
/// সব জায়গায় একই মান।
const double kExameliaWatermarkAlpha = 0.10;

Widget paperWatermark(String text) {
  return Center(
    child: Transform.rotate(
      angle: -0.42,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 72,
          fontWeight: FontWeight.w900,
          color: const Color(0xFF0E7569)
              .withValues(alpha: kExameliaWatermarkAlpha),
          letterSpacing: 4,
        ),
      ),
    ),
  );
}

/// কাগজের এক কলামের ভেতরের প্রস্থ (preview/PDF দুটোতেই একই
/// padding: দুই পাশে previewMargin, কলামের padding 11+11)।
double paperColumnInnerWidth(PaperFormat f) {
  final double content = f.previewWidth - f.marginLeftPx - f.marginRightPx;
  // কলামের padding: প্রথম কলামে বামে 0, শেষ কলামে ডানে 0,
  // মাঝে 11+11 — প্রতি কলামের ভেতরের প্রস্থ সমান (content/cols-11)।
  // আগে প্রথম কলাম চওড়া ছিল বলে tag-fit সিদ্ধান্ত মাপের সঙ্গে
  // মিলত না, পেজ উপচে পড়ত।
  return content / f.columns.clamp(1, 4) - 11;
}

/// প্রশ্নপত্রের normal লেখা: Word-এর সাধারণ লেখার মতো সামান্য
/// গাঢ় (w500), পুরোপুরি bold নয়। Bold চালু হলে w700।
const FontWeight paperNormalWeight = FontWeight.w500;
const FontWeight paperBoldWeight = FontWeight.w700;

TextStyle _paperTextStyle(PaperFormat f,
    {double? fontSize, FontWeight? w, bool? italic, bool? underline}) {
  return TextStyle(
    // MathText DefaultTextStyle merge করে letterSpacing 0.25 পায়;
    // মাপেও সেটা না থাকলে line wrap মিলত না, পেজ উপচে পড়ত।
    letterSpacing: 0.25,
    fontSize: fontSize ?? f.fontSize,
    color: Colors.black,
    height: f.lineHeight,
    fontWeight: w ?? paperNormalWeight,
    fontStyle: (italic ?? false) ? FontStyle.italic : FontStyle.normal,
    decoration:
        (underline ?? false) ? TextDecoration.underline : TextDecoration.none,
    decorationColor: Colors.black,
    decorationStyle: TextDecorationStyle.solid,
    // SolaimanLipi-তে একটাই weight: normal (w500) লেখা Word-এর
    // মতো সামান্য গাঢ় দেখাতে হালকা ink-shadow, layout/height
    // বদলায় না বলে pagination আগের মতোই থাকে। Bold-এ লাগে না।
    shadows: (w ?? paperNormalWeight) == paperNormalWeight
        ? const <Shadow>[Shadow(color: Color(0x73000000), blurRadius: 0.55)]
        : null,
    fontFamily: 'LiberationSerif',
    fontFamilyFallback: const <String>[
      'SolaimanLipi',
      'HindSiliguri',
      'Noto Serif Bengali',
      'Noto Sans Bengali',
      'serif',
    ],
  );
}

/// প্রশ্নের মূল লেখার style (preview/PDF/height মাপ — সব একই)।
TextStyle paperStemStyle(PaperFormat f) => _paperTextStyle(f,
    w: f.boldStem ? paperBoldWeight : paperNormalWeight,
    italic: f.italicStem,
    underline: f.underlineStem);

/// MCQ অপশনের style: normal গাঢ়, Italic/Underline toggle মানে।
TextStyle paperOptionStyle(PaperFormat f) => _paperTextStyle(f,
    fontSize: f.fontSize - 1, italic: f.italicStem, underline: f.underlineStem);

/// উত্তরমালা/paper-এর উত্তরের line height: stacked ভগ্নাংশের
/// লাইন যাতে ওপর-নিচের লাইনের গায়ে না লাগে/কাটে না
/// (akter, ২০২৬-১২-২৩) কমপক্ষে ১.৮৫; user বেশি spacing
/// বাছলে সেটাই। Height মাপ আর widget দুটোতেই এই মান —
/// নাহলে pagination-এর মাপের চেয়ে উত্তর লম্বা হয়ে কাটত।
double paperAnswerLineHeight(PaperFormat f) => math.max(f.lineHeight, 1.85);

TextStyle paperAnswerStyle(PaperFormat f) =>
    _paperTextStyle(f, fontSize: f.fontSize - 1, w: FontWeight.w600)
        .copyWith(height: paperAnswerLineHeight(f));

/// Rearrange order উত্তর Paper answer key-তে বড় font,
/// বেশি ফাঁক (akter, 2026-12-26): 'c  →  i  →  g'।
/// Height মাপ আর widget দুটোই এই style — pagination মিলবে।
TextStyle paperAnswerStyleFor(String answer, PaperFormat f) {
  final TextStyle base = paperAnswerStyle(f);
  if (!isRearrangeOrderText(answer)) return base;
  return base.copyWith(
    fontSize: (f.fontSize - 1) * 1.45,
    letterSpacing: 1.5,
    height: 1.9,
    fontWeight: FontWeight.w700,
  );
}

/// উত্তরের height মাপ — widget (MathText answerSteps) যেভাবে
/// সাজায় হুবহু সেভাবে: formatAnswerSteps-এর ধাপ-ভাঙা লাইনসহ।
/// আগে শুধু কাঁচা লেখা মাপা হতো; block split-এ newline হারিয়ে
/// গেলে widget আবার ধাপ ভেঙে লম্বা হতো, মাপের চেয়ে আসল
/// height বেড়ে কলাম উপচে উত্তরমালার ডানদিক/নিচ কেটে যেত
/// (akter-এর screenshot, ২০২৬-১২-২৪)।
double paperAnswerTextHeight(String text, PaperFormat f, double width) =>
    paperTextHeight(formatAnswerSteps(formatCqStem(text)),
        paperAnswerStyleFor(text, f), width);

/// বৃত্ত-ভরাট ধাঁচের অপশন চিহ্ন: গোল বৃত্তের ভেতরে ক/খ/গ/ঘ
/// বা A/B/C/D — "ক." ফোঁটা-স্টাইল নয়।
double paperOptionCircleSize(PaperFormat f) => f.fontSize + 4;

/// Roman option label (i./ii./iii./iv.)-এর fixed প্রস্থ —
/// widget আর height/per-row মাপ একই মান ব্যবহার করে
/// (আগে মাপে circle-এর প্রস্থ ধরা হতো, Roman option-এর
/// লেখা সরু হয়ে height কম ধরা পড়ত, কলাম উপচে যেত)।
const double paperRomanOptionLabelWidth = 30;
const double paperOptionLabelGap = 6;

double paperOptionLabelWidth(PaperFormat f, {bool roman = false}) =>
    roman ? paperRomanOptionLabelWidth : paperOptionCircleSize(f);

bool paperOptionsAreRoman(String subject) =>
    subject.isNotEmpty &&
    optionLettersForSubject(subject).any(isRomanOptionLetter);

final Map<String, String> _paperCleanOptionCache = <String, String>{};

/// উত্তর না দেখালে option-এর ভেতরে লুকানো উত্তর-চিহ্ন
/// (✓, (সঠিক), [correct], 'উত্তর: …' block) কাগজে যাবে না।
/// উত্তরমালায় (showAnswer) লেখা হুবহু থাকে।
String paperCleanOption(String text, {bool showAnswer = false}) {
  if (showAnswer) return text;
  final String? hit = _paperCleanOptionCache.remove(text);
  if (hit != null) {
    _paperCleanOptionCache[text] = hit;
    return hit;
  }
  String s = stripEmbeddedAnswer(text).trim();
  s = s
      .replaceAll(
          RegExp(
              r'\s*[\[(]\s*(?:সঠিক(?:\s*উত্তর)?|correct(?:\s*answer)?)\s*[\])]\s*$',
              caseSensitive: false),
          '')
      .replaceAll(
          RegExp(
              r'\s*(?:[-–—]\s*|\*\s*)(?:সঠিক(?:\s*উত্তর)?|correct(?:\s*answer)?)\s*[.!]?\s*$',
              caseSensitive: false),
          '')
      .replaceAll(_eoRe28, '')
      .replaceAll(_eoRe18, '')
      .replaceAll(_eoRe22, '')
      .trim();
  if (_paperCleanOptionCache.length >= 512) {
    _paperCleanOptionCache.remove(_paperCleanOptionCache.keys.first);
  }
  _paperCleanOptionCache[text] = s;
  return s;
}

List<String> paperCleanOptions(List<String> options,
        {bool showAnswer = false}) =>
    showAnswer
        ? options
        : <String>[for (final String o in options) paperCleanOption(o)];

/// Figure block-এর reserve height: QuestionFigure-এর আসল
/// বাক্স (ছবি 220×180, আঁকা/placeholder 220×160, ওপরে-নিচে
/// 8+8 padding) কলামের প্রস্থে scale-down হলে যতটা হয়,
/// হুবহু ততটাই — সরু কলামে fixed 196/176 ধরে ফাঁকা জায়গা
/// নষ্ট হতো, চওড়া ছবিতে reserve কম পড়ত।
double paperFigureReserveHeight(String fig, PaperFormat f,
    {bool compact = false}) {
  final String s = fig.trim();
  final bool image = s.startsWith('http') || s.startsWith('data:image');
  final double avail = math.max(0, paperColumnInnerWidth(f) - 34);
  // en: MCQ চিত্র 60% (প্রস্থ 132, padding 5+5), CQ আগের
  // বড় মাপ (220, padding 8+8) — widget-এর হুবহু হিসাব,
  // নাহলে পৃষ্ঠায় ফাঁকা জায়গা/উপচে পড়া হতো।
  final double targetW = compact ? 220 * kMcqFigureScale : 220;
  final double scale =
      (compact ? kMcqFigureScale : 1) * math.min(1, avail / targetW);
  return (compact ? 10 : 16) + (image ? 180 : 160) * scale;
}

Widget paperOptionWidget(String letter, String text, PaperFormat f,
    {double? width, bool showAnswer = false, bool compactFigure = false}) {
  final double d = paperOptionCircleSize(f);
  // English Roman option: i. ii. iii. iv. — circle/bracket নয়।
  final bool roman = isRomanOptionLetter(letter);
  final double labelW = paperOptionLabelWidth(f, roman: roman);
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      if (roman)
        SizedBox(
          width: labelW,
          child: Text('${letter.toLowerCase()}.',
              style: TextStyle(
                fontSize: f.fontSize - 1,
                height: f.lineHeight,
                color: Colors.black,
                fontWeight: FontWeight.w600,
                fontFamily: 'LiberationSerif',
                fontFamilyFallback: const <String>['SolaimanLipi'],
              )),
        )
      else
        Container(
          width: d,
          height: d,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.black, width: 1.1),
          ),
          child: Text(letter,
              style: TextStyle(
                fontSize: f.fontSize - 3.5,
                height: 1,
                color: Colors.black,
                fontWeight: FontWeight.w600,
                fontFamily: 'LiberationSerif',
                fontFamilyFallback: const <String>['SolaimanLipi'],
              )),
        ),
      const SizedBox(width: paperOptionLabelGap),
      Expanded(
        child: MathText(paperCleanOption(text, showAnswer: showAnswer),
            style: paperOptionStyle(f),
            textAlign: TextAlign.justify,
            exactStyle: true,
            mathMaxWidth:
                (width ?? paperOptionWidth(f)) - labelW - paperOptionLabelGap,
            compactFigure: compactFigure),
      ),
    ],
  );
}

final Map<String, double> _paperTextHeightCache = <String, double>{};

void _collectWidgetSpans(InlineSpan span, List<WidgetSpan> out) {
  if (span is WidgetSpan) {
    out.add(span);
  } else if (span is TextSpan && span.children != null) {
    for (final InlineSpan c in span.children!) {
      _collectWidgetSpans(c, out);
    }
  }
}

/// একটা span এক লাইনে আসলে কতটা জায়গা নেবে (ভেতরের math
/// widget-সহ, recursion-এ)।
Size _spanSize(InlineSpan span, TextStyle style) {
  final List<WidgetSpan> widgets = <WidgetSpan>[];
  _collectWidgetSpans(span, widgets);
  final TextPainter tp = TextPainter(
    text: TextSpan(style: style, children: <InlineSpan>[span]),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  );
  if (widgets.isNotEmpty) {
    tp.setPlaceholderDimensions(<PlaceholderDimensions>[
      for (final WidgetSpan w in widgets) _placeholderFor(w, style),
    ]);
  }
  tp.layout();
  final Size size = Size(tp.width, tp.height);
  tp.dispose();
  return size;
}

/// Math widget-এর আসল মাপ — widget গাছটা হুবহু মেপে (Row পাশাপাশি
/// যোগ, Column ওপরে-নিচে যোগ, Padding/Container-এর জায়গাসহ)।
/// আগে IntrinsicHeight-ওয়ালা matrix এই মাপে ধরা পড়ত না: সব
/// matrix-কেই একই ছোট বাক্স (fs×1.7 × fs×1.85) ধরা হতো, তাই
/// ৩ সারির matrix-ভরা CQ-তে মাপা height আসলের চেয়ে অনেক কম
/// হতো, কলাম উপচে Q10-এর গ আর Q11 পেজের নিচে কেটে যেত
/// (akter-এর screenshot, ২০২৬-১২-২৩)। এখন matrix, ভগ্নাংশ,
/// root, lim, binomial, script — প্রতিটা তার আসল মাপে।
Size _widgetSize(Widget w, TextStyle style) {
  final double fs = style.fontSize ?? 14;
  // eh: root sign CustomPaint — নিজের মাপ নেই, radicand
  // block-এর উচ্চতাই আসল (আগে default বাক্সে height ফুলত)।
  if (w is CustomPaint) return Size.zero;
  if (w is RichText) return _spanSize(w.text, style);
  if (w is Text) {
    return _spanSize(TextSpan(text: w.data ?? '', style: w.style), style);
  }
  if (w is Transform) {
    return w.child == null ? Size.zero : _widgetSize(w.child!, style);
  }
  if (w is IntrinsicWidth) {
    return w.child == null ? Size.zero : _widgetSize(w.child!, style);
  }
  if (w is IntrinsicHeight) {
    return w.child == null ? Size.zero : _widgetSize(w.child!, style);
  }
  if (w is Center) {
    return w.child == null ? Size.zero : _widgetSize(w.child!, style);
  }
  if (w is CappedMathWidget) {
    // ff H5: cap থাকলে অনুপাতে ছোট, না থাকলে natural মাপ
    // (render-এ available width cap হবে, মাপ বেশি থাকা নিরাপদ)।
    final Size c = _widgetSize(w.child, style);
    final double? cap = w.cap;
    if (cap != null && cap.isFinite && c.width > cap && c.width > 0) {
      return Size(cap, c.height * cap / c.width);
    }
    return c;
  }
  if (w is ConstrainedBox) {
    final Size c = w.child == null ? Size.zero : _widgetSize(w.child!, style);
    final double maxW = w.constraints.maxWidth;
    if (maxW.isFinite && c.width > maxW && c.width > 0) {
      // FittedBox scaleDown: প্রস্থ cap-এ, উচ্চতা অনুপাতে কমে।
      return Size(maxW, c.height * maxW / c.width);
    }
    return c;
  }
  if (w is FittedBox) {
    // আসল মাপই ধরা হয়; সরু কলামে render ছোট হলে মাপা height
    // আসলের চেয়ে বেশি থাকে — নিরাপদ, উপচাবে না।
    return w.child == null ? Size.zero : _widgetSize(w.child!, style);
  }
  if (w is Padding) {
    final Size c = w.child == null ? Size.zero : _widgetSize(w.child!, style);
    return Size(c.width + w.padding.horizontal, c.height + w.padding.vertical);
  }
  if (w is Container) {
    Size c = w.child == null ? Size.zero : _widgetSize(w.child!, style);
    if (w.padding != null) {
      c = Size(c.width + w.padding!.horizontal, c.height + w.padding!.vertical);
    }
    // Matrix-এর bracket (শুধু width) আর ভগ্নাংশের দাগ (শুধু
    // height) — Container-এর নিজের মাপটাই আসল।
    final BoxConstraints? box = w.constraints;
    if (box != null) {
      c = Size(math.max(c.width, box.minWidth.isFinite ? box.minWidth : 0),
          math.max(c.height, box.minHeight.isFinite ? box.minHeight : 0));
    }
    if (w.margin != null) {
      c = Size(c.width + w.margin!.horizontal, c.height + w.margin!.vertical);
    }
    return c;
  }
  if (w is SizedBox) {
    final Size c = w.child == null ? Size.zero : _widgetSize(w.child!, style);
    return Size(w.width ?? c.width, w.height ?? c.height);
  }
  if (w is Column) {
    double width = 0;
    double height = 0;
    for (final Widget child in w.children) {
      final Size c = _widgetSize(child, style);
      width = math.max(width, c.width);
      height += c.height;
    }
    return Size(width, height);
  }
  if (w is Row) {
    double width = 0;
    double height = 0;
    for (final Widget child in w.children) {
      final Size c = _widgetSize(child, style);
      width += c.width;
      height = math.max(height, c.height);
    }
    return Size(width, height);
  }
  return Size(fs * 1.7, fs * 1.85);
}

PlaceholderDimensions _placeholderFor(WidgetSpan span, TextStyle style) {
  final Widget child = span.child;
  final Size size = _widgetSize(child, style);
  if (child is Transform) {
    // Superscript/subscript: ছোট লেখাটাই আসল মাপ, baseline-এ বসে।
    return PlaceholderDimensions(
      size: size,
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      baselineOffset: size.height * 0.8,
    );
  }
  return PlaceholderDimensions(
    size: size,
    alignment: PlaceholderAlignment.middle,
  );
}

/// MathText আসলে যতটুকু জায়গা নেবে তার মাপ — একই font/style-এ
/// TextPainter দিয়ে মাপা, আন্দাজে অক্ষর গুনে নয়। আগের অক্ষর-গোনা
/// cost-এ এক পৃষ্ঠায় মাত্র ৬-৭টা MCQ ধরত, অর্ধেক পেজ ফাঁকা
/// রেখেই পরের পেজে চলে যেত (akter, ২০২৬-১২-২১)।
double paperTextHeight(String text, TextStyle style, double width,
    {bool? equationContext}) {
  if (text.trim().isEmpty || width <= 0) return 0;
  final String key = '${width.round()}|$equationContext|${style.fontSize}|${style.height}|'
      '${style.fontWeight?.value}|${style.fontStyle}|${style.decoration}|'
      '${style.decorationColor?.toARGB32()}|${style.fontFamily}|'
      '${style.fontFamilyFallback?.join(',')}|${style.letterSpacing}|'
      '${style.color?.toARGB32()}|$text';
  final double? hit = _paperTextHeightCache.remove(key);
  if (hit != null) {
    _paperTextHeightCache[key] = hit;
    return hit;
  }
  double h = 0;
  // ``` code বাক্স: monospace লাইন + padding/margin।
  final List<String> parts = text.split('```');
  for (int idx = 0; idx < parts.length; idx++) {
    String part = parts[idx];
    if (idx.isOdd) {
      final int nl = part.indexOf('\n');
      if (nl > 0 && !part.substring(0, nl).contains(' ')) {
        part = part.substring(nl + 1);
      }
      final String code = part.trim();
      if (code.isEmpty) continue;
      // কাগজে code wrap হয় (horizontal scroll capture-এ
      // কেটে যেত) — monospace অক্ষর ≈0.6em ধরে wrapped
      // লাইন গুনে height, widget-এর padding/marginসহ।
      final double codeFs = math.max(8, (style.fontSize ?? 14) - 1);
      final int charsPerLine =
          math.max(8, ((width - 20) / (codeFs * 0.6)).floor());
      int codeLines = 0;
      for (final String line in code.split('\n')) {
        codeLines += math.max(1, (line.length / charsPerLine).ceil());
      }
      h += codeLines * codeFs * 1.4 + 32;
      continue;
    }
    if (part.trim().isEmpty) continue;

    // Substitution/Matching pipe টেবিলের height (widget হুবহু)।
    // Clue box-এর মাপ cloze parser-এই (widget হুবহু) —
    // generic pipe মাপে গেলে preview/PDF-এ কাটত।
    final PipeTable? pipeTable =
        parseClozeBox(part.trim()) == null ? parsePipeTable(part.trim()) : null;
    if (pipeTable != null) {
      if (pipeTable.before.isNotEmpty) {
        h += paperTextHeight(pipeTable.before, style, width);
      }
      final int cols = pipeTable.rows.first.length;
      // Widget-এর হুবহু একই flex (cap-সহ) — মাপ মিলবে।
      final List<double> flex = <double>[
        for (int c = 0; c < cols; c++) pipeTableColumnFlex(pipeTable.rows, c),
      ];
      final double flexTotal = flex.reduce((double a, double b) => a + b);
      h += matchingTableVerticalMargin * 2;
      for (int r = 0; r < pipeTable.rows.length; r++) {
        double rowH = 0;
        for (int c = 0; c < cols; c++) {
          final double cellW =
              width * flex[c] / flexTotal - matchingTableCellHPadding * 2 - 1;
          final double ch = paperTextHeight(
              pipeTable.rows[r][c],
              pipeTable.header && r == 0
                  ? style.copyWith(fontWeight: FontWeight.w700)
                  : style,
              cellW);
          if (ch > rowH) rowH = ch;
        }
        h += rowH + matchingTableCellVPadding * 2 + 1;
      }
      if (pipeTable.after.isNotEmpty) {
        h += paperTextHeight(pipeTable.after, style, width);
      }
      continue;
    }
    // Cloze word box টেবিলের height: before + rows + after
    // (widget-এর padding/border/columns হুবহু)।
    final ClozeBox? cloze = parseClozeBox(part.trim());
    if (cloze != null) {
      if (cloze.before.isNotEmpty) {
        h += paperTextHeight(cloze.before, style, width);
      }
      final int cols = clozeBoxColumns(width, cloze.words);
      final double cellW = width / cols - clozeTableCellHPadding * 2 - 1;
      h += clozeTableVerticalMargin * 2;
      final int rows = (cloze.words.length + cols - 1) ~/ cols;
      for (int r = 0; r < rows; r++) {
        double rowH = 0;
        for (int c = 0; c < cols; c++) {
          final int idx = r * cols + c;
          if (idx >= cloze.words.length) break;
          final double ch = paperTextHeight(cloze.words[idx],
              style.copyWith(fontWeight: FontWeight.w600), cellW);
          if (ch > rowH) rowH = ch;
        }
        h += rowH + clozeTableCellVPadding * 2 + 1;
      }
      if (cloze.after.isNotEmpty) {
        h += paperTextHeight(cloze.after, style, width);
      }
      continue;
    }
    // Flow Chart বাক্সের height (HSC Q2, 2026-12-27-bp):
    // widget-এর 3 কলাম টেবিল হুবহু — preview/PDF-এ কাটে না।
    final FlowChartBoxes? flow = parseFlowChartBoxes(part.trim());
    if (flow != null) {
      if (flow.before.isNotEmpty) {
        h += paperTextHeight(flow.before, style, width);
      }
      const int cols = 3;
      final double cellW = width / cols - matchingTableCellHPadding * 2 - 1;
      h += matchingTableVerticalMargin * 2;
      final int rows = (flow.boxes.length + cols - 1) ~/ cols;
      for (int r = 0; r < rows; r++) {
        double rowH = 0;
        for (int c = 0; c < cols; c++) {
          final int idx = r * cols + c;
          if (idx >= flow.boxes.length) break;
          final String cell = idx == flow.boxes.length - 1
              ? flow.boxes[idx]
              : '${flow.boxes[idx]} →';
          final double ch = paperTextHeight(
              cell, style.copyWith(fontWeight: FontWeight.w600), cellW);
          if (ch > rowH) rowH = ch;
        }
        h += rowH + (matchingTableCellVPadding + 4) * 2 + 1;
      }
      if (flow.after.isNotEmpty) {
        h += paperTextHeight(flow.after, style, width);
      }
      continue;
    }
    // Matching টেবিলের height: intro + header + প্রতি row-তে
    // সবচেয়ে উঁচু cell (widget-এর padding/border হুবহু)।
    final MatchingColumns? matching = parseMatchingColumns(part.trim());
    if (matching != null) {
      if (matching.intro.isNotEmpty) {
        h += paperTextHeight(matching.intro, style, width);
      }
      final double cellW =
          width / matching.columns.length - matchingTableCellHPadding * 2 - 1;
      h += matchingTableVerticalMargin * 2;
      h += paperTextHeight(
              'Column A', style.copyWith(fontWeight: FontWeight.w700), cellW) +
          matchingTableCellVPadding * 2 +
          1;
      // Merged-cell substitution (2026-12-27-br): উচ্চতা =
      // সবচেয়ে লম্বা কলামের item-গুলোর যোগফল।
      final bool unequal = matching.columns.any((List<String> c) =>
          c.where((String e) => e.trim().isNotEmpty).length !=
          matching.columns.first
              .where((String e) => e.trim().isNotEmpty)
              .length);
      if (unequal) {
        double colMax = 0;
        for (final List<String> col in matching.columns) {
          double sum = 0;
          for (final String item
              in col.where((String e) => e.trim().isNotEmpty)) {
            sum += paperTextHeight(item, style, cellW) +
                matchingTableCellVPadding * 2 +
                1;
          }
          if (sum > colMax) colMax = sum;
        }
        h += colMax;
      } else {
        for (int r = 0; r < matching.columns.first.length; r++) {
          double rowH = 0;
          for (int c = 0; c < matching.columns.length; c++) {
            final double ch =
                paperTextHeight(matching.columns[c][r], style, cellW);
            if (ch > rowH) rowH = ch;
          }
          h += rowH + matchingTableCellVPadding * 2 + 1;
        }
      }
      // eh: টেবিলের পরের লেখার height-ও মাপে।
      if (matching.after.isNotEmpty) {
        h += paperTextHeight(matching.after, style, width);
      }
      continue;
    }
    final String display = formatCqStem(part.trim());
    // B/I/U অংশ render-এর মতোই মাপা — bold লেখা চওড়া বলে
    // plain ধরে মাপলে লাইন কম ধরা পড়ত, কলাম উপচে যেত।
    final List<InlineSpan> spans = <InlineSpan>[
      for (final MarkupSegment seg in markupSegments(display))
        ...mathSpans(
          seg.text,
          style.copyWith(
            fontWeight: seg.bold ? FontWeight.w700 : style.fontWeight,
            fontStyle: seg.italic ? FontStyle.italic : style.fontStyle,
            decoration:
                seg.underline ? TextDecoration.underline : TextDecoration.none,
            decorationColor: style.color,
            decorationStyle: TextDecorationStyle.solid,
          ),
          equationContext: equationContext,
          mathMaxWidth: width,
        ),
    ];
    final List<WidgetSpan> widgets = <WidgetSpan>[];
    for (final InlineSpan e in spans) {
      _collectWidgetSpans(e, widgets);
    }
    final TextPainter tp = TextPainter(
      text: TextSpan(style: style, children: spans),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    );
    if (widgets.isNotEmpty) {
      tp.setPlaceholderDimensions(<PlaceholderDimensions>[
        for (final WidgetSpan w in widgets) _placeholderFor(w, style),
      ]);
    }
    tp.layout(maxWidth: width);
    h += tp.height;
    tp.dispose();
  }
  if (_paperTextHeightCache.length >= 800) {
    _paperTextHeightCache.remove(_paperTextHeightCache.keys.first);
  }
  _paperTextHeightCache[key] = h;
  return h;
}

/// প্রশ্নের পাশের source tag (বোর্ড+সাল / প্রতিষ্ঠান / টেক্সটবুক·label)।
/// Widget আর height মাপ — দুটোই এখান থেকে, যাতে মাপ না মেলে না।
String paperSourceTag(Question q, PaperFormat f) {
  if (!f.boardTag) return '';
  // eh: non-board source আগে — textbook/school/extra
  // প্রশ্নের board ঘরে stray মান থাকলেও বোর্ড tag নয়
  // (আগে board আগে দেখে ভুল tag ছাপত)।
  final String src = q.source.trim().toLowerCase();
  if (normalizeClassNo(q.classNo) != 13 &&
      src.isNotEmpty &&
      src != 'board' &&
      src != 'admission') {
    return '';
  }
  if (q.classNo == 13) {
    final String name = cleanBoardName(q.board);
    if (name.toLowerCase() == 'extra') return '';
    return name.isEmpty ? '' : (q.year.isEmpty ? name : '$name · ${q.year}');
  }
  if (q.board.trim().isNotEmpty) {
    // dc: board ঘরে 'Extra' internal tag — paper-এ নয়।
    if (cleanBoardName(q.board).toLowerCase() == 'extra') return '';
    return boardYearLabel(q.board, q.year);
  }
  // Internal Extra/lesson/Unit tag paper-এ নয়; শুধু
  // board+year (toggle ON থাকলে)।
  // Extra/internal tag paper-এ নয় (bx)।
  if (q.source == 'extra' || q.source == 'school' || q.source == 'college') {
    return '';
  }
  return '';
}

/// অপশন সারিতে কয়টা: user-এর বাছাইই সর্বোচ্চ (৪/২/১),
/// কলাম যাই হোক। Width কলামের ঠিক ভাগ।
int paperOptionsPerRow(PaperFormat f, {bool roman = false}) {
  // eg: user ৪ বাছলে ৪-ই সর্বোচ্চ — কলাম ২+ বলে জোর করে
  // ২ করে দেওয়া নয়। জায়গা না আটলে ধাপে ৪→২→১।
  int perRow = f.optionsPerRow.clamp(1, 4);
  if (perRow == 3) perRow = 2;
  while (perRow > 1) {
    final double colW = paperColumnInnerWidth(f) - 34;
    final double optW = (colW - (perRow - 1) * 14) / perRow - 1;
    if (optW >=
        paperOptionLabelWidth(f, roman: roman) + paperOptionLabelGap + 24) {
      break;
    }
    perRow = perRow == 4 ? 2 : 1;
  }
  return perRow;
}

/// Option size অনুযায়ী সারি (akter, 2026-12-30): ছোট option
/// আটলে ৪টা, মাঝারি হলে ২টা, বড় হলে ১টা করে নিচে নিচে।
/// User-এর বাছাই সর্বোচ্চ সীমা (২ বাছলে ৪ হবে না, ১ বাছলে
/// ১-ই)। Height মাপ, preview, PDF, block split — একই হিসাব।
int paperOptionsPerRowFor(List<String> optionsIn, PaperFormat f,
    {bool showAnswer = false, String subject = ''}) {
  final List<String> options =
      paperCleanOptions(optionsIn, showAnswer: showAnswer);
  final bool roman = paperOptionsAreRoman(subject);
  final int maxPerRow = paperOptionsPerRow(f, roman: roman);
  final TextStyle style = paperOptionStyle(f);
  final double lineH = (f.fontSize - 1) * f.lineHeight;
  for (final int perRow in const <int>[4, 2, 1]) {
    if (perRow > maxPerRow) continue;
    if (perRow == 1) return 1;
    final double colW = paperColumnInnerWidth(f) - 34;
    final double optW = (colW - (perRow - 1) * 14) / perRow - 1;
    final double textW =
        optW - paperOptionLabelWidth(f, roman: roman) - paperOptionLabelGap;
    if (textW < 24) continue;
    bool fits = true;
    for (final String opt in options) {
      if (paperTextHeight(opt, style, textW) > lineH + 1) {
        fits = false;
        break;
      }
    }
    if (fits) return perRow;
  }
  return 1;
}

double paperOptionWidthFor(List<String> options, PaperFormat f,
    {bool showAnswer = false, String subject = ''}) {
  final int perRow = paperOptionsPerRowFor(options, f,
      showAnswer: showAnswer, subject: subject);
  final double colW = paperColumnInnerWidth(f) - 34;
  return (colW - (perRow - 1) * 14) / perRow - 1;
}

double paperOptionWidth(PaperFormat f, {bool roman = false}) {
  final int perRow = paperOptionsPerRow(f, roman: roman);
  // অপশন নম্বরের indent (34) থেকে শুরু হয়।
  final double colW = paperColumnInnerWidth(f) - 34;
  return (colW - (perRow - 1) * 14) / perRow - 1; // exact-fit-এ Wrap ভেঙে যেত
}

/// CQ stem ভাগ: উদ্দীপক + ক/খ/গ/ঘ অংশ, প্রতিটার নম্বরসহ।
/// stem-এ [২] আকারে থাকলে সেটাই ডানদিকে; না থাকলে ফাঁকা —
/// ef: আগে অংশসংখ্যা ধরে default বানিয়ে ভুল নম্বর ছাপা হতো।
(String, List<(String, String, String)>) paperCqParts(String stem) {
  final String text = formatCqStem(stem.trim());
  final RegExp marker = _eoRe2;
  final List<RegExpMatch> ms = marker.allMatches(text).toList();
  if (ms.length < 2 || ms.first.group(1) != 'ক') {
    return (text, const <(String, String, String)>[]);
  }
  final String stimulus = text.substring(0, ms.first.start).trim();
  final List<(String, String, String)> parts = <(String, String, String)>[];
  for (int i = 0; i < ms.length; i++) {
    final int start = ms[i].end;
    final int end = i + 1 < ms.length ? ms[i + 1].start : text.length;
    String body = text.substring(start, end).trim();
    String marks = '';
    final RegExpMatch? mm = _eoRe14.firstMatch(body);
    if (mm != null) {
      marks = mm.group(1)!;
      body = body.substring(0, mm.start).trim();
    }
    parts.add((ms[i].group(1)!, cleanPaperStem(body), marks));
  }
  // উদ্দীপকেও embedded উত্তর/board tag থাকলে কাগজে যাবে না।
  return (cleanPaperStem(stimulus), parts);
}

/// প্রশ্নের ধরন অনুযায়ী বিভাগের heading (মিশ্র paper-এ)।
String paperSectionHeading(String type) => switch (type) {
      'mcq' => tr('বহুনির্বাচনি প্রশ্ন', 'Multiple choice questions'),
      'cq' => tr('সৃজনশীল প্রশ্ন', 'Creative questions'),
      'short' => tr('সংক্ষিপ্ত প্রশ্ন', 'Short questions'),
      _ => '',
    };

const double paperSectionHeadingHeight = 32;

/// Heading/stimulus/options padding — widget আর height মাপ
/// একই constant থেকে, যাতে মাপ আর render কখনো না সরে।
const double paperSectionHeadingTopPad = 4;
const double paperSectionHeadingBottomPad = 8;
const double paperBlockHeadingTopPad = 10;
const double paperBlockHeadingBottomPad = 6;
const double paperStimulusTopPad = 4;
const double paperStimulusBottomPad = 2;
const double paperOptionsTopPad = 6;
const double paperOptionsContinuationTopPad = 4;
const double paperAnswerTopPad = 6;
const double paperCqTopPad = 3;
const double paperQuestionBottomPad = 10;

/// Section heading-এর আসল height (font/line অনুযায়ী) —
/// fixed 32 বড় font-এ কম পড়ে কলাম উপচে যেত।
double paperSectionHeadingHeightFor(PaperFormat f) =>
    paperSectionHeadingTopPad +
    paperSectionHeadingBottomPad +
    (f.fontSize + 1) * f.lineHeight;

/// Board paper-এর আসল pattern (dv, akter 2026-12-30):
/// SSC/HSC সাধারণ বিষয় CQ ১১টি (৭০) + MCQ ৩০টি (৩০) =
/// ১০০; ICT ও HSC ব্যবহারিক বিষয় CQ ৮টি (৫০) + MCQ
/// ২৫টি (২৫) = ৭৫; JSC (ক্লাস ৮) CQ ৬০ + MCQ ৪০ = ১০০।
/// Data কম থাকলেও header-এ এই আসল পূর্ণমান/সময়ই যাবে,
/// ঘাটতি আলাদা note-এ সত্যি করে লেখা থাকবে — data
/// গুনে বানানো পূর্ণমান (যেমন ৫৫) আর নয়।
({int cq, int mcq, int cqMarks, int mcqMarks, String time}) boardPaperPattern(
    int classNo, String subject) {
  final int cls = normalizeClassNo(classNo);
  // কারিগরি (BTEB): সাধারণ CQ ১১ + MCQ ৩০ = ১০০ নয়।
  // তত্ত্বীয় নম্বরের ৬০% চূড়ান্ত বোর্ড paper (১০০→৬০,
  // ৭৫→৪৫, ৫০→৩০), বাকি ৪০% ধারাবাহিক মূল্যায়ন।
  // প্রশ্ন বর্ণনামূলক/বিভাগভিত্তিক — CQ/MCQ সংখ্যা বানানো
  // নয় বলে cq/mcq ০, cqMarks-এ চূড়ান্ত পূর্ণমান।
  // SSC-তে ৪৫+ নম্বরের তত্ত্বীয় পরীক্ষা ৩ ঘণ্টা, কম হলে
  // ২ ঘণ্টা (প্রবিধান ২০২৫)।
  if ((cls == 9 || cls == 11) && isKarigariSubject(subject)) {
    final int? finalMarks = karigariFinalTheoryMarks(cls, subject);
    if (finalMarks != null) {
      return (
        cq: 0,
        mcq: 0,
        cqMarks: finalMarks,
        mcqMarks: 0,
        time: finalMarks >= 45
            ? tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours')
            : tr('সময়: ২ ঘণ্টা', 'Time: 2 hours')
      );
    }
  }
  final String s = subject.toLowerCase();
  final bool ict = s.contains('ict') ||
      subject.contains('তথ্য ও যোগাযোগ') ||
      subject.contains('তথ্য প্রযুক্তি');
  // eh: SSC ICT-তে CQ নেই — MCQ ২৫ (২৫) + ব্যবহারিক ২৫,
  // পূর্ণমান ৫০। cqMarks-এ ব্যবহারিকের ২৫ (cq=0 বলে CQ
  // heading আসে না, মোট ২৫+২৫=৫০ ঠিক থাকে)।
  if (cls == 9 && ict) {
    return (
      cq: 0,
      mcq: 25,
      cqMarks: 25,
      mcqMarks: 25,
      time: tr('সময়: ২৫ মিনিট', 'Time: 25 minutes')
    );
  }
  // SSC ব্যবহারিক বিষয় (পদার্থ/রসায়ন/জীববিজ্ঞান/কৃষি/
  // গার্হস্থ্য): CQ ৮টি থেকে ৫টি (৫০) + MCQ ২৫ (২৫),
  // ব্যবহারিক ২৫ আলাদা — HSC ব্যবহারিকের একই কাঠামো।
  final bool sscPractical = cls == 9 &&
      (subject.contains('পদার্থ') ||
          subject.contains('রসায়ন') ||
          subject.contains('জীববিজ্ঞান') ||
          subject.contains('কৃষি') ||
          subject.contains('গার্হস্থ্য') ||
          s.contains('physics') ||
          s.contains('chemistry') ||
          s.contains('biology') ||
          s.contains('agriculture') ||
          s.contains('home science'));
  final bool hscPractical = cls == 11 &&
      (ict ||
          subject.contains('পদার্থ') ||
          subject.contains('রসায়ন') ||
          subject.contains('জীববিজ্ঞান') ||
          subject.contains('উদ্ভিদ') ||
          subject.contains('প্রাণি') ||
          subject.contains('কৃষি') ||
          subject.contains('গার্হস্থ্য'));
  if (cls == 8) {
    return (
      cq: 9,
      mcq: 40,
      cqMarks: 60,
      mcqMarks: 40,
      time: tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours')
    );
  }
  if (sscPractical || hscPractical) {
    return (
      cq: 8,
      mcq: 25,
      cqMarks: 50,
      mcqMarks: 25,
      time: tr('সময়: ২ ঘণ্টা ৩৫ মিনিট', 'Time: 2 hours 35 minutes')
    );
  }
  return (
    cq: 11,
    mcq: 30,
    cqMarks: 70,
    mcqMarks: 30,
    time: tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours')
  );
}

/// একটা প্রশ্ন কাগজের কলামে আসলে কতটা উঁচু হবে।
double paperQuestionHeight(Question q, PaperFormat f,
    {bool showAnswer = false, bool answerOnly = false}) {
  final double colW = paperColumnInnerWidth(f);
  final TextStyle stemStyle = paperStemStyle(f);
  final TextStyle smallStyle = paperOptionStyle(f);
  // Serial "১২. " জায়গা নেয়; tag একই line-এ বসলে stem সরু হয়,
  // না বসলে tag আলাদা line নেয় (widget-এর নিয়ম হুবহু)।
  double stemW = colW - 34; // serial-এর fixed জায়গা (widget-এর মতো)
  double h = 0;
  final String tag = paperSourceTag(q, f);
  if (tag.isNotEmpty) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
          text: tag,
          style: const TextStyle(
              fontSize: 11,
              letterSpacing: 0.25,
              color: Colors.black54,
              fontFamily: 'LiberationSerif',
              fontFamilyFallback: <String>['SolaimanLipi'])),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    if (tp.width <= colW * 0.30) {
      stemW -= tp.width + 10;
    } else {
      h += 15;
    }
    tp.dispose();
  }
  final (String clean, List<String> figs) = splitFigures(cleanPaperStem(
      normalizeEnglishStem(q.stem,
          subject: q.subject, chapter: q.chapter, classNo: q.classNo),
      classNo: q.classNo));
  final (String stimulus, List<(String, String, String)> cqParts) =
      q.type == 'cq' && !answerOnly
          ? paperCqParts(splitFigures(paperStemKeepMarks(q)).$1)
          : (clean, const <(String, String, String)>[]);
  if (cqParts.isEmpty) {
    // Short প্রশ্নে ডানদিকে নম্বর (২) বসে, stem ততটা সরু।
    h += paperTextHeight(
        clean,
        stemStyle,
        q.type == 'short' &&
                !answerOnly &&
                !hideHeaderMarksForChapter(q.chapter, subject: q.subject)
            ? stemW - 28
            : stemW);
  } else {
    if (stimulus.isNotEmpty) {
      h += paperTextHeight(stimulus, stemStyle, stemW);
    }
    for (final (String letter, String body, String _) in cqParts) {
      // অংশের সারিতে tag নেই — প্রস্থ পুরো কলাম থেকে serial (34)
      // আর নম্বরের জায়গা (28) বাদে। আগে tag-এর জায়গাও বাদ
      // যেত বলে মাপে লাইন বেশি ধরত, height ফুলে যেত।
      h += paperCqTopPad +
          paperTextHeight('$letter. $body', stemStyle, colW - 34 - 28);
    }
  }
  for (final String fig in figs) {
    h += paperFigureReserveHeight(fig, f, compact: q.type == 'mcq');
  }
  if (!answerOnly && q.options.isNotEmpty) {
    final bool roman = paperOptionsAreRoman(q.subject);
    final List<String> opts =
        paperCleanOptions(q.options, showAnswer: showAnswer);
    final double optW = paperOptionWidthFor(q.options, f,
        showAnswer: showAnswer, subject: q.subject);
    final int perRow = paperOptionsPerRowFor(q.options, f,
        showAnswer: showAnswer, subject: q.subject);
    h += paperOptionsTopPad;
    for (int r = 0; r < opts.length; r += perRow) {
      double rowH = 0;
      for (int j = r; j < math.min(r + perRow, opts.length); j++) {
        rowH = math.max(
            rowH,
            math.max(
                roman
                    ? (f.fontSize - 1) * f.lineHeight
                    : paperOptionCircleSize(f),
                paperTextHeight(
                    opts[j],
                    smallStyle,
                    optW -
                        paperOptionLabelWidth(f, roman: roman) -
                        paperOptionLabelGap)));
      }
      h += rowH + (r > 0 ? 4 : 0);
    }
  }
  if (showAnswer && q.answer.isNotEmpty) {
    h += paperAnswerTopPad +
        paperAnswerTextHeight(
            '${tr('উত্তর', 'Answer')}: ${displayOptionAnswer(rearrangeOrderOnly(q.chapter, q.stem, q.answer), q.subject)}',
            f,
            colW - 34);
  }
  // নিচের ফাঁক (widget-এ bottom padding 10) + সামান্য safety।
  // Math widget এখন আসল মাপে মাপা হয় বলে আগের ৯% বাড়তি
  // লাগে না — ওটাই পেজ ফাঁকা রাখত।
  return h * 1.03 + 12;
}

/// Header কতটা উঁচু — preview আর PDF একই হিসাব ব্যবহার করে,
/// তাই প্রথম পৃষ্ঠায় কয়টা প্রশ্ন ধরবে দুটোতেই একই।
/// SSC English 1st Paper board header (akter, 2026-12-27-bq):
/// institution placeholder মাঝখানে (editable আগের মতোই),
/// ENGLISH / FIRST PAPER, Subject Code 1|0|7, Time 3 hours,
/// Full marks 100, N.B. figures in the right margin।
bool _isBoardEnglishClassLine(String s) =>
    s.contains('ssc') ||
    s.contains('hsc') ||
    s.contains('class: 6') ||
    s.contains('class: 7') ||
    s.contains('class: 8') ||
    s.contains('class: 9') ||
    s.contains('class: 11') ||
    s.contains('শ্রেণি: ৬') ||
    s.contains('শ্রেণি: ৭') ||
    s.contains('শ্রেণি: ৮') ||
    s.contains('শ্রেণি: ৯') ||
    s.contains('শ্রেণি: ১১');

/// Class 6-8-এ board subject code নেই — code box নয়,
/// শুধু ENGLISH/FIRST-SECOND PAPER header (2026-12-27-bs)।
bool _isClass68EnglishHeader(Map<String, String> h) {
  final String s =
      '${h['subject'] ?? ''} ${h['classLine'] ?? ''}'.toLowerCase();
  return s.contains('class: 6') ||
      s.contains('class: 7') ||
      s.contains('class: 8') ||
      s.contains('শ্রেণি: ৬') ||
      s.contains('শ্রেণি: ৭') ||
      s.contains('শ্রেণি: ৮');
}

/// SSC/HSC English 1st board header (HSC code-ও 107,
/// যাচাই: Dhaka Board HSC subject list, 2026-12-27-bs)।
bool isSscEnglishFirstHeader(Map<String, String> h) {
  final String s =
      '${h['subject'] ?? ''} ${h['classLine'] ?? ''}'.toLowerCase();
  return s.contains('english 1st') && _isBoardEnglishClassLine(s);
}

/// SSC English 2nd Paper board header (akter, 2026-12-27-br,
/// Dhaka Board 2026): ENGLISH / SECOND PAPER,
/// [According to the Syllabus of 2026], Subject Code 1|0|8।
bool isSscEnglishSecondHeader(Map<String, String> h) {
  final String s =
      '${h['subject'] ?? ''} ${h['classLine'] ?? ''}'.toLowerCase();
  return s.contains('english 2nd') && _isBoardEnglishClassLine(s);
}

/// Syllabus line SSC 2nd + HSC 2nd board ছবিতে যাচাই
/// করা (2026-12-27-bs); 1st Paper-এ অনুমান নয়।
bool _isSscOnlySecondHeader(Map<String, String> h) =>
    isSscEnglishSecondHeader(h);

bool isSscEnglishBoardHeader(Map<String, String> h) =>
    isSscEnglishFirstHeader(h) || isSscEnglishSecondHeader(h);

double _headerTextHeight(String text, TextStyle style, double width) {
  if (text.isEmpty || width <= 0) return 0;
  final TextPainter tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout(maxWidth: width);
  final double h = tp.height;
  tp.dispose();
  return h;
}

/// eh English header fields: editable time/exam/date/
/// instructions field-ই ব্যবহার হবে, hardcoded নয়।
/// Default placeholder (Model Test/সাধারণ নির্দেশনা) board
/// header-এ বাড়তি লাইন নয়।
String _englishHeaderTime(Map<String, String> h) {
  final String raw = (h['time'] ?? '').trim();
  if (raw.isEmpty) return 'Time: 3 hours';
  String ascii(String t) => t.replaceAllMapped(
      _eoRe12, (Match m) => '${'০১২৩৪৫৬৭৮৯'.indexOf(m.group(0)!)}');
  final String a = ascii(raw);
  final RegExpMatch? bn = _eoRe4.firstMatch(a);
  if (bn != null) {
    final String mins = bn.group(2) == null ? '' : ' ${bn.group(2)} minutes';
    return 'Time: ${bn.group(1)} hours$mins';
  }
  if (raw.contains('সময়')) return 'Time: ${a.replaceAll(_eoRe27, '')}';
  return a;
}

String _englishHeaderExam(Map<String, String> h) {
  final String raw = (h['exam'] ?? '').trim();
  if (raw.isEmpty || raw == 'মডেল টেস্ট' || raw == 'Model Test') return '';
  return raw;
}

String _englishHeaderDate(Map<String, String> h) {
  final String raw = (h['date'] ?? '').trim();
  final String rest = raw.replaceAll(_eoRe25, '').trim();
  return rest.isEmpty ? '' : 'Date: $rest';
}

String _englishHeaderInstructions(Map<String, String> h) {
  final String raw = (h['instructions'] ?? '').trim();
  if (raw.isEmpty ||
      raw == 'নির্দেশনা: সব প্রশ্নের উত্তর দাও।' ||
      raw == 'Instructions: Answer all questions.') {
    return '';
  }
  return raw;
}

/// Header-এর আসল উচ্চতা — লেখা মেপে (ef: আগে fixed estimate,
/// লম্বা institution/instructions-এ overflow/clip হতো)।
/// [width] পৃষ্ঠার content প্রস্থ; না দিলে A4 default ধরা হয়।
double paperHeaderHeight(Map<String, String> h,
    {Map<String, bool>? show,
    String setLabel = '',
    bool answerKeyOnly = false,
    double width = 698}) {
  bool visible(String k) =>
      (show == null || show[k] != false) && (h[k] ?? '').isNotEmpty;
  const TextStyle black = TextStyle(
    color: Colors.black,
    fontWeight: paperNormalWeight,
    fontFamily: 'LiberationSerif',
    fontFamilyFallback: <String>['SolaimanLipi', 'HindSiliguri'],
  );
  double line(String text, double size, FontWeight w, double atWidth,
          {double letterSpacing = 0, bool italic = false}) =>
      _headerTextHeight(
          text,
          black.copyWith(
              fontSize: size,
              fontWeight: w,
              letterSpacing: letterSpacing,
              fontStyle: italic ? FontStyle.italic : FontStyle.normal),
          atWidth);
  if (isSscEnglishBoardHeader(h)) {
    final bool secondPaper = isSscEnglishSecondHeader(h);
    double height = 0;
    if (visible('institution')) {
      final String inst = (h['institution'] == 'প্রতিষ্ঠানের নাম' ||
              h['institution'] == 'Institution name')
          ? '[Institution Name]'
          : h['institution']!;
      height += line(inst, 20, FontWeight.w800, width);
    }
    if (setLabel.isNotEmpty) {
      height += line(setLabel, 14, FontWeight.w800, width);
    }
    if (visible('exam') && _englishHeaderExam(h).isNotEmpty) {
      height += line(_englishHeaderExam(h), 14, FontWeight.w700, width);
    }
    height += line('ENGLISH', 22, FontWeight.w800, width, letterSpacing: 2);
    height += line(
        answerKeyOnly
            ? '${secondPaper ? 'SECOND' : 'FIRST'} PAPER · Answer key'
            : '${secondPaper ? 'SECOND' : 'FIRST'} PAPER',
        16,
        FontWeight.w700,
        width,
        letterSpacing: 1);
    if (_isSscOnlySecondHeader(h)) {
      height += line(
          '[According to the Syllabus of 2026]', 13, FontWeight.normal, width,
          italic: true);
    }
    height += 4;
    // Time সারি: code box থাকলে উচ্চতা box-এর (24)।
    final double timeH = line(
        visible('time') ? _englishHeaderTime(h) : 'Time: 3 hours',
        14,
        FontWeight.normal,
        _isClass68EnglishHeader(h) ? width : width - 180);
    height += timeH > 24 ? timeH : 24;
    if (visible('date') && _englishHeaderDate(h).isNotEmpty) {
      height += line(_englishHeaderDate(h), 14, FontWeight.normal, width);
    }
    height += line('Full marks: 100', 14, FontWeight.normal, width);
    height += line('N.B. The figures in the right margin indicate full marks.',
        13, FontWeight.normal, width,
        italic: true);
    if (visible('instructions') &&
        !answerKeyOnly &&
        _englishHeaderInstructions(h).isNotEmpty) {
      height += line('[${_englishHeaderInstructions(h)}]', 13,
              FontWeight.normal, width) +
          6;
    }
    height += 15 + 8; // divider + ফাঁক
    return height;
  }
  double height = 8; // divider-এর পরের ফাঁক
  if (visible('institution')) {
    height += line(h['institution']!, 20, FontWeight.w800, width);
  }
  if (setLabel.isNotEmpty) {
    height += line(setLabel, 14, FontWeight.w800, width);
  }
  if (visible('exam')) {
    height += 2 +
        line(
            answerKeyOnly
                ? '${h['exam']} · ${tr('উত্তরমালা', 'Answer key')}'
                : h['exam']!,
            16,
            FontWeight.w700,
            width);
  }
  height += 6;
  // সময় (বাম, flex 1) · বিষয়/শ্রেণি (মাঝ, flex 2) · পূর্ণমান
  // (ডান, flex 1) — সারির উচ্চতা সবচেয়ে লম্বাটার।
  final String subjectClass = <String>[
    if (visible('subject')) h['subject']!,
    if (visible('classLine')) h['classLine']!,
  ].join('  ·  ');
  double rowH =
      line(visible('time') ? h['time']! : '', 14, FontWeight.normal, width / 4);
  final double midH = line(subjectClass, 14, FontWeight.w700, width / 2);
  if (midH > rowH) rowH = midH;
  final double marksH = line(
      visible('marks') ? h['marks']! : '', 14, FontWeight.normal, width / 4);
  if (marksH > rowH) rowH = marksH;
  if (rowH == 0) rowH = line('X', 14, FontWeight.normal, width / 4);
  height += rowH;
  // eo: structure/model লাইন (default লুকানো, চালু করলেই)।
  if (visible('structure')) {
    height += line(h['structure']!, 13, FontWeight.normal, width);
  }
  if (visible('date')) {
    height += line(h['date']!, 14, FontWeight.normal, width);
  }
  height += 15; // divider
  if (visible('instructions') && !answerKeyOnly) {
    height += line('[${h['instructions']!}]', 13, FontWeight.normal, width) + 6;
  }
  return height;
}

/// বোর্ড প্রশ্নের মতো header — preview আর PDF হুবহু একই widget।
/// মাঝখানে প্রতিষ্ঠান + পরীক্ষা, নিচে বামে সময়, মাঝে বিষয়/শ্রেণি,
/// ডানে পূর্ণমান, তারপর দাগ আর [নির্দেশনা] justified।
Widget paperHeaderWidget(Map<String, String> h,
    {Map<String, bool>? show,
    String setLabel = '',
    bool answerKeyOnly = false}) {
  bool visible(String k) =>
      (show == null || show[k] != false) && (h[k] ?? '').isNotEmpty;
  const TextStyle black = TextStyle(
    color: Colors.black,
    fontWeight: paperNormalWeight,
    fontFamily: 'LiberationSerif',
    fontFamilyFallback: <String>['SolaimanLipi', 'HindSiliguri'],
  );
  final String subjectClass = <String>[
    if (visible('subject')) h['subject']!,
    if (visible('classLine')) h['classLine']!,
  ].join('  ·  ');
  if (isSscEnglishBoardHeader(h)) {
    final bool secondPaper = isSscEnglishSecondHeader(h);
    Widget codeBox(String d) => Container(
          width: 22,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              border: Border.all(color: Colors.black, width: 1.1)),
          child: Text(d,
              style: black.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (visible('institution'))
          Text(
              // English board paper-এ Bengali placeholder নয়
              // (2026-12-27-br); আসল নাম editable হুবহু থাকে।
              (h['institution'] == 'প্রতিষ্ঠানের নাম' ||
                      h['institution'] == 'Institution name')
                  ? '[Institution Name]'
                  : h['institution']!,
              textAlign: TextAlign.center,
              style: black.copyWith(fontSize: 20, fontWeight: FontWeight.w800)),
        if (setLabel.isNotEmpty)
          Text(setLabel,
              textAlign: TextAlign.center,
              style: black.copyWith(fontSize: 14, fontWeight: FontWeight.w800)),
        if (visible('exam') && _englishHeaderExam(h).isNotEmpty)
          Text(_englishHeaderExam(h),
              textAlign: TextAlign.center,
              style: black.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
        Text('ENGLISH',
            textAlign: TextAlign.center,
            style: black.copyWith(
                fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 2)),
        Text(
            answerKeyOnly
                ? '${secondPaper ? 'SECOND' : 'FIRST'} PAPER · Answer key'
                : '${secondPaper ? 'SECOND' : 'FIRST'} PAPER',
            textAlign: TextAlign.center,
            style: black.copyWith(
                fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1)),
        if (_isSscOnlySecondHeader(h))
          Text('[According to the Syllabus of 2026]',
              textAlign: TextAlign.center,
              style: black.copyWith(fontSize: 13, fontStyle: FontStyle.italic)),
        const SizedBox(height: 4),
        Row(
          children: <Widget>[
            Expanded(
                child: Text(
                    visible('time') ? _englishHeaderTime(h) : 'Time: 3 hours',
                    style: black.copyWith(fontSize: 14))),
            if (!_isClass68EnglishHeader(h)) ...<Widget>[
              Text('Subject Code: ', style: black.copyWith(fontSize: 14)),
              codeBox('1'),
              codeBox('0'),
              codeBox(secondPaper ? '8' : '7'),
            ],
          ],
        ),
        if (visible('date') && _englishHeaderDate(h).isNotEmpty)
          Text(_englishHeaderDate(h), style: black.copyWith(fontSize: 14)),
        Text(
            // আসল selected marks (header defaults থেকে);
            // incomplete paper-এ ভুয়া 100 নয় (bx)।
            'Full marks: ${_eoRe7.firstMatch(h['marks'] ?? '')?.group(0)?.replaceAllMapped(_eoRe12, (m) => '${'০১২৩৪৫৬৭৮৯'.indexOf(m.group(0)!)}') ?? (_isClass68EnglishHeader(h) && secondPaper ? '50' : '100')}',
            textAlign: TextAlign.right,
            style: black.copyWith(fontSize: 14)),
        Text('N.B. The figures in the right margin indicate full marks.',
            style: black.copyWith(fontSize: 13, fontStyle: FontStyle.italic)),
        if (visible('instructions') &&
            !answerKeyOnly &&
            _englishHeaderInstructions(h).isNotEmpty) ...<Widget>[
          Text('[${_englishHeaderInstructions(h)}]',
              textAlign: TextAlign.justify,
              style: black.copyWith(fontSize: 13)),
          const SizedBox(height: 6),
        ],
        const Divider(color: Colors.black, thickness: 1.2, height: 15),
        const SizedBox(height: 8),
      ],
    );
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      if (visible('institution'))
        Text(h['institution']!,
            textAlign: TextAlign.center,
            style: black.copyWith(fontSize: 20, fontWeight: FontWeight.w800)),
      if (setLabel.isNotEmpty)
        Text(setLabel,
            textAlign: TextAlign.center,
            style: black.copyWith(fontSize: 14, fontWeight: FontWeight.w800)),
      if (visible('exam')) ...<Widget>[
        const SizedBox(height: 2),
        Text(
            answerKeyOnly
                ? '${h['exam']} · ${tr('উত্তরমালা', 'Answer key')}'
                : h['exam']!,
            textAlign: TextAlign.center,
            style: black.copyWith(fontSize: 16, fontWeight: FontWeight.w700)),
      ],
      const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
              child: Text(visible('time') ? h['time']! : '',
                  style: black.copyWith(fontSize: 14))),
          Expanded(
            flex: 2,
            child: Text(subjectClass,
                textAlign: TextAlign.center,
                style:
                    black.copyWith(fontSize: 14, fontWeight: FontWeight.w700)),
          ),
          Expanded(
              child: Text(visible('marks') ? h['marks']! : '',
                  textAlign: TextAlign.right,
                  style: black.copyWith(fontSize: 14))),
        ],
      ),
      // eo: structure/model লাইন (default লুকানো, চালু করলেই)।
      if (visible('structure'))
        Text(h['structure']!,
            textAlign: TextAlign.center, style: black.copyWith(fontSize: 13)),
      if (visible('date'))
        Text(h['date']!, style: black.copyWith(fontSize: 14)),
      const Divider(color: Colors.black, thickness: 1.2, height: 15),
      if (visible('instructions') && !answerKeyOnly) ...<Widget>[
        Text('[${h['instructions']!}]',
            textAlign: TextAlign.justify, style: black.copyWith(fontSize: 13)),
        const SizedBox(height: 6),
      ],
      const SizedBox(height: 8),
    ],
  );
}

/// Footer + পৃষ্ঠা নম্বরের জন্য নিচে রাখা জায়গা।
double paperFooterReserve(PaperFormat f, {bool hasFooter = false}) =>
    30 + (hasFooter ? 20 : 0) + (f.pageNumber ? 20 : 0);

/// এক পৃষ্ঠার প্রশ্নের জায়গা (header/footer বাদে)।
double paperUsableHeight(PaperFormat f,
    {required bool firstPage,
    double headerHeight = 0,
    bool hasFooter = false}) {
  final double head = headerHeight.isFinite ? headerHeight : 0;
  final double raw = f.previewHeight -
      f.marginTopPx -
      f.marginBottomPx -
      paperFooterReserve(f, hasFooter: hasFooter) -
      (firstPage ? head : 0);
  // Floor: বড় margin/header-এ usable ঋণাত্মক হলে pagination
  // আটকে/অসীম loop হতো — অন্তত একটা block ধরার জায়গা থাকবে।
  return raw.isFinite ? math.max(120, raw) : 120;
}

/// প্রশ্নপত্রে উত্তর কখনো নয়: stem-এর ভেতরে ঢুকে থাকা
/// 'উত্তর: ...' অংশ ও OCR-এর � চিহ্ন কাগজে দেখানো হয় না
/// (উত্তর শুধু আলাদা উত্তরমালায়)।
/// CQ-র marks bracket বাদ: ক. ... [১]  খ. ... [২]  [১+২+৩+৪]
/// Math interval [0, 1] থাকবে (comma আছে বলে মিলবে না)।
// ea: RegExp প্রতি call-এ compile নয় — static final, আর
// ফল ছোট LRU cache-এ (প্রশ্নের কার্ড প্রতি build-এ ডাকে)।
final RegExp _cqMarksRe = RegExp(r'\s*\[[০-৯0-9]+(?:\s*[+×x]\s*[০-৯0-9]+)*\]');
final RegExp _cqMarksWordRe = RegExp(r'\s*\[নম্বর[^\]]*\]');
final Map<String, String> _stripCqMarksCache = <String, String>{};

String stripCqMarks(String stem) {
  final String? hit = _stripCqMarksCache.remove(stem);
  if (hit != null) {
    _stripCqMarksCache[stem] = hit;
    return hit;
  }
  // ef: যেকোনো [2] নয় (A=[2] গণিত হারাত) — শুধু CQ অংশের
  // শেষের marks bracket: ক/খ/গ/ঘ marker থাকলে অংশের শেষে
  // (পরের marker/লাইন-শেষ/stem-শেষের আগে), আর মোট
  // [১+২+৩+৪]/[নম্বর…] stem-এর শেষে।
  final bool hasCqParts = _eoRe3.hasMatch(stem);
  String out = stem;
  if (hasCqParts) {
    out = out.replaceAll(
        RegExp(
            r'\s*\[[০-৯0-9]+(?:\s*[+×x]\s*[০-৯0-9]+)*\](?=\s*(?:\n|$|[কখগঘ][.)]))'),
        '');
  }
  out = out.replaceAll(_eoRe19, '').replaceAll(_eoRe20, '');
  _stripCqMarksCache[stem] = out;
  while (_stripCqMarksCache.length > 256) {
    _stripCqMarksCache.remove(_stripCqMarksCache.keys.first);
  }
  return out;
}

/// SSC/HSC stem-এর ভেতরে থাকা বাড়তি board tag বাদ:
/// [রা. বো. ১৯], [ঢাকা বোর্ড ২০১৯], [Rajshahi Board 2019]।
/// Board+year label আলাদা ডানদিকে থাকেই। Math interval [0, 1]
/// বা অর্থপূর্ণ অন্য bracket এতে মুছবে না।
final RegExp _admTagRe = RegExp(
  r'\s*[\[(]\s*[0-9\u09E6-\u09EF]*\s*[A-Za-z]{2,6}\s*[-,·]?\s*[\x27\u2019]?\s*[0-9\u09E6-\u09EF]{2,4}(?:\s*[-–/]\s*[0-9\u09E6-\u09EF]{2,4})?\s*[\])]',
);
final RegExp _admTagTailRe = RegExp(
  r'\s*[-—–]\s*[0-9\u09E6-\u09EF]*\s*[A-Za-z]{2,6}\s*[-,·]?\s*[0-9\u09E6-\u09EF]{4}(?:\s*[-–/]\s*[0-9\u09E6-\u09EF]{2,4})?\s*$',
);
final RegExp _boardTagRe = RegExp(
  r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
  caseSensitive: false,
);
final RegExp _boardTagTailRe = RegExp(
  r'\s*[-—–]\s*[^\n]{0,32}?(?:বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*$',
  caseSensitive: false,
);
final RegExp _multiSpaceRe = RegExp(r'[ \t]{2,}');
final Map<String, String> _stripBoardTagCache = <String, String>{};

String stripEmbeddedBoardTag(String stem, int classNo) {
  if (classNo < 9) return stem;
  final String cacheKey = '$classNo\u0000$stem';
  final String? hit = _stripBoardTagCache.remove(cacheKey);
  if (hit != null) {
    _stripBoardTagCache[cacheKey] = hit;
    return hit;
  }
  final String out = _stripEmbeddedBoardTagUncached(stem, classNo);
  _stripBoardTagCache[cacheKey] = out;
  while (_stripBoardTagCache.length > 256) {
    _stripBoardTagCache.remove(_stripBoardTagCache.keys.first);
  }
  return out;
}

/// eh: admission tag শুধু whitelist university code-এই
/// বাদ যাবে — আগে [Figure 2020]/[sin 2021] জাতীয় যেকোনো
/// [ABC সাল] মুছে যেত।
const Set<String> _admTagWhitelist = <String>{
  'DU',
  'CU',
  'RU',
  'JU',
  'KU',
  'NU',
  'BUET',
  'KUET',
  'RUET',
  'CUET',
  'GST',
  'BAU',
  'SAU',
  'HSTU',
  'MBSTU',
  'NSTU',
  'PSTU',
  'BRUR',
  'COU',
  'IU',
  'JKKNIU',
  'BSMRSTU',
  'RMSTU',
  'BUTEX',
  'SUST',
  'JUST',
  'PUST',
  'HABIPROBIBI',
  'BSFMSTU',
  'EXIM',
  'DMC',
  'SSMC',
  'RMC',
  'CMC',
};

bool _isAdmTagCode(String raw) {
  final String code = raw.replaceAll(_eoRe26, '').toUpperCase();
  return _admTagWhitelist.contains(code);
}

String _stripAdmTags(String stem) {
  String out = stem.replaceAllMapped(_admTagRe, (Match m) {
    final String inner = m.group(0)!;
    final RegExpMatch? code = _eoRe8.firstMatch(inner);
    return code != null && _isAdmTagCode(code.group(0)!) ? '' : inner;
  });
  out = out.replaceAllMapped(_admTagTailRe, (Match m) {
    final String inner = m.group(0)!;
    final RegExpMatch? code = _eoRe8.firstMatch(inner);
    return code != null && _isAdmTagCode(code.group(0)!) ? '' : inner;
  });
  return out;
}

/// eh: stem-এর ভেতরে ঢুকে থাকা উত্তর/সমাধান block বাদ —
/// বহু-লাইন হলেও, একাধিক block থাকলেও সবগুলোই। লাইনের
/// শুরুতে (markdown/bracket prefixসহ) 'উত্তর:'/'সঠিক উত্তর -'/
/// 'উত্তরমালা:'/'সমাধানঃ'/'ব্যাখ্যা:'/'Answer:'/'Correct
/// answer -'/'Ans.'/'Solution:'/'Explanation:' জাতীয় রূপ;
/// passage/stimulus-এর মাঝখানে থাকলে পরের প্রশ্ন-marker
/// (a)/(i)/ক. পর্যন্তই বাদ, তারপরের প্রশ্ন থাকে।
/// 'উত্তর দাও'/'সঠিক উত্তরটি লেখো'/'Answer the following'
/// নির্দেশ বাদ নয় — separator উত্তর-শব্দের ঠিক পরেই লাগবে,
/// মাঝে দাও/লেখো থাকলে মিলবে না।
String stripEmbeddedAnswer(String stem) {
  const String answerWord =
      r'(?:নমুনা\s*)?(?:সঠিক\s*)?(?:উত্তরমালা|উত্তর|সমাধান|ব্যাখ্যা|'
      r'correct\s+answer|answer\s*key|answer|solution|explanation|ans)';
  final RegExp answerLine = RegExp(
      r'^\s*(?:\*\*|__)?\s*[\[(]?\s*' +
          answerWord +
          r'\s*(?:\*\*|__)?\s*[:ঃ\-–—.)\]]',
      caseSensitive: false);
  final RegExp questionLine = RegExp(
      r'^\s*(?:\([a-lA-L]\)|\((?:i{1,3}|iv|v)\)|[কখগঘ][.)]|[0-9\u09E6-\u09EF]{1,2}[.)])\s+\S');
  // Bracket-এ ঢাকা উত্তর যেকোনো জায়গায়: [উত্তর: ক] (Answer: B)।
  String out = stem.replaceAll(
      RegExp(r'\s*[\[(]\s*' + answerWord + r'\s*[:ঃ][^\]\)\n]*[\])]',
          caseSensitive: false),
      '');
  // সব block একে একে: একটা বাদ দেওয়ার পর পরেরটাও খোঁজা হয়
  // (আগে শুধু প্রথম block বাদ যেত, বাকি উত্তর ছেপে যেত)।
  for (int guard = 0; guard < 64; guard++) {
    final List<String> lines = out.split('\n');
    int start = -1;
    for (int i = 0; i < lines.length; i++) {
      if (answerLine.hasMatch(lines[i])) {
        start = i;
        break;
      }
    }
    if (start < 0) break;
    int end = lines.length;
    for (int i = start + 1; i < lines.length; i++) {
      if (questionLine.hasMatch(lines[i])) {
        end = i;
        break;
      }
    }
    out =
        <String>[...lines.sublist(0, start), ...lines.sublist(end)].join('\n');
  }
  // একই লাইনের শেষে '... উত্তর: ক' রূপ (সব variant, বারবার)।
  final RegExp inlineTail = RegExp(
      r'\s+(?:\*\*|__)?\s*' + answerWord + r'\s*(?:\*\*|__)?\s*[:ঃ\-–—][^\n]*$',
      caseSensitive: false,
      multiLine: true);
  for (int guard = 0; guard < 64 && inlineTail.hasMatch(out); guard++) {
    out = out.replaceAll(inlineTail, '');
  }
  return out.trim();
}

String _stripEmbeddedBoardTagUncached(String stem, int classNo) {
  // cw: Admission (13)-এর stem-এ embedded "[1NU 2014-15]" /
  // "[DU 2016-17]" tag — board label ডানদিকে আলাদা থাকেই,
  // stem-এর ভেতরেরটা বাদ। Math interval [0, 1] মুছবে না
  // (abbreviation + সাল দুটোই লাগবে)।
  String adm = _stripAdmTags(stem);
  if (classNo > 12) {
    return adm.replaceAll(_multiSpaceRe, ' ').trim();
  }
  stem = adm;
  String out = stem.replaceAll(_boardTagRe, '');
  out = out.replaceAll(_boardTagTailRe, '');
  return out.replaceAll(_multiSpaceRe, ' ').trim();
}

String cleanPaperStem(String stem, {int classNo = 0}) {
  String s = stripEmbeddedAnswer(
      stripEmbeddedBoardTag(stripCqMarks(stem.replaceAll('�', '')), classNo));
  // Source main number (12./13./Q4.) নয় — serial selection order-এ।
  // ef: Bengali stem-এও serial কাটবে (আগে শুধু A-Z/| lookahead
  // বলে duplicate serial থাকত)।
  s = s.replaceFirst(
      RegExp(
          r'^\s*(?:Q\.?\s*)?[0-9\u09E6-\u09EF]{1,2}[.)]\s+(?=[A-Z|\u0980-\u09FF(])'),
      '');
  return s.trim();
}

/// CQ-র জন্য stem — board tag বাদ, কিন্তু অংশের [নম্বর] থাকে
/// যাতে ডানদিকে আসল নম্বরটাই বসে।
String paperStemKeepMarks(Question q) {
  final String s = stripEmbeddedAnswer(
      stripEmbeddedBoardTag(q.stem.replaceAll('�', ''), q.classNo));
  return s.trim();
}

Widget paperQuestionWidget(int serial, Question q, PaperFormat f,
    {bool showAnswer = false, bool answerOnly = false}) {
  // Paper-এও অপশনের অক্ষর বিষয়ের ভাষায়, UI ভাষায় নয়।
  final List<String> letters = optionLettersForSubject(q.subject);
  final double optW = paperOptionWidthFor(q.options, f,
      showAnswer: showAnswer, subject: q.subject);
  final TextStyle stemStyle = paperStemStyle(f);
  final TextStyle marksStyle = TextStyle(
    fontSize: f.fontSize,
    color: Colors.black,
    height: f.lineHeight,
    fontFamily: 'LiberationSerif',
    fontFamilyFallback: const <String>['SolaimanLipi'],
  );
  // বোর্ড প্রশ্নের মতো: নম্বর বামে fixed জায়গায়, লেখা justified,
  // পরের লাইনগুলো নম্বরের পর থেকে সোজা (hanging indent)।
  const double serialW = 34;
  Widget serialText() => SizedBox(
        width: serialW,
        child: Text(
          '${numStr(serial)}.',
          style: TextStyle(
            fontSize: f.fontSize,
            color: Colors.black,
            height: f.lineHeight,
            fontWeight: FontWeight.w700,
            fontFamily: 'LiberationSerif',
            fontFamilyFallback: const <String>['SolaimanLipi'],
          ),
        ),
      );
  Widget justified(String text, {TextStyle? style}) => MathText(
        text,
        style: style ?? stemStyle,
        textAlign: TextAlign.justify,
        exactStyle: true,
        mathMaxWidth: paperColumnInnerWidth(f) - 62,
        compactFigure: q.type == 'mcq',
      );

  final (String stimulus, List<(String, String, String)> cqParts) =
      q.type == 'cq' && !answerOnly
          ? paperCqParts(paperStemKeepMarks(q))
          : ('', const <(String, String, String)>[]);

  return Padding(
    padding: const EdgeInsets.only(bottom: paperQuestionBottomPad),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
          final String tag = paperSourceTag(q, f);
          final TextStyle tagStyle = const TextStyle(
              fontSize: 11,
              letterSpacing: 0.25,
              color: Colors.black54,
              fontFamily: 'LiberationSerif',
              fontFamilyFallback: <String>['SolaimanLipi']);
          final TextPainter tp = TextPainter(
            text: TextSpan(text: tag, style: tagStyle),
            textDirection: TextDirection.ltr,
          )..layout();
          // Tag inline বসবে কিনা — সিদ্ধান্তটা height মাপের
          // (paperQuestionHeight) হুবহু একই হতে হবে। আসল কলাম
          // প্রস্থ দিয়ে বিচার করলে শেষ কলাম (padding কম বলে
          // একটু চওড়া) tag inline বসিয়ে stem সরু করে ফেলত,
          // মাপে ধরা height-এর চেয়ে প্রশ্ন লম্বা হয়ে পেজ
          // উপচে পড়ত (Letter+৪ কলামে ধরা পড়েছে)।
          final bool tagFits =
              tag.isNotEmpty && tp.width <= paperColumnInnerWidth(f) * 0.30;
          final String mainText = cqParts.isNotEmpty
              ? stimulus
              : cleanPaperStem(
                  normalizeEnglishStem(q.stem,
                      subject: q.subject, chapter: q.chapter),
                  classNo: q.classNo);
          final Widget row = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              serialText(),
              Expanded(child: justified(mainText)),
              // Short প্রশ্নের নম্বর ডানদিকে (বোর্ডের মতো)।
              if (q.type == 'short' &&
                  !answerOnly &&
                  !hideHeaderMarksForChapter(q.chapter, subject: q.subject))
                SizedBox(
                  width: 28,
                  child: Text(paperSlotFor(q)?.perItemMarksText ?? numStr(2),
                      textAlign: TextAlign.right, style: marksStyle),
                ),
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
        // CQ অংশ: ক./খ./গ. প্রতিটা নতুন লাইনে, নম্বর ডানদিকে।
        for (final (String letter, String body, String marks) in cqParts)
          Padding(
            padding: const EdgeInsets.only(left: serialW, top: paperCqTopPad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: justified('$letter. $body')),
                SizedBox(
                  width: 28,
                  child: Text(marks,
                      textAlign: TextAlign.right, style: marksStyle),
                ),
              ],
            ),
          ),
        if (!answerOnly && q.options.isNotEmpty) ...<Widget>[
          const SizedBox(height: paperOptionsTopPad),
          Padding(
            padding: const EdgeInsets.only(left: serialW),
            child: Wrap(
              spacing: 14,
              runSpacing: 4,
              children: List<Widget>.generate(
                q.options.length,
                (int j) => SizedBox(
                  width: optW,
                  child: paperOptionWidget(
                      j < letters.length ? letters[j] : numStr(j + 1),
                      q.options[j],
                      f,
                      width: optW,
                      showAnswer: showAnswer,
                      compactFigure: q.type == 'mcq'),
                ),
              ),
            ),
          ),
        ],
        if (showAnswer && (q.answer.isNotEmpty || answerOnly))
          Padding(
            padding:
                const EdgeInsets.only(top: paperAnswerTopPad, left: serialW),
            child: MathText(
                q.answer.isEmpty
                    ? '${tr('উত্তর', 'Answer')}: ${tr('উত্তর নেই', 'No answer')}'
                    : '${tr('উত্তর', 'Answer')}: ${displayOptionAnswer(rearrangeOrderOnly(q.chapter, q.stem, q.answer), q.subject)}',
                style: paperAnswerStyleFor(
                    rearrangeOrderOnly(q.chapter, q.stem, q.answer), f),
                textAlign: TextAlign.justify,
                exactStyle: true,
                answerSteps: true,
                mathMaxWidth: paperColumnInnerWidth(f) - 34,
                compactFigure: q.type == 'mcq'),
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
  bool showSectionHeadings = false,
  String previousType = '',
  double? bodyHeight,
}) {
  Widget heading(String type) => Padding(
        padding: const EdgeInsets.only(
            top: paperSectionHeadingTopPad,
            bottom: paperSectionHeadingBottomPad),
        child: Text(
          paperSectionHeading(type),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: f.fontSize + 1,
            height: f.lineHeight,
            fontWeight: FontWeight.w800,
            color: Colors.black,
            fontFamily: 'LiberationSerif',
            fontFamilyFallback: const <String>['SolaimanLipi'],
          ),
        ),
      );
  Widget one(int i) {
    final Widget q = paperQuestionWidget(
      answerNumbers != null ? answerNumbers[i] : numbers[i],
      page[i],
      f,
      showAnswer: showAnswer,
      answerOnly: answerOnly,
    );
    final String prev = i == 0 ? previousType : page[i - 1].type;
    if (!showSectionHeadings || page[i].type == prev) return q;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[heading(page[i].type), q],
    );
  }

  final int cols = f.columns.clamp(1, 4);
  if (cols == 1 || page.length < 2) {
    final Widget body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List<Widget>.generate(page.length, one),
    );
    return bodyHeight == null
        ? body
        : SizedBox(height: bodyHeight, child: body);
  }
  // কলাম ভাগ আসল height মেপে, এমনভাবে যাতে সবচেয়ে উঁচু
  // কলামটা যতটা সম্ভব ছোট হয় (contiguous partition, ক্রম ঠিক
  // থাকে)। নাহলে এক কলাম উপচে পড়ে, অন্য কলাম ফাঁকা থাকে —
  // আর pagination-এ ধরা প্রশ্ন preview-তে overflow করত।
  final List<double> heights = <double>[
    for (int i = 0; i < page.length; i++)
      paperQuestionHeight(page[i], f,
              showAnswer: showAnswer, answerOnly: answerOnly) +
          (showSectionHeadings &&
                  page[i].type != (i == 0 ? previousType : page[i - 1].type)
              ? paperSectionHeadingHeightFor(f)
              : 0),
  ];
  final List<(int, int)> ranges =
      paperColumnRanges(heights, math.min(cols, page.length));
  final List<Widget> children = <Widget>[];
  for (int c = 0; c < ranges.length; c++) {
    final int start = ranges[c].$1;
    final int end = ranges[c].$2;
    children.add(Expanded(
        child: Container(
      // Gutter 11 দুই কলামে ভাগ: মাঝের কলাম সরু হবে না,
      // নাহলে option Wrap এক কলামে ১টা করে নেমে পেজ উপচে পড়ে।
      padding: EdgeInsets.only(
          left: c == 0 ? 0 : 5.5, right: c == ranges.length - 1 ? 0 : 5.5),
      decoration: f.columnLine && c < ranges.length - 1
          ? const BoxDecoration(
              border:
                  Border(right: BorderSide(color: Color(0xFF9E9E9E), width: 1)))
          : null,
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children:
              List<Widget>.generate(end - start, (int i) => one(start + i))),
    )));
  }
  final Widget row = Row(
    // কলামের দাগ পেজের পুরো উচ্চতা জুড়ে (বোর্ডের মতো);
    // bodyHeight না থাকলে stretch-এ infinite height error হয়।
    crossAxisAlignment: bodyHeight == null
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.stretch,
    children: children,
  );
  return bodyHeight == null ? row : SizedBox(height: bodyHeight, child: row);
}

/// Height-এর তালিকাকে [cols]টা contiguous কলামে ভাগ করে যাতে
/// সবচেয়ে উঁচু কলাম সবচেয়ে ছোট হয়। Preview/PDF দুটোই এটা
/// ব্যবহার করে বলে কলাম ভাগ দুটোতেই হুবহু একই।
List<(int, int)> paperColumnRanges(List<double> heights, int cols) {
  final int n = heights.length;
  if (n == 0) return const <(int, int)>[];
  final int k = cols.clamp(1, n);
  if (k == 1) return <(int, int)>[(0, n)];
  final List<double> prefix = List<double>.filled(n + 1, 0);
  for (int i = 0; i < n; i++) {
    // eo: NaN/negative height-এ DP ভেঙে যেত।
    final double h = heights[i];
    prefix[i + 1] = prefix[i] + (h.isFinite && h > 0 ? h : 0);
  }
  // dp[c][i] = প্রথম iটা প্রশ্ন c কলামে ভাগে সবচেয়ে উঁচু কলাম।
  final List<List<double>> dp = List<List<double>>.generate(
      k + 1, (_) => List<double>.filled(n + 1, double.infinity));
  final List<List<int>> cut =
      List<List<int>>.generate(k + 1, (_) => List<int>.filled(n + 1, 0));
  dp[0][0] = 0;
  for (int c = 1; c <= k; c++) {
    for (int i = c; i <= n; i++) {
      for (int j = c - 1; j < i; j++) {
        final double v = math.max(dp[c - 1][j], prefix[i] - prefix[j]);
        if (v < dp[c][i]) {
          dp[c][i] = v;
          cut[c][i] = j;
        }
      }
    }
  }
  final List<(int, int)> ranges = <(int, int)>[];
  int end = n;
  for (int c = k; c >= 1; c--) {
    final int start = cut[c][end];
    ranges.add((start, end));
    end = start;
  }
  return ranges.reversed.toList();
}

/// Preview আর PDF একই pagination — একই মাপা height, একই
/// header/footer হিসাব। কলাম ধরে ধরে ভরে: প্রথম কলাম পুরো
/// ভরবে, তারপর দ্বিতীয় কলাম, সব কলাম ভরলেই পরের পৃষ্ঠা।
/// (আগে অক্ষর-গোনা cost-এ অর্ধেক পেজ ফাঁকা রেখে পেজ বদলে যেত।)
/// একই passage-এর একাধিক প্রশ্নে passage বারবার ছাপা নয়:
/// প্রথমটায় পুরো passage, পরেরগুলোতে শুধু নির্দেশনা।
/// Standard question chapter: 'Q7 · Paragraph [10]'।
/// Slot marks শুধু প্রথম প্রশ্নের chapter-এ থাকে; বাকি
/// sub-item-এ bracket নেই, তাই পূর্ণমান দ্বিগুণ হয় না।
EnglishPatternSlot? paperSlotFor(Question q) => englishPatternSlotFor(
    classNo: q.classNo, subject: q.subject, chapter: q.chapter, stem: q.stem);

/// Legacy saved set guard (akter 2026-12-28): পুরনো build-এ
/// poem lesson থেকে manual select করা প্রশ্ন chapter=lesson
/// নামে save হয়ে আছে, slot null — paper-এ sequential
/// নম্বর আর poem text ছাপা হতো, half-blank page। Passage
/// block-এর linked প্রশ্নে poem/poet চিহ্ন থাকলে পুরো
/// group-টাই Q8 Poems (story হলে Q9 Stories) — main 8/9,
/// sub (a)–(h), text block skip। নতুন select conversion-এই
/// ঠিক chapter পায় (screens _passageQuestion poem flag)।
List<Question> paperNormalizeLegacyPoemStory(List<Question> questions) {
  final Map<String, String> retag = <String, String>{};
  for (final Question block in questions.where((q) => q.type == 'passage')) {
    if (block.classNo != 9 ||
        !block.subject.toLowerCase().contains('english 1st')) {
      continue;
    }
    final List<Question> linked = questions
        .where((q) => q.type != 'passage' && q.passageId == block.id)
        .toList();
    if (linked.isEmpty) continue;
    // এরই মধ্যে ঠিক slot থাকলে হাত নয়।
    if (linked.every((q) {
      final String? qq = paperSlotFor(q)?.q;
      return qq == 'Q8' || qq == 'Q9';
    })) {
      continue;
    }
    final String hay = <String>[
      block.chapter,
      block.stem,
      for (final Question q in linked) q.stem,
    ].join(' ').toLowerCase();
    final bool poem = _eoRe17.hasMatch(hay) || hay.contains('sands of dee');
    final bool story = !poem &&
        (block.chapter.toLowerCase().contains('stor') ||
            linked.every((q) => q.stem.toLowerCase().contains('the story')));
    if (!poem && !story) continue;
    // Seen Q1/Q2 slot পাওয়া প্রশ্ন poem group-এ টানা নয়:
    // শুধু slot-ছাড়া (legacy) প্রশ্নই retag হবে।
    for (final Question q in linked) {
      if (paperSlotFor(q) == null) {
        retag[q.id] = poem ? 'Q8 · Poems' : 'Q9 · Stories';
      }
    }
  }
  if (retag.isEmpty) return questions;
  return <Question>[
    for (final Question q in questions)
      retag.containsKey(q.id) ? q.copyWith(chapter: retag[q.id]) : q,
  ];
}

(String, String, String)? paperStandardSlot(Question q) {
  final EnglishPatternSlot? slot = paperSlotFor(q);
  if (slot != null) {
    return (
      slot.q,
      slot.instruction.isEmpty ? slot.label : slot.instruction,
      slot.marksText
    );
  }
  final RegExpMatch? m = _eoRe23.firstMatch(q.chapter.trim());
  if (m == null) return null;
  return (m.group(1)!, m.group(2)!.trim(), m.group(3) ?? '');
}

/// English pattern paper-এ প্রশ্ন sample order-এ সাজানো
/// (akter, build 173: Substitution ১৮ নম্বরে চলে যেত)।
/// শুধু সব প্রশ্ন একই English pattern-এর হলেই sort হয়;
/// mixed set-এর ক্রম বদলায় না। Passage block তার প্রথম
/// প্রশ্নের ঠিক আগে থাকে।
List<Question> paperOrderedQuestions(List<Question> questions) {
  // English pattern paper (2026-12-28-bv, live audit):
  // preview/PDF board order Q1→Q11/Q16, selection order
  // যাই হোক। শুধু সব প্রশ্ন একই class+subject English
  // pattern slot পেলে sort; mixed set-এর ক্রম বদলায় না।
  // Passage block পরে dedupe-এ প্রথম প্রশ্নের আগে বসে।
  final List<Question> qs =
      questions.where((q) => q.type != 'passage').toList();
  if (qs.length < 2) return questions;
  final bool sameScope = qs.every(
      (q) => q.classNo == qs.first.classNo && q.subject == qs.first.subject);
  if (!sameScope) return questions;
  final Map<String, int> rank = <String, int>{};
  for (final Question q in qs) {
    final EnglishPatternSlot? s = paperSlotFor(q);
    if (s == null || !s.section.startsWith('Part ')) return questions;
    int r = (int.tryParse(s.q.substring(1)) ?? 99) * 10;
    if (s.passageSection == 'Q1B') r += 1;
    rank[q.id] = r;
  }
  final List<Question> sorted = List<Question>.of(questions);
  // Stable sort: একই slot-এর ভেতরে selection order থাকে।
  final Map<String, int> pos = <String, int>{
    for (int i = 0; i < questions.length; i++) questions[i].id: i
  };
  sorted.sort((a, b) {
    final int ra = rank[a.id] ?? -1;
    final int rb = rank[b.id] ?? -1;
    if (ra != rb) return ra.compareTo(rb);
    return (pos[a.id] ?? 0).compareTo(pos[b.id] ?? 0);
  });
  return sorted;
}

List<Question> paperDedupePassages(List<Question> questionsIn) {
  // SSC Q8/Q9: poem/story text paper-এ নয় (checkbox আগে
  // select থাকলেও) — block বাদ, প্রশ্ন (a)-(h) থাকে।
  // Class 6-8 Q10 poem+questions pattern, block থাকে।
  final List<Question> questions = questionsIn.where((Question q) {
    if (q.type != 'passage' || q.classNo != 9) return true;
    final List<Question> linked = questionsIn
        .where((Question e) => e.type != 'passage' && e.passageId == q.id)
        .toList();
    if (linked.isEmpty) return true;
    return !linked.every((Question e) {
      final String? qq = paperSlotFor(e)?.q;
      return qq == 'Q8' || qq == 'Q9';
    });
  }).toList();
  // Passage block (type='passage') তার প্রশ্নগুলোর ঠিক আগে
  // বসবে, যেখানেই select করা হোক। Passage select না থাকলে
  // কোনো block-ই নেই — শুধু প্রশ্ন যাবে (akter, 2026-12-26)।
  final List<Question> ordered =
      List<Question>.of(paperOrderedQuestions(questions));
  for (final Question block
      in questions.where((Question q) => q.type == 'passage')) {
    final int at = ordered.indexWhere(
        (Question q) => q.type != 'passage' && q.passageId == block.id);
    if (at < 0) continue;
    ordered.remove(block);
    ordered.insert(
        ordered.indexWhere(
            (Question q) => q.type != 'passage' && q.passageId == block.id),
        block);
  }
  // একই passage-এর Q4 Information Transfer সবসময় Q5
  // Summary-র আগে (selection order যাই হোক); বাকি ক্রম
  // selection order-ই থাকে।
  for (int i = 0; i < ordered.length; i++) {
    final EnglishPatternSlot? s = paperSlotFor(ordered[i]);
    if (s == null || !s.label.contains('Summary')) continue;
    final int infoAt = ordered.indexWhere((Question q) =>
        q.passageId.isNotEmpty &&
        q.passageId == ordered[i].passageId &&
        (paperSlotFor(q)?.label.contains('Information Transfer') ?? false));
    if (infoAt > i) {
      final Question info = ordered.removeAt(infoAt);
      ordered.insert(i, info);
    }
  }
  final Set<String> seen = <String>{};
  return ordered.map((Question q) {
    if (q.type == 'passage') return q;
    final int cut = q.stem.indexOf('\n\n');
    if (cut < 150) return q;
    final String passage = q.stem.substring(0, cut).trim();
    if (seen.add(passage)) return q;
    return q.copyWith(
      stem:
          'Read the passage above and answer the question.\n\n${q.stem.substring(cut + 2)}',
    );
  }).toList();
}

List<List<Question>> paperPaginate(
    List<Question> questionsIn, PaperFormat format,
    {bool withAnswers = false,
    bool answerOnly = false,
    double headerHeight = 0,
    bool hasFooter = false}) {
  final List<Question> questions =
      paperNormalizeLegacyPoemStory(paperDedupePassages(questionsIn));
  final int cols = format.columns.clamp(1, 4);
  final List<List<Question>> pages = <List<Question>>[];
  List<Question> page = <Question>[];
  List<double> pageHeights = <double>[];
  double usable() => paperUsableHeight(format,
      firstPage: pages.isEmpty,
      headerHeight: headerHeight,
      hasFooter: hasFooter);
  // পেজে ধরবে কিনা — render-এর মতোই balanced কলাম ভাগে বিচার।
  // আগে greedy কলাম ভরানো হতো: প্রথম কলামের শেষে জায়গা নষ্ট
  // হয়ে দ্বিতীয় কলাম আগেই ভরে যেত, পেজ ফাঁকা রেখেই পরের
  // পেজে চলে যেত, অথচ balanced ভাগে প্রশ্নটা ধরত।
  bool fits(List<double> heights) {
    if (heights.isEmpty) return true;
    final List<(int, int)> ranges =
        paperColumnRanges(heights, math.min(cols, heights.length));
    final double limit = usable();
    for (final (int start, int end) in ranges) {
      double sum = 0;
      for (int i = start; i < end; i++) {
        sum += heights[i];
      }
      if (sum > limit) return false;
    }
    return true;
  }

  final bool mixedTypes = questions
          .where((Question q) => q.type != 'passage')
          .map((Question q) => q.type)
          .toSet()
          .length >
      1;
  String prevType = '';
  for (final Question q in questions) {
    final double h = paperQuestionHeight(q, format,
            showAnswer: withAnswers, answerOnly: answerOnly) +
        (mixedTypes && q.type != prevType
            ? paperSectionHeadingHeightFor(format)
            : 0);
    prevType = q.type;
    if (page.isNotEmpty && !fits(<double>[...pageHeights, h])) {
      pages.add(page);
      page = <Question>[];
      pageHeights = <double>[];
    }
    page.add(q);
    pageHeights.add(h);
  }
  if (page.isNotEmpty || pages.isEmpty) pages.add(page);
  return pages;
}

/// Column পুরো ভরে তারপর পরের column (akter, ২০২৬-১২-২২):
/// পুরো CQ পরের column-এ ঠেলে দিয়ে আগের column-এর নিচে
/// ফাঁকা রাখা যাবে না। প্রশ্ন block-এ ভাঙা হয় — উদ্দীপক,
/// ক/খ/গ/ঘ প্রতিটা আলাদা, option সারি, উত্তর — আর লম্বা
/// block লাইন ধরে ভাঙে। প্রথম column সম্পূর্ণ ভরবে, তারপর
/// দ্বিতীয়, সব column ভরলেই পরের পৃষ্ঠা। Preview/PDF একই।
class PaperBlock {
  const PaperBlock({
    required this.qIndex,
    required this.serial,
    required this.kind,
    required this.q,
    this.text = '',
    this.letter = '',
    this.marks = '',
    this.optionStart = 0,
    this.optionCount = 0,
    this.continuation = false,
    this.lastOfQuestion = false,
    this.showMarks = true,
    this.spaceBefore = 0,
    this.spaceAfter = 0,
    this.groupKey = '',
    this.serialLabel = '',
    this.boardTag = '',
    this.hideBoardTag = false,
    this.scale = 1,
  });
  final int qIndex;
  final int serial;
  final String kind; // heading|main|cq|options|answer
  final Question q;
  final String text;
  final String letter;
  final String marks;
  final int optionStart;
  final int optionCount;
  final bool continuation;
  final bool lastOfQuestion;
  // CQ নম্বর শুধু paper-এ, sub-question-এর শেষ লাইনে
  // (column-এর ডানদিকে)। Split হলে head-এ নয়, tail-এ।
  final bool showMarks;
  // Tap-spacing: প্রথম block-এর আগে / শেষ block-এর পরে ফাঁক।
  final double spaceBefore;
  final double spaceAfter;
  // উদ্দীপক group-এর block গুলো একই key — pagination-এ
  // পুরো group এক column-এ রাখা হয় (ধরলে)।
  final String groupKey;
  // Standard English paper-এ Q-slot-এর ভেতরের (a)/(b)…;
  // ফাঁকা হলে আগের serial নম্বরই।
  final String serialLabel;
  // Heading-এর ডানদিকে board+year (Q5 Summary: main block
  // নেই বলে board tag heading-এই, marks-এর বাঁয়ে একবার)।
  final String boardTag;
  // Board tag heading-এই গেছে (Q6 Matching whole table):
  // main block-এ টেবিলের পাশে আবার নয়, টেবিল পুরো
  // প্রস্থ পাবে (akter, 2026-12-27-aw)।
  final bool hideBoardTag;
  // ef: column-এর চেয়ে বড় unsplittable block (টেবিল) কেটে
  // না গিয়ে অনুপাতে ছোট হয়ে পুরোটা এক column-এই থাকবে।
  final double scale;

  PaperBlock copyWith(
          {String? kind,
          String? text,
          String? letter,
          String? marks,
          int? optionStart,
          int? optionCount,
          bool? continuation,
          bool? lastOfQuestion,
          bool? showMarks,
          double? spaceBefore,
          double? spaceAfter,
          String? groupKey,
          String? serialLabel,
          String? boardTag,
          bool? hideBoardTag,
          double? scale}) =>
      PaperBlock(
        qIndex: qIndex,
        serial: serial,
        kind: kind ?? this.kind,
        q: q,
        text: text ?? this.text,
        letter: letter ?? this.letter,
        marks: marks ?? this.marks,
        optionStart: optionStart ?? this.optionStart,
        optionCount: optionCount ?? this.optionCount,
        continuation: continuation ?? this.continuation,
        lastOfQuestion: lastOfQuestion ?? this.lastOfQuestion,
        showMarks: showMarks ?? this.showMarks,
        spaceBefore: spaceBefore ?? this.spaceBefore,
        spaceAfter: spaceAfter ?? this.spaceAfter,
        groupKey: groupKey ?? this.groupKey,
        serialLabel: serialLabel ?? this.serialLabel,
        boardTag: boardTag ?? this.boardTag,
        hideBoardTag: hideBoardTag ?? this.hideBoardTag,
        scale: scale ?? this.scale,
      );
}

double _paperBlockHeight(PaperBlock b, PaperFormat f,
    {bool showAnswer = false, bool answerOnly = false}) {
  final double colW = paperColumnInnerWidth(f);
  final TextStyle stemStyle = paperStemStyle(f);
  double h = 0;
  switch (b.kind) {
    case 'heading':
      // Slot heading ("6. Match the parts…") সরু column-এ
      // ২–৩ লাইন হতে পারে — fixed 32 ধরে মাপলে টেবিল
      // column উপচে যেত। Board tag + marks-এর জায়গা
      // বাদ দিয়ে আসল লাইন মাপা হয় (2026-12-27-aw)।
      if (b.marks.isNotEmpty || b.boardTag.isNotEmpty) {
        double reserve = 0;
        if (b.marks.isNotEmpty) reserve += 34;
        if (b.boardTag.isNotEmpty) reserve += b.boardTag.length * 7.5 + 10;
        h = paperBlockHeadingTopPad +
            paperBlockHeadingBottomPad +
            paperTextHeight(
                b.text,
                TextStyle(
                    fontSize: f.fontSize,
                    fontWeight: FontWeight.w800,
                    height: f.lineHeight,
                    fontFamily: 'LiberationSerif',
                    fontFamilyFallback: const <String>['SolaimanLipi']),
                math.max(80, colW - reserve));
      } else {
        // Widget: block heading padding + (font+1) লাইন।
        h = paperBlockHeadingTopPad +
            paperBlockHeadingBottomPad +
            (f.fontSize + 1) * f.lineHeight;
      }
    case 'main':
      double stemW = colW - 34;
      if (!b.continuation && !b.hideBoardTag) {
        final String tag = paperSourceTag(b.q, f);
        if (tag.isNotEmpty) {
          final TextPainter tp = TextPainter(
            text: TextSpan(
                text: tag,
                style: const TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.25,
                    color: Colors.black54,
                    fontFamily: 'LiberationSerif',
                    fontFamilyFallback: <String>['SolaimanLipi'])),
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.noScaling,
          )..layout();
          if (tp.width <= colW * 0.30) {
            stemW -= tp.width + 10;
          } else {
            h += 15;
          }
          tp.dispose();
        }
      }
      final bool shortMarks = b.q.type == 'short' &&
          !answerOnly &&
          !hideHeaderMarksForChapter(b.q.chapter, subject: b.q.subject);
      h += paperTextHeight(b.text, stemStyle, shortMarks ? stemW - 28 : stemW);
    // eh: figure আলাদা 'figure' block-এ (নিজের heightসহ)
    // — main-এ reserve থাকলে দ্বিগুণ ফাঁক হতো।
    case 'cq':
      h = paperCqTopPad +
          paperTextHeight(b.continuation ? b.text : '${b.letter}. ${b.text}',
              stemStyle, colW - 34 - 28);
    case 'options':
      final bool roman = paperOptionsAreRoman(b.q.subject);
      final List<String> opts =
          paperCleanOptions(b.q.options, showAnswer: showAnswer);
      final double optW = paperOptionWidthFor(b.q.options, f,
          showAnswer: showAnswer, subject: b.q.subject);
      final int perRow = paperOptionsPerRowFor(b.q.options, f,
          showAnswer: showAnswer, subject: b.q.subject);
      final TextStyle smallStyle = paperOptionStyle(f);
      h = b.continuation ? paperOptionsContinuationTopPad : paperOptionsTopPad;
      for (int r = 0; r < b.optionCount; r += perRow) {
        double rowH = 0;
        for (int j = r; j < math.min(r + perRow, b.optionCount); j++) {
          final int idx = b.optionStart + j;
          if (idx < 0 || idx >= opts.length) continue;
          rowH = math.max(
              rowH,
              math.max(
                  roman
                      ? (f.fontSize - 1) * f.lineHeight
                      : paperOptionCircleSize(f),
                  paperTextHeight(
                      opts[idx],
                      smallStyle,
                      optW -
                          paperOptionLabelWidth(f, roman: roman) -
                          paperOptionLabelGap)));
        }
        h += rowH + (r > 0 ? 4 : 0);
      }
    case 'answer':
      h = paperAnswerTopPad + paperAnswerTextHeight(b.text, f, colW - 34);
    case 'stimulus':
      h = paperStimulusTopPad +
          paperStimulusBottomPad +
          paperTextHeight(b.text, stemStyle, colW);
    case 'figure':
      h = paperFigureReserveHeight(b.text, f, compact: b.q.type == 'mcq');
  }
  if (b.lastOfQuestion) h += paperQuestionBottomPad;
  return h * 1.03 * b.scale + b.spaceBefore + b.spaceAfter;
}

List<PaperBlock> paperQuestionBlocks(
  Question q,
  int qIndex,
  PaperFormat f, {
  bool showAnswer = false,
  bool answerOnly = false,
  bool heading = false,
  List<double>? spacing,
  String groupKey = '',
  String serialLabel = '',
  String headingText = '',
  String headingMarks = '',
  String headingBoardTag = '',
  bool suppressMain = false,
  bool hideMainBoardTag = false,
  int? serialOverride,
}) {
  final List<PaperBlock> out = <PaperBlock>[];
  final int serial = serialOverride ?? qIndex + 1;
  if (heading) {
    out.add(PaperBlock(
        qIndex: qIndex,
        serial: serial,
        kind: 'heading',
        q: q,
        text: headingText.isEmpty ? q.type : headingText,
        marks: headingMarks,
        groupKey: groupKey,
        boardTag: headingBoardTag));
  }
  String stemNorm = normalizeEnglishStem(q.stem,
      subject: q.subject, chapter: q.chapter, classNo: q.classNo);
  // Slot heading-এ instruction থাকলে stem-এ আবার নয়।
  if (headingText.isNotEmpty) {
    final QuestionInstruction? split = splitQuestionInstruction(stemNorm);
    if (split != null) {
      stemNorm = split.body;
    } else {
      // Duplicate instruction safeguard (2026-12-27-br,
      // Q4 live-এ দুইবার): split চিনতে না পারলেও stem-এর
      // প্রথম instruction বাক্য heading-এর সঙ্গে মিললে বাদ।
      final RegExpMatch? first = RegExp(
              r'^\s*((?:change|fill in|complete|make|use|read|write|match|rearrange|put|answer|choose)[^\n.:]{0,180}[.:])\s+',
              caseSensitive: false)
          .firstMatch(stemNorm);
      if (first != null) {
        String flat(String x) => x.toLowerCase().replaceAll(_eoRe11, ' ');
        final Set<String> headWords = flat(headingText).split(_eoRe21).toSet();
        final List<String> firstWords = flat(first.group(1)!)
            .split(_eoRe21)
            .where((String w) => w.length > 2)
            .toList();
        final int common =
            firstWords.where((String w) => headWords.contains(w)).length;
        if (firstWords.isNotEmpty && common / firstWords.length >= 0.6) {
          stemNorm = stemNorm.substring(first.end).trim();
        }
      }
    }
  }
  final (String clean, List<String> figs) =
      splitFigures(cleanPaperStem(stemNorm, classNo: q.classNo));
  final (String stimulus, List<(String, String, String)> cqParts) =
      q.type == 'cq' && !answerOnly
          ? paperCqParts(splitFigures(paperStemKeepMarks(q)).$1)
          : (clean, const <(String, String, String)>[]);
  // Q6 Matching: heading-এ instruction থাকলে main-এ শুধু
  // টেবিল — split চিনতে না পারলেও instruction দ্বিতীয়বার
  // নয় (akter, 2026-12-27-aw)।
  String mainText = clean;
  // Q7 Rearranging: heading-এ instruction থাকলে main-এ
  // শুধু (a)–(j) item — board instruction ('Put the
  // following parts…') split চিনতে না পারলেও দ্বিতীয়বার
  // নয় (akter, 2026-12-27-ax)।
  if (headingText.toLowerCase().contains('rearrange the following')) {
    final RegExpMatch? tm = _eoRe1.firstMatch(clean);
    if (tm != null && tm.start > 0) {
      mainText = clean.substring(tm.start).trim();
    }
  }
  if (headingText.toLowerCase().contains('match the parts')) {
    final RegExpMatch? tm = RegExp(
            r'(?:^|\n)\s*(?:columns?\s*[-–—:]?\s*[abc]\b|\|)',
            caseSensitive: false)
        .firstMatch(clean);
    if (tm != null && tm.start > 0) {
      mainText = clean.substring(tm.start).trim();
    }
  }
  // Q5 Summary instruction-only হলে main block নয়: heading-এই
  // নম্বর+instruction+marks+board একবার (akter, 2026-12-27-av)।
  if (!suppressMain) {
    out.add(PaperBlock(
        qIndex: qIndex,
        serial: serial,
        kind: 'main',
        q: q,
        text: cqParts.isNotEmpty ? stimulus : mainText,
        groupKey: groupKey,
        serialLabel: serialLabel,
        hideBoardTag: hideMainBoardTag));
  }
  // eh figure block flow path-এ: আগে splitFigures-এ চিত্র
  // বাদ যেত, height reserve থাকলেও paper/PDF-তে চিত্র
  // আসত না। এখন main-এর পরেই নিজের block (column ভাগে
  // পুরোটা একসঙ্গে, ভাঙে না)।
  for (final String fig in figs) {
    out.add(PaperBlock(
        qIndex: qIndex,
        serial: serial,
        kind: 'figure',
        q: q,
        text: fig,
        groupKey: groupKey));
  }
  for (final (String letter, String body, String marks) in cqParts) {
    out.add(PaperBlock(
        qIndex: qIndex,
        serial: serial,
        kind: 'cq',
        q: q,
        text: body,
        letter: letter,
        marks: marks,
        groupKey: groupKey,
        serialLabel: serialLabel));
  }
  if (!answerOnly && q.options.isNotEmpty) {
    out.add(PaperBlock(
        qIndex: qIndex,
        serial: serial,
        kind: 'options',
        q: q,
        optionStart: 0,
        optionCount: q.options.length,
        groupKey: groupKey,
        serialLabel: serialLabel));
  }
  if (showAnswer && (q.answer.isNotEmpty || answerOnly)) {
    // Q7 Rearranging উত্তর শুধু order (arrow রূপে বড়),
    // সাজানো passage নয় — import পথ যাই হোক
    // (akter, 2026-12-27-ax)।
    out.add(PaperBlock(
        qIndex: qIndex,
        serial: serial,
        kind: 'answer',
        q: q,
        text: q.answer.isEmpty
            ? '${tr('উত্তর', 'Answer')}: ${tr('উত্তর নেই', 'No answer')}'
            : formatAnswerSteps(
                '${tr('উত্তর', 'Answer')}: ${displayOptionAnswer(rearrangeOrderOnly(q.chapter, q.stem, q.answer), q.subject)}'),
        groupKey: groupKey));
  }
  if (out.isNotEmpty) {
    out[out.length - 1] = out.last.copyWith(
        lastOfQuestion: true,
        spaceAfter: spacing != null && spacing.length > 1 ? spacing[1] : 0);
    // Heading থাকলে ফাঁক heading-এর আগেই, নইলে প্রশ্নের আগে।
    out[0] = out[0].copyWith(
        spaceBefore: spacing != null && spacing.isNotEmpty ? spacing[0] : 0);
  }
  return out;
}

/// Block-কে [maxHeight]-এর মধ্যে ধরার মতো head + বাকি tail-এ
/// ভাঙে। লাইন ধরে: যত শব্দ ধরে ততটুকু head-এ। এক লাইনও না
/// ধরলে null (পুরো block পরের column-এ যাবে)।
(PaperBlock, PaperBlock)? paperSplitBlock(
    PaperBlock b, double maxHeight, PaperFormat f,
    {bool showAnswer = false, bool answerOnly = false}) {
  if (b.kind == 'options') {
    final int perRow = paperOptionsPerRowFor(b.q.options, f,
        showAnswer: showAnswer, subject: b.q.subject);
    for (int count = b.optionCount - perRow; count >= perRow; count -= perRow) {
      // copyWith: groupKey/serialLabel/space/boardTagসহ সব
      // metadata থাকে (আগে নতুন block-এ হারিয়ে যেত)।
      final PaperBlock head =
          b.copyWith(optionCount: count, lastOfQuestion: false, spaceAfter: 0);
      if (_paperBlockHeight(head, f,
              showAnswer: showAnswer, answerOnly: answerOnly) <=
          maxHeight) {
        final PaperBlock tail = b.copyWith(
            optionStart: b.optionStart + count,
            optionCount: b.optionCount - count,
            continuation: true,
            spaceBefore: 0);
        return (head, tail);
      }
    }
    return null;
  }
  if (b.kind == 'heading' || b.kind == 'figure' || b.text.trim().isEmpty) {
    return null;
  }
  // Pipe টেবিল (Q4 Information Transfer) শব্দ ধরে কাটলে
  // newline ভেঙে flattened/merged cell হতো — পুরো
  // টেবিল একসঙ্গে পরের column-এ যাবে, ভাঙবে না।
  if (parsePipeTable(b.text) != null) return null;
  // Cloze clue box+passage (Q1, 2026-12-27-bc): শব্দ ধরে
  // কাটলে box flatten/passage থেকে আলাদা হতো — পুরো
  // item একসঙ্গে পরের column-এ যাবে, ভাঙবে না।
  if (parseClozeBox(b.text) != null) return null;
  // Matching Column A/B/C টেবিলও (Q6, 2026-12-27-aw):
  // শব্দ ধরে কাটলে row ভেঙে flattened হতো — পুরো
  // টেবিল একসঙ্গে পরের column-এ যাবে।
  if (parseMatchingColumns(b.text) != null) return null;
  // Flow Chart বাক্স (HSC Q2, 2026-12-27-bp): শব্দ ধরে
  // কাটলে বাক্সের সারি ভেঙে যেত — পুরো item একসঙ্গে যাবে।
  if (parseFlowChartBoxes(b.text) != null) return null;
  // Line-aware split: newline কখনো হারাবে না (আগে শব্দ ধরে
  // কেটে join(' ') করায় passage/CQ/answer-step/code-এর
  // লাইন একটানা হয়ে যেত)। আগে পুরো লাইন ধরে কাটা, তারপর
  // জায়গা থাকলে পরের লাইনের শব্দ ধরে বাড়ানো — তবে item
  // লাইন ((a)/(i)/ক.) আর code fence-এর ভেতরের লাইন অক্ষত।
  (PaperBlock, PaperBlock) makeSplit(String headText, String tailText) {
    String head = headText.trim();
    String tail = tailText.trim();
    // Code fence-এর মাঝে কাটা পড়লে head-এ fence বন্ধ,
    // tail-এ আবার খোলা — নইলে দুটোই raw ``` দেখাত।
    if ('```'.allMatches(head).length.isOdd) {
      head = '$head\n```';
      tail = '```\n$tail';
    }
    return (
      b.copyWith(
          text: head, lastOfQuestion: false, showMarks: false, spaceAfter: 0),
      b.copyWith(
          text: tail, continuation: true, serialLabel: ' ', spaceBefore: 0),
    );
  }

  bool fitsText(String headText, String tailText) =>
      _paperBlockHeight(makeSplit(headText, tailText).$1, f,
          showAnswer: showAnswer, answerOnly: answerOnly) <=
      maxHeight;

  // এক লাইনের ভেতরে শব্দ ধরে কাটার সেরা জায়গা (bracket/
  // matrix/gap-pair-এর মাঝে নয়) — [prefix] আগের পুরো
  // লাইনগুলো, [suffix] পরের লাইনগুলো।
  int bestWordCut(String line, String prefix, String suffix) {
    final List<String> words = line.trim().split(_eoRe21);
    if (words.length < 2) return 0;
    final List<int> cuts = <int>[];
    int depth = 0;
    bool inBar = false;
    for (int w = 0; w < words.length - 1; w++) {
      for (final int unit in words[w].codeUnits) {
        final String c = String.fromCharCode(unit);
        if (c == '(' || c == '[' || c == '{') depth++;
        if (c == ')' || c == ']' || c == '}') depth--;
        if (c == '|') inBar = !inBar;
      }
      final bool gapCut = _eoRe29.hasMatch(words[w]) ||
          words[w] == '—' ||
          words[w] == '–' ||
          words[w + 1] == '—' ||
          words[w + 1] == '–';
      if (depth <= 0 && !inBar && !gapCut) cuts.add(w + 1);
    }
    int lo = 0, hi = cuts.length - 1, best = 0;
    while (lo <= hi) {
      final int mid = (lo + hi) ~/ 2;
      final String head = <String>[
        if (prefix.isNotEmpty) prefix,
        words.sublist(0, cuts[mid]).join(' '),
      ].join('\n');
      final String tail = <String>[
        words.sublist(cuts[mid]).join(' '),
        if (suffix.isNotEmpty) suffix,
      ].join('\n');
      if (fitsText(head, tail)) {
        best = cuts[mid];
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    // Summary/passage মাঝ-বাক্যে ভাঙা নয়: কাছাকাছি বাক্য-শেষ
    // থাকলে সেখানেই কাটা।
    for (int w = best - 1; w >= best * 3 ~/ 4 && w >= 1; w--) {
      if (_eoRe5.hasMatch(words[w - 1])) {
        best = w;
        break;
      }
    }
    return best;
  }

  final List<String> lines = b.text.trim().split('\n');
  if (lines.length > 1) {
    // পুরো লাইন ধরে সবচেয়ে বড় head যেটা ধরে (binary search)।
    int lo = 1, hi = lines.length - 1, bestCut = 0;
    while (lo <= hi) {
      final int mid = (lo + hi) ~/ 2;
      if (fitsText(
          lines.sublist(0, mid).join('\n'), lines.sublist(mid).join('\n'))) {
        bestCut = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    if (bestCut == 0) {
      // প্রথম লাইনই ধরে না: ওই লাইনের ভেতরে শব্দ ধরে কাটা,
      // বাকি লাইনগুলো tail-এ হুবহু।
      final int cut = bestWordCut(lines.first, '', lines.sublist(1).join('\n'));
      if (cut == 0) return null;
      final List<String> words = lines.first.trim().split(_eoRe21);
      return makeSplit(
          words.sublist(0, cut).join(' '),
          <String>[words.sublist(cut).join(' '), ...lines.sublist(1)]
              .join('\n'));
    }
    final String headLines = lines.sublist(0, bestCut).join('\n');
    final String nextLine = lines[bestCut];
    final bool itemLine = _eoRe31.hasMatch(nextLine);
    final bool inFence = '```'.allMatches(headLines).length.isOdd;
    if (!itemLine && !inFence && !nextLine.trim().startsWith('```')) {
      final String suffix = lines.sublist(bestCut + 1).join('\n');
      final int cut = bestWordCut(nextLine, headLines, suffix);
      if (cut > 0) {
        final List<String> words = nextLine.trim().split(_eoRe21);
        return makeSplit(
            '$headLines\n${words.sublist(0, cut).join(' ')}',
            <String>[
              words.sublist(cut).join(' '),
              if (suffix.isNotEmpty) suffix
            ].join('\n'));
      }
    }
    return makeSplit(headLines, lines.sublist(bestCut).join('\n'));
  }
  final int cut = bestWordCut(lines.first, '', '');
  if (cut == 0) return null;
  final List<String> words = lines.first.trim().split(_eoRe21);
  return makeSplit(
      words.sublist(0, cut).join(' '), words.sublist(cut).join(' '));
}

/// Pages → columns → blocks। Column ধরে ধরে ভরে।
/// Q5 Summary stem-এর বাকি অংশ (akter, 2026-12-27-av):
/// stem শুধু summary instruction হলে '' (heading-এই সব),
/// instruction-এর পরে বাড়তি নির্দেশ থাকলে সেটুকু, আর
/// stem-এ passage/লম্বা body থাকলে null (আগের মতোই main
/// block-এ body যাবে, কিছু হারাবে না)।
String? paperSummaryRemainder(Question q) {
  final String s = cleanPaperStem(
          normalizeEnglishStem(q.stem,
              subject: q.subject, chapter: q.chapter, classNo: q.classNo),
          classNo: q.classNo)
      .trim();
  if (s.isEmpty) return '';
  if (s.length > 220) return null;
  final List<String> sentences = _eoRe10
      .allMatches(s)
      .map((RegExpMatch m) => m.group(0)!.trim())
      .where((String e) => e.isNotEmpty)
      .toList();
  if (sentences.isEmpty || !sentences.first.toLowerCase().contains('summar')) {
    return null;
  }
  return sentences.skip(1).join(' ').trim();
}

List<List<List<PaperBlock>>> paperFlowPaginate(
    List<Question> questionsIn, PaperFormat format,
    {bool withAnswers = false,
    bool answerOnly = false,
    double headerHeight = 0,
    bool hasFooter = false,
    bool boardPaper = false,
    Map<String, List<double>> spacing = const <String, List<double>>{}}) {
  final List<Question> dedupedRaw =
      paperNormalizeLegacyPoemStory(paperDedupePassages(questionsIn));
  final Set<String> _gapSeen = <String>{};
  final List<Question> deduped = <Question>[
    for (final Question q in dedupedRaw)
      if (!((paperSlotFor(q)?.label.contains('Gap') ?? false) ||
              (paperSlotFor(q)?.wholeTable ?? false) ||
              // Q7 Rearranging পুরো একটাই প্রশ্ন — একই stem
              // দুবার select হলে paper-এ একবারই (2026-12-27-ax)।
              (paperSlotFor(q)?.label.contains('Rearrang') ?? false)) ||
          _gapSeen.add(q.stem.trim()))
        q,
  ];
  // উদ্দীপক group (akter, ২০২৬-১২-২৫): উদ্দীপক একবার,
  // সব linked MCQ একসঙ্গে, heading-এ আসল নম্বর।
  final List<Object> items = groupStimulusItems(deduped);
  final List<Question> questions = <Question>[
    for (final Object item in items)
      if (item is StimulusMcqGroup) ...item.questions else item as Question,
  ];
  final int cols = format.columns.clamp(1, 4);
  final bool mixedTypes = questions
          .where((Question q) => q.type != 'passage')
          .map((Question q) => q.type)
          .toSet()
          .length >
      1;
  final List<PaperBlock> blocks = <PaperBlock>[];
  String prevType = '';
  String prevSlot = '';
  String prevSection = '';
  final Map<String, int> slotCounts = <String, int>{};
  for (final Question q in questions) {
    final EnglishPatternSlot? slot = paperSlotFor(q);
    if (slot != null)
      slotCounts[slot.countKey] = (slotCounts[slot.countKey] ?? 0) + 1;
  }
  int qi = 0;
  int mainSerial = 1;
  // dv: board paper-এ প্রতি section-এর নিজের নম্বর —
  // CQ ১,২,… তারপর MCQ আবার ১,২,…৩০। আগে একটানা
  // নম্বরে MCQ ২ থেকে শুরু হতো (akter-এর PDF)।
  final Map<String, int> typeSerial = <String, int>{};
  int nextTypeSerial(String type) =>
      typeSerial[type] = (typeSerial[type] ?? 0) + 1;
  void addSectionHeading(Question q, String section) {
    if (section.isEmpty || section == prevSection) return;
    prevSection = section;
    // SSC Eng1 Part A/B (2026-12-27-bq): মাঝখানে Part,
    // ডানদিকে Marks—70/30 একবার।
    // Section marks আসল selected slot থেকে (incomplete-এ
    // hardcoded 70/30 নয়, bx)।
    final Map<String, int> secSeen = <String, int>{};
    double secTotal = 0;
    for (final Question e in questions) {
      if (e.type == 'passage') continue;
      final EnglishPatternSlot? es = paperSlotFor(e);
      if (es == null || es.section != section) continue;
      final int seen = secSeen[es.countKey] ?? 0;
      secSeen[es.countKey] = seen + 1;
      if (seen < es.effectiveAnswerCount) secTotal += es.perItemMarks;
    }
    final String secMarks =
        secTotal > 0 ? 'Marks—${englishMarksText(secTotal)}' : '';
    blocks.add(PaperBlock(
        qIndex: qi,
        serial: qi + 1,
        kind: 'heading',
        q: q,
        text: section,
        marks: secMarks));
  }

  final Map<String, int> slotSeen = <String, int>{};
  for (final Object item in items) {
    if (item is StimulusMcqGroup) {
      final String gk = 'stim-${item.questions.first.id}';
      final List<int> numbers = boardPaper
          ? <int>[
              for (int k = 0; k < item.questions.length; k++)
                (typeSerial[item.questions[k].type] ?? 0) + k + 1,
            ]
          : <int>[
              for (int k = 0; k < item.questions.length; k++) qi + k + 1,
            ];
      if (!answerOnly) {
        final (String stimClean, List<String> stimFigs) = splitFigures(
            cleanPaperStem(item.stimulus,
                classNo: item.questions.first.classNo));
        blocks.add(PaperBlock(
          qIndex: qi,
          serial: qi + 1,
          kind: 'stimulus',
          q: item.questions.first,
          text: '${stimulusHeading(numbers, english: isEn)}\n$stimClean',
          groupKey: gk,
        ));
        for (final String fig in stimFigs) {
          blocks.add(PaperBlock(
            qIndex: qi,
            serial: qi + 1,
            kind: 'figure',
            q: item.questions.first,
            text: fig,
            groupKey: gk,
          ));
        }
      }
      for (int k = 0; k < item.questions.length; k++) {
        final Question gq =
            item.questions[k].copyWith(stem: item.questionTexts[k]);
        final bool gHead = (mixedTypes || boardPaper) && gq.type != prevType;
        blocks.addAll(paperQuestionBlocks(gq, qi, format,
            showAnswer: withAnswers,
            answerOnly: answerOnly,
            heading: gHead,
            headingText:
                boardPaper && gHead ? paperSectionHeading(gq.type) : '',
            // কারিগরি: CQ/MCQ section heading-এ সাধারণ
            // বোর্ডের ৭০/৩০ নয় (বর্ণনামূলক বিভাগভিত্তিক
            // paper, section নম্বর যাচাই ছাড়া বসবে না)।
            headingMarks: boardPaper && gHead && !isKarigariSubject(gq.subject)
                ? numStr(gq.type == 'cq'
                    ? boardPaperPattern(gq.classNo, gq.subject).cqMarks
                    : boardPaperPattern(gq.classNo, gq.subject).mcqMarks)
                : '',
            serialOverride: boardPaper ? nextTypeSerial(gq.type) : null,
            spacing: spacing[item.questions[k].id],
            groupKey: gk));
        prevType = gq.type;
        qi++;
      }
    } else if ((item as Question).type == 'passage') {
      // Passage block: নম্বর/marks নেই, শুধু নির্দেশনা + passage।
      // উত্তরমালায় (answerOnly) passage আবার ছাপা নয়।
      if (!answerOnly) {
        // Passage-এর আগেই Part/Reading heading (sample মতো)।
        EnglishPatternSlot? firstSlot;
        for (final Question r in questions) {
          // Block নিজের passageId-ও নিজের id — নিজেকে first
          // ধরলে slot null হয়ে poem text ছেপে যেত।
          if (r.type != 'passage' && r.passageId == item.id) {
            firstSlot = paperSlotFor(r);
            if (firstSlot != null) {
              addSectionHeading(item, firstSlot.section);
            }
            break;
          }
        }
        // Q8 Poems/Q9 Stories: poem/story text paper-এ নয়,
        // শুধু প্রশ্ন (board format, 2026-12-27-bq)।
        final bool poemStory = firstSlot != null &&
            item.classNo == 9 &&
            (firstSlot.q == 'Q8' || firstSlot.q == 'Q9') &&
            firstSlot.section.startsWith('Part A');
        if (!poemStory) {
          // Seen/Unseen instruction passage-এর আগে একবার:
          // Seen শুধু Q1+Q2 (Q3 নিজের text), Unseen Q4+Q5।
          final String passageInstruction = firstSlot == null
              ? ''
              : item.classNo >= 6 &&
                      item.classNo <= 8 &&
                      <String>['Q1', 'Q2', 'Q3', 'Q4'].contains(firstSlot.q)
                  ? 'Read the passage carefully and answer the questions no. 1, 2, 3 and 4.'
                  : item.classNo >= 6 &&
                          item.classNo <= 8 &&
                          <String>['Q5', 'Q6', 'Q7'].contains(firstSlot.q)
                      ? 'Read the passage carefully and answer the questions no. 5, 6 and 7.'
                      : item.classNo == 11 && firstSlot.q == 'Q1'
                          ? '1. Read the following passage and answer the questions no. A and B:'
                          : item.classNo == 9 &&
                                  (firstSlot.q == 'Q1' || firstSlot.q == 'Q2')
                              ? 'Read the passage carefully and answer the questions no. 1 and 2.'
                              : item.classNo == 9 &&
                                      (firstSlot.q == 'Q4' ||
                                          firstSlot.q == 'Q5')
                                  ? 'Read the passage carefully and answer the questions no. 4 and 5.'
                                  : '';
          if (passageInstruction.isNotEmpty &&
              firstSlot!.section.startsWith('Part A')) {
            blocks.add(PaperBlock(
              qIndex: qi,
              serial: qi + 1,
              kind: 'heading',
              q: item,
              text: passageInstruction,
            ));
          }
          final (String passClean, List<String> passFigs) =
              splitFigures(cleanPaperStem(item.stem, classNo: item.classNo));
          blocks.add(PaperBlock(
            qIndex: qi,
            serial: qi + 1,
            kind: 'stimulus',
            q: item,
            text: passClean,
          ));
          for (final String fig in passFigs) {
            blocks.add(PaperBlock(
              qIndex: qi,
              serial: qi + 1,
              kind: 'figure',
              q: item,
              text: fig,
            ));
          }
        }
      }
    } else {
      Question q = item as Question;
      final EnglishPatternSlot? slot = paperSlotFor(q);
      String serialLabel = '';
      bool heading =
          (mixedTypes || boardPaper) && q.type != prevType && slot == null;
      String headingText = '';
      String headingMarks = '';
      String headingBoardTag = '';
      bool suppressMain = false;
      bool hideMainBoardTag = false;
      String groupKey = '';
      if (slot != null) {
        addSectionHeading(q, slot.section);
        final int seen = slotSeen[slot.countKey] ?? 0;
        slotSeen[slot.countKey] = seen + 1;
        // Main number heading-এ একবারই, sub-item (a)(b)(c)…;
        // পুরো টেবিল/একটাই প্রশ্ন (Q6 Matching) হলে main-এ
        // আবার একই নম্বর নয় (akter, 2026-12-27-aw)।
        serialLabel = slot.count > 1 ? slot.subLabel(seen) : ' ';
        // Q7 Rearranging-ও পুরো একটাই item (Q6 Matching-এর
        // মতো): board+year heading-এর ডানদিকে একবার
        // (marks-এর বাঁয়ে), (a) লাইনের পাশে চেপে নয়;
        // heading+item এক column-এ (akter, 2026-12-27-ax)।
        final bool wholeItem =
            slot.wholeTable || slot.label.contains('Rearrang');
        if (slot.key != prevSlot) {
          heading = true;
          // SSC Eng2 Q10–Q12 (2026-12-27-br): board-এ
          // numbered prompt-টাই heading (lead + Write a
          // paragraph / Suppose… application / composition),
          // generic instruction + একই prompt আবার নয়।
          final bool promptHeading = slot.section == 'Part B—Composition' ||
              slot.section == 'Part B—Guided Writing' ||
              slot.section == 'Part B—Writing';
          // Board pattern-এ main number slot-এর Q নম্বরই
          // (HSC Q1 A+B দুটো slot-ই 1, তারপর Q2…Q11;
          // আগে sequential-এ সব সরে যেত, 2026-12-27-bs)।
          final int headingNo = slot.section.startsWith('Part ')
              ? (int.tryParse(slot.q.substring(1)) ?? mainSerial)
              : mainSerial;
          headingText = promptHeading
              ? '$headingNo. ${cleanPaperStem(normalizeEnglishStem(q.stem, subject: q.subject, chapter: q.chapter, classNo: q.classNo), classNo: q.classNo)}'
              : slot.instruction.startsWith('A. ') ||
                      slot.instruction.startsWith('B. ')
                  ? slot.instruction
                  : '$headingNo. ${slot.instruction.trim().isEmpty ? slot.label : slot.instruction}';
          if (promptHeading) suppressMain = true;
          final int slotReal = slotCounts[slot.countKey] ?? 1;
          headingMarks = slotReal >= slot.count
              ? slot.marksText
              : englishMarksText(slot.perItemMarks *
                  (slotReal < slot.effectiveAnswerCount
                      ? slotReal
                      : slot.effectiveAnswerCount));
          mainSerial++;
          if (wholeItem || slot.section.startsWith('Part ')) {
            // Whole table (Q6 Matching/Q4) + SSC Eng1 সব slot:
            // board+year heading-এর ডানদিকে একবার (marks-এর
            // বাঁয়ে), প্রতি sub-item-এ নয়; toggle বন্ধ হলে
            // paperSourceTag ফাঁকা (2026-12-27-bq)।
            headingBoardTag = paperSourceTag(q, format);
            hideMainBoardTag = headingBoardTag.isNotEmpty;
          }
        }
        if (slot.section.startsWith('Part ')) {
          hideMainBoardTag = true;
        }
        if (wholeItem) {
          // Heading + পুরো টেবিল (+উত্তর) এক column-এই
          // থাকবে ধরলে — heading নিচে ঝুলে টেবিল পরের
          // column-এ যাবে না।
          groupKey = 'whole-${q.id}-$qi';
        }
        prevSlot = slot.key;
        if (slot.label.contains('Summary')) {
          // Q5 Summary (akter, 2026-12-27-av): instruction
          // heading-এ একবারই — main block-এ আবার instruction
          // + একই নম্বর নয়। Instruction-only হলে board+year
          // heading-এর ডানদিকে (marks-এর বাঁয়ে) একবার;
          // বাড়তি নির্দেশ থাকলে সেটুকুই main-এ, নম্বর ছাড়া,
          // board tag main-এর ডানদিকে আগের মতোই।
          final String? remainder = paperSummaryRemainder(q);
          if (remainder != null && remainder.isEmpty && heading) {
            suppressMain = true;
            headingBoardTag = paperSourceTag(q, format);
          } else if (remainder != null && remainder.isNotEmpty) {
            q = q.copyWith(stem: remainder);
            serialLabel = ' ';
          } else if (remainder != null && remainder.isEmpty) {
            // দ্বিতীয় Summary (heading আর নয়): প্রশ্নটা
            // হারাবে না, শুধু duplicate নম্বরটা নয়।
            serialLabel = ' ';
          }
        }
      }
      if (boardPaper && heading && slot == null) {
        headingText = paperSectionHeading(q.type);
        if (!isKarigariSubject(q.subject)) {
          final pat = boardPaperPattern(q.classNo, q.subject);
          headingMarks = numStr(q.type == 'cq' ? pat.cqMarks : pat.mcqMarks);
        }
      }
      blocks.addAll(paperQuestionBlocks(q, qi, format,
          showAnswer: withAnswers,
          answerOnly: answerOnly,
          heading: heading,
          headingText: headingText,
          headingMarks: headingMarks,
          headingBoardTag: headingBoardTag,
          suppressMain: suppressMain,
          hideMainBoardTag: hideMainBoardTag,
          groupKey: groupKey,
          serialLabel: serialLabel,
          serialOverride: slot != null
              ? mainSerial - 1
              : boardPaper
                  ? nextTypeSerial(q.type)
                  : mainSerial,
          spacing: spacing[q.id]));
      if (slot == null) mainSerial++;
      prevType = q.type;
      qi++;
    }
  }
  final List<List<List<PaperBlock>>> pages = <List<List<PaperBlock>>>[];
  List<List<PaperBlock>> page = <List<PaperBlock>>[];
  List<PaperBlock> column = <PaperBlock>[];
  double used = 0;
  double usable() => paperUsableHeight(format,
      firstPage: pages.isEmpty,
      headerHeight: headerHeight,
      hasFooter: hasFooter);
  void nextColumn() {
    page.add(column);
    column = <PaperBlock>[];
    used = 0;
    if (page.length >= cols) {
      pages.add(page);
      page = <List<PaperBlock>>[];
    }
  }

  int bi = 0;
  PaperBlock? pending;
  while (pending != null || bi < blocks.length) {
    final PaperBlock b = pending ?? blocks[bi++];
    pending = null;
    // উদ্দীপক group পুরোটা এক column-এ ধরলে ভাঙা যাবে না:
    // বাকি জায়গায় না ধরলে পুরো group পরের column-এ।
    if (b.groupKey.isNotEmpty &&
        !b.continuation &&
        column.isNotEmpty &&
        (column.isEmpty || column.last.groupKey != b.groupKey)) {
      double groupH = _paperBlockHeight(b, format,
          showAnswer: withAnswers, answerOnly: answerOnly);
      for (int j = bi;
          j < blocks.length && blocks[j].groupKey == b.groupKey;
          j++) {
        groupH += _paperBlockHeight(blocks[j], format,
            showAnswer: withAnswers, answerOnly: answerOnly);
      }
      // অর্ধেকের বেশি column ফাঁকা রেখে group ঠেলা নয়
      // (2026-12-28-bv half-blank page): বাকি জায়গা
      // usable-এর ৩৫%-এর কম হলেই পুরো group পরের column-এ,
      // নইলে এখানেই শুরু হয়ে ভাঙবে।
      if (groupH <= usable() &&
          used + groupH > usable() &&
          usable() - used < usable() * 0.35) {
        pending = b;
        nextColumn();
        continue;
      }
    }
    final double h = _paperBlockHeight(b, format,
        showAnswer: withAnswers, answerOnly: answerOnly);
    final double limit = usable();
    // Heading orphan নয় (2026-12-27-br): Part/section
    // heading column-এর নিচে একা ঝুলবে না — পরের block-এর
    // অন্তত কিছুটা জায়গা না থাকলে heading পরের column-এ।
    if (b.kind == 'heading' && column.isNotEmpty && bi < blocks.length) {
      final double nextH = _paperBlockHeight(blocks[bi], format,
          showAnswer: withAnswers, answerOnly: answerOnly);
      final double need = h + (nextH < 90 ? nextH : 90);
      if (used + need > limit) {
        pending = b;
        nextColumn();
        continue;
      }
    }
    if (used + h <= limit || column.isEmpty && h <= limit) {
      // Heading একা column-এর নিচে ঝুলবে না।
      column.add(b);
      used += h;
      continue;
    }
    if (column.isEmpty) {
      // এক column-এর চেয়েও বড় block: লাইন ধরে ভেঙে ভরো।
      final (PaperBlock, PaperBlock)? split = paperSplitBlock(b, limit, format,
          showAnswer: withAnswers, answerOnly: answerOnly);
      if (split == null) {
        // ef: এক column-এর চেয়েও বড় unsplittable block আগে
        // overflow হয়ে কেটে যেত — এখন scale-down করে পুরোটা
        // এই column-এই (পরের প্রশ্ন পরের column থেকে)।
        column.add(b.copyWith(scale: (limit / h).clamp(0.05, 1.0)));
        used = limit;
        nextColumn();
      } else {
        column.add(split.$1);
        used += _paperBlockHeight(split.$1, format,
            showAnswer: withAnswers, answerOnly: answerOnly);
        pending = split.$2;
        nextColumn();
      }
      continue;
    }
    // বাকি জায়গায় যতটুকু ধরে ততটুকু এই column-এই থাকবে।
    final double remaining = limit - used;
    final (PaperBlock, PaperBlock)? split = b.kind == 'heading'
        ? null
        : paperSplitBlock(b, remaining, format,
            showAnswer: withAnswers, answerOnly: answerOnly);
    if (split != null) {
      column.add(split.$1);
      pending = split.$2;
    } else {
      pending = b;
    }
    nextColumn();
  }
  if (column.isNotEmpty || page.isNotEmpty || pages.isEmpty) {
    page.add(column);
    while (page.length < cols) {
      page.add(<PaperBlock>[]);
    }
    pages.add(page);
  }
  // পুরো ফাঁকা শেষ page নয় (2026-12-27-br)।
  while (
      pages.length > 1 && pages.last.every((List<PaperBlock> c) => c.isEmpty)) {
    pages.removeLast();
  }
  return pages;
}

Widget paperBlockWidget(PaperBlock b, PaperFormat f,
    {bool answerOnly = false, bool showAnswer = false}) {
  const double serialW = 34;
  final TextStyle stemStyle = paperStemStyle(f);
  final TextStyle marksStyle = TextStyle(
    fontSize: f.fontSize,
    color: Colors.black,
    height: f.lineHeight,
    fontFamily: 'LiberationSerif',
    fontFamilyFallback: const <String>['SolaimanLipi'],
  );
  Widget justified(String text, {TextStyle? style}) => MathText(text,
      style: style ?? stemStyle,
      textAlign: TextAlign.justify,
      exactStyle: true,
      mathMaxWidth: paperColumnInnerWidth(f) - 62,
      compactFigure: b.q.type == 'mcq');
  final Widget inner = switch (b.kind) {
    'heading' => Padding(
        padding: const EdgeInsets.only(
            top: paperBlockHeadingTopPad, bottom: paperBlockHeadingBottomPad),
        // Slot heading '4. Complete the table…' রূপে আসে,
        // 'Q' দিয়ে শুরু নয় — আগে marks ডানদিকে দেখাতই না
        // (Q4 marks box missing)। Marks থাকলেই Row।
        child: b.text.startsWith('Part A') || b.text.startsWith('Part B')
            ? Stack(
                children: <Widget>[
                  Center(
                    child: Text(b.text,
                        style: TextStyle(
                          fontSize: f.fontSize + 1,
                          height: f.lineHeight,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                          fontFamily: 'LiberationSerif',
                          fontFamilyFallback: const <String>['SolaimanLipi'],
                        )),
                  ),
                  if (b.marks.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(b.marks, style: marksStyle),
                    ),
                ],
              )
            : b.marks.isNotEmpty ||
                    b.boardTag.isNotEmpty ||
                    b.text.startsWith('Q')
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(b.text,
                            style: TextStyle(
                              fontSize: f.fontSize,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                              fontFamily: 'LiberationSerif',
                              fontFamilyFallback: const <String>[
                                'SolaimanLipi'
                              ],
                            )),
                      ),
                      // Q5 Summary: board+year ডানদিকে একবার,
                      // marks তারও ডানদিকে (একদম শেষে)।
                      if (b.boardTag.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 10, top: 3),
                          child: Text(b.boardTag,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                  fontSize: 11,
                                  letterSpacing: 0.25,
                                  color: Colors.black54,
                                  fontFamily: 'LiberationSerif',
                                  fontFamilyFallback: <String>[
                                    'SolaimanLipi'
                                  ])),
                        ),
                      if (b.marks.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Text(b.marks,
                              textAlign: TextAlign.right, style: marksStyle),
                        ),
                    ],
                  )
                : Text(
                    paperSectionHeading(b.text).isEmpty
                        ? b.text
                        : paperSectionHeading(b.text),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: f.fontSize + 1,
                      height: f.lineHeight,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                      fontFamily: 'LiberationSerif',
                      fontFamilyFallback: const <String>['SolaimanLipi'],
                    ),
                  ),
      ),
    'cq' => Padding(
        padding: const EdgeInsets.only(left: serialW, top: paperCqTopPad),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
                child: justified(
                    b.continuation ? b.text : '${b.letter}. ${b.text}')),
            SizedBox(
              width: 28,
              child: !b.showMarks
                  ? null
                  : Text(b.marks,
                      textAlign: TextAlign.right, style: marksStyle),
            ),
          ],
        ),
      ),
    'options' => Padding(
        padding: EdgeInsets.only(
            left: serialW,
            top: b.continuation
                ? paperOptionsContinuationTopPad
                : paperOptionsTopPad),
        child: Wrap(
          spacing: 14,
          runSpacing: 4,
          children: List<Widget>.generate(b.optionCount, (int j) {
            final int idx = b.optionStart + j;
            final List<String> letters = optionLettersForSubject(b.q.subject);
            final double optW = paperOptionWidthFor(b.q.options, f,
                showAnswer: showAnswer, subject: b.q.subject);
            return SizedBox(
              width: optW,
              child: paperOptionWidget(
                  idx < letters.length ? letters[idx] : numStr(idx + 1),
                  idx >= 0 && idx < b.q.options.length ? b.q.options[idx] : '',
                  f,
                  width: optW,
                  showAnswer: showAnswer,
                  compactFigure: b.q.type == 'mcq'),
            );
          }),
        ),
      ),
    'stimulus' => Padding(
        padding: const EdgeInsets.only(
            top: paperStimulusTopPad, bottom: paperStimulusBottomPad),
        // Passage normal, bold নয় (SSC Eng1 board preview);
        // justified আগের মতোই।
        child: justified(b.text,
            style: stemStyle.copyWith(
                fontWeight: b.q.subject.toLowerCase().contains('english')
                    ? paperNormalWeight
                    : FontWeight.w600)),
      ),
    'figure' => Padding(
        padding: const EdgeInsets.only(left: serialW),
        child: QuestionFigure(b.text,
            ink: Colors.black, compact: b.q.type == 'mcq'),
      ),
    'answer' => Padding(
        padding: const EdgeInsets.only(top: paperAnswerTopPad, left: serialW),
        child: MathText(b.text,
            style: paperAnswerStyleFor(b.text, f),
            textAlign: TextAlign.justify,
            exactStyle: true,
            answerSteps: true,
            mathMaxWidth: paperColumnInnerWidth(f) - 34,
            compactFigure: b.q.type == 'mcq'),
      ),
    _ => LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
        final String tag =
            b.continuation || b.hideBoardTag ? '' : paperSourceTag(b.q, f);
        final TextStyle tagStyle = const TextStyle(
            fontSize: 11,
            letterSpacing: 0.25,
            color: Colors.black54,
            fontFamily: 'LiberationSerif',
            fontFamilyFallback: <String>['SolaimanLipi']);
        final TextPainter tp = TextPainter(
          text: TextSpan(text: tag, style: tagStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final bool tagFits =
            tag.isNotEmpty && tp.width <= paperColumnInnerWidth(f) * 0.30;
        final Widget row = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: serialW,
              child: b.continuation
                  ? null
                  : Text(
                      b.serialLabel.isEmpty
                          ? '${numStr(b.serial)}.'
                          : b.serialLabel,
                      style: TextStyle(
                        fontSize: f.fontSize,
                        color: Colors.black,
                        height: f.lineHeight,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'LiberationSerif',
                        fontFamilyFallback: const <String>['SolaimanLipi'],
                      )),
            ),
            Expanded(child: justified(b.text)),
            if (b.q.type == 'short' &&
                !hideHeaderMarksForChapter(b.q.chapter, subject: b.q.subject) &&
                paperStandardSlot(b.q) == null &&
                !answerOnly &&
                !b.continuation)
              SizedBox(
                width: 28,
                child: Text(numStr(2),
                    textAlign: TextAlign.right, style: marksStyle),
              ),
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
  };
  Widget shown = inner;
  if (b.scale < 1) {
    final double colW = paperColumnInnerWidth(f);
    final double naturalH =
        _paperBlockHeight(b.copyWith(scale: 1), f, answerOnly: answerOnly);
    shown = SizedBox(
      width: colW,
      height: naturalH * b.scale,
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: colW,
        maxWidth: colW,
        minHeight: 0,
        maxHeight: double.infinity,
        child: Transform.scale(
          scale: b.scale,
          alignment: Alignment.topLeft,
          child: SizedBox(width: colW, child: inner),
        ),
      ),
    );
  }
  return Padding(
    padding: EdgeInsets.only(
        top: b.spaceBefore,
        bottom: (b.lastOfQuestion ? paperQuestionBottomPad : 0) + b.spaceAfter),
    child: shown,
  );
}

/// Flow page body: column ধরে ভরা block, মাঝে দাগ।
Widget paperFlowPageBody({
  required List<List<PaperBlock>> columns,
  required PaperFormat f,
  bool answerOnly = false,
  bool showAnswer = false,
  double? bodyHeight,
  void Function(PaperBlock)? onBlockTap,
}) {
  final List<Widget> children = <Widget>[];
  for (int c = 0; c < columns.length; c++) {
    children.add(Expanded(
        child: Container(
      padding: EdgeInsets.only(
          left: c == 0 ? 0 : 5.5, right: c == columns.length - 1 ? 0 : 5.5),
      decoration: f.columnLine && c < columns.length - 1
          ? const BoxDecoration(
              border:
                  Border(right: BorderSide(color: Color(0xFF9E9E9E), width: 1)))
          : null,
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final PaperBlock b in columns[c])
              if (onBlockTap == null)
                paperBlockWidget(b, f,
                    answerOnly: answerOnly, showAnswer: showAnswer)
              else
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onBlockTap(b),
                  child: paperBlockWidget(b, f,
                      answerOnly: answerOnly, showAnswer: showAnswer),
                ),
          ]),
    )));
  }
  final Widget row = Row(
    crossAxisAlignment: bodyHeight == null
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.stretch,
    children: children,
  );
  return bodyHeight == null ? row : SizedBox(height: bodyHeight, child: row);
}

/// Slot marks-সহ মোট পূর্ণমান (set page + header একই হিসাব)।
double paperTotalMarks(List<Question> questionsIn,
    [Map<String, int> fallback = const <String, int>{}]) {
  final List<Question> questions = paperNormalizeLegacyPoemStory(questionsIn);
  double total = 0;
  final Map<String, int> seenCount = <String, int>{};
  final Set<String> gapStems = <String>{};
  for (final Question e in questions) {
    if (e.type == 'passage') continue;
    final EnglishPatternSlot? slot = paperSlotFor(e);
    if (slot != null) {
      // ef: Gap-এর মতো Matching/Rearranging duplicate-ও একবারই
      // — আগে পূর্ণমান দ্বিগুণ হতো (paperFlowPaginate-এর dedupe-ই)।
      if (slot.label.contains('Gap') ||
          slot.wholeTable ||
          slot.label.contains('Rearrang')) {
        final String key = e.stem.trim();
        if (!gapStems.add(key)) continue;
      }
      final int seen = seenCount[slot.countKey] ?? 0;
      seenCount[slot.countKey] = seen + 1;
      final int cap = slot.effectiveAnswerCount;
      if (seen < cap) total += slot.perItemMarks;
    } else {
      // eo: negative fallback-এ পূর্ণমান কমে যেত।
      total += (fallback[e.type] ?? 0) < 0
          ? 0
          : fallback[e.type] ??
              (e.type == 'cq'
                  ? 10
                  : e.type == 'short' || e.type == 'textbook'
                      ? 2
                      : 1);
    }
  }
  return total;
}

/// eo: header-এর কোন লাইন set থেকে automatic, কোনটা user-এর
/// নিজের লেখা (persist) — এক জায়গা থেকে সব surface নেয়।
/// Automatic: structure/model, বিষয়, শ্রেণি, সময়, পূর্ণমান —
/// প্রতি set-এ প্রশ্ন থেকে হিসাব, আগের set-এর সেভ করা মান
/// কখনো পরের set-এ আসবে না (edit-এ বদলালে শুধু ওই paper-এর
/// জন্যই)। Persist: প্রতিষ্ঠানের নাম, পরীক্ষার নাম (মডেল
/// টেস্ট ইত্যাদি), তারিখ, নির্দেশনা, footer — বিষয়-ছাড়া
/// normal লেখা user যা লিখবে পরেরবার আগেরটাই থাকবে।
/// লাইন দেখানো/লুকানোর বাছাই সব লাইনের জন্যই persist হয়।
const Set<String> paperHeaderAutoKeys = <String>{
  'structure',
  'subject',
  'classLine',
  'time',
  'marks',
};

bool paperHeaderIsAuto(String key) => paperHeaderAutoKeys.contains(key);

/// eo: header সংখ্যা — 12.5000000001 জাতীয় float ছাপ নয়;
/// বাংলা UI-তে দশমিক সংখ্যাও বাংলায়।
String _paperHeaderNum(double value) {
  String out = value == value.roundToDouble()
      ? numStr(value.toInt())
      : value.toStringAsFixed(2).replaceAll(_eoMarksTrimRe, '');
  if (!isEn) {
    const String bn = '০১২৩৪৫৬৭৮৯';
    out = out.split('').map((String c) {
      final int d = c.codeUnitAt(0) - 48;
      return d >= 0 && d <= 9 ? bn[d] : c;
    }).join();
  }
  return out;
}

String _paperHeaderTimeText(int minutes) {
  if (minutes < 60) {
    return tr('সময়: ${numStr(minutes)} মিনিট', 'Time: $minutes minutes');
  }
  final int h = minutes ~/ 60;
  final int m = minutes % 60;
  if (m == 0) {
    return h == 1
        ? tr('সময়: ১ ঘণ্টা', 'Time: 1 hour')
        : tr('সময়: ${numStr(h)} ঘণ্টা', 'Time: $h hours');
  }
  return tr('সময়: ${numStr(h)} ঘণ্টা ${numStr(m)} মিনিট',
      'Time: $h hours $m minutes');
}

/// eo: সময়ও set থেকেই — পূর্ণমান/কাঠামো অনুযায়ী।
/// বোর্ড pattern-এর পুরো set (SSC/HSC/JSC/কারিগরি, পূর্ণমান
/// pattern-এর সমান) হলে বোর্ডের আসল সময় (ব্যবহারিক বিষয়ে
/// ২ ঘণ্টা ৩৫, SSC ICT ২৫ মিনিট ইত্যাদি)। শুধু MCQ হলে
/// প্রশ্নপ্রতি ১ মিনিট। English pattern-এ ১০০ নম্বরে
/// ৩ ঘণ্টা, ৫০ নম্বরে ২ ঘণ্টা। বাকি set-এ পূর্ণমান ধরে
/// (preset-এর সঙ্গে মিলিয়ে: ২০→৩০ মিনিট, ৫০→১ ঘণ্টা,
/// ১০০→৩ ঘণ্টা)।
String paperHeaderAutoTime(List<Question> questions, double marksValue) {
  final List<Question> real =
      questions.where((Question e) => e.type != 'passage').toList();
  if (real.isEmpty) return _paperHeaderTimeText(180);
  final Question q = real.first;
  final bool sameSubject = real.every((Question e) => e.subject == q.subject);
  final bool sameClass = real.every((Question e) => e.classNo == q.classNo);
  if (sameSubject && sameClass) {
    final int cls = normalizeClassNo(q.classNo);
    if (cls == 8 || cls == 9 || cls == 11) {
      final pat = boardPaperPattern(q.classNo, q.subject);
      if ((marksValue - (pat.cqMarks + pat.mcqMarks)).abs() < 0.01) {
        return pat.time;
      }
    }
    if (real.any((Question e) => paperSlotFor(e) != null)) {
      if (marksValue >= 90) return _paperHeaderTimeText(180);
      if (marksValue >= 40) return _paperHeaderTimeText(120);
    }
  }
  if (real.every((Question e) => e.type == 'mcq')) {
    final int mins = ((real.length + 4) ~/ 5) * 5;
    return _paperHeaderTimeText(mins < 15 ? 15 : mins);
  }
  if (marksValue <= 20) return _paperHeaderTimeText(30);
  if (marksValue <= 30) return _paperHeaderTimeText(45);
  if (marksValue <= 50) return _paperHeaderTimeText(60);
  if (marksValue <= 60) return _paperHeaderTimeText(90);
  if (marksValue <= 75) return _paperHeaderTimeText(120);
  if (marksValue < 100) return _paperHeaderTimeText(150);
  return _paperHeaderTimeText(180);
}

/// eo: set-এর কাঠামো/model — কোন ধরনের কয়টা প্রশ্ন, কত
/// নম্বর (paperTotalMarks-এর একই হিসাব, English slot cap-সহ)।
/// English pattern-এ section ধরে (Reading/Writing/Grammar)।
String paperHeaderStructure(List<Question> questions) {
  final List<Question> real = paperNormalizeLegacyPoemStory(questions)
      .where((Question e) => e.type != 'passage')
      .toList();
  if (real.isEmpty) return '';
  final bool english = real.any((Question e) => paperSlotFor(e) != null);
  final Map<String, int> counts = <String, int>{};
  final Map<String, double> marksBy = <String, double>{};
  final Map<String, int> seenCount = <String, int>{};
  final Set<String> gapStems = <String>{};
  for (final Question e in real) {
    final EnglishPatternSlot? slot = paperSlotFor(e);
    if (slot != null) {
      if (slot.label.contains('Gap') ||
          slot.wholeTable ||
          slot.label.contains('Rearrang')) {
        if (!gapStems.add(e.stem.trim())) continue;
      }
      final int seen = seenCount[slot.countKey] ?? 0;
      seenCount[slot.countKey] = seen + 1;
      if (seen >= slot.effectiveAnswerCount) continue;
      final String label = english && slot.section.isNotEmpty
          ? slot.section
          : paperSectionHeading(e.type);
      counts[label] = (counts[label] ?? 0) + 1;
      marksBy[label] = (marksBy[label] ?? 0) + slot.perItemMarks;
    } else {
      final String label = switch (e.type) {
        'mcq' => tr('বহুনির্বাচনি', 'MCQ'),
        'cq' => tr('সৃজনশীল', 'CQ'),
        'short' || 'textbook' => tr('সংক্ষিপ্ত', 'Short'),
        _ => tr('অন্যান্য', 'Other'),
      };
      counts[label] = (counts[label] ?? 0) + 1;
      marksBy[label] = (marksBy[label] ?? 0) +
          (e.type == 'cq'
              ? 10
              : e.type == 'short' || e.type == 'textbook'
                  ? 2
                  : 1);
    }
  }
  final List<String> parts = <String>[
    for (final MapEntry<String, int> en in counts.entries)
      if (en.key.isNotEmpty)
        english
            ? '${en.key} (${_paperHeaderNum(marksBy[en.key] ?? 0)})'
            : '${en.key} ${numStr(en.value)}${tr('টি', '')} (${_paperHeaderNum(marksBy[en.key] ?? 0)})',
  ];
  if (parts.isEmpty) return '';
  return '${tr('কাঠামো', 'Structure')}: ${parts.join(' + ')}';
}

/// Header-এর structure/বিষয়/শ্রেণি/সময়/পূর্ণমান প্রশ্ন
/// থেকেই — ভুল default বা আগের set-এর সেভ করা মান নয়।
Map<String, String> paperHeaderDefaults(List<Question> questions) {
  if (questions.isEmpty) return <String, String>{};
  final Question q = questions.first;
  final bool sameSubject =
      questions.every((Question e) => e.subject == q.subject);
  final double marksValue = paperTotalMarks(questions);
  final bool sameClass =
      questions.every((Question e) => e.classNo == q.classNo);
  return <String, String>{
    'structure': paperHeaderStructure(questions),
    'subject': sameSubject
        ? '${tr('বিষয়', 'Subject')}: ${subjectLabel(q.subject)}'
        : tr('বিষয়: একাধিক বিষয়', 'Subject: Multiple subjects'),
    'classLine': sameClass
        ? '${tr('শ্রেণি', 'Class')}: ${classLabel(q.classNo)}'
        : tr('শ্রেণি: একাধিক শ্রেণি', 'Class: Multiple classes'),
    'time': paperHeaderAutoTime(questions, marksValue),
    'marks': '${tr('পূর্ণমান', 'Full marks')}: ${_paperHeaderNum(marksValue)}',
  };
}

Future<Map<String, String>> _loadHeader(
    [List<Question> questions = const <Question>[]]) async {
  final Map<String, String> header = <String, String>{
    'institution': tr('প্রতিষ্ঠানের নাম', 'Institution name'),
    'exam': tr('মডেল টেস্ট', 'Model Test'),
    'structure': '',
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
    // Typed read (getString/getBool) ভুল type-এর পুরনো value-তে
    // throw করে পুরো PDF পথ মেরে ফেলত — type মিললেই নাও।
    final Object? rawV = prefs.get('examelia_header_$k');
    final String? v = rawV is String ? rawV : null;
    final Object? rawShow = prefs.get('examelia_header_show_$k');
    final bool? show = rawShow is bool ? rawShow : null;
    // eo: automatic লাইন (structure/বিষয়/শ্রেণি/সময়/পূর্ণমান)
    // সবসময় এই set-এর প্রশ্ন থেকে — আগের set-এর সেভ করা মান
    // অন্য paper-এ ছাপবে না। বাকি normal লেখা (প্রতিষ্ঠান,
    // মডেল টেস্ট, তারিখ, নির্দেশনা, footer) persist: user যা
    // লিখেছে পরেরবার আগেরটাই।
    if (paperHeaderIsAuto(k) && questions.isNotEmpty) {
      // header-এ set থেকে হিসাব করা মান বসানোই আছে
    } else if (!paperHeaderIsAuto(k) &&
        v != null &&
        (v.isNotEmpty || k == 'footer')) {
      header[k] = v;
    }
    // A4 preview-তে লুকানো লাইন PDF-এও আসবে না।
    if (show == false) header[k] = '';
    // ef: show-pref না থাকলেও saved date/instructions মোছা নয় —
    // শুধু saved-ই না থাকলে preview default-এর মতো ফাঁকা।
    if (show == null &&
        (k == 'date' || k == 'instructions') &&
        (v == null || v.isEmpty)) {
      header[k] = '';
    }
    // eo: structure লাইন default লুকানো — edit-এ automatic
    // মান থাকবে, চোখের বাটনে চালু করলেই (persist) ছাপবে।
    if (k == 'structure' && show != true) header[k] = '';
  }
  return header;
}

/// eh filename sanitize: illegal/control অক্ষর, শুরু/শেষের
/// dot-space, দ্বিগুণ .pdf, অতিরিক্ত লম্বা নাম — সব ঠিক
/// করে একটাই .pdf নাম। বাংলা নাম অক্ষত থাকে।
String sanitizePdfFilename(String filename) {
  String base = filename
      .replaceAll(_eoRe9, '_')
      .replaceAll(_eoRe21, ' ')
      .trim()
      .replaceAll(_eoRe30, '')
      .trim();
  if (base.toLowerCase().endsWith('.pdf')) {
    base = base.substring(0, base.length - 4).trim();
    base = base.replaceAll(_eoRe13, '').trim();
  }
  if (base.isEmpty || base == '.' || base == '..') base = 'Examelia';
  // eo: Windows reserved নাম (CON/PRN/AUX/NUL/COM1…) ফাইল
  // হিসেবে সেভ হয় না — আগে Examelia- যোগ।
  if (_eoRe24.hasMatch(base)) {
    base = 'Examelia-$base';
  }
  if (base.length > 120) {
    base = base.substring(0, 120).trim();
    // eo: কাটায় surrogate pair ভাঙলে শেষের অর্ধেক বাদ।
    if (base.isNotEmpty) {
      final int last = base.codeUnitAt(base.length - 1);
      if (last >= 0xD800 && last <= 0xDBFF) {
        base = base.substring(0, base.length - 1).trim();
      }
    }
    if (base.isEmpty) base = 'Examelia';
  }
  return '$base.pdf';
}

String _fileName(String title, bool answerKeyOnly) {
  final String base = sanitizePdfFilename(title);
  final String stem = base.substring(0, base.length - 4);
  return answerKeyOnly ? '$stem-uttarmala.pdf' : base;
}

/// PDF বানিয়ে download/share করে। [answerKeyOnly] হলে শুধু
/// উত্তরমালা, [includeAnswers] হলে প্রশ্নের নিচে উত্তরসহ।
/// OMR sheet-এর customize করা তথ্য (akter, ২০২৬-১২-২৪):
/// header-এ Examelia-র বদলে নিজের প্রতিষ্ঠানের নামও দেওয়া
/// যায়। Generate চাপলেই তৈরি হয়, auto নয়; পুরোপুরি offline।
/// OMR প্রশ্ন সংখ্যা পড়া — বাংলা অঙ্ক (৩৭) দিলেও চলবে,
/// নাহলে int.tryParse fail করে চুপচাপ ৩০ হয়ে যেত।
/// OMR প্রশ্ন সংখ্যা শুধু তিন ধাপে (akter, ২০২৬-১২-২৫):
/// ৩০ -> ৪০ -> ৫০, সর্বনিম্ন ৩০, সর্বোচ্চ ৫০। টাইপ করে
/// সংখ্যা দেওয়া যাবে না, শুধু +/- stepper। Paper-এ MCQ
/// মাঝামাঝি (যেমন ৩৭) হলে পরের ধাপ (৪০) — সব প্রশ্নের
/// জায়গা থাকবে; ৫০-এর বেশি হলেও সর্বোচ্চ ৫০।
const List<int> kOmrCountStops = <int>[30, 40, 50];

int snapOmrCount(int n) {
  for (final int s in kOmrCountStops) {
    if (n <= s) return s;
  }
  return kOmrCountStops.last;
}

/// এক পৃষ্ঠায় সব (৩০/৪০/৫০): সংখ্যা বাড়লে row spacing ও
/// বৃত্ত সামান্য ছোট। বৃত্তের ভেতরের অক্ষর বৃত্তের অনুপাতে
/// (bubble-এ size * 0.42) — ছোট অক্ষর বড় খালি বৃত্তে নয়।
/// PDF মাপ: (বৃত্ত, row-এর উপর-নিচ padding)।
(double, double) omrPdfRowMetrics(int count) {
  if (count <= 30) return (14, 3);
  if (count <= 40) return (12.5, 2);
  return (11, 1.2);
}

/// Preview widget মাপ (PDF-এর চেয়ে বড় scale)।
(double, double) omrPreviewRowMetrics(int count) {
  if (count <= 30) return (21, 4);
  if (count <= 40) return (19, 2.5);
  return (17, 1.5);
}

int parseOmrCount(String text, {int fallback = 30}) {
  const String bn = '০১২৩৪৫৬৭৮৯';
  final String ascii = text.trim().split('').map((String c) {
    final int i = bn.indexOf(c);
    return i >= 0 ? '$i' : c;
  }).join();
  // eo: '30.0' লিখলেও ৩০-ই, fallback অস্বাভাবিক হলেও
  // সীমার ভেতরে।
  final int parsed =
      int.tryParse(ascii) ?? double.tryParse(ascii)?.toInt() ?? fallback;
  return parsed.clamp(1, 500);
}

/// Paper-এর আসল MCQ সংখ্যা (type-এর case যাই হোক)।
int omrPaperMcqCount(List<Question> questions) => questions
    .where((Question q) => q.type.trim().toLowerCase() == 'mcq')
    .length;

class OmrOptions {
  const OmrOptions({
    this.institution = 'Examelia',
    this.examName = '',
    this.subject = '',
    this.date = '',
    this.setLabel = '',
    this.english = false,
    this.count,
  });
  final String institution;
  final String examName;
  final String subject;
  final String date;
  final String setLabel;
  final bool english;
  final int? count; // null হলে MCQ প্রশ্নের সংখ্যাই
}

/// OMR PDF সরাসরি vector হিসেবে বানানো হয় — screen-এর ছবি
/// তোলা (RepaintBoundary.toImage) নয়। Website/mobile-এ ছবি
/// তোলা আটকে গেলে/ধীর হলে OMR download হতো না (akter,
/// ২০২৬-১২-২৪ বারবার অভিযোগ); vector পথে সেই ধাপই নেই,
/// তাই web আর mobile দুটোতেই একইভাবে, সঙ্গে সঙ্গে তৈরি হয়।
Future<Uint8List> buildOmrPdfBytes({
  required OmrOptions options,
  required List<int> numbers,
  // ef: preview-র মতোই প্রতি প্রশ্নের option সংখ্যা (2-4) —
  // আগে PDF-তে সবসময় 4 bubble, preview-র সঙ্গে মিলত না।
  List<int> optionCounts = const <int>[],
}) async {
  // Font load আটকে গেলে চিরকাল spinner নয় — timeout-এ
  // OMR-PDF-TimeoutException error দেখাবে, retry করা যাবে।
  // Future.wait নয়: rootBundle-এর synchronous future-এ
  // wait খালি list ফেরত দিতে পারে (test-এ ধরা পড়েছে)।
  final ByteData regular = await rootBundle
      .load('assets/fonts/HindSiliguri-Regular.ttf')
      .timeout(const Duration(seconds: 10));
  final ByteData bold = await rootBundle
      .load('assets/fonts/HindSiliguri-Bold.ttf')
      .timeout(const Duration(seconds: 10));
  final pw.Font font = pw.Font.ttf(regular);
  final pw.Font fontBold = pw.Font.ttf(bold);
  final bool en = options.english;
  String t(String bn, String eng) => en ? eng : bn;
  // em: ঋণাত্মক মানে '-' int.parse crash নয়।
  String n(int v) => en
      ? '$v'
      : '$v'.replaceAllMapped(
          _eoRe6, (Match m) => '০১২৩৪৫৬৭৮৯'[int.parse(m.group(0)!)]);
  // eh: ৫ option-এর প্রশ্নেও bubble (ঙ/E) — আগে ৪-এ কাটত।
  final List<String> letters = en
      ? const <String>['A', 'B', 'C', 'D', 'E']
      : const <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
  pw.TextStyle st(double size, {bool b = false}) => pw.TextStyle(
      font: b ? fontBold : font, fontSize: size, color: PdfColors.black);
  // ff H2: pdf package-এর vector text-এ বাংলা ি-কার/
  // যুক্তাক্ষর ভাঙে (file-এর শুরুতেই লেখা) — ঝুঁকির বাংলা
  // লেখা Flutter দিয়ে render করে ছবি বসানো হয়, বাকি
  // (সংখ্যা/একক অক্ষর/English) vector-ই থাকে, layout একই।
  final Map<String, pw.Widget> _omrTextImages = <String, pw.Widget>{};
  bool _riskyBangla(String v) => _ffRiskyBanglaRe.hasMatch(v);
  pw.Widget txt(String v, double size, {bool b = false}) {
    final pw.Widget? img = _omrTextImages['$size|$b|$v'];
    if (img != null) return img;
    return pw.Text(v, style: st(size, b: b));
  }

  pw.Widget txtCenter(String v, double size, {bool b = false}) {
    final pw.Widget? img = _omrTextImages['$size|$b|$v'];
    if (img != null) return pw.Center(child: img);
    return pw.Text(v, textAlign: pw.TextAlign.center, style: st(size, b: b));
  }

  Future<void> prerenderOmrText(String v, double size,
      {bool b = false, double maxW = 470}) async {
    if (v.isEmpty || !_riskyBangla(v)) return;
    final String key = '$size|$b|$v';
    if (_omrTextImages.containsKey(key)) return;
    try {
      const double scale = 3;
      final TextPainter tp = TextPainter(
        text: TextSpan(
            text: v,
            style: TextStyle(
                fontSize: size,
                height: 1.25,
                color: Colors.black,
                fontWeight: b ? FontWeight.w700 : FontWeight.w400,
                fontFamily: 'HindSiliguri')),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout(maxWidth: 1200);
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      canvas.scale(scale);
      tp.paint(canvas, Offset.zero);
      final ui.Image image = await recorder
          .endRecording()
          .toImage((tp.width * scale).ceil(), (tp.height * scale).ceil());
      final ByteData? data =
          await image.toByteData(format: ui.ImageByteFormat.png);
      final double w = tp.width;
      final double h = tp.height;
      tp.dispose();
      image.dispose();
      if (data == null) return;
      final double scaleDown = w > maxW && w > 0 ? maxW / w : 1;
      _omrTextImages[key] = pw.Image(pw.MemoryImage(data.buffer.asUint8List()),
          width: w * scaleDown, height: h * scaleDown, fit: pw.BoxFit.contain);
    } catch (_) {
      // ছবি না হলে vector fallback-ই চলবে, OMR আটকাবে না।
    }
  }

  pw.Widget bubble(String label, double size) => pw.Container(
        width: size,
        height: size,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          shape: pw.BoxShape.circle,
          border: pw.Border.all(color: PdfColors.black, width: 1),
        ),
        child: pw.Text(label, style: st(size * 0.42)),
      );
  pw.Widget digitGrid(String title, int digits) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          txt(title, 10, b: true),
          pw.SizedBox(height: 4),
          pw.Row(children: <pw.Widget>[
            for (int i = 0; i < digits; i++)
              pw.Container(
                width: 13,
                height: 17,
                margin: const pw.EdgeInsets.only(right: 2),
                decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.black, width: 0.9)),
              ),
          ]),
          pw.SizedBox(height: 4),
          for (int r = 0; r < 10; r++)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 1.6),
              child: pw.Row(children: <pw.Widget>[
                for (int i = 0; i < digits; i++)
                  // বাক্স 13 + ফাঁক 2 = pitch 15; বৃত্ত 11-কে
                  // 13 চওড়া ঘরের মাঝখানে বসালে প্রতিটা
                  // column ঠিক তার বাক্সের বরাবর থাকে
                  // (আগে pitch 13 হওয়ায় ডানদিকে সরে যেত)।
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(right: 2),
                    child: pw.SizedBox(
                        width: 13, child: pw.Center(child: bubble(n(r), 11))),
                  ),
              ]),
            ),
        ],
      );
  pw.Widget field(String label, String value, double w) => pw.SizedBox(
        width: w,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            txt(label, 9.5, b: true),
            pw.SizedBox(
                height: 15,
                child: pw.Align(
                    alignment: pw.Alignment.bottomLeft,
                    child: txt(value, 10))),
            pw.Container(height: 1.1, color: PdfColors.black),
          ],
        ),
      );
  pw.Widget questionRow(int number, double bubbleSize, double vPad,
          {int opts = 4}) =>
      pw.Padding(
        padding: pw.EdgeInsets.symmetric(vertical: vPad),
        child: pw.Row(children: <pw.Widget>[
          pw.SizedBox(
              width: 30,
              child: pw.Text('${n(number)}.',
                  style: st(bubbleSize * 0.73, b: true))),
          for (int j = 0; j < opts.clamp(2, 5); j++) ...<pw.Widget>[
            bubble(letters[j], bubbleSize),
            pw.SizedBox(width: 30),
          ],
        ]),
      );
  pw.Widget page(List<int> pageNumbers, int startIndex) {
    final int half = (pageNumbers.length / 2).ceil();
    final (double omrBubble, double omrVPad) =
        omrPdfRowMetrics(pageNumbers.length);
    return pw.Stack(children: <pw.Widget>[
      pw.Positioned.fill(child: pw.Center(child: exameliaPdfWatermark())),
      pw.Container(
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.black, width: 1.4)),
        padding: const pw.EdgeInsets.fromLTRB(18, 12, 18, 10),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            txtCenter(
                options.institution.isEmpty ? 'Examelia' : options.institution,
                24,
                b: true),
            txtCenter(
                t('বহুনির্বাচনি অভীক্ষা উত্তরপত্র',
                    'Multiple Choice Answer Sheet (OMR)'),
                14,
                b: true),
            pw.SizedBox(height: 7),
            pw.Container(height: 1.1, color: PdfColors.black),
            pw.SizedBox(height: 7),
            pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  field(t('পরীক্ষার নাম', 'Exam name'), options.examName, 210),
                  field(t('বিষয়', 'Subject'), options.subject, 135),
                  field(t('তারিখ', 'Date'), options.date, 92),
                ]),
            pw.SizedBox(height: 10),
            pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  digitGrid(t('রোল নম্বর', 'Roll No.'), 6),
                  digitGrid(t('রেজিস্ট্রেশন নম্বর', 'Registration No.'), 10),
                  digitGrid(t('বিষয় কোড', 'Subject Code'), 3),
                  pw.Column(children: <pw.Widget>[
                    txt(t('সেট কোড', 'Set Code'), 10, b: true),
                    pw.SizedBox(height: 4),
                    pw.SizedBox(
                        width: 46,
                        child: pw.Center(
                            child: pw.Container(
                                width: 18,
                                height: 18,
                                alignment: pw.Alignment.center,
                                decoration: pw.BoxDecoration(
                                    border: pw.Border.all(
                                        color: PdfColors.black, width: 0.9)),
                                child: txt(options.setLabel, 10, b: true)))),
                    pw.SizedBox(height: 7),
                    for (final String l in letters
                        .take(optionCounts.any((int c) => c >= 5) ? 5 : 4))
                      pw.Padding(
                          padding: const pw.EdgeInsets.only(bottom: 8),
                          child: pw.SizedBox(
                              width: 46,
                              child: pw.Center(child: bubble(l, 20)))),
                  ]),
                ]),
            pw.SizedBox(height: 6),
            pw.Container(height: 1.1, color: PdfColors.black),
            pw.SizedBox(height: 6),
            txt(
                t('নির্দেশনা: কালো বলপয়েন্ট কলম দিয়ে সঠিক উত্তরের বৃত্তটি সম্পূর্ণ ভরাট করো।',
                    'Instruction: Fill the correct bubble completely with a black ballpoint pen.'),
                9.5),
            pw.SizedBox(height: 6),
            pw.Row(children: <pw.Widget>[
              txt(t('উদাহরণ:', 'Example:'), 9.5, b: true),
              pw.SizedBox(width: 10),
              pw.Container(
                  width: 16,
                  height: 16,
                  decoration: const pw.BoxDecoration(
                      color: PdfColors.black, shape: pw.BoxShape.circle)),
              pw.SizedBox(width: 6),
              txt(t('সঠিক', 'Correct'), 9.5),
              pw.SizedBox(width: 30),
              txt(t('ভুল:', 'Wrong:'), 9.5, b: true),
              pw.SizedBox(width: 8),
              bubble('X', 16),
              pw.SizedBox(width: 10),
              bubble('/', 16),
              pw.SizedBox(width: 10),
              pw.Row(children: <pw.Widget>[
                pw.Container(
                    width: 16,
                    height: 16,
                    decoration: const pw.BoxDecoration(
                        color: PdfColors.black, shape: pw.BoxShape.circle)),
                pw.SizedBox(width: 2),
                pw.Container(
                    width: 16,
                    height: 16,
                    decoration: const pw.BoxDecoration(
                        color: PdfColors.black, shape: pw.BoxShape.circle)),
              ]),
            ]),
            pw.SizedBox(height: 7),
            pw.Container(height: 1.1, color: PdfColors.black),
            pw.SizedBox(height: 4),
            pw.Expanded(
              child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    pw.Expanded(
                        child: pw.Column(children: <pw.Widget>[
                      for (int i = 0; i < half; i++)
                        questionRow(pageNumbers[i], omrBubble, omrVPad,
                            opts: startIndex + i < optionCounts.length
                                ? optionCounts[startIndex + i]
                                : 4),
                    ])),
                    pw.Container(width: 0.8, color: PdfColors.grey700),
                    pw.SizedBox(width: 18),
                    pw.Expanded(
                        child: pw.Column(children: <pw.Widget>[
                      for (int i = half; i < pageNumbers.length; i++)
                        questionRow(pageNumbers[i], omrBubble, omrVPad,
                            opts: startIndex + i < optionCounts.length
                                ? optionCounts[startIndex + i]
                                : 4),
                    ])),
                  ]),
            ),
            pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  txt(
                      t('পরীক্ষার্থীর স্বাক্ষর: ________________',
                          "Candidate's signature: ________________"),
                      9),
                  txt(
                      t('পরিদর্শকের স্বাক্ষর: ________________',
                          "Invigilator's signature: ________________"),
                      9),
                ]),
          ],
        ),
      ),
    ]);
  }

  // ff H2: ঝুঁকির বাংলা লেখাগুলো আগে render।
  await prerenderOmrText(
      options.institution.isEmpty ? 'Examelia' : options.institution, 24,
      b: true);
  await prerenderOmrText(
      t('বহুনির্বাচনি অভীক্ষা উত্তরপত্র', 'Multiple Choice Answer Sheet (OMR)'),
      14,
      b: true);
  for (final String v in <String>[
    t('পরীক্ষার নাম', 'Exam name'),
    t('বিষয়', 'Subject'),
    t('তারিখ', 'Date'),
  ]) {
    await prerenderOmrText(v, 9.5, b: true);
  }
  await prerenderOmrText(options.examName, 10, maxW: 205);
  await prerenderOmrText(options.subject, 10, maxW: 130);
  await prerenderOmrText(options.date, 10, maxW: 88);
  for (final String v in <String>[
    t('রোল নম্বর', 'Roll No.'),
    t('রেজিস্ট্রেশন নম্বর', 'Registration No.'),
    t('বিষয় কোড', 'Subject Code'),
    t('সেট কোড', 'Set Code'),
  ]) {
    await prerenderOmrText(v, 10, b: true);
  }
  await prerenderOmrText(options.setLabel, 10, b: true);
  await prerenderOmrText(
      t('নির্দেশনা: কালো বলপয়েন্ট কলম দিয়ে সঠিক উত্তরের বৃত্তটি সম্পূর্ণ ভরাট করো।',
          'Instruction: Fill the correct bubble completely with a black ballpoint pen.'),
      9.5);
  await prerenderOmrText(t('উদাহরণ:', 'Example:'), 9.5, b: true);
  await prerenderOmrText(t('সঠিক', 'Correct'), 9.5);
  await prerenderOmrText(t('ভুল:', 'Wrong:'), 9.5, b: true);
  await prerenderOmrText(
      t('পরীক্ষার্থীর স্বাক্ষর: ________________',
          "Candidate's signature: ________________"),
      9);
  await prerenderOmrText(
      t('পরিদর্শকের স্বাক্ষর: ________________',
          "Invigilator's signature: ________________"),
      9);
  final pw.Document doc = pw.Document(title: 'OMR');
  final List<int> all = numbers.isEmpty ? const <int>[1] : numbers;
  // ৩০/৪০/৫০ সব এক পৃষ্ঠায় (akter); ৫০-এর বেশি এলে
  // প্রতি পৃষ্ঠায় ৫০ করে পরের পৃষ্ঠা।
  for (int i = 0; i < all.length; i += 50) {
    final List<int> chunk =
        all.sublist(i, i + 50 > all.length ? all.length : i + 50);
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (pw.Context context) => page(chunk, i),
    ));
  }
  return doc.save().timeout(const Duration(seconds: 20));
}

/// Vector PDF-এর Examelia watermark (note/OMR/periodic):
/// মাঝখানে বাঁকা, preview-র একই গাঢ়ত্ব — ছাপায় দেখা যাবে,
/// লেখা পড়তে বাধা নয়।
pw.Widget exameliaPdfWatermark({pw.Font? font}) =>
    // eg audit: Settings-এ watermark বন্ধ থাকলে OMR/periodic
    // vector PDF-এও আসবে না (আগে setting মানত না)।
    !Store.instance.watermarkEnabled
        ? pw.SizedBox.shrink()
        : pw.Transform.rotate(
            angle: -0.42,
            child: pw.Text('Examelia',
                style: pw.TextStyle(
                  font: font,
                  fontSize: 64,
                  fontWeight: pw.FontWeight.bold,
                  // eh: preview-র kExameliaWatermarkAlpha (0.10)
                  // হুবহু — teal 0x0E7569 alpha .10 সাদায় মেশানো।
                  color: const PdfColor(0.905, 0.946, 0.941),
                  letterSpacing: 4,
                )),
          );

/// Note PDF-এর লেখা পরিষ্কার: math markup ($...$, \frac)
/// ছাপার মতো সাধারণ লেখায়, যাতে vector PDF-এ ভাঙা
/// চিহ্ন না আসে।
String notePdfCleanText(String raw) {
  String s = raw.replaceAll(r'$', '').trim();
  final RegExp frac = _eoRe16;
  for (int i = 0; i < 4 && frac.hasMatch(s); i++) {
    s = s.replaceAllMapped(
        frac, (Match m) => '(${m.group(1)})/(${m.group(2)})');
  }
  s = s
      .replaceAll(r'\times', '×')
      .replaceAll(r'\cdot', '·')
      .replaceAll(r'\div', '÷')
      .replaceAll(r'\pm', '±')
      .replaceAll(r'\sqrt', '√')
      .replaceAll(r'\pi', 'π')
      .replaceAll(r'\theta', 'θ')
      .replaceAll(r'\alpha', 'α')
      .replaceAll(r'\beta', 'β')
      .replaceAll(r'\leq', '≤')
      .replaceAll(r'\geq', '≥')
      .replaceAll(r'\neq', '≠')
      .replaceAll(r'\infty', '∞')
      .replaceAll(r'\degree', '°')
      .replaceAll(_eoRe15, '')
      .replaceAll('{', '')
      .replaceAll('}', '')
      .replaceAll(_eoRe21, ' ')
      .trim();
  return s;
}

/// Note PDF-এর একটা অংশ (topic/অধ্যায়ের heading বা একটা
/// নিয়ম/সূত্র) — আনুমানিক উচ্চতাসহ, পৃষ্ঠা ভাগের জন্য।
class NotePdfItem {
  const NotePdfItem(this.estimatedHeight, this.builder,
      {this.linkUrl,
      this.linkTop = 0,
      this.linkHeight = 0,
      this.qrUrl,
      this.qrTop = 0,
      this.qrHeight = 0,
      this.groupId,
      this.repeatHeaderHeight = 0,
      this.repeatHeaderBuilder});
  final double estimatedHeight;
  final Widget Function() builder;
  // hd: PDF-এ clickable link/QR-এর জায়গা (item-এর ভেতরে)।
  final String? linkUrl;
  final double linkTop;
  final double linkHeight;
  final String? qrUrl;
  final double qrTop;
  final double qrHeight;
  // hd: table পৃষ্ঠা ভেঙে গেলে header আবার দেখানো।
  final int? groupId;
  final double repeatHeaderHeight;
  final Widget Function()? repeatHeaderBuilder;
}

/// Note পৃষ্ঠার content প্রস্থ: 794 − দুই পাশের 48 padding।
const double _noteContentWidth = 698;

/// আসল style + আসল প্রস্থে TextPainter দিয়ে মাপা height —
/// আগে অক্ষর-গোনা charsPerLine আন্দাজে বাংলা/English মেশানো
/// লেখায় লাইন কম/বেশি ধরা পড়ত, পৃষ্ঠা উপচে/ফাঁকা হতো।
double _noteTextHeight(String text, TextStyle style, double width) {
  if (text.trim().isEmpty || width <= 0) return 0;
  final TextPainter tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout(maxWidth: width);
  final double h = tp.height;
  tp.dispose();
  return h;
}

/// MathText লাইনের height আসল প্রস্থে (ভগ্নাংশ/rootসহ) —
/// paper-এর একই মাপক (paperTextHeight)।
double _noteMathHeight(String text, TextStyle style, double width,
        {bool formula = false}) =>
    // ff M10: render formula:true হলে মাপেও equationContext।
    paperTextHeight(text, style, width,
        equationContext: formula ? true : null);

/// FittedBox(scaleDown)-এ বসা সূত্র লাইন: natural প্রস্থ
/// জায়গার চেয়ে বড় হলে অনুপাতে ছোট হয় — height-ও সেই
/// অনুপাতেই, wrap ধরে নয়।
double _noteFittedMathHeight(String text, TextStyle style, double width) {
  if (text.trim().isEmpty || width <= 0) return 0;
  final List<InlineSpan> spans = mathSpans(text, style, equationContext: true);
  final Size natural =
      _spanSize(TextSpan(style: style, children: spans), style);
  if (natural.width <= width || natural.width <= 0) return natural.height;
  return natural.height * width / natural.width;
}

/// he (akter): সূত্র নির্দিষ্ট font size-এই থাকবে — লম্বা
/// লাইন FittedBox-এ চেপে ছোট হবে না, operator/শব্দের
/// ফাঁকে ভেঙে ২+ লাইনে যাবে। ভাঙা হয় শুধু bracket-এর
/// বাইরে (ভগ্নাংশ/root-এর ভেতর নয়)।
List<String> _formulaWrapLines(String line, TextStyle style, double width) {
  final String t = line.trim();
  if (t.isEmpty) return const <String>[];
  double measure(String x) => _spanSize(
          TextSpan(
              style: style,
              children: mathSpans(x, style, equationContext: true)),
          style)
      .width;
  if (measure(t) <= width) return <String>[t];
  // Token: শব্দ/অংশ, operator আলাদা token (পরের লাইনের শুরুতে
  // থাকবে), '=' আগের অংশের শেষে।
  final List<String> tokens = <String>[];
  final StringBuffer buf = StringBuffer();
  int depth = 0;
  void flush() {
    final String x = buf.toString().trim();
    if (x.isNotEmpty) tokens.add(x);
    buf.clear();
  }

  final List<int> runes = t.runes.toList();
  for (int i = 0; i < runes.length; i++) {
    final String ch = String.fromCharCode(runes[i]);
    if (ch == '(' || ch == '[' || ch == '{') depth++;
    if (ch == ')' || ch == ']' || ch == '}') depth--;
    if (depth == 0 && ch == ' ') {
      flush();
      continue;
    }
    if (depth == 0 && ch == '=') {
      buf.write(' =');
      flush();
      continue;
    }
    if (depth == 0 &&
        (ch == '+' || ch == '×' || ch == '÷' || ch == '∪' || ch == '∩')) {
      flush();
      buf.write('$ch ');
      continue;
    }
    if (depth == 0 && (ch == '-' || ch == '−')) {
      // বাংলা শব্দের hyphen (A-এর) ভাঙা নয়।
      final bool banglaBefore =
          i > 0 && runes[i - 1] >= 0x0980 && runes[i - 1] <= 0x09FE;
      final bool banglaAfter = i + 1 < runes.length &&
          runes[i + 1] >= 0x0980 &&
          runes[i + 1] <= 0x09FE;
      if (!banglaBefore && !banglaAfter) {
        flush();
        buf.write('$ch ');
        continue;
      }
    }
    buf.write(ch);
  }
  flush();
  if (tokens.length <= 1) return <String>[t];
  final List<String> lines = <String>[];
  String cur = '';
  for (final String tok in tokens) {
    final String cand = cur.isEmpty ? tok : '$cur $tok';
    if (cur.isNotEmpty && measure(cand) > width) {
      lines.add(cur);
      cur = tok;
    } else {
      cur = cand;
    }
  }
  if (cur.isNotEmpty) lines.add(cur);
  return lines;
}

const TextStyle _noteBody = TextStyle(
    fontSize: 15,
    height: 1.45,
    color: Colors.black,
    fontFamily: 'HindSiliguri');
const TextStyle _noteExample = TextStyle(
    fontSize: 14.5,
    height: 1.45,
    color: Color(0xFF0B4F45),
    fontWeight: FontWeight.w700,
    fontFamily: 'HindSiliguri');
const TextStyle _noteSmall = TextStyle(
    fontSize: 13.5,
    height: 1.4,
    color: Colors.black54,
    fontFamily: 'HindSiliguri');

/// Grammar note-এর অংশগুলো: topic heading + প্রতিটা নিয়ম
/// (নিয়ম, Example, note) — pack-এর ক্রমেই, কিছু বাদ নয়।
List<NotePdfItem> grammarNoteItems(List<dynamic> topics) {
  final List<NotePdfItem> out = <NotePdfItem>[];
  int ti = 0;
  for (final dynamic e in topics) {
    if (e is! Map || e['rules'] is! List) continue;
    final List<dynamic> rules = e['rules'] as List<dynamic>;
    if (rules.isEmpty) continue;
    ti++;
    final String title = '${e['title'] ?? 'Grammar'}';
    final int topicNo = ti;
    out.add(NotePdfItem(
        14 +
            4 +
            _noteTextHeight(
                '$topicNo. $title',
                const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0B4F45),
                    fontFamily: 'HindSiliguri'),
                _noteContentWidth),
        () => Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Text('$topicNo. $title',
                  style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0B4F45),
                      fontFamily: 'HindSiliguri')),
            )));
    for (int ri = 0; ri < rules.length; ri++) {
      if (rules[ri] is! Map) continue;
      final Map<dynamic, dynamic> r = rules[ri] as Map<dynamic, dynamic>;
      final String rule = '${r['rule'] ?? ''}'.trim();
      final String example = '${r['example'] ?? ''}'.trim();
      final String note = '${r['note'] ?? ''}'.trim();
      final int ruleNo = ri + 1;
      final double h = _noteTextHeight(
              '$ruleNo. $rule', _noteBody, _noteContentWidth) +
          (example.isEmpty
              ? 0
              : 2 +
                  _noteTextHeight('Example: $example', _noteExample,
                      _noteContentWidth - 20)) +
          (note.isEmpty
              ? 0
              : 2 + _noteTextHeight(note, _noteSmall, _noteContentWidth - 20)) +
          10;
      out.add(NotePdfItem(
          h,
          () => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('$ruleNo. $rule', style: _noteBody),
                      if (example.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(left: 20, top: 2),
                            child:
                                Text('Example: $example', style: _noteExample)),
                      if (note.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(left: 20, top: 2),
                            child: Text(note, style: _noteSmall)),
                    ]),
              )));
    }
  }
  return out;
}

/// hd: সূত্র PDF table v3 (akter confirm 2027-01-02) —
/// প্রতি chapter-এর আলাদা table, প্রতি সূত্রের আলাদা cell/row,
/// দুই column: সূত্র | পরিচয় ও একক (heading center)। Topic
/// লেখা থাকবে, এক topic-এর cell এক রঙ, অন্য topic অন্য রঙ
/// (৩টা muted রঙ — লাল/হলুদ highlight নয়)। পরিচয় নিচে
/// নিচে আলাদা লাইনে। বাংলা SolaimanLipi, সূত্র/English
/// LiberationSerif (Times New Roman ধাঁচ)। প্রতি chapter-এর
/// শেষে QR (scan -> get.html: APK + web দুটোই) আর নিচে
/// web version-এর clickable link লেখা।
const String kExameliaGetUrl = 'https://examelia.web.app/get.html';
const String kExameliaWebUrl = 'https://examelia.web.app/';

class _FormulaQrPainter extends CustomPainter {
  _FormulaQrPainter(this.data);
  final String data;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final Paint black = Paint()..color = Colors.black;
    try {
      for (final BarcodeElement e in Barcode.qrCode()
          .make(data, width: size.width, height: size.height)) {
        if (e is BarcodeBar && e.black) {
          canvas.drawRect(
              Rect.fromLTWH(e.left, e.top, e.width + 0.5, e.height + 0.5),
              black);
        }
      }
    } catch (_) {}
  }

  @override
  bool shouldRepaint(_FormulaQrPainter old) => old.data != data;
}

Widget _formulaQrBlock() => Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFF0B4F45), width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: CustomPaint(
              size: const Size(132, 132),
              painter: _FormulaQrPainter(kExameliaGetUrl)),
        ),
        const SizedBox(height: 8),
        const Text('QR scan করে Examelia app (APK) download করো',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0B4F45),
                fontFamily: 'SolaimanLipi')),
        const SizedBox(height: 2),
        const Text('examelia.web.app',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1565C0),
                decoration: TextDecoration.underline,
                fontFamily: 'LiberationSerif')),
        const SizedBox(height: 12),
      ],
    );

List<NotePdfItem> formulaNoteItems(
    List<(String, List<Map<dynamic, dynamic>>)> chapters) {
  final List<NotePdfItem> out = <NotePdfItem>[];
  // ৩টা muted রঙ: (সূত্র cell, পরিচয় cell হালকা, accent, topic band)
  const List<(Color, Color, Color, Color)> palette =
      <(Color, Color, Color, Color)>[
    (Color(0xFFE7F0EC), Color(0xFFF3F8F5), Color(0xFF1A7565),
        Color(0xFFCDE2D8)),
    (Color(0xFFE8EEF4), Color(0xFFF4F7FB), Color(0xFF3E6486),
        Color(0xFFCEDBE8)),
    (Color(0xFFF5EFE3), Color(0xFFFBF7EE), Color(0xFF96762E),
        Color(0xFFE9DCC2)),
  ];
  const double tableW = _noteContentWidth;
  const double accentW = 6;
  const double formulaCellW = 380;
  const double introCellW = tableW - accentW - formulaCellW - 2;
  const TextStyle headingStyle = TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w900,
      color: Colors.white,
      fontFamily: 'SolaimanLipi');

  Widget tableHeader() => Container(
        height: 44,
        decoration: const BoxDecoration(color: Color(0xFF0B4F45)),
        child: const Row(
          children: <Widget>[
            SizedBox(width: accentW),
            SizedBox(
              width: formulaCellW,
              child: Text('সূত্র',
                  textAlign: TextAlign.center, style: headingStyle),
            ),
            SizedBox(
              width: introCellW,
              child: Text('পরিচয়/একক',
                  textAlign: TextAlign.center, style: headingStyle),
            ),
          ],
        ),
      );

  int chapterIndex = -1;
  for (final (String chapter, List<Map<dynamic, dynamic>> chapterFormulas)
      in chapters) {
    if (chapterFormulas.isEmpty) continue;
    chapterIndex++;
    final int groupId = chapterIndex;
    int serial = 0;
    final List<Map<dynamic, dynamic>> formulas = <Map<dynamic, dynamic>>[
      ...groupFormulasByTopic(<Map<dynamic, dynamic>>[
        for (final Map<dynamic, dynamic> f in chapterFormulas)
          if ('${f['kind'] ?? ''}'.trim().toLowerCase() != 'corollary') f,
      ]),
      ...groupFormulasByTopic(<Map<dynamic, dynamic>>[
        for (final Map<dynamic, dynamic> f in chapterFormulas)
          if ('${f['kind'] ?? ''}'.trim().toLowerCase() == 'corollary') f,
      ]),
    ];
    final Map<String, int> topicOrder = <String, int>{};
    final Map<String, int> topicCount = <String, int>{};
    for (final Map<dynamic, dynamic> f in formulas) {
      final String t = formulaTopicOf(f);
      if (t.isNotEmpty && !formulaTopicIsFragment(t)) {
        if (!topicOrder.containsKey(t)) topicOrder[t] = topicOrder.length;
        topicCount[t] = (topicCount[t] ?? 0) + 1;
      }
    }
    // Chapter heading + amber underline + table header একসঙ্গে।
    final double chapterTitleH = _noteTextHeight(
        chapter,
        const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: Color(0xFF0B4F45),
            fontFamily: 'SolaimanLipi'),
        tableW - 150);
    out.add(NotePdfItem(
      16 + chapterTitleH + 6 + 3 + 10 + 44,
      () => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: Text(chapter,
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0B4F45),
                          fontFamily: 'SolaimanLipi')),
                ),
                Text('মোট ${formulas.length}টি সূত্র',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF5B6B66),
                        fontFamily: 'SolaimanLipi')),
              ],
            ),
            const SizedBox(height: 6),
            Container(height: 3, color: const Color(0xFFF5A400)),
            const SizedBox(height: 10),
            tableHeader(),
          ],
        ),
      ),
      groupId: groupId,
      repeatHeaderHeight: 44,
      repeatHeaderBuilder: tableHeader,
    ));
    String lastTopic = '\u0000';
    bool? lastCorollary;
    final bool hasCorollary = formulas.any((Map<dynamic, dynamic> f) =>
        '${f['kind'] ?? ''}'.trim().toLowerCase() == 'corollary');
    final bool hasFormula = formulas.any((Map<dynamic, dynamic> f) =>
        '${f['kind'] ?? ''}'.trim().toLowerCase() != 'corollary');
    for (final Map<dynamic, dynamic> f in formulas) {
      final bool corollary =
          '${f['kind'] ?? ''}'.trim().toLowerCase() == 'corollary';
      // he: 'সূত্র' band নয় — table heading-এই সূত্র আছে,
      // দুইবার দেখাত (akter screenshot)। শুধু অনুসিদ্ধান্ত band।
      if (hasCorollary && hasFormula && corollary != lastCorollary && corollary) {
        final String label = 'অনুসিদ্ধান্ত';
        out.add(NotePdfItem(
          40,
          () => Container(
            height: 40,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            color: const Color(0xFF0B4F45),
            child: Text(label,
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    fontFamily: 'SolaimanLipi')),
          ),
          groupId: groupId,
          repeatHeaderHeight: 44,
          repeatHeaderBuilder: tableHeader,
        ));
        lastTopic = '\u0000';
      }
      lastCorollary = corollary;
      final String topic = formulaTopicOf(f);
      final bool hasTopic = topic.isNotEmpty && !formulaTopicIsFragment(topic);
      final int colorIndex =
          (hasTopic ? (topicOrder[topic] ?? 0) : serial) % palette.length;
      final (Color cellBg, Color introBg, Color accent, Color bandBg) =
          palette[colorIndex];
      if (hasTopic && topic != lastTopic) {
        final int count = topicCount[topic] ?? 0;
        out.add(NotePdfItem(
          36,
          () => Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: bandBg,
              border: Border(
                left: BorderSide(color: accent, width: accentW),
                bottom: const BorderSide(color: Color(0xFFCDD8D2)),
              ),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text('টপিক: $topic',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0B4F45),
                          fontFamily: 'SolaimanLipi')),
                ),
                Text('$countটি',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF5B6B66),
                        fontFamily: 'SolaimanLipi')),
              ],
            ),
          ),
          groupId: groupId,
          repeatHeaderHeight: 44,
          repeatHeaderBuilder: tableHeader,
        ));
      }
      lastTopic = topic;
      serial++;
      final int no = serial;
      final String formula0 = '${f['formula'] ?? ''}'.trim();
      final String title = formulaDisplayTitle('${f['title'] ?? ''}', formula0);
      final List<String> formulaLines = formula0
          .split('\n')
          .map((String e) => e.trim())
          .where((String e) => e.isNotEmpty)
          .toList();
      final List<dynamic> symbols =
          f['symbols'] is List ? f['symbols'] as List<dynamic> : <dynamic>[];
      final List<Map<dynamic, dynamic>> validSymbols =
          <Map<dynamic, dynamic>>[
        for (final dynamic sym in symbols)
          if (sym is Map && '${sym['meaning'] ?? ''}'.trim().isNotEmpty) sym,
      ];
      final String note = '${f['note'] ?? f['example'] ?? ''}'.trim();
      const double leftW = formulaCellW - 24 - 38;
      // he: নির্দিষ্ট 25 — লম্বা সূত্র ছোট হবে না, লাইনে ভাঙবে।
      const TextStyle formulaStyle = TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w700,
          height: 1.25,
          color: Color(0xFF1F1A14),
          fontFamily: 'LiberationSerif');
      final List<String> wrappedLines = <String>[
        for (final String line in formulaLines)
          ..._formulaWrapLines(line, formulaStyle, leftW),
      ];
      double formulaH = 0;
      for (final String line in wrappedLines) {
        formulaH += _noteMathHeight(line, formulaStyle, leftW, formula: true);
      }
      if (formulaH < 38) formulaH = 38;
      final double titleH = title.isEmpty
          ? 0
          : _noteMathHeight(
                  title,
                  const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF5B6B66),
                      fontFamily: 'SolaimanLipi'),
                  leftW) +
              5;
      final double noteH = note.isEmpty
          ? 0
          : 4 +
              _noteMathHeight(
                  note,
                  const TextStyle(
                      fontSize: 14.5,
                      height: 1.4,
                      color: Colors.black54,
                      fontFamily: 'SolaimanLipi'),
                  leftW);
      double symbolsH = 0;
      for (final Map<dynamic, dynamic> sym in validSymbols) {
        final String unit = '${sym['unit'] ?? ''}'.trim();
        symbolsH += 4 +
            _noteMathHeight(
                '${sym['symbol'] ?? ''} = ${sym['meaning']}'
                '${unit.isEmpty ? '' : ' ($unit)'}',
                const TextStyle(
                    fontSize: 16.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF26332E),
                    fontFamily: 'SolaimanLipi'),
                introCellW - 24,
                formula: true);
      }
      final double rowH =
          math.max(math.max(titleH + formulaH + noteH, symbolsH), 34) + 30;
      out.add(NotePdfItem(
        rowH,
        () => Container(
          height: rowH,
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: Color(0xFFCDD8D2)),
              right: BorderSide(color: Color(0xFFCDD8D2)),
              bottom: BorderSide(color: Color(0xFFCDD8D2)),
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(width: accentW, color: accent),
                Container(
                  width: formulaCellW,
                  color: cellBg,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: accent, shape: BoxShape.circle),
                        child: Text('$no',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                fontFamily: 'LiberationSerif')),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            if (title.isNotEmpty) ...<Widget>[
                              MathText(title,
                                  exactStyle: true,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF5B6B66),
                                      fontFamily: 'SolaimanLipi')),
                              const SizedBox(height: 5),
                            ],
                            for (final String line in wrappedLines)
                              MathText(line,
                                  formula: true,
                                  exactStyle: true,
                                  textAlign: TextAlign.center,
                                  style: formulaStyle),
                            if (note.isNotEmpty)
                              Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: MathText(note,
                                      exactStyle: true,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontSize: 14.5,
                                          height: 1.4,
                                          color: Colors.black54,
                                          fontFamily: 'SolaimanLipi'))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: introCellW,
                  color: introBg,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final Map<dynamic, dynamic> sym in validSymbols)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: MathText(
                              '${sym['symbol'] ?? ''} = ${sym['meaning']}'
                              '${'${sym['unit'] ?? ''}'.trim().isEmpty ? '' : ' (${'${sym['unit']}'.trim()})'}',
                              formula: true,
                              exactStyle: true,
                              textAlign: TextAlign.left,
                              style: const TextStyle(
                                  fontSize: 16.5,
                                  height: 1.35,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF26332E),
                                  fontFamily: 'SolaimanLipi')),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        groupId: groupId,
        repeatHeaderHeight: 44,
        repeatHeaderBuilder: tableHeader,
      ));
    }
    // প্রতি chapter-এর শেষে QR + web clickable link।
    out.add(NotePdfItem(
      238,
      () => Center(child: _formulaQrBlock()),
      linkUrl: kExameliaWebUrl,
      linkTop: 196,
      linkHeight: 30,
      qrUrl: kExameliaGetUrl,
      qrTop: 14,
      qrHeight: 154,
    ));
  }
  return out;
}


/// অংশগুলোকে A4 পৃষ্ঠায় ভাগ (আনুমানিক উচ্চতায়)।
List<List<NotePdfItem>> paginateNoteItems(List<NotePdfItem> items,
    {double firstUsable = 940, double usable = 940}) {
  firstUsable = firstUsable.isFinite ? math.max(120, firstUsable) : 940;
  usable = usable.isFinite ? math.max(120, usable) : 940;
  final List<List<NotePdfItem>> pages = <List<NotePdfItem>>[];
  List<NotePdfItem> page = <NotePdfItem>[];
  double used = 0;
  int? lastGroup;
  for (final NotePdfItem item in items) {
    final double limit = pages.isEmpty ? firstUsable : usable;
    if (page.isNotEmpty && used + item.estimatedHeight > limit) {
      pages.add(page);
      page = <NotePdfItem>[];
      used = 0;
      // hd: একই chapter-এর table পরের পৃষ্ঠায় চললে
      // সূত্র | পরিচয় ও একক header আবার।
      if (item.groupId != null &&
          item.groupId == lastGroup &&
          item.repeatHeaderBuilder != null) {
        page.add(NotePdfItem(
            item.repeatHeaderHeight, item.repeatHeaderBuilder!));
        used += item.repeatHeaderHeight;
      }
    }
    page.add(item);
    used += item.estimatedHeight;
    if (item.groupId != null) lastGroup = item.groupId;
  }
  if (page.isNotEmpty) pages.add(page);
  return pages;
}

/// Note PDF preview + download: প্রশ্নপত্রের মতো Flutter
/// render করে ছবি তুলে PDF — বাংলা যুক্তাক্ষর/ি-কার ঠিক
/// থাকে (vector text-এ ভাঙত)। Watermark প্রতি পৃষ্ঠায়।
void pushNotePdf(
  BuildContext context, {
  required String title,
  required String subtitle,
  required String filename,
  required List<NotePdfItem> items,
  bool formulaBranding = false,
  // ea: preview খুললেই নয় — আসল Download সফল হলেই একবার
  // ডাকা হয় (সূত্র whole-subject quota record-এর জন্য)।
  Future<void> Function()? onDownloaded,
}) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => _NotePdfScreen(
        title: title,
        subtitle: subtitle,
        filename: filename,
        items: items,
        formulaBranding: formulaBranding,
        onDownloaded: onDownloaded),
  ));
}

/// dj (akter): সূত্র PDF header/footer — মাঝখানে নতুন logo +
/// 'সৌজন্যে Examelia Study App', বড় ও চোখে পড়া।
const List<String> _formulaPdfTaglines = <String>[
  'Examelia — শিক্ষক এখন তোমার ঘরে',
  'Examelia — প্রশ্ন বানানো এখন হাতের মুঠোয়',
  'Examelia — তোমার পরীক্ষার প্রস্তুতির সঙ্গী',
];

Widget _formulaPdfBrand(
        {bool large = false, String text = 'সৌজন্যে Examelia Study App'}) =>
    Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Image.asset('assets/logo.png',
            width: large ? 64 : 34,
            height: large ? 64 : 34,
            // eo slow: পুরো logo decode নয়, দেখানো মাপে।
            cacheWidth: large ? 192 : 102,
            errorBuilder: (BuildContext c, Object e, StackTrace? st) => Icon(
                Icons.school,
                size: large ? 56 : 30,
                color: const Color(0xFF0E7569))),
        const SizedBox(height: 2),
        Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: large ? 22 : 15,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
                color: const Color(0xFF0B4F45),
                fontFamily: 'SolaimanLipi')),
      ],
    );

class _NotePdfScreen extends StatefulWidget {
  const _NotePdfScreen(
      {required this.title,
      required this.subtitle,
      required this.filename,
      required this.items,
      this.formulaBranding = false,
      this.onDownloaded});
  final String title;
  final String subtitle;
  final String filename;
  final List<NotePdfItem> items;
  final bool formulaBranding;
  final Future<void> Function()? onDownloaded;
  @override
  State<_NotePdfScreen> createState() => _NotePdfScreenState();
}

class _NotePdfScreenState extends State<_NotePdfScreen> {
  final GlobalKey _pageKey = GlobalKey();
  late List<List<NotePdfItem>> _pages = _paginate();
  List<List<NotePdfItem>> _paginate() => paginateNoteItems(widget.items,
      firstUsable: widget.formulaBranding ? 740 : 940,
      usable: widget.formulaBranding ? 972 : 940);
  int _page = 0;
  bool _working = false;
  bool _cancelled = false;

  @override
  void didUpdateWidget(_NotePdfScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // ff M9: নতুন items এলে পুরনো পৃষ্ঠা নয়।
    if (!identical(oldWidget.items, widget.items) ||
        oldWidget.formulaBranding != widget.formulaBranding) {
      _pages = _paginate();
      _page = 0;
    }
  }

  @override
  void dispose() {
    _cancelled = true; // ff M9: back চাপলে capture/save থামবে
    super.dispose();
  }
  bool _downloadNotified = false;
  String? _error;

  Widget _pageWidget(int pi) {
    return Container(
      width: 794,
      height: 1123,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(48, 44, 48, 44),
      child: Stack(children: <Widget>[
        // eg audit: note PDF-ও Settings watermark মানে।
        if (Store.instance.watermarkEnabled)
          Positioned.fill(child: paperWatermark('Examelia')),
        Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.formulaBranding && pi == 0) ...<Widget>[
                Center(child: _formulaPdfBrand(large: true)),
                const SizedBox(height: 6),
              ],
              if (pi == 0) ...<Widget>[
                if (!widget.formulaBranding)
                  const Text('Examelia',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0E7569),
                          fontFamily: 'HindSiliguri')),
                Text(widget.title,
                    style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                        fontFamily: 'HindSiliguri')),
                Text(widget.subtitle, style: _noteSmall),
                const SizedBox(height: 8),
                Container(height: 2, color: const Color(0xFF0E7569)),
              ],
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: 698,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (final NotePdfItem item in _pages[pi])
                            item.builder(),
                        ]),
                  ),
                ),
              ),
              if (widget.formulaBranding) ...<Widget>[
                const SizedBox(height: 6),
                Container(height: 1.5, color: const Color(0xFF0E7569)),
                const SizedBox(height: 6),
                Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Image.asset('assets/logo.png',
                          width: 34,
                          height: 34,
                          cacheWidth: 102,
                          errorBuilder:
                              (BuildContext c, Object e, StackTrace? st) =>
                                  const Icon(Icons.school,
                                      size: 30, color: Color(0xFF0E7569))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(
                              _formulaPdfTaglines[
                                  pi % _formulaPdfTaglines.length],
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.3,
                                  color: Color(0xFF0B4F45),
                                  fontFamily: 'SolaimanLipi'))),
                      Text('${pi + 1}/${_pages.length}', style: _noteSmall),
                    ]),
              ] else
                Text('Examelia · ${pi + 1}/${_pages.length}',
                    textAlign: TextAlign.center, style: _noteSmall),
            ]),
      ]),
    );
  }

  Future<void> _download() async {
    if (_working || widget.items.isEmpty) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final List<Uint8List> pagePngs = <Uint8List>[];
      for (int pi = 0; pi < _pages.length; pi++) {
        if (!mounted || _cancelled) return;
        setState(() => _page = pi);
        await WidgetsBinding.instance.endOfFrame;
        final RenderRepaintBoundary boundary = _pageKey.currentContext!
            .findRenderObject()! as RenderRepaintBoundary;
        Uint8List? png;
        for (final double ratio in paperCaptureRatios(
            width: 794,
            height: 1123,
            fontSize: widget.formulaBranding ? 17 : 15,
            pages: _pages.length)) {
          try {
            final ui.Image image = await boundary
                .toImage(pixelRatio: ratio)
                .timeout(const Duration(seconds: 15));
            try {
              final ByteData? data =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              if (data == null) throw StateError('png-null');
              png = data.buffer.asUint8List();
            } finally {
              image.dispose();
            }
            break;
          } catch (_) {
            png = null;
          }
        }
        if (png == null) throw StateError('capture-failed');
        pagePngs.add(png);
        // dt: প্রতি পৃষ্ঠার পর yield — বড় সূত্র PDF-এ শেষের
        // দিকে Page Unresponsive/fail হতো (akter)।
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
      await Future<void>.delayed(const Duration(milliseconds: 16));
      // ed: save isolate-এ — বড় সূত্র PDF-এ screen জমবে না।
      // hd: প্রতি পৃষ্ঠায় QR/web link-এর clickable জায়গা।
      final List<List<Map<String, dynamic>>> pdfLinks =
          <List<Map<String, dynamic>>>[];
      for (int pi = 0; pi < _pages.length; pi++) {
        final List<Map<String, dynamic>> pageLinks =
            <Map<String, dynamic>>[];
        final double headerH = pi == 0
            ? (widget.formulaBranding ? 172 : 90)
            : 0;
        final double footerH = widget.formulaBranding ? 54 : 24;
        final double expandedH = 1123 - 88 - headerH - footerH;
        double contentH = 0;
        for (final NotePdfItem it in _pages[pi]) {
          contentH += it.estimatedHeight;
        }
        final double scale =
            contentH <= 0 ? 1 : math.min(1, expandedH / contentH);
        double offset = 0;
        for (final NotePdfItem it in _pages[pi]) {
          void addLink(String? url, double top, double h) {
            if (url == null || h <= 0) return;
            pageLinks.add(<String, dynamic>{
              'url': url,
              'x': 48 * PdfPageFormat.a4.width / 794,
              'y': (44 + headerH + (offset + top) * scale) *
                  PdfPageFormat.a4.height /
                  1123,
              'w': 698 * scale * PdfPageFormat.a4.width / 794,
              'h': h * scale * PdfPageFormat.a4.height / 1123,
            });
          }

          addLink(it.qrUrl, it.qrTop, it.qrHeight);
          addLink(it.linkUrl, it.linkTop, it.linkHeight);
          offset += it.estimatedHeight;
        }
        pdfLinks.add(pageLinks);
      }
      final Uint8List bytes = await buildImagePdfBytes(
        title: widget.title,
        pages: pagePngs,
        width: PdfPageFormat.a4.width,
        height: PdfPageFormat.a4.height,
        timeout: const Duration(seconds: 120),
        links: pdfLinks,
      );
      pagePngs.clear(); // ff H4: PNG আর ধরে রাখা নয়
      if (!mounted || _cancelled) return;
      await savePdfBytes(context, bytes: bytes, filename: widget.filename);
      // আসল download সফল — তবেই quota record (ea)। একই
      // preview থেকে বারবার download-এ একবারই।
      if (!_downloadNotified && widget.onDownloaded != null) {
        try {
          await widget.onDownloaded!();
          // fj audit: record সফল হলেই notified — ব্যর্থ হলে
          // পরের download-এ আবার চেষ্টা হবে।
          _downloadNotified = true;
        } catch (_) {}
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr('PDF বানানো যায়নি — আবার চেষ্টা করো',
            'Could not make the PDF — please try again'));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // ea: items খালি হলে _pages খালি — clamp(0, -1) crash
    // হতো। ফাঁকা অবস্থা দেখাও, Download বন্ধ।
    if (_pages.isEmpty) {
      return Scaffold(
        appBar: AppBar(
            title: Text(widget.title), actions: <Widget>[fontSizeTopButton()]),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr('এখানে PDF বানানোর মতো কিছু নেই।',
                  'There is nothing here to make a PDF from.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, height: 1.45),
            ),
          ),
        ),
      );
    }
    final int pi = _page.clamp(0, _pages.length - 1);
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.title), actions: <Widget>[fontSizeTopButton()]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: <Widget>[
            if (_pages.length > 1) ...<Widget>[
              IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed:
                      pi <= 0 ? null : () => setState(() => _page = pi - 1)),
              Text('${pi + 1}/${_pages.length}'),
              IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: pi >= _pages.length - 1
                      ? null
                      : () => setState(() => _page = pi + 1)),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _working ? null : _download,
                icon: _working
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator())
                    : const Icon(Icons.download_outlined),
                label: Text(tr('Download করো', 'Download')),
              ),
            ),
          ]),
        ),
      ),
      body: Stack(children: <Widget>[
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.noScaling),
              child: RepaintBoundary(key: _pageKey, child: _pageWidget(pi)),
            ),
          ),
        ),
        if (_error != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Card(
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(_error!, textAlign: TextAlign.center))),
          ),
      ]),
    );
  }
}

/// Save/share কোন ধাপে fail হলো — preview-তে OMR-SAVE-<type> /
/// OMR-SHARE-<type> code দেখানোর জন্য। চুপচাপ হারিয়ে যাওয়া নয়।
class PdfSaveStageException implements Exception {
  const PdfSaveStageException(this.stage, this.cause);
  final String stage; // 'SAVE' বা 'SHARE'
  final Object cause;
  @override
  String toString() => 'PdfSaveStageException($stage, $cause)';
}

/// Native Downloads save — ef: 8s timeout-এ fallback share
/// শুরু হলে native পরে শেষ হয়ে duplicate ফাইল হতো। এখন
/// আসল future-টাই আরও অপেক্ষা করে; তবু শেষ না হলে
/// PdfSaveStageException('SAVE', Timeout) — caller share
/// fallback-এ যাবে না, Downloads যাচাই করতে বলবে।
Future<String?> _nativeSavePdf(Uint8List bytes, String filename) async {
  final Future<String?> future = const MethodChannel('examelia/downloads')
      .invokeMethod<String>('savePdf', <String, dynamic>{
    'bytes': bytes,
    'filename': filename,
  });
  try {
    return await future.timeout(const Duration(seconds: 15));
  } on TimeoutException {
    try {
      return await future.timeout(const Duration(seconds: 15));
    } on TimeoutException catch (e) {
      throw PdfSaveStageException('SAVE', e);
    }
  }
}

/// তৈরি PDF download/save করে সব জায়গায় একইভাবে, শেষে
/// নিশ্চিত বার্তা দেখায় — web-এ চুপচাপ pop হয়ে গেলে
/// download হয়েছে কিনা বোঝা যেত না। সব fallback fail হলে
/// PdfSaveStageException throw হয়, caller preview-তেই
/// error+retry দেখায় (silent pop নয়)।
Future<void> savePdfBytes(
  BuildContext context, {
  required Uint8List bytes,
  required String filename,
  bool printMode = false,
}) async {
  filename = sanitizePdfFilename(filename);
  if (printMode) {
    try {
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: filename)
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      throw PdfSaveStageException('SHARE', e);
    }
    return;
  }
  if (kIsWeb) {
    bool direct = false;
    try {
      direct = downloadBytesWeb(bytes, filename);
    } catch (_) {
      direct = false;
    }
    if (!direct) {
      try {
        await Printing.sharePdf(bytes: bytes, filename: filename)
            .timeout(const Duration(seconds: 30));
      } catch (e) {
        throw PdfSaveStageException('SHARE', e);
      }
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        icon: const Icon(Icons.download_done, size: 36),
        // ff M11: browser block করলে মিথ্যা সফল বার্তা নয়।
        title: Text(tr('Download শুরু হয়েছে', 'Download started')),
        content: Text(
          tr('ফাইলটা Downloads-এ না এলে নিচের বাটনে আবার চাপো:\n$filename',
              'If the file does not appear in Downloads, tap below again:\n$filename'),
          style: const TextStyle(height: 1.45),
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              try {
                if (!downloadBytesWeb(bytes, filename)) {
                  await Printing.sharePdf(bytes: bytes, filename: filename)
                      .timeout(const Duration(seconds: 30));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(tr(
                          'Download হয়নি — আবার চেষ্টা করো (OMR-SHARE-${e.runtimeType})',
                          'Download failed — please try again (OMR-SHARE-${e.runtimeType})'))));
                }
              }
            },
            icon: const Icon(Icons.download_outlined),
            label: Text(tr('আবার download', 'Download again')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr('ঠিক আছে', 'OK')),
          ),
        ],
      ),
    );
    return;
  }
  // Mobile: একই নামের ফাইল আগে থাকলে MediaStore save
  // আটকে যেতে পারে — সময়সহ আলাদা নামে সেভ হয়।
  final DateTime now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final String stem = filename.toLowerCase().endsWith('.pdf')
      ? filename.substring(0, filename.length - 4)
      : filename;
  final String uniqueName = '$stem-${now.year}${two(now.month)}${two(now.day)}-'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}'
      '-${now.millisecond.toString().padLeft(3, '0')}.pdf';
  String? savedPath;
  try {
    savedPath = await _nativeSavePdf(bytes, uniqueName);
  } on PdfSaveStageException {
    // ef: native save এখনো চলতে পারে — duplicate share নয়,
    // আসল ফল যাচাইয়ের বার্তা।
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'Save-এ দেরি হচ্ছে — Downloads/Examelia folder-এ ফাইল এসেছে কিনা দেখো, তারপর দরকার হলে আবার চেষ্টা করো।',
              'Saving is taking long — check the Downloads/Examelia folder before retrying.'))));
    }
    rethrow;
  } catch (_) {
    savedPath = null;
  }
  if (!context.mounted) return;
  if (savedPath == null || savedPath.isEmpty) {
    // Downloads/Examelia-তে save হয়নি — share, সেটাও না হলে
    // print; দুটোই fail হলে OMR-SHARE code-সহ throw।
    // ef: share cancel করলে print/download dialog নয়।
    bool shared = false;
    try {
      shared = await Printing.sharePdf(bytes: bytes, filename: uniqueName)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException catch (e) {
      // ff M11: share sheet হয়তো এখনো খোলা — দ্বিতীয়
      // dialog (print) খোলা নয়, অপেক্ষার বার্তা।
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'Share-এ দেরি হচ্ছে — একটু অপেক্ষা করো, না হলে আবার চেষ্টা করো।',
                'Sharing is taking long — wait a bit, then retry.'))));
      }
      throw PdfSaveStageException('SHARE', e);
    } catch (_) {
      try {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: uniqueName)
            .timeout(const Duration(seconds: 30));
        shared = true;
      } catch (e) {
        throw PdfSaveStageException('SHARE', e);
      }
    }
    if (!shared) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('Share বাতিল হয়েছে — ফাইল সেভ হয়নি।',
                'Share cancelled — the file was not saved.'))));
      }
      throw PdfSaveStageException('SHARE', StateError('share-cancelled'));
    }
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
            try {
              await Printing.sharePdf(bytes: bytes, filename: uniqueName)
                  .timeout(const Duration(seconds: 20));
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(tr(
                        'Share হয়নি — আবার চেষ্টা করো (OMR-SHARE-${e.runtimeType})',
                        'Share failed — please try again (OMR-SHARE-${e.runtimeType})'))));
              }
            }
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
}

/// OMR preview সরাসরি push — SYNCHRONOUS, কোনো await নেই।
/// আগে Generate → downloadPaperPdf → _loadHeader (prefs typed
/// read) + PaperFormat.load await শেষ না হলে preview খুলতই
/// না; throw/hang হলে Home-এ ফিরে যেত, error-ও দেখাত না
/// (akter, ২০২৬-১২-২৫)। OMR-এর header/format লাগেই না:
/// dialog-এর তথ্যই sheet-এ বসে, মাপ default PaperFormat।
/// Paper (non-OMR) PDF আগের মতোই _loadHeader/PaperFormat.load
/// ব্যবহার করে — সেটা বদলায়নি।
void pushOmrPreview(
  NavigatorState navigator, {
  required String title,
  List<Question> questions = const <Question>[],
  OmrOptions? omrOptions,
  bool printMode = false,
}) {
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => _PaperPdfScreen(
        title: title,
        questions: questions,
        header: const <String, String>{},
        includeAnswers: false,
        answerKeyOnly: false,
        format: PaperFormat(),
        printMode: printMode,
        omr: true,
        omrOptions: omrOptions,
      ),
    ),
  );
}

Future<void> downloadPaperPdf(
  BuildContext context, {
  required String title,
  required List<Question> questions,
  bool includeAnswers = false,
  bool answerKeyOnly = false,
  bool printMode = false,
  bool omr = false,
  String setLabel = '',
  Map<String, String>? headerOverride,
  PaperFormat? formatOverride,
  OmrOptions? omrOptions,
  bool boardPaper = false,
}) async {
  if (omr) {
    // Zero awaits before push: async function-এর body প্রথম
    // await পর্যন্ত synchronous চলে, তাই preview সঙ্গে সঙ্গে।
    pushOmrPreview(
      Navigator.of(context),
      title: title,
      questions: questions,
      omrOptions: omrOptions,
      printMode: printMode,
    );
    return;
  }
  // Prefs আটকে গেলে PDF download চিরকাল ঝুলে থাকবে না
  // (akter, ২০২৬-১২-২৬: PDF download হচ্ছে না + slow):
  // ৩ সেকেন্ডে না এলে default header/format দিয়েই এগোবে।
  final Map<String, String> header = headerOverride ??
      await _loadHeader(questions)
          .timeout(const Duration(seconds: 3),
              onTimeout: () => paperHeaderDefaults(questions))
          .catchError((Object _) => paperHeaderDefaults(questions));
  final PaperFormat loaded = formatOverride ??
      await PaperFormat.load()
          .timeout(const Duration(seconds: 3), onTimeout: PaperFormat.new)
          .catchError((Object _) => PaperFormat());
  // Preview ছাড়া সরাসরি PDF-তেও English default ১ কলাম —
  // eh: user-এর সেভ করা column বাছাই overwrite নয়; সেভ
  // করা format থাকলে সেটাই থাকবে।
  if (formatOverride == null &&
      paperDefaultColumns(questions) == 1 &&
      !loaded.columnsChosen) {
    loaded.columns = 1;
  }
  // উত্তরমালায় margin সবদিকে কমপক্ষে 0.5 inch (default-ও
  // তাই) — paper-এর ছোট বাছাই উত্তরমালায় কাটবে না।
  final PaperFormat format =
      answerKeyOnly ? paperAnswerKeyFormat(loaded) : loaded;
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
        omrOptions: omrOptions,
        boardPaper: boardPaper,
      ),
    ),
  );
}

/// Capture pixel ratio পৃষ্ঠার মাপ + font অনুযায়ী: ছোট
/// font-এ বেশি ratio (নইলে print ঝাপসা), বড় পৃষ্ঠা/অনেক
/// পৃষ্ঠায় মোট pixel cap (নইলে পুরনো ফোনে memory শেষ)।
/// Fail হলে ধাপে ধাপে কম ratio-তে আবার চেষ্টা।
List<double> paperCaptureRatios({
  required double width,
  required double height,
  required double fontSize,
  required int pages,
}) {
  final double desired = (15 / math.max(8, fontSize) * 1.7).clamp(1.4, 2.2);
  final double maxPixels = pages > 12
      ? 2200000
      : pages > 6
          ? 3000000
          : (kIsWeb ? 5500000 : 4500000);
  final double area = math.max(1, width * height);
  final double capped = math.min(desired, math.sqrt(maxPixels / area));
  final double first = capped.clamp(1.0, 2.2);
  return <double>[
    first,
    math.max(1.0, first * 0.8),
    math.max(0.85, first * 0.64),
  ];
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
    this.omrOptions,
    this.boardPaper = false,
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
  final OmrOptions? omrOptions;
  final bool boardPaper;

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
  bool _cancelled = false;
  // OMR (akter, ২০২৬-১২-২৪): Generate চাপলে সরাসরি
  // download নয় — আগে app-এর ভিতরে পুরো OMR preview,
  // ভিতরের Download icon/button চাপলেই download হবে।
  bool _omrPreview = false;
  String? _error;
  // Web: PDF তৈরি হলে auto-download নয়, Download বাটন —
  // browser user-এর চাপ ছাড়া download আটকে দেয়।
  Uint8List? _readyBytes;
  String _readyFilename = '';

  // উত্তরমালায় ফাঁকা উত্তরও নম্বরসহ "উত্তর নেই" হয়ে থাকবে —
  // নম্বরে ফাঁক থাকবে না।
  List<Question> get _list => widget.questions;

  /// A4 পৃষ্ঠা অনুযায়ী ভাগ (preview-র মতোই, একটু কম ধারণক্ষমতা
  /// যাতে পৃষ্ঠা উপচে না পড়ে)।
  late List<List<Question>> _omrPages = _computeOmrPages();
  // Tap-spacing preview-র মতোই PDF-তে — একবার load হয়।
  Map<String, List<double>> _spacing = const <String, List<double>>{};
  List<List<List<PaperBlock>>>? _flowPagesCache;
  List<List<List<PaperBlock>>> get _flowPages {
    if (widget.omr) return const <List<List<PaperBlock>>>[];
    return _flowPagesCache ??= paperFlowPaginate(_list, widget.format,
        withAnswers: widget.includeAnswers || widget.answerKeyOnly,
        answerOnly: widget.answerKeyOnly,
        headerHeight: paperHeaderHeight(widget.header,
            setLabel: widget.setLabel,
            answerKeyOnly: widget.answerKeyOnly,
            width: widget.format.previewWidth -
                widget.format.marginLeftPx -
                widget.format.marginRightPx),
        hasFooter: (widget.header['footer'] ?? '').isNotEmpty,
        boardPaper: widget.boardPaper,
        spacing: _spacing);
  }

  int get _pageCount => widget.omr ? _omrPages.length : _flowPages.length;
  List<List<Question>> _computeOmrPages() {
    if (widget.omr) {
      final int? want = widget.omrOptions?.count;
      final List<Question> mcqs = want != null
          ? List<Question>.generate(
              want.clamp(1, 500),
              (int i) => Question(
                  id: 'omr-$i',
                  classNo: 11,
                  division: '',
                  subject: '',
                  chapter: '',
                  source: 'general',
                  type: 'mcq',
                  stem: '',
                  options: const <String>['', '', '', '']))
          : widget.questions
              .where((Question q) => q.type.trim().toLowerCase() == 'mcq')
              .toList();
      // ৩০/৪০/৫০ সব এক পৃষ্ঠায় (akter, ২০২৬-১২-২৫);
      // ৫০-এর বেশি হলে প্রতি পৃষ্ঠায় ৫০।
      const int perPage = 50;
      final List<List<Question>> omrPages = <List<Question>>[];
      for (int i = 0; i < mcqs.length; i += perPage) {
        omrPages.add(mcqs.sublist(
            i, i + perPage > mcqs.length ? mcqs.length : i + perPage));
      }
      return omrPages.isEmpty ? <List<Question>>[<Question>[]] : omrPages;
    }
    return <List<Question>>[<Question>[]];
  }

  @override
  void initState() {
    super.initState();
    _omrPreview = widget.omr && !widget.printMode;
    if (_omrPreview) _working = false;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.omr) {
        // Preview pure widget — prefs/spacing কিছুই load নয়।
        // Print entry হলে সরাসরি vector PDF।
        if (widget.printMode && mounted) await _downloadOmrVector();
        return;
      }
      _spacing = await loadPaperSpacing();
      _flowPagesCache = null;
      if (mounted) await _capturePaperPdf();
    });
  }

  @override
  void didUpdateWidget(_PaperPdfScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // ff M9: questions/format বদলালে পুরনো pagination নয়।
    if (!identical(oldWidget.questions, widget.questions) ||
        !identical(oldWidget.format, widget.format) ||
        oldWidget.includeAnswers != widget.includeAnswers ||
        oldWidget.answerKeyOnly != widget.answerKeyOnly ||
        oldWidget.boardPaper != widget.boardPaper) {
      _flowPagesCache = null;
      _omrPages = _computeOmrPages();
    }
  }

  @override
  void dispose() {
    _cancelled = true; // ff M9
    super.dispose();
  }

  /// OMR-এর নম্বরগুলো: dialog-এ সংখ্যা দেওয়া থাকলে ১..সংখ্যা,
  /// নাহলে প্রশ্নপত্রে MCQ যেসব নম্বরে আছে সেগুলোই।
  List<int> _omrNumbers() {
    final int? count = widget.omrOptions?.count;
    if (count != null) {
      return List<int>.generate(count.clamp(1, 500), (int i) => i + 1);
    }
    return <int>[
      for (int i = 0; i < widget.questions.length; i++)
        if (widget.questions[i].type.trim().toLowerCase() == 'mcq') i + 1,
    ];
  }

  String get _omrFilename =>
      '${_fileName(widget.title, false).replaceAll('.pdf', '')}-omr.pdf';

  /// OMR Download (akter, ২০২৬-১২-২৫): preview থেকে Download
  /// চাপলেই সরাসরি vector PDF — screen-এর ছবি তোলা
  /// (RepaintBoundary.toImage) একদমই নয়। আগের পথে vector
  /// ছিল শুধু capture fail হলে fallback; ফোনে capture আটকে
  /// গেলে/ধীর হলে fallback পর্যন্ত পৌঁছাতই না, তাই mobile-এ
  /// বারবার download হতো না। এখন capture ধাপটাই নেই:
  /// buildOmrPdfBytes → savePdfBytes (mobile: Downloads/
  /// Examelia, সময়সহ আলাদা নাম, আটকালে share/print;
  /// web: ready card-এর Download বাটন + সরাসরি নামানোর চেষ্টা)।
  /// Preview (_omrWidget) আগের মতোই আছে, শুধু দেখার জন্য।
  Future<void> _startOmrDownload() async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
      _readyBytes = null;
    });
    await _downloadOmrVector();
  }

  Future<void> _downloadOmrVector() async {
    // কোন ধাপে fail: PDF বানানো / SAVE / SHARE — code-সহ
    // preview-তেই error+retry, silent pop কখনোই নয়।
    String stage = 'PDF';
    try {
      final Uint8List bytes = await buildOmrPdfBytes(
        options: widget.omrOptions ?? const OmrOptions(),
        numbers: _omrNumbers(),
        optionCounts: widget.omrOptions?.count != null
            ? const <int>[]
            : <int>[
                for (final Question q in widget.questions)
                  if (q.type.trim().toLowerCase() == 'mcq')
                    q.options.length.clamp(2, 5),
              ],
      ).timeout(const Duration(seconds: 25));
      if (!mounted) return;
      if (widget.printMode) {
        stage = 'SHARE';
        await savePdfBytes(context,
            bytes: bytes, filename: _omrFilename, printMode: true);
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (kIsWeb) {
        setState(() {
          _readyBytes = bytes;
          _readyFilename = _omrFilename;
        });
        // Download চাপের পর তৈরি: সরাসরি নামানোর চেষ্টা,
        // browser আটকালে ready card-এর Download বাটন আছেই।
        try {
          downloadBytesWeb(bytes, _omrFilename);
        } catch (e) {
          if (mounted) {
            setState(() => _error = tr(
                'সরাসরি download হয়নি — নিচের Download বাটন চাপো (OMR-SAVE-${e.runtimeType})',
                'Direct download failed — tap the Download button below (OMR-SAVE-${e.runtimeType})'));
          }
        }
        return;
      }
      stage = 'SAVE';
      // Mobile: Downloads/Examelia, সময়সহ আলাদা নাম;
      // save না হলে share/print fallback savePdfBytes-এর ভেতরে।
      await savePdfBytes(context, bytes: bytes, filename: _omrFilename);
      // সফল হলেও preview-তেই থাকো — নিজে back চাপলেই ফিরবে।
    } catch (e) {
      if (mounted) {
        final String code = e is PdfSaveStageException
            ? 'OMR-${e.stage}-${e.cause.runtimeType}'
            : 'OMR-$stage-${e.runtimeType}';
        setState(() {
          _error = tr('OMR download হয়নি — আবার চেষ্টা করো ($code)',
              'OMR download failed — please try again ($code)');
        });
      }
    } finally {
      if (mounted && _working) setState(() => _working = false);
    }
  }

  /// Frame-এর জন্য অপেক্ষা, কিন্তু চিরকাল নয়: কোনো কারণে
  /// frame না এলে (route transition/overlay) endOfFrame
  /// ঝুলে থেকে পুরো PDF download আটকে দিত, spinner ঘুরতেই
  /// থাকত। ১.৫ সেকেন্ড পর এগিয়ে যাওয়া হয়।
  Future<void> _waitFrame() async {
    WidgetsBinding.instance.scheduleFrame();
    try {
      await WidgetsBinding.instance.endOfFrame
          .timeout(const Duration(milliseconds: 1500));
    } catch (_) {}
  }

  Future<void> _capturePaperPdf() async {
    // OMR কখনোই capture পথে যাবে না — কোনো entry (Home,
    // paper, saved set) বা print থেকেই আসুক, vector-ই শেষ কথা।
    if (widget.omr) {
      await _downloadOmrVector();
      return;
    }
    try {
      final List<Uint8List> pagePngs = <Uint8List>[];
      final int totalPages = _pageCount;
      if (totalPages <= 0) {
        // ea: প্রশ্ন খালি হলে clamp/capture crash নয় — ফাঁকা অবস্থা।
        if (mounted) {
          setState(() {
            _working = false;
            _error = tr('এখানে PDF বানানোর মতো প্রশ্ন নেই।',
                'There are no questions here to make a PDF from.');
          });
        }
        return;
      }
      for (int pi = 0; pi < totalPages; pi++) {
        if (!mounted || _cancelled) return;
        setState(() => _capturePage = pi);
        // এই পৃষ্ঠা paint হওয়া পর্যন্ত অপেক্ষা করো।
        await _waitFrame();
        // Figure (network/data) আসলেই load হওয়া পর্যন্ত
        // precache await — আগে fixed 900ms delay-তে ধীর
        // network-এ ফাঁকা/placeholder ছেপে যেত, আর stimulus/
        // passage/option-এর figure ধরা পড়ত না। Timeout-এ
        // এগিয়ে যাওয়া হয় (offline-এ PDF আটকাবে না)।
        final Set<String> figSpecs = <String>{};
        for (final PaperBlock b
            in _flowPages[pi].expand((List<PaperBlock> c) => c)) {
          if (b.kind == 'figure') figSpecs.add(b.text.trim());
          figSpecs.addAll(splitFigures(b.text).$2);
          for (final String opt in b.q.options) {
            figSpecs.addAll(splitFigures(opt).$2);
          }
          figSpecs.addAll(splitFigures(b.q.answer).$2);
        }
        final List<Future<void>> precaches = <Future<void>>[];
        for (final String spec in figSpecs) {
          // ff H3: render-এর হুবহু একই ResizeImage provider।
          final ImageProvider? provider = figureImageProvider(spec);
          if (provider != null && mounted) {
            precaches.add(precacheImage(provider, context)
                .timeout(const Duration(seconds: 6))
                .catchError((Object _) {}));
          }
        }
        if (precaches.isNotEmpty) {
          try {
            await Future.wait(precaches).timeout(const Duration(seconds: 8));
          } catch (_) {}
          await _waitFrame();
        }
        if (!mounted || _cancelled) return;
        final RenderRepaintBoundary boundary = _pageKey.currentContext!
            .findRenderObject()! as RenderRepaintBoundary;
        // পুরনো ফোনে 2.6x capture-এ memory শেষ হয়ে PDF fail হতো
        // (internet-এর দোষ নয়, PDF পুরোপুরি offline/local)।
        // 2.0x-এ print পরিষ্কার থাকে; fail হলে ধাপে ধাপে কমিয়ে
        // আবার চেষ্টা হয়, যাতে PDF যেভাবেই হোক তৈরি হয়।
        Uint8List? png;
        Object? lastError;
        // Mobile-এ 2.0x capture-এ memory চাপ বেশি (OMR-এর অনেক
        // bubble) — 1.6x থেকে শুরু, fail হলে কমে।
        // Capture ratio কম = PNG encode + PDF save অনেক
        // হালকা (আগে web 2.0x-এ প্রতি পৃষ্ঠা ভারী হয়ে
        // download slow/আটকে যেত)। 1.5x-এও print পরিষ্কার।
        final List<double> ratios = paperCaptureRatios(
            width: widget.format.previewWidth,
            height: widget.format.previewHeight,
            fontSize: widget.format.fontSize,
            pages: totalPages);
        for (final double ratio in ratios) {
          try {
            final ui.Image image = await boundary
                .toImage(pixelRatio: ratio)
                .timeout(const Duration(seconds: 15));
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
        pagePngs.add(png);
        // প্রতি পৃষ্ঠার পর UI-কে এক frame শ্বাস নিতে দাও —
        // নাহলে spinner-সহ পুরো screen জমে slow মনে হয়।
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
      if (!mounted || _cancelled) return;
      // ed: save isolate-এ — spinner/screen জমবে না।
      final Uint8List bytes = await buildImagePdfBytes(
        title: widget.title,
        pages: pagePngs,
        width: widget.format.pdfFormat.width,
        height: widget.format.pdfFormat.height,
      );
      pagePngs.clear(); // ff H4
      if (!mounted || _cancelled) return;
      final String filename = _fileName(widget.title, widget.answerKeyOnly);
      if (widget.printMode) {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: filename)
            .timeout(const Duration(seconds: 30));
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (kIsWeb) {
        if (mounted) {
          setState(() {
            _working = false;
            _readyBytes = bytes;
            _readyFilename = filename;
          });
        }
        return;
      }
      // Mobile: share sheet নয় — সরাসরি Downloads/Examelia
      // folder-এ save (folder অ্যাপ নিজেই বানায়, Android 10+
      // MediaStore দিয়ে; পুরনো ফোনে app-এর Examelia folder-এ)।
      String? savedPath;
      try {
        // ef: আসল native ফল পর্যন্ত অপেক্ষা — timeout-এ
        // fallback share হয়ে duplicate ফাইল নয়।
        savedPath = await _nativeSavePdf(bytes, filename);
      } on PdfSaveStageException {
        if (!mounted) return;
        setState(() {
          _working = false;
          _error = tr(
              'Save-এ দেরি হচ্ছে — Downloads/Examelia folder-এ ফাইল এসেছে কিনা দেখো, তারপর দরকার হলে আবার চেষ্টা করো।',
              'Saving is taking long — check the Downloads/Examelia folder before retrying.');
        });
        return;
      } catch (_) {
        savedPath = null;
      }
      if (!mounted) return;
      if (savedPath == null || savedPath.isEmpty) {
        // Save না হলে share sheet, সেটাও fail হলে print preview
        // (সেখান থেকে Save as PDF) — কোনোভাবেই আটকে থাকবে না।
        // ef: share cancel করলে print dialog নয়।
        bool shared = false;
        try {
          shared = await Printing.sharePdf(bytes: bytes, filename: filename)
              .timeout(const Duration(seconds: 30));
        } on TimeoutException {
          // ff M11: দ্বিতীয় dialog নয়।
          if (mounted) {
            setState(() {
              _working = false;
              _error = tr(
                  'Share-এ দেরি হচ্ছে — একটু অপেক্ষা করে আবার চেষ্টা করো।',
                  'Sharing is taking long — wait a bit and retry.');
            });
          }
          return;
        } catch (_) {
          await Printing.layoutPdf(onLayout: (_) async => bytes, name: filename)
              .timeout(const Duration(seconds: 30));
          shared = true;
        }
        if (!shared) {
          if (mounted) {
            setState(() {
              _working = false;
              _error = tr('Share বাতিল হয়েছে — ফাইল সেভ হয়নি।',
                  'Share cancelled — the file was not saved.');
            });
          }
          return;
        }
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
          _error = tr(
              'PDF বানানো যায়নি — আবার চেষ্টা করো (PDF-${e.runtimeType})',
              'Could not make the PDF — please try again (PDF-${e.runtimeType})');
        });
      }
    }
  }

  Widget _headerWidget() => paperHeaderWidget(widget.header,
      setLabel: widget.setLabel, answerKeyOnly: widget.answerKeyOnly);

  Widget _omrWidget(List<Question> page, int startSerial) {
    final OmrOptions o = widget.omrOptions ?? const OmrOptions();
    final bool en = o.english;
    String t(String bn, String eng) => en ? eng : bn;
    String n(int v) => en
        ? '$v'
        : '$v'.replaceAllMapped(
            _eoRe6, (Match m) => '০১২৩৪৫৬৭৮৯'[int.parse(m.group(0)!)]);
    final List<String> letters = en
        ? const <String>['A', 'B', 'C', 'D', 'E']
        : const <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
    const TextStyle ink = TextStyle(color: Colors.black);
    Widget bubble(String label, double size) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black, width: 1.4)),
          child: Text(label,
              maxLines: 1,
              style: TextStyle(
                  fontSize: size * 0.42, color: Colors.black, height: 1)),
        );
    Widget digitGrid(String title, int digits) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title,
                style: ink.copyWith(
                    fontSize: 14, fontWeight: FontWeight.w800, height: 1.15)),
            const SizedBox(height: 4),
            Row(children: <Widget>[
              for (int i = 0; i < digits; i++)
                Container(
                    width: 20,
                    height: 24,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                        border: Border.all(color: Colors.black, width: 1.3))),
            ]),
            const SizedBox(height: 5),
            for (int r = 0; r < 10; r++)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(children: <Widget>[
                  for (int i = 0; i < digits; i++)
                    // বাক্স 20 + ফাঁক 3 = pitch 23; বৃত্ত 17-কে
                    // 20 চওড়া ঘরের মাঝখানে — column বাক্সের
                    // ঠিক বরাবর (screenshot-এর সরে যাওয়া fix)।
                    Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: SizedBox(
                            width: 20, child: Center(child: bubble(n(r), 17)))),
                ]),
              ),
          ],
        );
    Widget field(String label, String value, double w) => SizedBox(
          width: w,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ink.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        height: 1.15)),
                SizedBox(
                    height: 21,
                    child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Text(value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                ink.copyWith(fontSize: 14.5, height: 1.15)))),
                Container(height: 1.6, color: Colors.black),
              ]),
        );
    // নম্বর: মূল প্রশ্নপত্রের নম্বরই (mixed paper-এ ফাঁক থাকবে)।
    // eg audit: indexOf নয় — একই প্রশ্ন দুবার থাকলে দুটোই
    // প্রথমটার নম্বর পেত। MCQ ক্রমের offset (startSerial)
    // ধরে _omrNumbers থেকে নেওয়া হয়, PDF-এর সঙ্গে হুবহু।
    final List<int> allNumbers = _omrNumbers();
    final List<int> numbers = List<int>.generate(
        page.length,
        (int i) => startSerial + i < allNumbers.length
            ? allNumbers[startSerial + i]
            : startSerial + i + 1);
    final (double omrBubble, double omrVPad) =
        omrPreviewRowMetrics(page.length);
    Widget questionRow(int idx) {
      final int opts =
          o.count != null ? 4 : page[idx].options.length.clamp(2, 5);
      return Padding(
        padding: EdgeInsets.symmetric(vertical: omrVPad),
        child: Row(children: <Widget>[
          SizedBox(
              width: 42,
              child: Text('${n(numbers[idx])}.',
                  style: ink.copyWith(
                      fontSize: omrBubble * 0.74,
                      fontWeight: FontWeight.w800,
                      height: 1.15))),
          for (int j = 0; j < opts; j++) ...<Widget>[
            bubble(letters[j], omrBubble),
            const SizedBox(width: 42),
          ],
        ]),
      );
    }

    final int half = (page.length / 2).ceil();
    return Container(
      decoration:
          BoxDecoration(border: Border.all(color: Colors.black, width: 2)),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(o.institution.isEmpty ? 'Examelia' : o.institution,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ink.copyWith(
                  fontSize: 30, fontWeight: FontWeight.w900, height: 1.15)),
          Text(
              t('বহুনির্বাচনি অভীক্ষা উত্তরপত্র',
                  'Multiple Choice Answer Sheet (OMR)'),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ink.copyWith(
                  fontSize: 18, fontWeight: FontWeight.w800, height: 1.15)),
          const SizedBox(height: 7),
          Container(height: 1.6, color: Colors.black),
          const SizedBox(height: 7),
          Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                field(t('পরীক্ষার নাম', 'Exam name'), o.examName, 300),
                field(t('বিষয়', 'Subject'), o.subject, 190),
                field(t('তারিখ', 'Date'), o.date, 130),
              ]),
          const SizedBox(height: 9),
          Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                digitGrid(t('রোল নম্বর', 'Roll No.'), 6),
                digitGrid(t('রেজিস্ট্রেশন নম্বর', 'Registration No.'), 10),
                digitGrid(t('বিষয় কোড', 'Subject Code'), 3),
                Column(children: <Widget>[
                  Text(t('সেট কোড', 'Set Code'),
                      maxLines: 1,
                      style: ink.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          height: 1.15)),
                  const SizedBox(height: 4),
                  SizedBox(
                      width: 56,
                      child: Center(
                          child: Container(
                              width: 25,
                              height: 25,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  border: Border.all(
                                      color: Colors.black, width: 1.3)),
                              child: Text(o.setLabel,
                                  maxLines: 1,
                                  style: ink.copyWith(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      height: 1.15))))),
                  const SizedBox(height: 8),
                  for (final String l in letters.take(
                      page.any((Question q) => q.options.length >= 5) ? 5 : 4))
                    Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: SizedBox(
                            width: 56, child: Center(child: bubble(l, 27)))),
                ]),
              ]),
          const SizedBox(height: 6),
          Container(height: 1.6, color: Colors.black),
          const SizedBox(height: 6),
          Text(
              t('নির্দেশনা: কালো বলপয়েন্ট কলম দিয়ে সঠিক উত্তরের বৃত্তটি সম্পূর্ণ ভরাট করো।',
                  'Instruction: Fill the correct bubble completely with a black ballpoint pen.'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ink.copyWith(fontSize: 13.5, height: 1.2)),
          const SizedBox(height: 6),
          Row(children: <Widget>[
            Text(t('উদাহরণ:', 'Example:'),
                style: ink.copyWith(fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(width: 14),
            Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                    color: Colors.black, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text(t('সঠিক', 'Correct'), style: ink.copyWith(fontSize: 14)),
            const SizedBox(width: 42),
            Text(t('ভুল:', 'Wrong:'),
                style: ink.copyWith(fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(width: 12),
            // অর্ধেক ভরাট
            Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black, width: 1.4),
                    gradient: const LinearGradient(
                        colors: <Color>[Colors.black, Colors.white],
                        stops: <double>[0.5, 0.5]))),
            const SizedBox(width: 14),
            bubble('✓', 24),
            const SizedBox(width: 14),
            bubble('✗', 24),
            const SizedBox(width: 14),
            Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black, width: 1.4)),
                child: bubble('', 20)),
            const SizedBox(width: 14),
            Row(children: <Widget>[
              Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                      color: Colors.black, shape: BoxShape.circle)),
              const SizedBox(width: 3),
              Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                      color: Colors.black, shape: BoxShape.circle)),
            ]),
          ]),
          const SizedBox(height: 7),
          Container(height: 1.6, color: Colors.black),
          const SizedBox(height: 4),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Expanded(
                child: Column(children: <Widget>[
              for (int i = 0; i < half; i++) questionRow(i),
            ])),
            Container(
                width: 1.2,
                height: half * (omrBubble + omrVPad * 2),
                color: Colors.black54),
            const SizedBox(width: 26),
            Expanded(
                child: Column(children: <Widget>[
              for (int i = half; i < page.length; i++) questionRow(i),
            ])),
          ]),
          const SizedBox(height: 8),
          Row(children: <Widget>[
            Expanded(
              child: Text(
                  t('পরীক্ষার্থীর স্বাক্ষর: ________________',
                      "Candidate's signature: ________________"),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ink.copyWith(fontSize: 12.5, height: 1.15)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                  t('পরিদর্শকের স্বাক্ষর: ________________',
                      "Invigilator's signature: ________________"),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: ink.copyWith(fontSize: 12.5, height: 1.15)),
            ),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_pageCount <= 0) {
      return Scaffold(
        appBar: AppBar(
            title: Text(widget.omr ? tr('OMR শিট', 'OMR sheet') : widget.title),
            actions: <Widget>[fontSizeTopButton()]),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _error ??
                  tr('এখানে PDF বানানোর মতো প্রশ্ন নেই।',
                      'There are no questions here to make a PDF from.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, height: 1.45),
            ),
          ),
        ),
      );
    }
    final int pi = _capturePage.clamp(0, _pageCount - 1);
    int serial = 0;
    if (widget.omr) {
      for (int i = 0; i < pi; i++) {
        serial += _omrPages[i].length;
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.omr ? tr('OMR শিট', 'OMR sheet') : widget.title),
        actions: <Widget>[
          fontSizeTopButton(),
          if (_omrPreview && !_working && _readyBytes == null)
            IconButton(
              tooltip: tr('Download করো', 'Download'),
              icon: const Icon(Icons.download_outlined),
              onPressed: _startOmrDownload,
            ),
        ],
      ),
      bottomNavigationBar: _omrPreview && !_working && _readyBytes == null
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: <Widget>[
                    if (_pageCount > 1) ...<Widget>[
                      IconButton(
                        tooltip: tr('আগের পৃষ্ঠা', 'Previous page'),
                        icon: const Icon(Icons.chevron_left),
                        onPressed: pi <= 0
                            ? null
                            : () => setState(() => _capturePage = pi - 1),
                      ),
                      Flexible(
                        child: Text(
                            tr('পৃষ্ঠা ${numStr(pi + 1)}/${numStr(_pageCount)}',
                                'Page ${pi + 1}/$_pageCount'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                      IconButton(
                        tooltip: tr('পরের পৃষ্ঠা', 'Next page'),
                        icon: const Icon(Icons.chevron_right),
                        onPressed: pi >= _pageCount - 1
                            ? null
                            : () => setState(() => _capturePage = pi + 1),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _startOmrDownload,
                        icon: const Icon(Icons.download_outlined),
                        label: Text(tr('Download করো', 'Download'),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: Stack(
        children: <Widget>[
          if (widget.omr)
            // পুরো OMR sheet একসঙ্গে FittedBox scale-down: ফোনের
            // প্রস্থ/font scale যাই হোক, ভেতরের Row/Column
            // RenderFlex overflow করবে না — sheet ছোট হয়ে
            // পুরোটাই দেখাবে। Capture boundary নেই, preview
            // শুধু দেখার; PDF vector পথে তৈরি হয়।
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.noScaling),
                    child: Container(
                      // উচ্চতা natural: fixed 1087-তে ভেতরের
                      // Column overflow করত (font metrics
                      // বদলালেই)। FittedBox পুরো sheet-কে
                      // screen-এ scale-down করে বসায়।
                      width: 758,
                      color: Colors.white,
                      padding: const EdgeInsets.all(18),
                      child: _omrWidget(_omrPages[pi], serial),
                    ),
                  ),
                ),
              ),
            )
          else
            // পৃষ্ঠাগুলো আসল A4 অনুপাতে (794x1123) render হয়,
            // তারপর ছবি তুলে PDF-এ বসে। ছোট screen-এ scale হয়ে
            // দেখালেও ছবি পূর্ণ মাপেই ওঠে।
            Center(
              child: Builder(builder: (BuildContext context) {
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
                        // Preview-র padding হুবহু — নাহলে PDF-এর
                        // কলাম সরু হয়ে page break মিলত না।
                        padding: widget.omr
                            ? const EdgeInsets.all(18)
                            : widget.format.pagePadding,
                        child: Stack(
                          children: <Widget>[
                            if (!widget.omr &&
                                widget.format.watermark.isNotEmpty)
                              Positioned.fill(
                                  child:
                                      paperWatermark(widget.format.watermark)),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                if (pi == 0 && !widget.omr) _headerWidget(),
                                if (!widget.omr &&
                                    _flowPages[pi].every(
                                        (List<PaperBlock> c) => c.isEmpty))
                                  Text(
                                    // eh: ফাঁকা পৃষ্ঠার লেখা অবস্থা অনুযায়ী —
                                    // উত্তরমালা ছাড়া 'উত্তর নেই' নয়।
                                    widget.answerKeyOnly
                                        ? tr(
                                            'এই সেটের কোনো প্রশ্নের উত্তর বইয়ে দেওয়া নেই।',
                                            'No answers are given in the book for this set’s questions.')
                                        : tr('এই সেটে কোনো প্রশ্ন নেই।',
                                            'There are no questions in this set.'),
                                    style: const TextStyle(color: Colors.black),
                                  ),
                                paperFlowPageBody(
                                  columns: _flowPages[pi],
                                  f: widget.format,
                                  answerOnly: widget.answerKeyOnly,
                                  showAnswer: widget.includeAnswers ||
                                      widget.answerKeyOnly,
                                  bodyHeight: paperUsableHeight(widget.format,
                                      firstPage: pi == 0,
                                      headerHeight: paperHeaderHeight(
                                          widget.header,
                                          setLabel: widget.setLabel,
                                          answerKeyOnly: widget.answerKeyOnly,
                                          width: widget.format.previewWidth -
                                              widget.format.marginLeftPx -
                                              widget.format.marginRightPx),
                                      hasFooter: (widget.header['footer'] ?? '')
                                          .isNotEmpty),
                                ),
                                const Spacer(),
                                if (!widget.omr &&
                                    (widget.header['footer'] ?? '').isNotEmpty)
                                  Text(widget.header['footer']!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.black)),
                                if (!widget.omr && widget.format.pageNumber)
                                  Text(
                                    (widget.header['subject'] ?? '')
                                            .toLowerCase()
                                            .contains('english')
                                        ? 'Page ${pi + 1} / $_pageCount'
                                        : tr(
                                            'পৃষ্ঠা ${numStr(pi + 1)} / ${numStr(_pageCount)}',
                                            'Page ${numStr(pi + 1)} / ${numStr(_pageCount)}'),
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
          if (_working || _error != null || _readyBytes != null)
            Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (_readyBytes != null) ...<Widget>[
                          const Icon(Icons.download_done, size: 40),
                          const SizedBox(height: 12),
                          Text(tr('PDF তৈরি হয়ে গেছে ✓', 'PDF is ready ✓'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          if (_error != null) ...<Widget>[
                            const SizedBox(height: 8),
                            Text(_error!, textAlign: TextAlign.center),
                          ],
                          const SizedBox(height: 14),
                          ElevatedButton.icon(
                            onPressed: () async {
                              try {
                                if (!downloadBytesWeb(
                                    _readyBytes!, _readyFilename)) {
                                  await Printing.sharePdf(
                                          bytes: _readyBytes!,
                                          filename: _readyFilename)
                                      .timeout(const Duration(seconds: 30));
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(() => _error = tr(
                                      'Download হয়নি — আবার চেষ্টা করো (OMR-SHARE-${e.runtimeType})',
                                      'Download failed — please try again (OMR-SHARE-${e.runtimeType})'));
                                }
                              }
                            },
                            icon: const Icon(Icons.download_outlined),
                            label: Text(tr('Download করো', 'Download')),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(tr('বন্ধ করো', 'Close')),
                          ),
                        ] else if (_working) ...<Widget>[
                          const CircularProgressIndicator(),
                          const SizedBox(height: 14),
                          Text(tr(
                              'PDF তৈরি হচ্ছে… পৃষ্ঠা ${numStr(_capturePage + 1)}/${numStr(_pageCount)}',
                              'Making the PDF… page ${_capturePage + 1}/$_pageCount')),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: () {
                              _cancelled = true;
                              Navigator.of(context).pop();
                            },
                            child: Text(tr('বাতিল করো', 'Cancel')),
                          ),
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
                                  // OMR retry-ও vector পথেই,
                                  // capture-এ কখনোই নয়।
                                  if (widget.omr) {
                                    _startOmrDownload();
                                    return;
                                  }
                                  setState(() {
                                    _working = true;
                                    _error = null;
                                    _capturePage = 0;
                                  });
                                  WidgetsBinding.instance.addPostFrameCallback(
                                      (_) => _capturePaperPdf());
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
