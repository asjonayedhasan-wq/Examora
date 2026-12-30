import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

// eo slow: RegExp compile একবারই (প্রতি build/card/PDF-এ নয়)।
final RegExp _eoRe1 = RegExp(r'(?:^|[^A-Z])([A-Z])(?![A-Z])');
final RegExp _eoRe2 = RegExp(r'(?:^|\n)\s*\|');
final RegExp _eoRe3 = RegExp(r'([A-Z])([A-Z])([A-Z])');
final RegExp _eoRe4 = RegExp(r'([A-Z])([A-Z])([A-Z])([A-Z])');
final RegExp _eoRe5 = RegExp(r'(\((?:[a-e]|i{1,3}|iv|v)\))\s*');
final RegExp _eoRe6 = RegExp(r',$');
final RegExp _eoRe7 =
    RegExp(r'Box\s*:\s*([^\n]*(?:;[^\n]*){4,})', caseSensitive: false);
final RegExp _eoRe8 = RegExp(r'[ \t]{2,}');
final RegExp _eoRe9 = RegExp(r'[,\-–—]$');
final RegExp _eoRe10 = RegExp(r'[.:](?:\s+|(?=[A-Z]))');
final RegExp _eoRe11 = RegExp(r'[=+\-−/<>^×÷]');
final RegExp _eoRe12 = RegExp(r'[=+^√<>]');
final RegExp _eoRe13 = RegExp(r'[=²³√^θ∫<>]');
final RegExp _eoRe14 = RegExp(r'[A-Za-z\u0980-\u09FF0-9]');
final RegExp _eoRe15 = RegExp(r'[A-Za-z\u0980-\u09FF]{3,}');
final RegExp _eoRe16 = RegExp(r'[\s,|]+');
final RegExp _eoRe17 = RegExp(r'[\s_]+');
final RegExp _eoRe18 = RegExp(r'[\u0332\u0333]');
final RegExp _eoRe19 = RegExp(r'[\u0370-\u03FF]');
final RegExp _eoRe20 = RegExp(r'[\u0980-\u09FEA-Za-z]');
final RegExp _eoRe21 = RegExp(r'[\u0980-\u09FF]');
final RegExp _eoRe22 = RegExp(r'[|/]');
final RegExp _eoRe23 = RegExp(r'\((?:[a-e]|i{1,3}|iv|v)\)\s');
final RegExp _eoRe24 = RegExp(r'\.$');
final RegExp _eoRe25 = RegExp(r'\[([A-Za-z][^\[\]]*)\]');
final RegExp _eoRe26 = RegExp(r'\[([^\[\]]*\|[^\[\]]*)\]');
final RegExp _eoRe27 = RegExp(r'\bBox\s*:', caseSensitive: false);
final RegExp _eoRe28 = RegExp(r'\bgraph\b|\bchart\b');
final RegExp _eoRe29 = RegExp(r'\n{3,}');
final RegExp _eoRe30 = RegExp(r'\s*[-–]\s*');
final RegExp _eoRe31 = RegExp(r'\s*[\[(]\s*\d+\s*[\])]\s*$');
final RegExp _eoRe32 = RegExp(r'\s*\([^)]*\)\s*$');
final RegExp _eoRe33 = RegExp(r'\s+');
final RegExp _eoRe34 =
    RegExp(r'^(column|part)[\s\-–—]*[abc]?$', caseSensitive: false);
final RegExp _eoRe35 = RegExp(r'^-\s');
final RegExp _eoRe36 = RegExp(r'^:?-+:?$');
final RegExp _eoRe37 = RegExp(r'^Column\s+([ABC123]):$', caseSensitive: false);
final RegExp _eoRe38 = RegExp(r'^[0-9০-৯A-Za-z\s=+\-−*/^√<>≤≥().,]+$');
final RegExp _eoRe39 = RegExp(r'^[0-9০-৯A-Za-z]');
final RegExp _eoRe40 = RegExp(r'^[0-9০-৯A-Za-z°%().\-−+×½¼¾⅓⅔ ]+$');
final RegExp _eoRe41 = RegExp(r'^[0-9০-৯A-Za-z°%().\-−½¼¾⅓⅔ ]+$');
final RegExp _eoRe42 = RegExp(r'^[0-9০-৯]+$');
final RegExp _eoRe43 = RegExp(r'^[0-9০-৯][0-9০-৯.,]*\s+([A-Za-z]+)$');
final RegExp _eoRe44 = RegExp(r'^[A-Za-z]+$');
final RegExp _eoRe45 = RegExp(r'^[a-z]');
final RegExp _eoRe46 = RegExp(r'^[|\s]*$');
final RegExp _eoRe47 = RegExp(r'^[|\s]+$');
final RegExp _eoRe48 = RegExp(r'^\(');
final RegExp _eoRe49 = RegExp(r'^\([A-Za-z][^)]{0,24}\)');
final RegExp _eoRe50 = RegExp(r'^\s*\d+\s*[.)]\s*');
final RegExp _eoRe51 =
    RegExp(r'columns?\s*[-–—:]?\s*([abc123])\b', caseSensitive: false);
final RegExp _eoRe52 =
    RegExp(r'columns?\s*[-–—:]?\s*[abc123]\b', caseSensitive: false);
final RegExp _eoRe53 = RegExp(r'flow\s*chart\s+showing', caseSensitive: false);
final RegExp _eoRe54 = RegExp(r'→|->');
// ff M4: hot path-এর inline RegExp top-level-এ (একবার compile)।
final RegExp _ffHeadingRe = RegExp(
    r'^\s*(?:\d{1,2}[.)]\s*)?columns?\s*[-–—:]?\s*([abc123])\b\s*([:\-–—])?\s*(.*)$',
    caseSensitive: false);
final RegExp _ffItemRe = RegExp(
    r'^\s*(\((?:[a-e]|i{1,3}|iv|v)\)|(?:[a-e]|i{1,3}|iv|v)[.)])\s*(.*)$');
final RegExp _ffMultiHeadingRe = RegExp(
    r'^\s*columns?\s*[-–—:]?\s*[abc123]\b(?:\s*[:\-–—])?(?:\s+columns?\s*[-–—:]?\s*[abc123]\b(?:\s*[:\-–—])?)+\s*$',
    caseSensitive: false);
final RegExp _ffNextQuestionRe = RegExp(
    r'^\s*(?:\d{1,2}[.)]\s*)?(rearrange|re-arrange|put the following|write a|write an|answer the following|complete the|fill in the|read the following|match the parts|make five sentences|change the following)\b',
    caseSensitive: false);
final RegExp _ffFlatHeading1Re = RegExp(
    r'\s+(columns?\s*[-–—:]?\s*[abc123]\b\s*[:\-–—]\s*(?=\())',
    caseSensitive: false);
final RegExp _ffFlatHeading2Re = RegExp(
    r'\s+(columns?\s+[-–—:]?\s*[abc]\b\s+(?=\((?:a|i)\)))',
    caseSensitive: false);
final RegExp _ffBoxPipeRe =
    RegExp(r"Box\s*:\s*([A-Za-z][^\n]*(?:[|/][^\n]*)+)", caseSensitive: false);
final RegExp _ffBoxCommaRe = RegExp(
    r"Box\s*:\s*([A-Za-z][A-Za-z'\- ]*(?:\s*,\s*[A-Za-z][A-Za-z'\- ]*){4,})\.?\s*\n?\s*(?=\(a\))",
    caseSensitive: false);
final RegExp _ffBoxRe = RegExp(
    r"Box\s*:\s*([A-Za-z][A-Za-z'\- ]*(?:\s*,\s*[A-Za-z][A-Za-z'\- ]*)+)\.\s*(?:Text\s*:\s*)?",
    caseSensitive: false);
final RegExp _ffFlowRe = RegExp(
    r'(?:^|\n)\s*flow\s*chart\s*:\s*([^\n]*(?:→|->)[^\n]*)',
    caseSensitive: false);
final List<RegExp> _ffFlowNumRe = <RegExp>[
  for (int i = 1; i <= 8; i++) RegExp('^$i\\b'),
];
final RegExp _ffMarkupRe = RegExp(
    r'\*\*([^\*\n]+)\*\*|(?<!_)__(?!_)([^_\n]+?)(?<!_)__(?!_)|(?<!\*)\*([^\*\n]+)\*(?!\*)');
final RegExp _ffMarksTailRe = RegExp(
    r'\s*\(?\s*(?:marks?\s*:?\s*)?\d+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?\s*$',
    caseSensitive: false);
final RegExp _ffAnswerLabelRe = RegExp(
    r'^(উত্তর|সঠিক উত্তর|Answer|Correct answer)\s*[:ঃ]\s*',
    caseSensitive: false);
final RegExp _ffRearrangePartsRe = RegExp(
    r'\((iv|vi{1,3}|v|ix|i{1,3}|x|[a-l])\)|(iv|vi{1,3}|v|ix|i{1,3}|x|[a-l])',
    caseSensitive: false);
final RegExp _ffFigureRe = RegExp(
    r'\[figure:([^\]]+)\]|\[চিত্র:\s*([^\]]+)\]|\[\s*(?:চিত্র|figure)\s*\]',
    caseSensitive: false);


/// Renders plain question text with book / Word-equation style maths.
///
/// Bengali (and other non-maths) text passes through unchanged with the
/// given [style]. Maths fragments written in plain text are typeset:
///
/// * `a/b`, `(2x + 1)/(2x − 1)`, `5/√3`, `3 71/90` → stacked fraction
/// * `√5`, `√(16/9)`, `∛(8/27)` → root sign with an overline (vinculum)
/// * `2^(n+4)`, `3^m`, `a²` → raised superscript
/// * `log_x25`, `log_(2√5)400`, `t₁`, `log₃81` → lowered subscript
///
/// Anything unparseable falls back to plain text; this widget never throws
/// on weird input. A `/` only becomes a fraction when both sides look like
/// maths operands, so Bengali words, dates (`12/05/2026`), acronyms
/// (`MCQ/CQ`) and units (`km/h`) stay as ordinary text.
/// MathText-এর effective style — build আর pre-warm দুটোই
/// একই হিসাব ব্যবহার করে, যাতে warm করা span cache-এই
/// scroll-এর সময় hit হয়।
TextStyle mathTextEffectiveStyle(BuildContext context,
    {TextStyle? style, bool exactStyle = false, bool answerSteps = false}) {
  final TextStyle base = DefaultTextStyle.of(context).style.merge(style);
  // The maths widgets inside the spans are laid out at a fixed size, so
  // bake the system text scaling into the font size once here and turn
  // scaling off for the RichText itself (otherwise it would apply twice).
  // exactStyle (কাগজ): caller-এর fontSize হুবহু — system
  // text scaler বসলে pagination-এর মাপের চেয়ে লেখা বড় হয়ে
  // কলাম উপচে যেত (preview MediaQuery noScaling-এর বাইরে
  // থাকলেও)। App-এ scaler bake হয় আগের মতোই।
  final double fontSize = exactStyle
      ? (base.fontSize ?? 14)
      : MediaQuery.textScalerOf(context).scale(base.fontSize ?? 14);
  // প্রশ্নপত্রের মতো সুন্দর বাংলা: SolaimanLipi (SIL OFL),
  // English Times-like LiberationSerif — Bangla glyph
  // fallback-এ SolaimanLipi। স্বাভাবিক ওজন, line height বেশি।
  final FontWeight w = base.fontWeight ?? FontWeight.normal;
  // eh: exactStyle (কাগজ) caller-এর family/decoration হুবহু
  // থাকবে — আগে LiberationSerif জোর করে বসত আর underline
  // toggle decoration:none-এ মুছে যেত। কাগজ সাদা: dark
  // palette-এর হালকা ink exactStyle-এ কালো হবে (নইলে
  // সাদা কাগজে অদৃশ্য), গাঢ় রঙ caller দিলে সেটাই থাকে।
  final Color? baseColor = base.color;
  final Color ink =
      exactStyle && (baseColor == null || baseColor.computeLuminance() > 0.6)
          ? Colors.black
          : (baseColor ?? Theme.of(context).colorScheme.onSurface);
  return base.copyWith(
    fontStyle:
        exactStyle ? (base.fontStyle ?? FontStyle.normal) : FontStyle.normal,
    fontSize: fontSize,
    fontFamily: exactStyle && base.fontFamily != null
        ? base.fontFamily
        : 'LiberationSerif',
    fontFamilyFallback: exactStyle && base.fontFamilyFallback != null
        ? base.fontFamilyFallback
        : const <String>[
            'SolaimanLipi',
            'HindSiliguri',
            'Noto Serif Bengali',
            'Noto Sans Bengali',
            'serif',
          ],
    fontWeight: exactStyle
        ? w
        : (w.value > FontWeight.w500.value ? FontWeight.w500 : w),
    // উত্তরের ধাপে stacked ভগ্নাংশ (উচ্চতা ~১.৮×font) যাতে
    // পাশের লাইনের গায়ে না লাগে: কমপক্ষে ২.০ line height।
    // Paper-এ (exactStyle) মাপ pagination-এর সঙ্গে মিলিয়ে
    // caller-ই height দেয়, তাই সেখানে বদল নয়।
    height: answerSteps && !exactStyle
        ? ((base.height ?? 1.55) < 2.0 ? 2.0 : base.height)
        : base.height ?? 1.55,
    color: ink,
    // হলুদ double দাগ (akter 2026-12-29): inherited/default
    // decoration প্রশ্নের লেখায় আসবে না — root-এ বন্ধ।
    // শুধু __underline__ markup-এর অংশেই দাগ, তাও লেখার
    // নিজের রঙে, হলুদ নয়। Practice/Self/Live/PDF সব একই।
    // eh: exactStyle-এ caller-এর decoration (কাগজের
    // Underline toggle) হুবহু থাকবে।
    decoration: exactStyle ? base.decoration : TextDecoration.none,
    decorationColor:
        exactStyle && base.decorationColor != null ? base.decorationColor : ink,
    decorationStyle:
        exactStyle ? base.decorationStyle : TextDecorationStyle.solid,
    decorationThickness: exactStyle ? base.decorationThickness : null,
  );
}

/// পরীক্ষা শুরুর পর background-এ একটা লেখার math parse আগেই
/// cache-এ তুলে রাখে — scroll করে কার্ড এলে parse-এর জন্য
/// frame আটকায় না (akter, ২০২৬-১২-২৫ Self Test hang)।
void warmMathText(BuildContext context, String text,
    {TextStyle? style, bool answerSteps = false}) {
  try {
    final String displayText = formatCqStem(text);
    final TextStyle effective =
        mathTextEffectiveStyle(context, style: style, answerSteps: answerSteps);
    for (final MarkupSegment seg in markupSegments(displayText)) {
      mathSpans(
        seg.text,
        effective.copyWith(
          fontWeight: seg.bold ? FontWeight.w700 : effective.fontWeight,
          fontStyle: seg.italic ? FontStyle.italic : effective.fontStyle,
          decoration:
              seg.underline ? TextDecoration.underline : TextDecoration.none,
          decorationColor: effective.color,
          decorationStyle: TextDecorationStyle.solid,
        ),
      );
    }
  } catch (_) {}
}

/// English লেখা Word-এর মতো justified (akter, ২০২৬-১২-২৬):
/// লেখাটা মূলত English (Latin অক্ষর বাংলা অক্ষরের চেয়ে
/// বেশি) আর যথেষ্ট লম্বা হলে দুই পাশ সমান করে সাজানো হয়।
/// বাংলা লেখা, ছোট label/option, সূত্র আর rearrange-এর
/// উত্তর-ক্রম আগের মতোই থাকে। Caller নিজে textAlign দিলে
/// সেটাই জেতে (centre/right বদলায় না)।
bool isEnglishDominantText(String text) {
  int latin = 0;
  int bangla = 0;
  for (final int r in text.runes) {
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) {
      latin++;
    } else if (r >= 0x0980 && r <= 0x09FE) {
      bangla++;
    }
  }
  return latin >= 40 && latin > bangla * 2;
}

TextAlign mathTextAlignFor(String text,
    {TextAlign? textAlign, bool formula = false, int? maxLines}) {
  if (textAlign != null) return textAlign;
  if (formula || maxLines != null) return TextAlign.start;
  if (isRearrangeOrderText(text)) return TextAlign.start;
  // লম্বা পড়ার লেখা সব ভাষাতেই justified (akter, 2026-12-26)।
  final String t = text.trim();
  return t.length >= 40 && t.contains(' ')
      ? TextAlign.justify
      : TextAlign.start;
}

/// Matching প্রশ্ন (akter, 2026-12-26): SSC-তে Column A/B/C
/// তিনটা আলাদা কলাম, Class 6-8-এ A/B দুই কলাম। Canonical
/// stem-এ "Column A:" / "Column B:" / "Column C:" heading-এর
/// নিচে (a)/(i) item থাকলে সেটা আসল টেবিলে সাজানো হয় —
/// একটানা paragraph-এ উল্টাপাল্টা নয়। Paper height মাপও
/// এই parser-ই ব্যবহার করে, তাই preview/PDF-এ কাটে না।
class MatchingColumns {
  const MatchingColumns(this.intro, this.columns,
      {this.headers = const <String>[], this.after = ''});
  final String intro;
  final List<List<String>> columns;

  /// eh: টেবিলের পরের লেখা (পরের নির্দেশ/প্রশ্ন) — আগে
  /// parser সেটা ফেলে দিত, sample/paper-এ হারাত।
  final String after;

  /// Header নাম: Matching-এ Column A/B/C, Substitution
  /// Column 1/2/3 রূপে Column 1/2/3-ই।
  final List<String> headers;
}

const double matchingTableCellHPadding = 6;
const double matchingTableCellVPadding = 4;
const double matchingTableVerticalMargin = 6;

// eh: cache key পুরো লেখা — int hash collision-এ অন্য
// প্রশ্নের টেবিল ফিরত।
final Map<String, MatchingColumns?> _matchingCache =
    <String, MatchingColumns?>{};

MatchingColumns? parseMatchingColumns(String text) {
  if (!_eoRe52.hasMatch(text)) {
    return null;
  }
  final String cacheKey = text;
  if (_matchingCache.containsKey(cacheKey)) {
    final MatchingColumns? hit = _matchingCache.remove(cacheKey);
    _matchingCache[cacheKey] = hit;
    return hit;
  }
  final MatchingColumns? parsed = _parseMatchingColumnsUncached(text);
  if (cacheKey.length <= 3000) _matchingCache[cacheKey] = parsed; // ff M3
  // ea: ৩২ পেরোলেই পুরো cache clear নয় — বড় LRU (১২৮),
  // শুধু সবচেয়ে পুরনোটা বাদ।
  while (_matchingCache.length > 128) {
    _matchingCache.remove(_matchingCache.keys.first);
  }
  return parsed;
}

MatchingColumns? _parseMatchingColumnsUncached(String text) {
  // Heading শুধু লাইনের শুরুতে (akter, Build 175 live bug):
  // instruction-এর "given in columns A, B and C to write…"
  // বাক্যের ভেতরের 'columns A' heading নয় — আগে global
  // replace সেটাকেও Column A heading বানিয়ে ", B and C…"
  // stray লাইন রেখে পুরো parser null করে দিত, তাই SSC
  // Matching 21টার বেশিরভাগই plain text দেখাত।
  // রূপ: "Column A:", "Column-A", "Column: A", "Columns A",
  // এক লাইনে "Column A Column B Column C", heading-এর
  // পরেই একই লাইনে item, আর Substitution-এর
  // "Column 1: item; item; …" (semicolon ধরে item)।
  final RegExp headingRe = _ffHeadingRe;
  final RegExp itemRe = _ffItemRe;
  final RegExp multiHeadingRe = _ffMultiHeadingRe;
  // পরের প্রশ্নের instruction টেবিলের ভেতরে ঢুকবে না
  // (item 5-এ Matching-এর ভেতরে rearranging story ছিল)।
  final RegExp nextQuestionRe = _ffNextQuestionRe;

  int headingIndex(String token) {
    final String t = token.toLowerCase();
    if (t == 'a' || t == '1') return 0;
    if (t == 'b' || t == '2') return 1;
    return 2;
  }

  bool isHeadingLine(String line) {
    if (multiHeadingRe.hasMatch(line)) return true;
    final RegExpMatch? m = headingRe.firstMatch(line);
    if (m == null) return false;
    final String rest = m.group(3)!.trim();
    // Colon/dash থাকলে, লাইন ফাঁকা থাকলে, item/semicolon
    // item শুরু হলে heading; নইলে বাক্যের অংশ।
    return m.group(2) != null ||
        rest.isEmpty ||
        itemRe.hasMatch(rest) ||
        rest.contains(';');
  }

  // Flattened রূপ (akter, 2026-12-27-aw Q6): পুরো টেবিল
  // এক লাইনে "…sentences. Column A: (a) … (b) … Column B:
  // (i) …" থাকলেও heading/item ধরে ভেঙে আসল টেবিল হবে —
  // একটানা paragraph নয়। Instruction-এর "columns A, B
  // and C" heading নয় (colon/item নেই বলে মিলবে না)।
  final String flat = text
      .replaceAllMapped(
          _ffFlatHeading1Re,
          (Match m) => '\n${m.group(1)}')
      .replaceAllMapped(
          _ffFlatHeading2Re,
          (Match m) => '\n${m.group(1)}');
  final List<String> rawLines = <String>[];
  final RegExp flatMarkerRe = _eoRe23;
  for (final String rawLine in flat.split('\n')) {
    final List<RegExpMatch> ms = flatMarkerRe.allMatches(rawLine).toList();
    if (ms.length < 2) {
      rawLines.add(rawLine);
      continue;
    }
    // এক লাইনে একাধিক item: marker-এর আগে ভাঙা। Heading
    // অংশ ("Column A:") নিজের টুকরোয় থাকে।
    int start = 0;
    for (final RegExpMatch m in ms) {
      if (m.start > start) {
        final String piece = rawLine.substring(start, m.start).trim();
        if (piece.isNotEmpty) rawLines.add(piece);
      }
      start = m.start;
    }
    rawLines.add(rawLine.substring(start).trim());
  }

  // Heading লাইনগুলোকে canonical "Column A:" লাইনে ভাঙা;
  // heading-এর পরের item একই লাইনে থাকলে পরের লাইনে।
  final List<String> lines = <String>[];
  final List<String> headers = <String>[];
  for (final String raw in rawLines) {
    final String line = raw.trim();
    if (line.isEmpty) continue;
    if (multiHeadingRe.hasMatch(line)) {
      for (final RegExpMatch m in _eoRe51.allMatches(line)) {
        final int idx = headingIndex(m.group(1)!);
        lines.add('Column ${'ABC'[idx]}:');
        if (!headers.contains('Column ${'ABC'[idx]}')) {
          headers.add('Column ${'ABC'[idx]}');
        }
      }
      continue;
    }
    if (isHeadingLine(line)) {
      final RegExpMatch m = headingRe.firstMatch(line)!;
      final int idx = headingIndex(m.group(1)!);
      final bool numeric = '123'.contains(m.group(1)!);
      final String header =
          numeric ? 'Column ${idx + 1}' : 'Column ${'ABC'[idx]}';
      lines.add('$header:');
      if (!headers.contains(header)) headers.add(header);
      final String rest = m.group(3)!.trim();
      if (rest.isNotEmpty) {
        if (rest.contains(';') && !itemRe.hasMatch(rest)) {
          // Substitution Column 1: item; item; item…
          for (final String part in rest.split(';')) {
            final String item = part.trim();
            // Sentinel: label-ছাড়া হলেও নিজে একটা item,
            // আগের item-এর সঙ্গে জুড়বে না।
            if (item.isNotEmpty) lines.add('\u0001$item');
          }
        } else {
          lines.add(rest);
        }
      }
      continue;
    }
    lines.add(line);
  }
  final RegExp headLineRe = _eoRe37;
  final int firstHeading =
      lines.indexWhere((String e) => headLineRe.hasMatch(e));
  if (firstHeading < 0) return null;
  int hCount = 0;
  while (firstHeading + hCount < lines.length &&
      headLineRe.hasMatch(lines[firstHeading + hCount])) {
    hCount++;
  }
  if (hCount >= 2) {
    // Sample/board রূপ: heading পরপর, তারপর row ধরে cell।
    List<String> cells = lines.sublist(firstHeading + hCount);
    // পরের প্রশ্ন শুরু হলে টেবিল সেখানেই শেষ; বাকিটা
    // after-এ থাকবে, হারাবে না (eh)।
    String rowAfter = '';
    final int tailAt = cells.indexWhere(
        (String e) => nextQuestionRe.hasMatch(e) && !itemRe.hasMatch(e));
    if (tailAt >= 0) {
      rowAfter = cells.sublist(tailAt).join('\n').trim();
      cells = cells.sublist(0, tailAt);
    }
    // Cell-এর লেখা পরের লাইনে গড়ালে (label ছাড়া
    // continuation) আগের cell-এর সঙ্গেই থাকবে — আলাদা
    // cell হয়ে পুরো row সরে যাবে না (2026-12-27-aw)।
    {
      final List<String> merged = <String>[];
      for (final String cell in cells) {
        // শুধু ছোট হাতের continuation / comma-hyphen-এ শেষ
        // cell-এর ধারাবাহিকতা — label-ছাড়া আসল cell
        // (বড় হাতের শুরু) আলাদা cell-ই থাকবে।
        final bool continuation = cell.isNotEmpty &&
            (_eoRe45.hasMatch(cell) ||
                merged.isNotEmpty && _eoRe9.hasMatch(merged.last.trim()));
        if (merged.isNotEmpty &&
            continuation &&
            !itemRe.hasMatch(cell) &&
            itemRe.hasMatch(merged.last) &&
            !nextQuestionRe.hasMatch(cell)) {
          merged[merged.length - 1] = '${merged.last} $cell'.trim();
        } else {
          merged.add(cell);
        }
      }
      cells = merged;
    }
    // পাশাপাশি row এক লাইনে থাকলে marker ধরে ভাঙা।
    if (cells.length < hCount * 3) {
      final List<String> split = <String>[];
      final RegExp markerRe = _eoRe5;
      for (final String cell in cells) {
        final List<RegExpMatch> ms = markerRe.allMatches(cell).toList();
        if (ms.length < 2) {
          split.add(cell);
          continue;
        }
        for (int k = 0; k < ms.length; k++) {
          final int end = k + 1 < ms.length ? ms[k + 1].start : cell.length;
          split.add(cell.substring(ms[k].start, end).trim());
        }
      }
      cells = split;
    }
    // শেষে instruction/উত্তর লাইন থাকলে টেবিলের বাইরে।
    while (cells.isNotEmpty &&
        !itemRe.hasMatch(cells.last) &&
        cells.length % hCount != 0) {
      cells.removeLast();
    }
    if (cells.length >= hCount * 3 && cells.length % hCount == 0) {
      final List<List<String>> cols =
          List<List<String>>.generate(hCount, (_) => <String>[]);
      for (int i = 0; i < cells.length; i++) {
        cols[i % hCount].add(cells[i]);
      }
      return MatchingColumns(
          lines.sublist(0, firstHeading).join('\n').trim(), cols,
          headers: headers, after: rowAfter);
    }
  }
  // Column-major রূপ: Column A-এর নিচে তার item, তারপর
  // Column B… কলামে item সংখ্যা সমান না হলেও টেবিল হবে
  // (খালি cell দিয়ে পূরণ) — আগে সমান না হলে পুরো
  // টেবিলই বাদ যেত।
  final List<List<String>> columns = <List<String>>[];
  final List<String> intro = <String>[];
  final List<String> afterLines = <String>[];
  List<String>? current;
  for (final String raw in lines) {
    final RegExpMatch? h = headLineRe.firstMatch(raw.trim());
    if (h != null && afterLines.isEmpty) {
      final int idx = headingIndex(h.group(1)!);
      if (idx != columns.length) return null;
      current = <String>[];
      columns.add(current);
      continue;
    }
    if (current == null) {
      intro.add(raw);
      continue;
    }
    // পরের প্রশ্নের instruction/গল্প টেবিলে নয় — after-এ
    // থাকবে, বাকি লাইনসহ (eh: আগে break-এ হারাত)।
    if (current.length >= 3 &&
        nextQuestionRe.hasMatch(raw) &&
        !itemRe.hasMatch(raw)) {
      afterLines.add(raw);
      continue;
    }
    if (afterLines.isNotEmpty) {
      afterLines.add(raw);
      continue;
    }
    // শুধু চিহ্ন/OCR আবর্জনা লাইন বাদ।
    if (!_eoRe14.hasMatch(raw)) continue;
    if (raw.startsWith('\u0001')) {
      current.add(raw.substring(1).trim());
      continue;
    }
    final RegExpMatch? item = itemRe.firstMatch(raw);
    if (item != null) {
      current.add('${item.group(1)} ${item.group(2)!.trim()}'.trim());
    } else if (raw.trim().isNotEmpty && current.isNotEmpty) {
      current[current.length - 1] = '${current.last} ${raw.trim()}'.trim();
    } else if (raw.trim().isNotEmpty) {
      // Heading-এর ঠিক পরে label-ছাড়া item (Substitution
      // Column 1/2/3 semicolon রূপ) — নিজেই একটা item।
      current.add(raw.trim());
    }
  }
  if (columns.length < 2 || columns.length > 3) return null;
  int rows = 0;
  for (final List<String> c in columns) {
    if (c.length > rows) rows = c.length;
  }
  if (rows < 3) return null;
  for (final List<String> c in columns) {
    while (c.length < rows) {
      c.add('');
    }
  }
  return MatchingColumns(intro.join('\n').trim(), columns,
      headers: headers, after: afterLines.join('\n').trim());
}

/// Substitution Table / Matching / Information Transfer-এর
/// pipe টেবিল (akter, 2026-12-26): stem-এ
/// "| I | play | ... |" সারি, অথবা এক লাইনে
/// "| a / b / c | d / e / f | g / h / i |" (প্রতি cell-এ
/// কলামের itemগুলো / দিয়ে) — দুটোই আসল কলাম টেবিলে।
/// আগে এগুলো একটানা লাইনে ভেঙে যেত। Paper height মাপও
/// এই parser ব্যবহার করে।
class PipeTable {
  const PipeTable(this.before, this.rows, this.after, {this.header = false});
  final String before;
  final List<List<String>> rows;
  final String after;
  final bool header;
}

/// Pipe টেবিলের কলাম প্রস্থের ভাগ (akter, 2026-12-27-av):
/// লম্বা লেখার কলাম বেশি জায়গা পাবে, কিন্তু cap আছে —
/// একটা লম্বা cell ৫-কলাম টেবিলের বাকি কলাম চেপে
/// ফেলবে না, টেবিল page/column width-এর ভেতরেই থাকবে।
/// Widget আর paper height মাপ দুটোই এখান থেকে।
double pipeTableColumnFlex(List<List<String>> rows, int col) {
  int longest = 4;
  for (final List<String> r in rows) {
    if (col < r.length && r[col].length > longest) {
      longest = r[col].length;
    }
  }
  return 1 + longest.clamp(4, 36) / 18;
}

bool _isPipeRow(String line) {
  final String t = line.trim();
  if (t.startsWith('[') || t.startsWith('<!--')) return false;
  return t.contains('|');
}

List<String> _pipeCells(String line) {
  String t = line.trim();
  if (t.startsWith('|')) t = t.substring(1);
  if (t.endsWith('|')) t = t.substring(0, t.length - 1);
  return t.split('|').map((String e) => e.trim()).toList();
}

bool _isPipeSeparator(List<String> cells) =>
    cells.isNotEmpty && cells.every((String c) => _eoRe36.hasMatch(c));

// eb: parse ফল LRU cache-এ — scroll/rebuild-এ একই লেখা
// বারবার parse হতো। Null-ও cache (containsKey)।
final Map<String, PipeTable?> _pipeTableCache = <String, PipeTable?>{};

PipeTable? parsePipeTable(String text) {
  if (_pipeTableCache.containsKey(text)) {
    final PipeTable? hit = _pipeTableCache.remove(text);
    _pipeTableCache[text] = hit;
    return hit;
  }
  final PipeTable? out = _parsePipeTableUncached(text);
  if (text.length <= 3000) _pipeTableCache[text] = out; // ff M3
  while (_pipeTableCache.length > 256) {
    _pipeTableCache.remove(_pipeTableCache.keys.first);
  }
  return out;
}

PipeTable? _parsePipeTableUncached(String text) {
  if (!text.contains('|')) return null;
  // Database রূপ (HSC Flow Chart / Information Transfer):
  // "instruction. Who | Event | When; row | ... | ...; ..."
  // — এক লাইনে semicolon দিয়ে row ভাগ। আগে এটা একটানা
  // লেখা হয়ে থাকত, টেবিল হতো না (akter, build 171)।
  if (!text.contains('\n') && text.contains(';')) {
    final List<String> segments = text.split(';');
    final List<List<String>> semiRows = <List<String>>[];
    String before = '';
    bool ok = segments.length >= 3;
    for (int i = 0; ok && i < segments.length; i++) {
      String seg = segments[i].trim();
      if (seg.isEmpty) continue;
      if (i == 0) {
        final int pipe = seg.indexOf('|');
        if (pipe < 0) {
          ok = false;
          break;
        }
        // Header-এর আগের instruction: শেষ বাক্য-শেষের পর
        // থেকে header শুরু ধরা হয়।
        final int dot = seg.lastIndexOf('. ', pipe);
        if (dot >= 0) {
          before = seg.substring(0, dot + 1).trim();
          seg = seg.substring(dot + 2).trim();
        }
      }
      final List<String> cells =
          seg.split('|').map((String e) => e.trim()).toList();
      if (cells.length < 2) {
        ok = false;
        break;
      }
      semiRows.add(cells);
    }
    if (ok && semiRows.length >= 2) {
      // Ragged সারি (শেষ cell ফাঁকা বলে বাদ) হলেও টেবিলই
      // হবে (akter, 2026-12-27-av): কলাম সবচেয়ে লম্বা সারি
      // থেকে, কম cell ফাঁকা দিয়ে পূরণ — আগে পুরো টেবিল
      // বাতিল হয়ে একটানা লেখা (flatten) হয়ে যেত।
      int cols = 0;
      for (final List<String> r in semiRows) {
        if (r.length > cols) cols = r.length;
      }
      if (cols >= 2 && cols <= 7) {
        return PipeTable(
            before,
            <List<String>>[
              for (final List<String> r in semiRows)
                <String>[
                  ...r,
                  for (int i = r.length; i < cols; i++) '',
                ],
            ],
            '',
            header: true);
      }
    }
  }
  final List<String> lines = text.split('\n');
  int start = -1;
  for (int i = 0; i < lines.length; i++) {
    if (_isPipeRow(lines[i])) {
      start = i;
      break;
    }
  }
  if (start < 0) return null;
  // Information Transfer-এর সব রূপ (akter, 2026-12-27):
  // সারির মাঝে ফাঁকা লাইন বা শুধু '|' লাইন থাকতে পারে
  // (screenshot Q4: header, |---|, |, (i) | ... |, |, ...) —
  // আগে ওই '|' লাইনেই parser ভেঙে raw markdown দেখাত।
  // ফাঁকা/'|' লাইন বাদ দিয়ে পরের pipe সারি পর্যন্ত যাওয়া হয়;
  // pipe-ছাড়া লেখা এলে টেবিল শেষ (সেটা after)।
  int end = start;
  final List<List<String>> raw = <List<String>>[];
  for (int i = start; i < lines.length; i++) {
    final String t = lines[i].trim();
    if (t.isEmpty || _eoRe47.hasMatch(t)) {
      // টেবিলের ভেতরের ফাঁক — পরের সারি pipe হলে চলবে,
      // নাহলে এখানেই শেষ ধরা হবে নিচের break-এ।
      continue;
    }
    if (!_isPipeRow(lines[i])) break;
    end = i;
    raw.add(_pipeCells(lines[i]));
  }
  if (raw.isEmpty) return null;
  final bool hadSeparator = raw.any(_isPipeSeparator);
  List<List<String>> rows =
      raw.where((List<String> r) => !_isPipeSeparator(r)).toList();
  if (rows.isEmpty) return null;
  // পুরো ফাঁকা header/body row বাদ (2026-12-28-bv Q4/flow):
  // spanning header-এর ফাঁকা cell থাকে, ফাঁকা সারি নয়।
  rows = rows
      .where((List<String> r) => r.any((String c) => c.trim().isNotEmpty))
      .toList();
  if (rows.isEmpty) return null;
  // Join-এর আগেই ফাঁকা কলাম বাদ: নইলে বাড়তি cell শেষ
  // cell-এ ' | ' দিয়ে জুড়ে merged wrong cell হতো, আর
  // leading ফাঁকা cell empty left column হয়ে থাকত।
  {
    int maxW = 0;
    for (final List<String> r in rows) {
      if (r.length > maxW) maxW = r.length;
    }
    final List<int> keep = <int>[
      for (int c = 0; c < maxW; c++)
        if (rows
            .any((List<String> r) => c < r.length && r[c].trim().isNotEmpty))
          c,
    ];
    if (keep.length >= 2 && keep.length < maxW) {
      rows = <List<String>>[
        for (final List<String> r in rows)
          <String>[
            for (final int c in keep) c < r.length ? r[c] : '',
          ],
      ];
    }
  }
  // Header-এর চেয়ে লম্বা সারির leading/trailing ফাঁকা
  // cell আগে বাদ (নইলে ফাঁকা বাড়তি কলাম/merged cell),
  // তারপর কলাম সংখ্যা সবচেয়ে লম্বা সারি থেকে (akter,
  // 2026-12-27-av): header-এ cell বাদ থাকলেও data-র
  // ৩/৪/৫ কলাম হুবহু থাকবে, শেষ cell-এ ' | ' জুড়ে
  // flatten নয়। Separator আগেই বাদ, তাই separator-এর
  // বাড়তি কলাম ফাঁকা কলাম হয়ে আসে না (Q4 extra empty
  // column, akter 2026-12-27)। কম cell ফাঁকা দিয়ে পূরণ।
  final int headerCols = rows.first.length;
  rows = <List<String>>[
    for (final List<String> r in rows)
      () {
        List<String> x = List<String>.of(r);
        while (x.length > headerCols && x.first.trim().isEmpty) {
          x = x.sublist(1);
        }
        while (x.length > headerCols && x.last.trim().isEmpty) {
          x = x.sublist(0, x.length - 1);
        }
        return x;
      }(),
  ];
  int cols = 0;
  for (final List<String> r in rows) {
    if (r.length > cols) cols = r.length;
  }
  if (cols < 2 || cols > 7) return null;
  // eh pipe guard: গণিতের |...| লাইন (মান/সমীকরণ) টেবিল
  // নয় — সব cell-এ গণিত চিহ্ন আর কোনো শব্দ-শিরোনাম না
  // থাকলে, বা কোনো সারিই '|' দিয়ে শুরু/শেষ না হলে এবং
  // cell লম্বা বাক্য হলে plain লেখাই থাকবে।
  {
    final bool anyBordered = lines
        .sublist(start, end + 1)
        .any((String l) => l.trim().startsWith('|') || l.trim().endsWith('|'));
    final List<String> allCells = <String>[
      for (final List<String> r in rows) ...r
    ];
    final bool mathOnly = allCells
        .every((String c) => c.trim().isEmpty || _eoRe38.hasMatch(c.trim()));
    final bool hasWordHeader = rows.first
        .any((String c) => _eoRe15.hasMatch(c) && !_eoRe12.hasMatch(c));
    if (!anyBordered && mathOnly && !hasWordHeader) return null;
    if (rows.length < 2 && !anyBordered) return null;
  }
  rows = <List<String>>[
    for (final List<String> r in rows)
      if (r.length == cols)
        r
      else if (r.length < cols)
        <String>[...r, for (int i = r.length; i < cols; i++) '']
      else
        <String>[
          ...r.sublist(0, cols - 1),
          r.sublist(cols - 1).join(' | '),
        ],
  ];
  // এক লাইনে প্রতি cell-এ / দিয়ে কলামের সব item
  // (Substitution Table-এর database রূপ)।
  if (rows.length == 1 && rows.first.every((String c) => c.contains(' / '))) {
    final List<List<String>> columns = <List<String>>[
      for (final String c in rows.first)
        c
            .split(' / ')
            .map((String e) => e.trim())
            .where((String e) => e.isNotEmpty)
            .toList(),
    ];
    int n = 0;
    for (final List<String> c in columns) {
      if (c.length > n) n = c.length;
    }
    // এক কলামে একটা item কম থাকলেও (data-তে reuse item
    // বাদ) টেবিল হবে, খালি cell দিয়ে — plain text নয়।
    if (n < 2 || columns.any((List<String> c) => c.length < n - 2)) {
      return null;
    }
    for (final List<String> c in columns) {
      while (c.length < n) {
        c.add('');
      }
    }
    rows = <List<String>>[
      for (int r = 0; r < n; r++)
        <String>[for (int c = 0; c < cols; c++) columns[c][r]],
    ];
  } else if (rows.length < 2) {
    return null;
  }
  // পুরোপুরি ফাঁকা কলাম বাদ (extra empty column) আর
  // হুবহু duplicate সারি একবারই (duplicated (iv)/(v))।
  if (rows.length > 1) {
    final List<int> keepCols = <int>[
      for (int c = 0; c < cols; c++)
        if (rows.any((List<String> r) => r[c].trim().isNotEmpty)) c,
    ];
    if (keepCols.length >= 2 && keepCols.length < cols) {
      rows = <List<String>>[
        for (final List<String> r in rows)
          <String>[for (final int c in keepCols) r[c]],
      ];
      cols = keepCols.length;
    }
    // Duplicate row বাদ শুধু No./Information টেবিলে —
    // Matching/Substitution-এ বৈধ repeat row থাকতে পারে।
    final bool infoTable =
        rows.first.any((String c) => c.toLowerCase().contains('information'));
    if (infoTable) {
      final Set<String> seenRows = <String>{};
      rows = <List<String>>[
        for (int i = 0; i < rows.length; i++)
          if (i == 0 ||
              seenRows.add(rows[i]
                  .map((String c) =>
                      c.trim().replaceAll(_eoRe33, ' ').toLowerCase())
                  .join('\u0001')))
            rows[i],
      ];
    }
  }
  final bool header = hadSeparator ||
      rows.first.every((String c) =>
          _eoRe34.hasMatch(c) ||
          c.toLowerCase().contains('information') ||
          c.toLowerCase() == 'topic');
  return PipeTable(
    lines.sublist(0, start).join('\n').trim(),
    rows,
    lines
        .sublist(end + 1)
        .where((String l) => !_eoRe46.hasMatch(l.trim()))
        .join('\n')
        .trim(),
    header: header,
  );
}

/// Cloze with Clues-এর word box (akter, 2026-12-26): box-এর
/// শব্দগুলো একটানা লাইনে ভেঙে যেত — এখন আসল টেবিলে,
/// প্রতি শব্দ নিজের cell-এ মাঝখানে। Stem-এর তিন রূপই ধরা
/// হয়: [word | word | ...], Box: word, word. Text: ...,
/// আর [word, word, ...]। Paper height মাপও এই parser +
/// clozeTableColumns ব্যবহার করে, preview/PDF-এ কাটে না।
class ClozeBox {
  const ClozeBox(this.before, this.words, this.after);
  final String before;
  final List<String> words;
  final String after;
}

const double clozeTableCellHPadding = 6;
const double clozeTableCellVPadding = 5;
const double clozeTableVerticalMargin = 6;

int clozeTableColumns(double width) => width >= 700
    ? 6
    : width >= 480
        ? 4
        : 3;

/// Box-এর cell লম্বা phrase হলে (HSC English 2nd Q3 Special
/// Phrases, 2026-12-27-bp: 'what does....look like') board-এর
/// মতো কম কলামে — ৩ কলামে চেপে ভেঙে যাবে না। ছোট শব্দের
/// box (SSC Q1 / HSC Q4 Cloze) আগের কলামেই, regress নয়।
int clozeBoxColumns(double width, List<String> words) {
  int longest = 0;
  for (final String w in words) {
    if (w.length > longest) longest = w.length;
  }
  if (longest > 16) return width >= 700 ? 3 : 2;
  // Board box (akter, 2026-12-27-br): 10 শব্দ = 5×2,
  // 9 শব্দ = 3×3 — শেষ সারিতে খালি cell নয়।
  if (words.length == 10) return 5;
  if (words.length == 9) return 3;
  if (longest > 11) return width >= 700 ? 4 : 3;
  return clozeTableColumns(width);
}

final Map<String, ClozeBox?> _clozeCache = <String, ClozeBox?>{};

ClozeBox? parseClozeBox(String text) {
  if (!text.contains('[') &&
      !text.contains('|') &&
      !text.contains('/') &&
      !text.toLowerCase().contains('box:')) {
    return null;
  }
  final String key = text;
  if (_clozeCache.containsKey(key)) {
    final ClozeBox? hit = _clozeCache.remove(key);
    _clozeCache[key] = hit;
    return hit;
  }
  final ClozeBox? parsed = _parseClozeBoxUncached(text);
  if (key.length <= 3000) _clozeCache[key] = parsed; // ff M3
  // ea: ৩২ পেরোলেই পুরো cache clear নয় — বড় LRU (১২৮)।
  while (_clozeCache.length > 128) {
    _clozeCache.remove(_clozeCache.keys.first);
  }
  return parsed;
}

bool _clozeWordsOk(List<String> words) =>
    words.length >= 5 &&
    words.length <= 24 &&
    words.every((String w) =>
        w.isNotEmpty && w.length <= 40 && !w.contains('—') && !w.contains('('));

ClozeBox? _parseClozeBoxUncached(String text) {
  // Pipe-row clue box (2026-12-27-bc): board-এর আসল রূপ
  // '| of | out | ... |' এক সারিতে ৯/১০ শব্দ, বা ২ সারিতে
  // ৫+৫। আগে parsePipeTable ৭ কলামের বেশি/এক সারি নিত না
  // বলে box flatten হয়ে যেত। কড়া শর্ত: intro-তে box/clues,
  // প্রতি cell ছোট শব্দ, পরে (a) — gap-ওয়ালা passage —
  // Substitution/Matching/Information টেবিল এতে ধরা পড়বে না।
  {
    final List<String> lines = text.split('\n');
    int start = -1;
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].trim().startsWith('|') && lines[i].contains('|')) {
        start = i;
        break;
      }
    }
    if (start >= 0) {
      final String before = lines.sublist(0, start).join('\n').trim();
      final String beforeLow = before.toLowerCase();
      // Paper/Practice-এ instruction heading-এ গেলে main
      // সরাসরি clue box দিয়ে শুরু হয় (before ফাঁকা)।
      // Q3 Right Form-এর top verb box (2026-12-27-be):
      // intro-তে box/clue না থাকলেও verb/gap নির্দেশ
      // থাকলে box টেবিলই হবে, flatten নয়। Substitution/
      // Matching intro-তে এই শব্দ নেই, cell-ও লম্বা।
      if (before.isEmpty ||
          beforeLow.contains('box') ||
          beforeLow.contains('clue') ||
          beforeLow.contains('verb') ||
          beforeLow.contains('fill in the gap')) {
        final List<String> words = <String>[];
        int end = start;
        bool ok = true;
        for (int i = start; i < lines.length && i < start + 3; i++) {
          final String t = lines[i].trim();
          if (!t.startsWith('|')) break;
          end = i;
          String row = t;
          if (row.startsWith('|')) row = row.substring(1);
          if (row.endsWith('|')) row = row.substring(0, row.length - 1);
          final List<String> cells =
              row.split('|').map((String e) => e.trim()).toList();
          if (cells.length < 3 ||
              cells.any((String c) =>
                  c.isEmpty ||
                  c.length > 24 ||
                  c.split(_eoRe33).length > 3 ||
                  _eoRe36.hasMatch(c))) {
            ok = false;
            break;
          }
          words.addAll(cells);
        }
        final String after = lines.sublist(end + 1).join('\n').trim();
        if (ok &&
            !after.startsWith('|') &&
            _clozeWordsOk(words) &&
            after.contains('(a)')) {
          return ClozeBox(before, words, after);
        }
      }
    }
    // Bracket-row রূপ: '[added brought later origin When'
    // পরের লাইনে '[seeds chocolate tree vanilla produce]'
    // (পুরোনো garbled import) — প্রতি লাইন এক সারি শব্দ।
    int bStart = -1;
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].trim().startsWith('[')) {
        bStart = i;
        break;
      }
    }
    if (bStart >= 0) {
      final String before = lines.sublist(0, bStart).join('\n').trim();
      final String beforeLow = before.toLowerCase();
      // Q3 Right Form-এর top verb box (2026-12-27-be):
      // intro-তে box/clue না থাকলেও verb/gap নির্দেশ
      // থাকলে box টেবিলই হবে, flatten নয়। Substitution/
      // Matching intro-তে এই শব্দ নেই, cell-ও লম্বা।
      if (before.isEmpty ||
          beforeLow.contains('box') ||
          beforeLow.contains('clue') ||
          beforeLow.contains('verb') ||
          beforeLow.contains('fill in the gap')) {
        final List<String> words = <String>[];
        int end = bStart;
        for (int i = bStart; i < lines.length && i < bStart + 3; i++) {
          final String t = lines[i].trim();
          if (!t.startsWith('[')) break;
          end = i;
          words.addAll(t
              .replaceAll('[', ' ')
              .replaceAll(']', ' ')
              .split(_eoRe16)
              .map((String e) => e.trim())
              .where((String e) => e.isNotEmpty));
        }
        final String after = lines.sublist(end + 1).join('\n').trim();
        if (_clozeWordsOk(words) && after.contains('(a)')) {
          return ClozeBox(before, words, after);
        }
      }
    }
  }
  // [word | word | ...] রূপ।
  final RegExpMatch? pipe = _eoRe26.firstMatch(text);
  if (pipe != null) {
    final List<String> words = pipe
        .group(1)!
        .split('|')
        .map((String w) => w.trim())
        .where((String w) => w.isNotEmpty)
        .toList();
    if (_clozeWordsOk(words)) {
      return ClozeBox(text.substring(0, pipe.start).trim(), words,
          text.substring(pipe.end).trim());
    }
  }
  // Box: verb | verb | … / verb / verb রূপ (HSC Q5 Right
  // Form top verb box, 2026-12-27-bo): আসল guide/board
  // data-তে এই রূপটাই থাকে — আগে comma-Box ছাড়া কোনো
  // Box: রূপই টেবিল হতো না, raw pipe লাইন দেখাত
  // Practice/Make/paper/PDF সব জায়গায়।
  final RegExpMatch? boxPipe =
      _ffBoxPipeRe.firstMatch(text);
  if (boxPipe != null) {
    final List<String> words = boxPipe
        .group(1)!
        .split(_eoRe22)
        .map((String w) => w.trim().replaceAll(_eoRe24, '').trim())
        .where((String w) => w.isNotEmpty)
        .toList();
    final String after = text.substring(boxPipe.end).trim();
    if (_clozeWordsOk(words) && after.contains('(a)')) {
      return ClozeBox(text.substring(0, boxPipe.start).trim(), words, after);
    }
  }
  // Box: phrase; phrase; … রূপ (HSC English 2nd Q3 Special
  // Phrases, 2026-12-27-bp): আসল board/guide data-তে box
  // semicolon দিয়ে থাকে ('let alone; have to; …') — আগে
  // এটা টেবিল হতো না, raw 'Box: …; …' লাইন দেখাত Practice/
  // প্রশ্ন বানানো/paper/PDF সব জায়গায়। Phrase-এ dot থাকতে
  // পারে ('what's....like'), তাই semicolon-ই separator।
  // কড়া শর্ত: পরে (a) বাক্য/passage থাকতে হবে।
  final RegExpMatch? boxSemi = _eoRe7.firstMatch(text);
  if (boxSemi != null) {
    final List<String> words = boxSemi
        .group(1)!
        .split(';')
        .map((String w) => w.trim().replaceAll(_eoRe24, '').trim())
        .where((String w) => w.isNotEmpty)
        .toList();
    final String after = text.substring(boxSemi.end).trim();
    if (_clozeWordsOk(words) && after.contains('(a)')) {
      return ClozeBox(text.substring(0, boxSemi.start).trim(), words, after);
    }
  }
  // Box: word, word, … তারপর সরাসরি (a) passage (HSC Q4
  // Cloze-এর কিছু board রূপ, 2026-12-27-bp): মাঝে 'Text:'
  // না থাকলেও box টেবিল হবে। Phrase-এ comma নেই বলেই
  // comma separator নিরাপদ; পরে (a) থাকা বাধ্যতামূলক।
  final RegExpMatch? boxComma = _ffBoxCommaRe.firstMatch(text);
  if (boxComma != null) {
    final List<String> words = boxComma
        .group(1)!
        .split(',')
        .map((String w) => w.trim())
        .where((String w) => w.isNotEmpty)
        .toList();
    final String after = text.substring(boxComma.end).trim();
    if (_clozeWordsOk(words) && after.contains('(a)')) {
      return ClozeBox(text.substring(0, boxComma.start).trim(), words, after);
    }
  }
  // Box: word, word, ... . Text: ... রূপ।
  final RegExpMatch? box = _ffBoxRe.firstMatch(text);
  if (box != null) {
    final List<String> words = box
        .group(1)!
        .split(',')
        .map((String w) => w.trim())
        .where((String w) => w.isNotEmpty)
        .toList();
    if (_clozeWordsOk(words)) {
      return ClozeBox(text.substring(0, box.start).trim(), words,
          text.substring(box.end).trim());
    }
  }
  // Label-ছাড়া slash box লাইন: 'reign / speak / …'
  // (HSC Q5, 2026-12-27-bo)। কড়া শর্ত: আগের intro-তে
  // verb/box/fill নির্দেশ, প্রতি শব্দ ছোট, পরে (a) gap
  // passage — সাধারণ slash-ওয়ালা লেখা টেবিল হবে না।
  {
    final List<String> lines = text.split('\n');
    for (int i = 0; i < lines.length; i++) {
      final String t = lines[i].trim();
      if (!t.contains('/') || t.contains('—') || t.contains('(')) continue;
      final List<String> words = t
          .split('/')
          .map((String w) => w.trim())
          .where((String w) => w.isNotEmpty)
          .toList();
      if (!_clozeWordsOk(words)) continue;
      final String before = lines.sublist(0, i).join('\n').trim();
      final String beforeLow = before.toLowerCase();
      final String after = lines.sublist(i + 1).join('\n').trim();
      if ((before.isEmpty ||
              beforeLow.contains('verb') ||
              beforeLow.contains('box') ||
              beforeLow.contains('fill in the gap')) &&
          after.contains('(a)')) {
        return ClozeBox(before, words, after);
      }
    }
  }
  // [word, word, ...] রূপ (box-এর কথা stem-এ থাকলেই)।
  if (text.toLowerCase().contains('box')) {
    final RegExpMatch? comma = _eoRe25.firstMatch(text);
    if (comma != null && comma.group(1)!.contains(',')) {
      final List<String> words = comma
          .group(1)!
          .split(',')
          .map((String w) => w.trim())
          .where((String w) => w.isNotEmpty)
          .toList();
      if (_clozeWordsOk(words)) {
        return ClozeBox(text.substring(0, comma.start).trim(), words,
            text.substring(comma.end).trim());
      }
    }
  }
  return null;
}

/// HSC English 1st Q2 Flow Chart (2026-12-27-bp): board-এ
/// বাক্সের সারি — 1 নম্বর বাক্স করা থাকে, বাকিগুলো ফাঁকা,
/// মাঝে arrow। Database রূপ 'Flow chart: 1. … → 2 → … → 6'
/// এক লাইনে flatten হয়ে থাকত; এখন আসল বাক্সের টেবিলে
/// (3 কলাম × 2 সারি, ক্রম হুবহু)। Paper height মাপও এই
/// parser ব্যবহার করে, preview/PDF-এ কাটে না।
class FlowChartBoxes {
  const FlowChartBoxes(this.before, this.boxes, this.after);
  final String before;
  final List<String> boxes;
  final String after;
}

final Map<String, FlowChartBoxes?> _flowChartCache =
    <String, FlowChartBoxes?>{};

FlowChartBoxes? parseFlowChartBoxes(String text) {
  if (_flowChartCache.containsKey(text)) {
    final FlowChartBoxes? hit = _flowChartCache.remove(text);
    _flowChartCache[text] = hit;
    return hit;
  }
  final FlowChartBoxes? out = _parseFlowChartBoxesUncached(text);
  if (text.length <= 3000) _flowChartCache[text] = out; // ff M3
  while (_flowChartCache.length > 128) {
    _flowChartCache.remove(_flowChartCache.keys.first);
  }
  return out;
}

FlowChartBoxes? _parseFlowChartBoxesUncached(String text) {
  final RegExpMatch? m = _ffFlowRe.firstMatch(text);
  if (m == null) return null;
  final List<String> boxes = m
      .group(1)!
      .split(_eoRe54)
      .map((String e) => e.trim().replaceAll(_eoRe24, '').trim())
      .where((String e) => e.isNotEmpty)
      .toList();
  if (boxes.length < 3 || boxes.length > 8) return null;
  // বাক্সগুলো নম্বর দিয়ে শুরু হতে হবে (1. করা, 2, 3…) —
  // সাধারণ arrow-ওয়ালা লেখা flow chart নয়।
  for (int i = 0; i < boxes.length; i++) {
    if (!_ffFlowNumRe[i].hasMatch(boxes[i])) return null;
  }
  return FlowChartBoxes(
      text.substring(0, m.start).trim(), boxes, text.substring(m.end).trim());
}

class MathText extends StatelessWidget {
  const MathText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.formula = false,
    this.exactStyle = false,
    this.answerSteps = false,
    this.mathMaxWidth,
    this.compactFigure = false,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  /// সূত্র card: পুরো লেখাটাই সূত্র, তাই = না থাকলেও বাংলা
  /// অনুপাত (চলতি সম্পদ/চলতি দায়) stacked ভগ্নাংশ হবে।
  final bool formula;

  /// প্রশ্নপত্র: দেওয়া weight/style হুবহু থাকবে — normal সামান্য
  /// গাঢ় (w500), Bold পুরোপুরি bold (w700), Italic/Underline
  /// কাটা যাবে না। App-এর তালিকায় আগের মতোই হালকা cap থাকে।
  final bool exactStyle;

  /// CQ/পূর্ণ উত্তরের ধাপ: বিদ্যমান লেখাই বই/guide-এর মতো
  /// ধাপে ধাপে আলাদা লাইনে সাজানো হয় (নতুন লেখা যোগ হয়
  /// না — শুধু line break), আর stacked ভগ্নাংশের লাইন যাতে
  /// ওপর-নিচে গায়ে না লাগে/কাটে না সেজন্য line height বেশি।
  final bool answerSteps;

  /// কাগজের সরু কলাম: চওড়া matrix/determinant এই প্রস্থের
  /// বেশি হলে অনুপাতে ছোট হয়ে কলামের ভেতরেই থাকবে, ডানদিকে
  /// কেটে যাবে না (উত্তরমালা screenshot, ২০২৬-১২-২৪)।
  final double? mathMaxWidth;

  /// en (akter): MCQ-তে জায়গা কম, চিত্র অনুপাতে ছোট
  /// (220→132 প্রস্থ, 60%)। CQ/short/passage-এ আগের বড়
  /// মাপই থাকে — caller প্রশ্নের type দেখে ঠিক করে।
  final bool compactFigure;

  @override
  Widget build(BuildContext context) {
    // চিত্র: [figure:...]/[চিত্র:...] যেখানে আছে সেখানেই —
    // ef: আগে সব লেখা, তারপর সব চিত্র শেষে জড়ো হতো,
    // মাঝের অবস্থান/order হারাত।
    if ((text.contains('[figure:') ||
            text.contains('[চিত্র:') ||
            text.contains('[চিত্র]')) &&
        maxLines == null) {
      final List<(String, String?)> segments = figureTextSegments(text);
      // শুধু '[চিত্র]' placeholder, আসল চিত্র নেই: recursion
      // নয়, সাধারণ লেখা হিসেবেই নিচে যাবে।
      if (segments.any(((String, String?) e) => e.$2 != null)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final (String segText, String? fig) in segments)
              if (fig != null)
                QuestionFigure(fig,
                    ink: exactStyle ? Colors.black : null,
                    compact: compactFigure)
              else if (segText.trim().isNotEmpty)
                MathText(segText.trim(),
                    style: style,
                    textAlign: textAlign,
                    exactStyle: exactStyle,
                    formula: formula,
                    answerSteps: answerSteps,
                    mathMaxWidth: mathMaxWidth,
                    compactFigure: compactFigure),
          ],
        );
      }
    }
    // CQ stem: উদ্দীপক first, then ক./খ./গ./ঘ. each on its own line.
    // Code fences are left alone here; the non-code parts recurse into
    // MathText below and get formatted there.
    final String displayText = text.contains('```')
        ? text
        : answerSteps
            ? formatAnswerSteps(formatCqStem(text))
            : formatCqStem(text);
    // ``` fence-এর ভেতরের কোড (HTML/SQL/C) monospace বাক্সে, বাকিটা সাধারণ।
    if (displayText.contains('```') && maxLines == null) {
      final List<String> parts = displayText.split('```');
      final List<Widget> children = <Widget>[];
      for (int idx = 0; idx < parts.length; idx++) {
        String part = parts[idx];
        if (idx.isOdd) {
          // প্রথম লাইনে ভাষার নাম (html/sql/...) থাকলে বাদ।
          final int nl = part.indexOf('\n');
          if (nl > 0 && !part.substring(0, nl).contains(' ')) {
            part = part.substring(nl + 1);
          }
          final String code = part.trim();
          if (code.isEmpty) continue;
          final ColorScheme scheme = Theme.of(context).colorScheme;
          final TextStyle codeStyle = TextStyle(
            fontFamily: 'monospace',
            fontSize: math.max(
                8,
                mathTextEffectiveStyle(context,
                            style: style, exactStyle: exactStyle)
                        .fontSize! -
                    1),
            height: 1.4,
            color: exactStyle ? Colors.black : scheme.onSurface,
            decoration: TextDecoration.none,
          );
          children.add(Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              // eh: কাগজে (exactStyle) dark palette নয়।
              color: exactStyle ? Colors.white : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: exactStyle ? Colors.black54 : scheme.outlineVariant),
            ),
            // কাগজে (exactStyle) horizontal scroll নয়: capture-এ
            // লম্বা লাইন কেটে যেত — wrap হয়ে পুরোটা ছাপা হবে।
            // App-এ আগের মতোই scroll + selectable।
            child: exactStyle
                ? Text(code,
                    softWrap: true,
                    textScaler: TextScaler.noScaling,
                    style: codeStyle)
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SelectableText(
                      code,
                      textScaler: TextScaler.noScaling,
                      style: codeStyle,
                    ),
                  ),
          ));
        } else if (part.trim().isNotEmpty) {
          children.add(MathText(part.trim(),
              style: style,
              textAlign: textAlign,
              exactStyle: exactStyle,
              formula: formula,
              answerSteps: answerSteps,
              mathMaxWidth: mathMaxWidth,
              compactFigure: compactFigure));
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: children,
      );
    }

    // ea: parseClozeBox একবারই — pipe check আর cloze
    // section দুটোতেই একই ফল reuse (আগে দুবার call হতো)।
    final ClozeBox? clozeBox =
        (maxLines == null && !answerSteps) ? parseClozeBox(displayText) : null;
    // Substitution/Matching pipe টেবিল: আসল কলামে।
    if (maxLines == null && !answerSteps) {
      // Clue box আগে: ২×৫ pipe box generic টেবিলে গেলে
      // cell বাঁয়ে চেপে board রূপ হারাত (2026-12-27-bc)।
      final PipeTable? pipeTable =
          clozeBox == null ? parsePipeTable(displayText) : null;
      if (pipeTable != null) {
        final ColorScheme scheme = Theme.of(context).colorScheme;
        final TextStyle cellStyle = mathTextEffectiveStyle(context,
            style: style, exactStyle: exactStyle);
        final int cols = pipeTable.rows.first.length;
        // সব কলামই grid-এ (৩/৪/৫…), flex cap-সহ যাতে
        // টেবিল width-এর ভেতরে fit করে।
        final Map<int, TableColumnWidth> widths = <int, TableColumnWidth>{
          for (int c = 0; c < cols; c++)
            c: FlexColumnWidth(pipeTableColumnFlex(pipeTable.rows, c)),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (pipeTable.before.isNotEmpty)
              MathText(pipeTable.before,
                  style: style,
                  textAlign: textAlign,
                  exactStyle: exactStyle,
                  formula: formula,
                  compactFigure: compactFigure),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(
                  vertical: matchingTableVerticalMargin),
              child: Table(
                columnWidths: widths,
                border: TableBorder.all(
                    color: exactStyle ? Colors.black54 : scheme.outline,
                    width: 1.1),
                defaultVerticalAlignment: TableCellVerticalAlignment.top,
                children: <TableRow>[
                  for (int r = 0; r < pipeTable.rows.length; r++)
                    TableRow(
                      decoration: pipeTable.header && r == 0
                          ? BoxDecoration(
                              color: exactStyle
                                  ? const Color(0xFFF0F0F0)
                                  : scheme.surfaceContainerHighest)
                          : null,
                      children: <Widget>[
                        for (int c = 0; c < cols; c++)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: matchingTableCellHPadding,
                                vertical: matchingTableCellVPadding),
                            child: pipeTable.header && r == 0
                                ? Text(pipeTable.rows[r][c],
                                    // ef: cellStyle-এ scaler bake করা —
                                    // Text আবার scale করলে double।
                                    textScaler: TextScaler.noScaling,
                                    textAlign: TextAlign.center,
                                    style: cellStyle.copyWith(
                                        fontWeight: FontWeight.w700))
                                : MathText(pipeTable.rows[r][c],
                                    style: style,
                                    textAlign: TextAlign.start,
                                    exactStyle: exactStyle,
                                    formula: formula,
                                    compactFigure: compactFigure),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            if (pipeTable.after.isNotEmpty)
              MathText(pipeTable.after,
                  style: style,
                  textAlign: textAlign,
                  exactStyle: exactStyle,
                  formula: formula,
                  compactFigure: compactFigure),
          ],
        );
      }
    }
    // Cloze word box: আসল টেবিলে (akter, 2026-12-26)।
    if (maxLines == null && !answerSteps) {
      final ClozeBox? cloze = clozeBox;
      if (cloze != null) {
        final ColorScheme scheme = Theme.of(context).colorScheme;
        final TextStyle cellStyle = mathTextEffectiveStyle(context,
            style: style, exactStyle: exactStyle);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (cloze.before.isNotEmpty)
              MathText(cloze.before,
                  style: style,
                  textAlign: textAlign,
                  exactStyle: exactStyle,
                  formula: formula,
                  compactFigure: compactFigure),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                final int cols = clozeBoxColumns(box.maxWidth, cloze.words);
                final int rows = (cloze.words.length + cols - 1) ~/ cols;
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(
                      vertical: clozeTableVerticalMargin),
                  child: Table(
                    border: TableBorder.all(
                        color: exactStyle ? Colors.black54 : scheme.outline,
                        width: 1.1),
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    children: <TableRow>[
                      for (int r = 0; r < rows; r++)
                        TableRow(children: <Widget>[
                          for (int c = 0; c < cols; c++)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: clozeTableCellHPadding,
                                  vertical: clozeTableCellVPadding),
                              child: Text(
                                r * cols + c < cloze.words.length
                                    ? cloze.words[r * cols + c]
                                    : '',
                                textScaler: TextScaler.noScaling,
                                textAlign: TextAlign.center,
                                style: cellStyle.copyWith(
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                        ]),
                    ],
                  ),
                );
              },
            ),
            if (cloze.after.isNotEmpty)
              MathText(cloze.after,
                  style: style,
                  textAlign: textAlign,
                  exactStyle: exactStyle,
                  formula: formula,
                  compactFigure: compactFigure),
          ],
        );
      }
    }
    // Flow Chart বাক্স (HSC Q2, 2026-12-27-bp): board-এর
    // মতো বাক্সের টেবিল, শেষ বাক্স ছাড়া প্রতিটার শেষে arrow।
    if (maxLines == null && !answerSteps) {
      final FlowChartBoxes? flow = parseFlowChartBoxes(displayText);
      if (flow != null) {
        final ColorScheme scheme = Theme.of(context).colorScheme;
        final TextStyle cellStyle = mathTextEffectiveStyle(context,
            style: style, exactStyle: exactStyle);
        const int cols = 3;
        final int rows = (flow.boxes.length + cols - 1) ~/ cols;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (flow.before.isNotEmpty)
              MathText(flow.before,
                  style: style,
                  textAlign: textAlign,
                  exactStyle: exactStyle,
                  formula: formula,
                  compactFigure: compactFigure),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(
                  vertical: matchingTableVerticalMargin),
              child: Table(
                border: TableBorder.all(
                    color: exactStyle ? Colors.black54 : scheme.outline,
                    width: 1.1),
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: <TableRow>[
                  for (int r = 0; r < rows; r++)
                    TableRow(children: <Widget>[
                      for (int c = 0; c < cols; c++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: matchingTableCellHPadding,
                              vertical: matchingTableCellVPadding + 4),
                          child: Text(
                            r * cols + c < flow.boxes.length
                                ? (r * cols + c == flow.boxes.length - 1
                                    ? flow.boxes[r * cols + c]
                                    : '${flow.boxes[r * cols + c]} →')
                                : '',
                            textScaler: TextScaler.noScaling,
                            textAlign: TextAlign.center,
                            style:
                                cellStyle.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ]),
                ],
              ),
            ),
            if (flow.after.isNotEmpty)
              MathText(flow.after,
                  style: style,
                  textAlign: textAlign,
                  exactStyle: exactStyle,
                  formula: formula,
                  compactFigure: compactFigure),
          ],
        );
      }
    }
    // Matching: Column A/B/C আসল টেবিলে (SSC তিন কলাম)।
    if (maxLines == null && !answerSteps) {
      final MatchingColumns? matching = parseMatchingColumns(displayText);
      if (matching != null) {
        final ColorScheme scheme = Theme.of(context).colorScheme;
        final TextStyle cellStyle = mathTextEffectiveStyle(context,
            style: style, exactStyle: exactStyle);
        Widget cell(String value, {bool header = false}) => Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: matchingTableCellHPadding,
                  vertical: matchingTableCellVPadding),
              child: header
                  ? Text(value,
                      textScaler: TextScaler.noScaling,
                      textAlign: TextAlign.center,
                      style: cellStyle.copyWith(fontWeight: FontWeight.w700))
                  : MathText(value,
                      style: style,
                      textAlign: TextAlign.start,
                      exactStyle: exactStyle,
                      formula: formula,
                      compactFigure: compactFigure),
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (matching.intro.isNotEmpty)
              MathText(matching.intro,
                  style: style,
                  textAlign: textAlign,
                  exactStyle: exactStyle,
                  formula: formula,
                  compactFigure: compactFigure),
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(
                  vertical: matchingTableVerticalMargin),
              // Substitution board রূপ (akter, 2026-12-27-br):
              // কলামে item সংখ্যা অসমান হলে merged cell —
              // কম item-এর কলামে খালি cell নয়, item পুরো
              // উচ্চতা জুড়ে ছড়িয়ে থাকে। Matching সমান
              // সংখ্যায় আগের Table-ই।
              child: matching.columns.any((List<String> c) =>
                      c.where((String e) => e.trim().isNotEmpty).length !=
                      matching.columns.first
                          .where((String e) => e.trim().isNotEmpty)
                          .length)
                  ? IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (int c = 0; c < matching.columns.length; c++)
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                    border: Border.all(
                                        color: exactStyle
                                            ? Colors.black54
                                            : scheme.outline,
                                        width: 1.1)),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    Container(
                                      color: exactStyle
                                          ? const Color(0xFFF0F0F0)
                                          : scheme.surfaceContainerHighest,
                                      child: cell(
                                          c < matching.headers.length
                                              ? matching.headers[c]
                                              : 'Column ${'ABC'[c]}',
                                          header: true),
                                    ),
                                    for (final String item
                                        in matching.columns[c].where(
                                            (String e) => e.trim().isNotEmpty))
                                      Expanded(
                                        child: Container(
                                          decoration: BoxDecoration(
                                              border: Border(
                                                  top: BorderSide(
                                                      color: exactStyle
                                                          ? Colors.black54
                                                          : scheme.outline,
                                                      width: 1.1))),
                                          child: cell(item),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  : Table(
                      border: TableBorder.all(
                          color: exactStyle ? Colors.black54 : scheme.outline,
                          width: 1.1),
                      defaultVerticalAlignment: TableCellVerticalAlignment.top,
                      children: <TableRow>[
                        TableRow(
                            decoration: BoxDecoration(
                                color: exactStyle
                                    ? const Color(0xFFF0F0F0)
                                    : scheme.surfaceContainerHighest),
                            children: <Widget>[
                              for (int c = 0; c < matching.columns.length; c++)
                                cell(
                                    c < matching.headers.length
                                        ? matching.headers[c]
                                        : 'Column ${'ABC'[c]}',
                                    header: true),
                            ]),
                        for (int r = 0; r < matching.columns.first.length; r++)
                          TableRow(children: <Widget>[
                            for (int c = 0; c < matching.columns.length; c++)
                              cell(matching.columns[c][r]),
                          ]),
                      ],
                    ),
            ),
            if (matching.after.isNotEmpty)
              MathText(matching.after,
                  style: style,
                  textAlign: textAlign,
                  exactStyle: exactStyle,
                  formula: formula,
                  compactFigure: compactFigure),
          ],
        );
      }
    }
    TextStyle effective = mathTextEffectiveStyle(context,
        style: style, exactStyle: exactStyle, answerSteps: answerSteps);
    // Rearrange order উত্তর: বড় font, বেশি ফাঁক (akter)।
    // Paper-এ exactStyle — সেখানে caller-এর বড় style-ই
    // height মাপের সঙ্গে মিলিয়ে দেওয়া হয়, এখানে বদল নয়।
    if (answerSteps && !exactStyle && isRearrangeOrderText(displayText)) {
      effective = effective.copyWith(
        fontSize: (effective.fontSize ?? 14) * 1.45,
        letterSpacing: 1.5,
        height: 1.9,
        fontWeight: FontWeight.w700,
      );
    }
    return RichText(
      text: TextSpan(style: effective, children: <InlineSpan>[
        for (final MarkupSegment seg in markupSegments(displayText))
          ...mathSpans(
            seg.text,
            effective.copyWith(
              fontWeight: seg.bold ? FontWeight.w700 : effective.fontWeight,
              fontStyle: seg.italic ? FontStyle.italic : effective.fontStyle,
              decoration: seg.underline
                  ? TextDecoration.underline
                  : (exactStyle ? effective.decoration : TextDecoration.none),
              decorationColor: effective.decorationColor ?? effective.color,
              decorationStyle: TextDecorationStyle.solid,
            ),
            equationContext: formula ? true : null,
            mathMaxWidth: mathMaxWidth,
          ),
      ]),
      maxLines: maxLines,
      overflow: overflow ?? TextOverflow.clip,
      textAlign: mathTextAlignFor(displayText,
          textAlign: textAlign, formula: formula, maxLines: maxLines),
      textDirection: Directionality.of(context),
      textScaler: TextScaler.noScaling,
    );
  }
}

/// Edit-এ B/I/U বাটনে বসানো চিহ্ন: **bold**, *italic*, __underline__।
/// নির্দিষ্ট প্রশ্ন/লেখার অংশেই কাজ করে। গুণের * (2*3*4, a*b*c)
/// চিহ্ন ধরা হয় না — italic-এর ভেতরে অন্তত ২ অক্ষরের লেখা লাগবে
/// আর শুধু সংখ্যা/চিহ্ন হলে সাধারণ লেখাই থাকবে।
class MarkupSegment {
  const MarkupSegment(this.text,
      {this.bold = false, this.italic = false, this.underline = false});
  final String text;
  final bool bold;
  final bool italic;
  final bool underline;
}

/// Plain Text-এ প্রশ্ন দেখালে (পরিচালনা তালিকা, passage
/// option): markup/combining দাগ লেখা হিসেবে দেখাবে না।
String plainQuestionText(String text) => <String>[
      for (final MarkupSegment seg in markupSegments(text)) seg.text
    ].join();

final Map<String, List<MarkupSegment>> _markupCache =
    <String, List<MarkupSegment>>{};

List<MarkupSegment> markupSegments(String textIn) {
  final List<MarkupSegment>? hit = _markupCache.remove(textIn);
  if (hit != null) {
    _markupCache[textIn] = hit;
    return hit;
  }
  final List<MarkupSegment> out = _markupSegmentsUncached(textIn);
  if (textIn.length <= 3000) _markupCache[textIn] = out; // ff M3
  while (_markupCache.length > 512) {
    _markupCache.remove(_markupCache.keys.first);
  }
  return out;
}

List<MarkupSegment> _markupSegmentsUncached(String textIn) {
  // Combining low-line (U+0332/U+0333) extraction-এর দাগ —
  // কোনো পথেই (code fence-সহ) দেখাবে না।
  final String text = textIn.replaceAll(_eoRe18, '');
  // Gap blank (_____ ) underline নয় (cd): __ শুধু তখনই
  // underline markup যখন লম্বা underscore run-এর অংশ নয়,
  // নইলে দুই gap-এর মাঝের পুরো লেখা underline হতো।
  final RegExp re = _ffMarkupRe;
  final List<MarkupSegment> out = <MarkupSegment>[];
  int last = 0;
  for (final RegExpMatch m in re.allMatches(text)) {
    final bool isBold = m.group(1) != null;
    final bool isUnderline = m.group(2) != null;
    final String inner = m.group(1) ?? m.group(2) ?? m.group(3)!;
    // eh: গণিতের * italic নয় — 'a * b + c * d'-তে মাঝের
    // অংশ italic হয়ে যেত। Italic-এর ভেতরে operator/
    // সমীকরণ চিহ্ন থাকলে, বা দুই পাশে ফাঁক থাকলে নয়।
    final bool italicOk = inner.trim().length >= 2 &&
        inner == inner.trim() &&
        !_eoRe11.hasMatch(inner) &&
        _eoRe20.hasMatch(inner);
    if (!isBold && !isUnderline && !italicOk) continue;
    if (m.start > last) out.add(MarkupSegment(text.substring(last, m.start)));
    out.add(MarkupSegment(inner,
        bold: isBold, underline: isUnderline, italic: !isBold && !isUnderline));
    last = m.end;
  }
  if (last < text.length) out.add(MarkupSegment(text.substring(last)));
  if (out.isEmpty) out.add(MarkupSegment(text));
  // পুরো প্রশ্ন/option জুড়ে underline extraction-এর ভুল
  // (akter 2026-12-29 হলুদ দাগ, Practice/Self/Live/PDF):
  // দাগ বাদ। শুধু নির্দিষ্ট শব্দের underline (board-এর
  // আসল দাগ) থাকবে, লেখার রঙে এক দাগ।
  final int total =
      out.fold<int>(0, (int a, MarkupSegment e) => a + e.text.trim().length);
  final int underlined = out
      .where((MarkupSegment e) => e.underline)
      .fold<int>(0, (int a, MarkupSegment e) => a + e.text.trim().length);
  if (total > 0 && underlined / total > 0.8) {
    return <MarkupSegment>[
      for (final MarkupSegment e in out)
        MarkupSegment(e.text, bold: e.bold, italic: e.italic)
    ];
  }
  return out;
}

/// Edit form-এর B/I/U বাটন: select করা লেখা চিহ্নে মুড়ে দেয়,
/// select না থাকলে মাঝখানে লেখার জায়গাসহ বসায়।
void wrapSelectionWithMarkup(
    TextEditingController controller, String marker, String placeholder) {
  final TextSelection sel = controller.selection;
  final String text = controller.text;
  final int start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
  final int end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
  final String inner = end > start ? text.substring(start, end) : placeholder;
  final String next =
      '${text.substring(0, start)}$marker$inner$marker${text.substring(end)}';
  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection(
        baseOffset: start + marker.length,
        extentOffset: start + marker.length + inner.length),
  );
}

/// CQ (সৃজনশীল) stem formatting: the উদ্দীপক stays as the first
/// paragraph and every ক./খ./গ./ঘ. part (also ক) / (ক) variants)
/// starts on its own new line — never on the line where the উদ্দীপক
/// or the previous part ends.
///
/// Existing newlines are preserved. Only Bengali ক-ঘ markers are
/// touched, so MCQ options and English (a)/(b) subparts are unchanged.
/// The text is only reformatted when a ক marker is followed later by a
/// খ marker (a real CQ/subpart sequence), so a lone "উত্তর: ক. …" MCQ
/// answer or a single option is never broken up. A marker glued to the
/// end of a Bengali word (e.g. "থাক.") is not a part marker.
final RegExp _cqMarkerRe = RegExp(r'(\([কখগঘ]\)|[কখগঘ][.)])(?=\s|$)');
final RegExp _bareSerialRe = RegExp(r'^[০-৯0-9]+[.)]$');
final Map<String, String> _cqStemCache = <String, String>{};

String formatCqStem(String text) {
  // Perf recheck 2026-12-24: প্রতি rebuild-এ regex scan নয় —
  // answerSteps-এর মতো LRU cache (scroll/select-এ একই stem বারবার আসে)।
  final String? hit = _cqStemCache.remove(text);
  if (hit != null) {
    _cqStemCache[text] = hit;
    return hit;
  }
  final String clean = text.replaceAll(_eoRe18, '');
  final String out =
      _formatCqStemInner(_formatRearrangeItems(_formatRomanItems(clean)));
  if (_cqStemCache.length >= 300) {
    _cqStemCache.remove(_cqStemCache.keys.first);
  }
  if (text.length <= 3000) _cqStemCache[text] = out; // ff M3
  return out;
}

/// বহুপদী MCQ (akter, ২০২৬-১২-২৮): (i) (ii) (iii) প্রতিটা
/// নিজের আলাদা লাইনে নিচে নিচে — root formatting-এ থাকায়
/// Practice/প্রশ্ন বানানো/Self/Live/Sample/A4/PDF সব জায়গায়।
/// শুধু পরপর (i)→(ii)→(iii) (বা i.→ii.→iii.) ক্রম থাকলেই
/// ভাঙে; option-এর "i, ii" লেখা ছোঁয়া হয় না।
String _formatRomanItems(String text) {
  if (text.contains('```')) return text;
  for (final List<String> marks in const <List<String>>[
    <String>['(i)', '(ii)', '(iii)'],
    <String>['i.', 'ii.', 'iii.'],
    <String>['i)', 'ii)', 'iii)'],
  ]) {
    final List<int> at = <int>[];
    int from = 0;
    bool ok = true;
    for (final String m in marks) {
      final int i = text.indexOf(m, from);
      if (i < 0) {
        ok = false;
        break;
      }
      // marker-এর আগে space/newline/বিরাম থাকতে হবে (শব্দের
      // মাঝখানের i. নয়), পরে space থাকতে হবে।
      if (i > 0 && !' \n\t।:;-–—'.contains(text[i - 1])) {
        ok = false;
        break;
      }
      final int after = i + m.length;
      if (after < text.length && !' \n\t'.contains(text[after])) {
        ok = false;
        break;
      }
      at.add(i);
      from = after;
    }
    if (!ok) continue;
    // প্রতিটা item-এ আসল লেখা থাকতে হবে।
    if (text.substring(at[0] + marks[0].length, at[1]).trim().isEmpty ||
        text.substring(at[1] + marks[1].length, at[2]).trim().isEmpty) {
      continue;
    }
    final StringBuffer b = StringBuffer();
    int cursor = 0;
    for (int k = 0; k < 3; k++) {
      final String before = text.substring(cursor, at[k]).trimRight();
      b.write(before);
      if (before.isNotEmpty) b.write('\n');
      b.write(marks[k]);
      cursor = at[k] + marks[k].length;
    }
    b.write(text.substring(cursor));
    return b.toString();
  }
  return text;
}

/// Rearrange প্রশ্ন সাজানো (akter, 2026-12-26 — কাল বাদ
/// পড়েছিল): (a) (b) (c)… বা (i) (ii) (iii)… প্রতিটা item
/// আলাদা লাইনে নিচে নিচে, একটানা paragraph-এ চাপা নয়।
/// MathText-এর কেন্দ্রীয় formatting-এ থাকায় Practice/প্রশ্ন
/// বানানো/Self/Live/Passage/Paper preview+PDF+height মাপ —
/// সব জায়গায় একই সাজ। শুধু পরপর অন্তত ৪টা সঠিক ক্রমের
/// marker থাকলেই ভাঙে, তাই MCQ option/ছোট subpart/
/// সাধারণ লেখার (a) (b) ছোঁয়া হয় না। শব্দ বদলায় না,
/// শুধু marker-এর আগে newline বসে।
final RegExp _rearrangeMarkerRe = RegExp(
    r'(\((?:[a-lA-L]|i{1,3}|iv|v|vi{1,3}|ix|x)\)|(?:[a-l]|i{1,3}|iv|v|vi{1,3}|ix|x)[.)])(?=\s|$)');

String _formatRearrangeItems(String text) {
  if (text.contains('```')) return text;
  final List<RegExpMatch> all = _rearrangeMarkerRe.allMatches(text).toList();
  if (all.length < 4) return text;
  String labelOf(RegExpMatch m) {
    final String raw = m.group(1)!;
    // (A)–(J) বড় হাতের label-ও একই ক্রম (2026-12-27-ax)।
    return (raw.startsWith('(')
            ? raw.substring(1, raw.length - 1)
            : raw.substring(0, raw.length - 1))
        .toLowerCase();
  }

  bool parenOf(RegExpMatch m) => m.group(1)!.startsWith('(');
  bool boundaryBefore(RegExpMatch m) {
    if (m.start == 0) return true;
    final String c = text[m.start - 1];
    return c == ' ' ||
        c == '\n' ||
        c == '\t' ||
        c == '.' ||
        c == ',' ||
        c == ';' ||
        c == ':' ||
        c == ']';
  }

  const List<String> alpha = <String>[
    'a',
    'b',
    'c',
    'd',
    'e',
    'f',
    'g',
    'h',
    'i',
    'j',
    'k',
    'l'
  ];
  const List<String> roman = <String>[
    'i',
    'ii',
    'iii',
    'iv',
    'v',
    'vi',
    'vii',
    'viii',
    'ix',
    'x'
  ];
  // সঠিক ক্রমের সবচেয়ে লম্বা run খোঁজা (a থেকে বা i থেকে)।
  List<RegExpMatch> best = const <RegExpMatch>[];
  for (int start = 0; start < all.length; start++) {
    final String first = labelOf(all[start]);
    final List<String>? seq =
        first == 'a' ? alpha : (first == 'i' ? roman : null);
    if (seq == null || !boundaryBefore(all[start])) continue;
    final List<RegExpMatch> run = <RegExpMatch>[all[start]];
    int expect = 1;
    for (int k = start + 1; k < all.length && expect < seq.length; k++) {
      final RegExpMatch m = all[k];
      if (labelOf(m) != seq[expect]) continue;
      if (parenOf(m) != parenOf(all[start])) continue;
      if (!boundaryBefore(m)) continue;
      // দুই marker-এর মাঝে আসল লেখা থাকতে হবে।
      if (text.substring(run.last.end, m.start).trim().isEmpty) continue;
      run.add(m);
      expect++;
    }
    if (run.length > best.length) best = run;
  }
  if (best.length < 4) return text;
  // Gap passage (Q1 clue / Q3 right form, 2026-12-27-be):
  // '(a) — (be) happy. He (b) — (can) work…' rearranging
  // item নয় — প্রতি gap-এ লাইন ভাঙলে board passage-এর
  // একটানা রূপ নষ্ট হয়। Marker-এর পরে dash/underscore
  // বা (verb) থাকলে gap-ই, passage হুবহু থাকবে।
  int gapLike = 0;
  for (final RegExpMatch m in best) {
    final String after = text.substring(m.end).trimLeft();
    if (after.startsWith('—') ||
        after.startsWith('–') ||
        after.startsWith('___') ||
        _eoRe49.hasMatch(after) ||
        _eoRe35.hasMatch(after)) {
      gapLike++;
    }
  }
  if (gapLike >= 2) return text;
  final StringBuffer buffer = StringBuffer();
  int cursor = 0;
  for (final RegExpMatch m in best) {
    final String before = text.substring(cursor, m.start);
    final String trimmed = before.trimRight();
    if (trimmed.isEmpty || trimmed.endsWith('\n')) {
      buffer.write(before);
    } else {
      buffer.write(trimmed);
      buffer.write('\n');
    }
    buffer.write(m.group(1));
    cursor = m.end;
  }
  buffer.write(text.substring(cursor));
  return buffer.toString();
}

/// Rearrange section তালিকায় instruction প্রতি item-এ নয়
/// (akter, 2026-12-26): "Rearrange the following
/// sentences…" শুধু section-এর ওপরে একবার, item-এ শুধু
/// নম্বর + (a)/(i) sentence-গুলো আলাদা লাইনে। এই function
/// stem-এর শুরুর instruction অংশটা বাদ দেয়; Paper/Self/
/// Live-এ ডাকা হয় না, সেখানে instruction প্রশ্নের সঙ্গেই
/// থাকে। Instruction চেনা না গেলে stem হুবহু ফেরত।
String stripRearrangeInstruction(String stem) {
  final RegExpMatch? first = _rearrangeMarkerRe.firstMatch(stem);
  if (first == null || first.start == 0) return stem;
  final String head = stem.substring(0, first.start).toLowerCase();
  final bool isInstruction = head.contains('rearrang') ||
      head.contains('re-arrang') ||
      head.contains('jumbled') ||
      head.contains('coherent order') ||
      head.contains('proper sequence') ||
      head.contains('correct order');
  if (!isInstruction) return stem;
  return stem.substring(first.start).trimLeft();
}

/// Chapter-টা Rearrange কিনা (section header/strip-এর জন্য)।
bool isRearrangeChapter(String chapter) {
  final String c = chapter.toLowerCase();
  return c.contains('rearrang') || c.contains('re-arrang');
}

/// প্রশ্নের ওপরের instruction (akter, 2026-12-26): Practice-এ
/// instruction section-এর ওপরে একবারই bold, প্রতি প্রশ্নে নয়
/// (Rearrange-এর মতোই সব English section-এ); প্রশ্ন বানানো/
/// paper-এ প্রতি প্রশ্নের সঙ্গেই instruction যাবে। এই split
/// stem-এর শুরুর instruction বাক্যগুলো আলাদা করে; চেনা না
/// গেলে null — stem হুবহু থাকে, কিছু বাদ যায় না।
class QuestionInstruction {
  const QuestionInstruction(this.instruction, this.body);
  final String instruction;
  final String body;
}

final RegExp _instructionStartRe = RegExp(
    r'^(read the following|read the text|read the passage|based on your reading|fill in the (blanks|gaps)|fill in each blank|rearrange|re-arrange|put the following parts|complete the|answer the following|choose the correct|rewrite|change the following|make (five )?sentences|make tag questions|add tag questions|use the following|write (a|an|the) following|write (a suitable|the) ending|give (the story )?a suitable (ending|title)|match the|join the following|transform the|punctuate|use capitals|use capital letters|use punctuation|add (a )?(suffix|prefix)|use (a )?(suffix|prefix)|put the (right|correct) form|use the (right|correct) form|correct the following|identify the|underline the|translate the|write (the|a) summary|summarise|summarize|make a flow|questions? \d+\s*[-–]\s*\d+ (are|is) based)',
    caseSensitive: false);

final RegExp _instructionContinueRe = RegExp(
    r'^(there are more words|make any grammatical|use only one word|only the corresponding|you may need|you need to|answer the following questions|choose the correct answer|write your answer|give a suitable (title|ending)|add at least|use appropriate|change the form|one word for each|more words than)',
    caseSensitive: false);

QuestionInstruction? splitQuestionInstruction(String stem) {
  String t = stem.trim();
  // HSC Q2 Flow Chart (2026-12-27-bp): instruction-এই topic
  // ('showing the functions of education') — split করে
  // ফেললে Practice/paper-এ topic হারিয়ে যেত। পুরো stem
  // হুবহু থাকবে, header-এ generic instruction+marks একবার।
  if (_eoRe53.hasMatch(t)) {
    return null;
  }
  // শুরুর নম্বর/চিহ্ন থাকলে বাদ দিয়ে দেখা।
  t = t.replaceFirst(_eoRe50, '');
  if (!_instructionStartRe.hasMatch(t)) return null;
  // Cloze box-এর আগে instruction শেষ: [word | ...] / Box: /
  // pipe-row clue box ('| of | out | ...') — pipe রূপ আগে
  // চেনা যেত না বলে instruction+marks+box একসঙ্গে body-তে
  // যেত (2026-12-27-bc)।
  final int bracket = t.indexOf('[');
  final RegExpMatch? boxM = _eoRe27.firstMatch(t);
  final RegExpMatch? pipeM = _eoRe2.firstMatch(t);
  int cut = -1;
  if (bracket > 0 && t.substring(bracket).contains('|')) cut = bracket;
  if (boxM != null && boxM.start > 0 && (cut < 0 || boxM.start < cut)) {
    cut = boxM.start;
  }
  if (pipeM != null && pipeM.start > 0 && (cut < 0 || pipeM.start < cut)) {
    cut = pipeM.start;
  }
  if (cut > 0) {
    // Instruction-এর শেষে marks token নয় — marks heading-এ
    // একবার ডানদিকে (0.5×10=5 / [5])।
    final String ins = t
        .substring(0, cut)
        .trim()
        .replaceAll(
            _ffMarksTailRe,
            '')
        .replaceAll(_eoRe31, '')
        .trim();
    final String body = t.substring(cut).trim();
    if (ins.length <= 340 && body.length > 10) {
      return QuestionInstruction(ins, body);
    }
  }
  // বাক্য ধরে: প্রথম বাক্য instruction, পরেরগুলো continuation
  // হলেই সঙ্গে যাবে; আসল প্রশ্ন/passage body-তে থাকে।
  // 'context.Health' (marks/board মোছার পর জোড়া) হলেও
  // বাক্য শেষ ধরা হবে — passage-এর প্রথম বাক্য হারাবে না।
  final List<RegExpMatch> ends = _eoRe10.allMatches(t).toList();
  int instrEnd = -1;
  for (int i = 0; i < ends.length; i++) {
    final int end = ends[i].start + 1;
    if (end > 340) break;
    instrEnd = end;
    final String rest = t.substring(ends[i].end);
    if (!_instructionContinueRe.hasMatch(rest)) break;
  }
  if (instrEnd <= 0) return null;
  final String ins = t.substring(0, instrEnd).trim();
  final String body = t.substring(instrEnd).trim();
  if (body.length < 15) return null;
  return QuestionInstruction(ins, body);
}

/// Chapter জানা থাকলে তার canonical instruction — stem-এ
/// instruction না থাকলেও Practice-এর ওপরে একবার bold দেখাবে।
String canonicalChapterInstruction(String chapter) {
  final String c = chapter.toLowerCase();
  if (c.contains('information transfer')) {
    return 'Complete the table below with information from the passage.';
  }
  if (c.contains('rearranging sentences')) {
    return 'Rearrange the following sentences in a coherent order.';
  }
  // SSC Eng1 Q7 (2026-12-27-bq): শুধু number লিখলেই হবে।
  if (c.contains('rearrang')) {
    return 'Put the following parts of the story in correct order to rewrite the whole story. Only the corresponding numbers of the sentences need to be written.';
  }
  // ef: Theme of Poem আগে — 'poem' check আগে থাকলে ভুল
  // any-five instruction আসত।
  if (c.contains('theme')) {
    return 'Write the theme of the following poem.';
  }
  // SSC Eng1 Q8/Q9: any five, marks 2×5=10।
  if (c.contains('poem')) {
    return 'Answer any five of the following questions from poems.';
  }
  if (c.contains('stories')) {
    return 'Answer any five of the following questions from stories.';
  }
  if (c.contains('dialogue')) {
    return 'Write a dialogue on the following topic.';
  }
  // Q3 Right Form of Verbs (2026-12-27-be): board
  // instruction হুবহু, Practice/paper heading-এ হারাবে
  // না; chapter-এ box/gap শব্দ থাকলেও এটাই আগে।
  if (c.contains('right form') || c.contains('correct form of verb')) {
    return 'Read the text and fill in the gaps with the correct form of verbs as per subject and context.';
  }
  // Q4 Changing Sentences (2026-12-27-bf): board instruction হুবহু।
  if (c.contains('changing sentence') || c.contains('transformation')) {
    return 'Change the following sentences according to directions.';
  }
  // Q5 Tag Questions (2026-12-27-bg): board instruction হুবহু।
  if (c.contains('tag question')) {
    return 'Make tag questions of the following sentences.';
  }
  // Q6 Suffix/Prefix (2026-12-27-bh): board instruction হুবহু।
  if (c.contains('suffix') || c.contains('prefix')) {
    return 'Complete the text adding suffixes, prefixes or both with the root words given in the parentheses.';
  }
  // Q7 Prepositions (2026-12-27-bi): board instruction হুবহু।
  if (c.contains('preposition')) {
    return 'Fill in the gaps with appropriate prepositions.';
  }
  // Q8 Connectors (2026-12-27-bj): board instruction হুবহু।
  if (c.contains('connector')) {
    return 'Complete the passage using suitable connectors.';
  }
  // Q9 Punctuation (2026-12-27-bk): SSC board instruction
  // হুবহু; HSC chapter-এ capitalization নেই, সেটা rewrite।
  if (c.contains('punctuation') && c.contains('capitalization')) {
    return 'Use capitals and punctuation marks where necessary in the following text:';
  }
  if (c.contains('punctuation')) {
    return 'Rewrite the following text correcting the errors in capitalization and punctuation.';
  }
  // HSC Q3 Special Phrases (2026-12-27-bp): chapter-এ
  // 'with clues' থাকলেও এটা Cloze নয় — board instruction
  // হুবহু, box-এর phrase টেবিলে যাবে।
  if (c.contains('special phrase')) {
    return 'Complete the sentences with suitable words/phrases given in the box.';
  }
  // HSC Q11 Synonym/Antonym (2026-12-27-bp): board instruction হুবহু।
  if (c.contains('synonym') || c.contains('antonym')) {
    return 'Read the passage and then write the synonym or antonym of the words as directed below.';
  }
  if (c.contains('cloze') && c.contains('without')) {
    return 'Fill in the blanks with suitable words. Use only one word for each gap.';
  }
  if (c.contains('cloze')) {
    return 'Fill in the gaps using suitable words from the box. There are more words than necessary. Make any grammatical change if necessary.';
  }
  if (c.contains('seen passage') || c.contains('unseen passage')) {
    return 'Read the following passage and answer the questions.';
  }
  if (c.contains('matching')) {
    return 'Match the parts of sentences given in the columns to write five complete sentences.';
  }
  // Q2 Substitution Table (2026-12-27-bd): board instruction
  // হুবহু, Practice/paper heading-এ হারাবে না।
  if (c.contains('substitution')) {
    return 'Make five sentences using parts of sentences from each column of the table below.';
  }
  if (c.contains('flow chart') || c.contains('flowchart')) {
    // HSC Q2 (2026-12-27-bp): topic প্রতি প্রশ্নের stem-এই
    // থাকে; header-এ শুধু এই সাধারণ রূপ, marks 10 ডানে।
    return 'Make a flow chart showing the information in the passage. (No. 1 has been done for you.)';
  }
  // 'paragraph'-এ 'graph' আছে বলে word-boundary ছাড়া নয়।
  if (_eoRe28.hasMatch(c)) {
    return 'Describe the following graph/chart in your own words. You should highlight and summarize the information given in the graph/chart.';
  }
  if (c.contains('summary')) {
    return 'Write the summary of the following passage.';
  }
  // Q10 Completing Story (2026-12-27-ba): stem-এ
  // instruction না থাকলেও Practice header-এ instruction
  // + marks 15 একবার ডানদিকে আসবে, হারাবে না।
  if (c.contains('completing story') ||
      c.contains('completing a story') ||
      c.contains('complete the story')) {
    return 'Read the beginning of the story. Add at least ten sentences to complete the story and give a suitable title to it.';
  }
  // Q10 Paragraph (2026-12-27-bl): board instruction হুবহু,
  // Practice header-এ instruction + marks 10 একবার ডানদিকে,
  // card-এ শুধু title।
  if (c.contains('paragraph')) {
    return 'Write a paragraph on the following topic.';
  }
  // Q11 Application/Formal Letter/E-mail (2026-12-27-bm)
  if (c.contains('formal letter') || c.contains('application')) {
    return 'Write an application/formal letter/e-mail on the following topic.';
  }
  // Q12 Composition (2026-12-27-bn)
  if (c.contains('composition')) {
    return 'Write a composition on the following topic.';
  }
  return '';
}

String _formatCqStemInner(String text) {
  final marker = _cqMarkerRe;
  final matches = marker.allMatches(text).toList();
  if (matches.length < 2) return text;

  String letterOf(RegExpMatch m) {
    final raw = m.group(1)!;
    return raw.startsWith('(') ? raw[1] : raw[0];
  }

  bool isWordChar(String c) {
    final u = c.codeUnitAt(0);
    // Bengali letters/digits (excluding danda । U+0964) mean the marker
    // is really the end of a word, not a CQ part.
    return u >= 0x0980 && u <= 0x09FE && u != 0x0964;
  }

  // Valid part markers, in order; require ক before খ somewhere.
  final valid = <RegExpMatch>[];
  for (final m in matches) {
    if (m.start > 0 && isWordChar(text[m.start - 1])) continue;
    valid.add(m);
  }
  final letters = [for (final m in valid) letterOf(m)];
  final kaIndex = letters.indexOf('ক');
  if (kaIndex < 0 || !letters.sublist(kaIndex + 1).contains('খ')) {
    return text;
  }

  final buffer = StringBuffer();
  var cursor = 0;
  for (final m in valid) {
    final before = text.substring(cursor, m.start);
    final trimmedBefore = before.trimRight();
    final alreadyNewLine =
        trimmedBefore.isEmpty || trimmedBefore.endsWith('\n');
    // Keep a bare serial ("১. ক. …") or a short label ("উত্তর: ক. …")
    // on the same line as the first part.
    final wholeBefore = text.substring(0, m.start).trim();
    final isBarePrefix = _bareSerialRe.hasMatch(wholeBefore) ||
        (wholeBefore.endsWith(':') && wholeBefore.length <= 20);
    if (alreadyNewLine || isBarePrefix) {
      buffer.write(before);
    } else {
      buffer.write(trimmedBefore);
      buffer.write('\n');
    }
    buffer.write(m.group(1));
    cursor = m.end;
  }
  buffer.write(text.substring(cursor));
  return buffer.toString();
}

/// CQ/পূর্ণ উত্তরের ধাপ সাজানো (akter, ২০২৬-১২-২৩ screenshot):
/// উত্তর একটানা ঘন লাইনে ছিল, stacked ভগ্নাংশ ওপর-নিচের
/// লাইনের গায়ে লাগত, ধাপগুলো গায়ে গায়ে লেগে থাকত।
/// এখানে শুধু বিদ্যমান লেখার মাঝে line break বসে — কোনো
/// শব্দ/সংখ্যা/চিহ্ন যোগ, বাদ বা বদল হয় না (whitespace ছাড়া
/// লেখা হুবহু একই থাকে, test-এ যাচাই করা)।
///
/// ভাঙে যেখানে ধাপ বদলায়:
/// * ক)/খ)/গ)/ঘ) অংশের আগে (আগের অংশের লাইনে নয়)
/// * । (দাঁড়ি)-এর পরে পরের বাক্য/ধাপ নতুন লাইনে
/// * ধাপের শব্দের আগে: তাহলে/এবং/ভাগ করলে/সুতরাং/অতএব/
///   অর্থাৎ/তাই/আবার — তবে লাইনটা ইতিমধ্যে যথেষ্ট লম্বা হলেই,
///   ছোট বাক্যের মাঝের 'এবং' ভাঙে না
/// * লম্বা সমীকরণ-শৃঙ্খলে পরের '='-এর আগে (guide-এর মতো
///   '=' দিয়ে নতুন লাইন), ছোট সমীকরণ এক লাইনেই থাকে
/// * লম্বা লাইনে ';'-এর পরে

/// Rearrange উত্তর order দেখানো (akter, 2026-12-26):
/// 'c-i-g' নয়, বড় করে ফাঁক দিয়ে 'c → i → g' — sequence
/// এক নজরে বোঝা যায়। App-এ MathText নিজে font বড় করে,
/// Paper answer key-তে paper style-এ বড় হয় (height মাপসহ)।
final RegExp _rearrangeOrderRe = RegExp(
    r'^\s*(?:\((?:[a-l]|i{1,3}|iv|v|vi{1,3}|ix|x)\)|[a-l]|i{1,3}|iv|v|vi{1,3}|ix|x)(?:\s*(?:→|->|-|–|,|>)\s*(?:\((?:[a-l]|i{1,3}|iv|v|vi{1,3}|ix|x)\)|[a-l]|i{1,3}|iv|v|vi{1,3}|ix|x)){2,}\s*\.?\s*$',
    caseSensitive: false);

bool isRearrangeOrderText(String text) {
  String t = text.trim();
  // eh: বীজগণিত 'a-b-c' / 'x-x-x' rearrange order নয় —
  // বন্ধনী/arrow/comma ছাড়া শুধু hyphen-এ কমপক্ষে ৬টা
  // আলাদা item লাগবে (আসল rearranging ৮-১০টা)।
  {
    final String bare = t.replaceFirst(
        _ffAnswerLabelRe,
        '');
    if (!bare.contains('(') &&
        !bare.contains('→') &&
        !bare.contains('->') &&
        !bare.contains(',') &&
        !bare.contains('>')) {
      final List<String> parts = bare
          .split(_eoRe30)
          .map((String e) => e.trim().toLowerCase())
          .where((String e) => e.isNotEmpty)
          .toList();
      if (parts.length < 6 || parts.toSet().length != parts.length) {
        return false;
      }
    }
  }
  // 'উত্তর:' / 'Answer:' / 'সঠিক উত্তর:' label থাকলে বাদ দিয়ে দেখা।
  t = t.replaceFirst(
      _ffAnswerLabelRe,
      '');
  return _rearrangeOrderRe.hasMatch(t);
}

String rearrangeOrderDisplay(String text) {
  String label = '';
  String t = text.trim();
  final RegExpMatch? lm = _ffAnswerLabelRe.firstMatch(t);
  if (lm != null) {
    label = '${lm.group(1)}: ';
    t = t.substring(lm.end).trim();
  }
  if (!_rearrangeOrderRe.hasMatch(t)) return text;
  final List<String> parts = _ffRearrangePartsRe
      .allMatches(t)
      .map((RegExpMatch m) => (m.group(1) ?? m.group(2))!.toLowerCase())
      .toList();
  if (parts.length < 3) return text;
  return '$label${parts.join('  →  ')}';
}

final Map<String, String> _answerStepsCache = <String, String>{};

String formatAnswerSteps(String text) {
  if (text.contains('```')) return text;
  // একই উত্তর scroll/rebuild-এ বারবার সাজানো নয় (cache)।
  final String? hit = _answerStepsCache.remove(text);
  if (hit != null) {
    _answerStepsCache[text] = hit;
    return hit;
  }
  final String out = _formatAnswerStepsInner(text);
  if (_answerStepsCache.length >= 200) {
    _answerStepsCache.remove(_answerStepsCache.keys.first);
  }
  if (text.length <= 3000) _answerStepsCache[text] = out; // ff M3
  return out;
}

String _formatAnswerStepsInner(String text) {
  final String normalized = text.replaceAll('\r\n', '\n');
  final List<String> outLines = <String>[];
  for (final String rawLine in normalized.split('\n')) {
    final String line = rawLine.trim();
    if (line.isEmpty) {
      if (outLines.isNotEmpty && outLines.last.isNotEmpty) {
        outLines.add('');
      }
      continue;
    }
    if (isRearrangeOrderText(line)) {
      outLines.add(rearrangeOrderDisplay(line));
      continue;
    }
    outLines.addAll(_answerStepLines(line));
  }
  while (outLines.isNotEmpty && outLines.last.isEmpty) {
    outLines.removeLast();
  }
  return outLines.join('\n');
}

const List<String> _answerStepWords = <String>[
  'ভাগ করলে',
  'তাহলে',
  'সুতরাং',
  'অতএব',
  'অর্থাৎ',
  'এবং',
  'আবার',
  'তাই',
];

List<String> _answerStepLines(String line) {
  final List<String> lines = <String>[];
  final StringBuffer cur = StringBuffer();
  int i = 0;
  // cur-এর trim করা দৈর্ঘ্য হাতে রাখা — প্রতি অক্ষরে
  // cur.toString() করলে লম্বা উত্তরে O(n²) হয়ে build স্লো হতো।
  int curLen = 0;

  void write(String t) {
    cur.write(t);
    curLen += t.trim().length;
  }

  void flush() {
    final String t = cur.toString().trim();
    if (t.isNotEmpty) lines.add(t);
    cur.clear();
    curLen = 0;
  }

  bool isSpaceAt(int j) =>
      j < line.length && (line[j] == ' ' || line[j] == '\t');

  while (i < line.length) {
    final String c = line[i];

    // ক)/খ)/গ)/ঘ) অংশ: আগের লেখা থাকলে নতুন লাইন থেকে শুরু।
    // 'উত্তর:' label-এর পরের প্রথম অংশও নিজের লাইনে।
    if ('কখগঘ'.contains(c) &&
        i + 1 < line.length &&
        (line[i + 1] == ')' || line[i + 1] == '.') &&
        (i + 2 >= line.length || isSpaceAt(i + 2)) &&
        curLen > 0) {
      flush();
      write(line.substring(i, i + 2));
      i += 2;
      continue;
    }

    // ধাপের শব্দের আগে ভাঙা — লাইন ইতিমধ্যে লম্বা হলেই, যাতে
    // 'ক এবং খ'-জাতীয় ছোট বাক্য না ভাঙে। আগের অক্ষর space
    // হতে হবে (শব্দের গায়ে লেগে থাকা অংশ নয়)।
    if (curLen >= 14 && (i == 0 || isSpaceAt(i - 1))) {
      String? hit;
      for (final String w in _answerStepWords) {
        if (line.startsWith(w, i) &&
            (i + w.length >= line.length ||
                isSpaceAt(i + w.length) ||
                line[i + w.length] == ',')) {
          hit = w;
          break;
        }
      }
      if (hit != null) {
        flush();
        write(hit);
        i += hit.length;
        continue;
      }
    }

    // লম্বা সমীকরণ-শৃঙ্খল: পরের '=' নতুন লাইনের শুরুতে।
    // <=/>=/!=/== ভাঙে না; প্রথম ছোট সমীকরণ এক লাইনেই।
    if (c == '=' &&
        curLen >= 42 &&
        line.length - i > 18 &&
        (i == 0 || !'<>=!'.contains(line[i - 1])) &&
        (i + 1 >= line.length || line[i + 1] != '=')) {
      flush();
      write('=');
      i++;
      continue;
    }

    write(c);
    i++;

    // দাঁড়ির পরের ধাপ/বাক্য নতুন লাইনে।
    if (c == '।' && i < line.length) {
      int j = i;
      while (isSpaceAt(j)) {
        j++;
      }
      if (j < line.length) {
        flush();
        i = j;
      }
      continue;
    }
    // লম্বা লাইনে ';'-এর পরের ধাপ নতুন লাইনে।
    if (c == ';' && curLen >= 28 && i < line.length) {
      int j = i;
      while (isSpaceAt(j)) {
        j++;
      }
      if (j < line.length) {
        flush();
        i = j;
      }
      continue;
    }
    // English বাক্য শেষের '. ' — পরেরটা বড় হাতের/বাংলা হলেই
    // (দশমিক 1.5-এ space নেই বলে ভাঙে না)।
    if (c == '.' && curLen >= 30 && isSpaceAt(i)) {
      int j = i;
      while (isSpaceAt(j)) {
        j++;
      }
      if (j < line.length) {
        final int u = line.codeUnitAt(j);
        final bool nextStarts =
            (u >= 0x41 && u <= 0x5A) || (u >= 0x0980 && u <= 0x09FE);
        if (nextStarts) {
          flush();
          i = j;
        }
      }
      continue;
    }
  }
  flush();
  return lines.isEmpty ? <String>[line] : lines;
}

/// Parses [text] into inline spans, typesetting maths fragments as
/// described on [MathText]. Exposed for reuse (e.g. inside a larger
/// [TextSpan] tree) and testing.
///
/// [style]'s font size is treated as final (already text-scaled): the
/// fraction/root/script widgets inside the spans are sized from it and do
/// not apply [MediaQuery] text scaling again.
/// Parse cache: একই লেখা+style আবার এলে parse না করে আগের spans-ই
/// ফেরত — scroll/select/stepper rebuild-এ প্রতিটা কার্ডের stem+option
/// আবার parse হওয়াই স্লো হওয়ার বড় কারণ ছিল (akter, ২০২৬-১২-২১)।
/// সীমিত আকার (LRU-ধাঁচে পুরনো বাদ), তাই memory বাড়ে না।
final Map<String, List<InlineSpan>> _mathSpanCache =
    <String, List<InlineSpan>>{};
const int _mathSpanCacheMax = 1500;
int _mathSpanCacheChars = 0; // ff M3

List<InlineSpan> mathSpans(String text, TextStyle style,
    {bool? equationContext, double? mathMaxWidth}) {
  // eh: key-তে পুরো style (letterSpacing/fallback/background/
  // shadow/decorationThickness-সহ) + পুরো লেখা — আগে
  // letterSpacing বদলালে পুরনো span ফিরত, মাপ মিলত না।
  final String key = '${style.fontSize}|${style.color?.toARGB32()}|'
      '${style.backgroundColor?.toARGB32()}|'
      '${style.fontWeight?.value}|${style.fontStyle}|${style.decoration}|'
      '${style.decorationColor?.toARGB32()}|${style.decorationStyle}|'
      '${style.decorationThickness}|${style.fontFamily}|'
      '${style.fontFamilyFallback?.join(',')}|${style.height}|'
      '${style.letterSpacing}|${style.wordSpacing}|'
      '${style.shadows?.length}|$equationContext|'
      '${mathMaxWidth?.round()}|$text';
  final List<InlineSpan>? hit = _mathSpanCache.remove(key);
  if (hit != null) {
    _mathSpanCache[key] = hit; // সবচেয়ে নতুন হিসেবে রাখা
    return hit;
  }
  List<InlineSpan> spans;
  try {
    spans = _Parser(text, style,
            equationContext: equationContext, mathMaxWidth: mathMaxWidth)
        .parse();
  } catch (_) {
    // Never throw on weird input — plain text is always acceptable.
    spans = [TextSpan(text: text, style: style)];
  }
  // ff M3: সংখ্যার পাশাপাশি মোট অক্ষর-বাজেট; লম্বা
  // passage cache নয় (span tree memory চাপ দিত)।
  if (text.length <= 3000) {
    _mathSpanCache[key] = spans;
    _mathSpanCacheChars += key.length;
    while (_mathSpanCache.length > _mathSpanCacheMax ||
        _mathSpanCacheChars > 400000) {
      final String old = _mathSpanCache.keys.first;
      _mathSpanCacheChars -= old.length;
      _mathSpanCache.remove(old);
      if (_mathSpanCache.isEmpty) break;
    }
  }
  return spans;
}

// ---------------------------------------------------------------------------
// Parser
// ---------------------------------------------------------------------------

enum _Kind { text, operand, operator, space }

/// One parsed piece of the input. [raw] is the exact source slice, which
/// lets a fraction re-parse its numerator/denominator at a smaller size
/// (and makes nested fractions/roots recurse naturally).
class _Item {
  _Item(this.span, this.kind, this.raw, {this.innerRaw});

  final InlineSpan span;
  final _Kind kind;
  final String raw;

  /// For bracket groups: the source inside the brackets, so a group used
  /// as a whole numerator/denominator/radicand can drop its brackets.
  final String? innerRaw;
}

/// Root sign (√/∛/∜) আঁকা: বাঁয়ের ছোট hook থেকে নিচের
/// বিন্দু, সেখান থেকে খাড়া উঠে vinculum-এর top-এ মেশে।
/// উচ্চতা radicand block-এর সমান (stretch), তাই ভগ্নাংশ
/// radicand-এও sign ছোট/আলাদা হয় না। ∛/∜-এ index
/// সংখ্যা hook-এর ভাঁজে বসে।
class _RootSignPainter extends CustomPainter {
  const _RootSignPainter({
    required this.color,
    required this.thickness,
    required this.index,
    required this.indexStyle,
  });
  final Color color;
  final double thickness;
  final int index;
  final TextStyle indexStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter;
    final double w = size.width;
    final double h = size.height;
    // Vinculum-এর top border-এর মাঝ বরাবর শেষ বিন্দু —
    // ডান প্রান্তে গিয়ে দাগের সঙ্গে এক হয়ে যায়।
    final double topY = thickness / 2;
    final Path path = Path()
      // hook: বাঁয়ে ছোট অনুভূমিক শুরু, তারপর ঢালু নেমে
      // নিচের বিন্দু, তারপর খাড়া উঠে top, শেষে ডানে
      // vinculum-এর সঙ্গে মেশা।
      ..moveTo(0, h * 0.58)
      ..lineTo(w * 0.30, h * 0.58)
      ..lineTo(w * 0.52, h - thickness)
      ..lineTo(w * 0.92, topY)
      ..lineTo(w, topY);
    canvas.drawPath(path, paint);
    if (index > 0) {
      final TextPainter tp = TextPainter(
        text: TextSpan(text: '$index', style: indexStyle),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      // ff M6: index hook-এর ভাঁজে (0.58h), মাঝখানে ভাসবে না।
      final double iy = h * 0.58 - tp.height * 0.78;
      tp.paint(canvas, Offset(w * 0.02, iy < 0 ? 0 : iy));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_RootSignPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.thickness != thickness ||
      oldDelegate.index != index ||
      oldDelegate.indexStyle != indexStyle;
}

/// ff H5: চওড়া math widget-এর cap — caller cap দিলে সেটাই,
/// না দিলে আসল available width (LayoutBuilder)। Paper-এর
/// height মাপক এই widget চেনে (child/cap field থেকে)।
class CappedMathWidget extends StatelessWidget {
  const CappedMathWidget({super.key, required this.cap, required this.child});
  final double? cap;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (cap != null) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: cap!),
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      );
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double maxW = box.maxWidth.isFinite && box.maxWidth > 0
            ? box.maxWidth
            : double.infinity;
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        );
      },
    );
  }
}

class _Parser {
  _Parser(this.s, TextStyle style, {bool? equationContext, this.mathMaxWidth})
      : equationContext =
            equationContext ?? (s.contains('=') || s.contains('%')),
        plainStyle = style.copyWith(fontSize: style.fontSize ?? 14),
        fontSize = style.fontSize ?? 14 {
    mathStyle = _mathStyle(plainStyle);
    mathVarStyle = mathStyle.copyWith(fontStyle: FontStyle.normal);
  }

  final String s;

  /// Equation context (= / % আছে): বাংলা শব্দের ভগ্নাংশও
  /// (লম্ব/অতিভুজ) stacked হবে। Bracket-এর ভেতরেও এই
  /// context থাকে, নইলে (লাভ/ক্রয়মূল্য) slash থেকে যেত।
  final bool equationContext;
  final double? mathMaxWidth;
  final TextStyle plainStyle;
  final double fontSize;
  late final TextStyle mathStyle;
  late final TextStyle mathVarStyle;
  int i = 0;

  static TextStyle _mathStyle(TextStyle style) {
    // Serif feel for maths parts. If the caller chose a font family we keep
    // it and only add serif to the fallback chain; otherwise default to a
    // serif face (Noto Serif on Android, generic serif on web) with symbol
    // fonts behind it for √ π θ ∠ △ ≤ ≥ etc.
    return style.copyWith(
      fontFamily: style.fontFamily ?? 'serif',
      fontFamilyFallback: <String>[
        'serif',
        'Noto Serif',
        'Times New Roman',
        'Noto Sans Math',
        'STIX Two Math',
        'Cambria Math',
        'DejaVu Sans',
        ...?style.fontFamilyFallback,
      ],
    );
  }

  Color get _barColor => plainStyle.color ?? Colors.black;

  /// চওড়া math widget (ভগ্নাংশ/root/lim/binomial) কলামের
  /// প্রস্থ cap-এ অনুপাতে ছোট হবে, ডানদিকে উপচে কেটে যাবে
  /// না — matrix-এর একই নিয়ম সবগুলোতে।
  Widget _capped(Widget child) =>
      CappedMathWidget(cap: mathMaxWidth, child: child);

  List<InlineSpan> parse() {
    final items = <_Item>[];
    while (i < s.length) {
      final c = s[i];
      if (c == '/' || c == '⁄' || c == '∕') {
        // বাংলা phrase আগে: BMI=ভর (kg)/[উচ্চতা (m)]²-এ
        // numerator পুরো 'ভর (kg)', শুধু kg নয়। বাংলা না
        // থাকলে _tryBengaliFraction নিজেই ফিরে আসে।
        if (!_tryBengaliFraction(items) && !_tryFraction(items)) {
          items.add(_Item(
            TextSpan(text: c, style: plainStyle),
            _Kind.operator,
            c,
          ));
          i++;
        }
      } else if (c == '^' || c == '_') {
        final script = _tryScript(items, superscript: c == '^');
        if (script != null) {
          items.add(script);
        } else {
          items.add(_Item(
            TextSpan(text: c, style: plainStyle),
            _Kind.text,
            c,
          ));
          i++;
        }
      } else if (_tryLim(items) || _tryBinomial(items)) {
        // lim / binomial item যোগ হয়েছে।
      } else {
        items.add(_nextItem(items));
      }
    }
    return [for (final item in items) item.span];
  }

  // --- single items ---------------------------------------------------------

  /// Parses one item at [i] (not `/`, `^` or `_`, which [parse] handles).
  _Item _nextItem(List<_Item> previous) {
    final start = i;
    final c = s[i];

    if (c == ' ' || c == '\t' || c == '\n') {
      while (i < s.length && (s[i] == ' ' || s[i] == '\t' || s[i] == '\n')) {
        i++;
      }
      final raw = s.substring(start, i);
      return _Item(TextSpan(text: raw, style: plainStyle), _Kind.space, raw);
    }

    if (_isDigit(c)) return _numberItem();

    if (_vulgarFractions.containsKey(c)) {
      i++;
      final (String num, String den) = _vulgarFractions[c]!;
      // T½: অক্ষরের গায়ে লেগে থাকা ½ subscript-ধাঁচে glyph-ই
      // থাকবে; আলাদা দাঁড়ালে (½×ভূমি, =½mv²) stacked হবে।
      final bool gluedToLetter = previous.isNotEmpty &&
          previous.last.kind == _Kind.operand &&
          previous.last.raw.isNotEmpty &&
          (_isLatin(previous.last.raw[previous.last.raw.length - 1]) ||
              _greekAndSymbols
                  .contains(previous.last.raw[previous.last.raw.length - 1]));
      if (!equationContext || gluedToLetter) {
        return _Item(TextSpan(text: c, style: mathStyle), _Kind.operand, c);
      }
      return _Item(_fractionSpan(num, den), _Kind.operand, c);
    }

    if (_isLatin(c)) return _letterItem();

    if (c == '√' || c == '∛' || c == '∜') {
      final root = _tryRoot();
      if (root != null) return root;
      i++;
      return _Item(TextSpan(text: c, style: mathStyle), _Kind.operand, c);
    }

    if (c == '(' || c == '[' || c == '{') {
      final group = _tryGroup();
      if (group != null) return group;
      i++;
      return _Item(TextSpan(text: c, style: plainStyle), _Kind.text, c);
    }

    if (c == '|' &&
        (previous.isEmpty ||
            previous.last.kind != _Kind.operand ||
            previous.last.raw == 'Σ' ||
            previous.last.raw == '∫')) {
      final group = _tryBarGroup();
      if (group != null) return group;
    }

    if (_superscripts.containsKey(c) || _subscripts.containsKey(c)) {
      final superscript = _superscripts.containsKey(c);
      final map = superscript ? _superscripts : _subscripts;
      final buffer = StringBuffer();
      while (i < s.length && map.containsKey(s[i])) {
        buffer.write(map[s[i]]);
        i++;
      }
      final raw = s.substring(start, i);
      return _Item(
        _scriptSpan(buffer.toString(), superscript: superscript),
        _Kind.operand,
        raw,
      );
    }

    if (_greekAndSymbols.contains(c)) {
      i++;
      _absorbCombiningMarks();
      final raw = s.substring(start, i);
      // ∫ / Σ বইয়ের মতো একটু বড়।
      final TextStyle st = (c == '∫' || c == '∮' || c == 'Σ')
          ? mathStyle.copyWith(fontSize: fontSize * 1.18, height: 1.0)
          : mathStyle;
      return _Item(TextSpan(text: raw, style: st), _Kind.operand, raw);
    }

    if (c == '!') {
      i++;
      final attached =
          previous.isNotEmpty && previous.last.kind == _Kind.operand;
      return _Item(
        TextSpan(text: c, style: attached ? mathStyle : plainStyle),
        attached ? _Kind.operand : _Kind.text,
        c,
      );
    }

    if (_operators.contains(c)) {
      i++;
      var shown = c;
      // Book-style minus / multiplication when clearly between operands.
      // ef: space পেরিয়ে — 'a - b' / 'a * b'-তেও আগের/পরের
      // operand দেখা হয় (আগে শুধু 'a-b'-তে হতো)।
      bool prevOperand = false;
      for (int k = previous.length - 1; k >= 0; k--) {
        if (previous[k].kind == _Kind.space) continue;
        prevOperand = previous[k].kind == _Kind.operand;
        break;
      }
      int j = i;
      while (j < s.length && (s[j] == ' ' || s[j] == '\t')) {
        j++;
      }
      final nextOperand = j < s.length && _isOperandStart(s[j], j);
      if (c == '-' && prevOperand && nextOperand) shown = '−';
      if (c == '*' && prevOperand && nextOperand) shown = '×';
      return _Item(
        TextSpan(text: shown, style: mathStyle),
        _Kind.operator,
        c,
      );
    }

    if (_punctuation.contains(c)) {
      i++;
      return _Item(
        TextSpan(text: c, style: plainStyle),
        _Kind.operator,
        c,
      );
    }

    // Plain run: Bengali and any other ordinary text, unchanged. Stops at
    // anything maths-significant so the pieces around it can typeset.
    while (i < s.length && !_isSpecial(s[i])) {
      i++;
    }
    if (i == start) i++; // safety: always advance
    final raw = s.substring(start, i);
    return _Item(TextSpan(text: raw, style: plainStyle), _Kind.text, raw);
  }

  _Item _numberItem() {
    final start = i;
    final bengali = _isBengaliDigit(s[i]);
    while (i < s.length && _isDigit(s[i])) {
      i++;
      // Decimal point / thousands comma only when a digit follows.
      if (i + 1 < s.length &&
          (s[i] == '.' || s[i] == ',') &&
          _isDigit(s[i + 1])) {
        i++;
      }
    }
    _absorbCombiningMarks(); // e.g. recurring decimal 0.3̇ stays intact
    if (i < s.length && (s[i] == '°' || s[i] == '%')) i++;
    final raw = s.substring(start, i);
    return _Item(
      TextSpan(text: raw, style: bengali ? plainStyle : mathStyle),
      _Kind.operand,
      raw,
    );
  }

  _Item _letterItem() {
    final start = i;
    while (i < s.length && _isLatin(s[i])) {
      i++;
    }
    _absorbCombiningMarks();
    final raw = s.substring(start, i);
    final word = raw.toLowerCase();
    // Glued function+argument (`cosA`, `sinθ` written without a space in
    // the data) is still one maths operand, not an English word.
    final gluedFunction = _functions.any((f) =>
        word.startsWith(f) &&
        word.length > f.length &&
        word.length <= f.length + 2);
    final isFunction = _functions.contains(word) || gluedFunction;
    // Long ordinary words (English in a Bengali sentence) are plain text,
    // not operands — so they never get pulled into a fraction.
    if (raw.length > 3 && !isFunction) {
      return _Item(TextSpan(text: raw, style: plainStyle), _Kind.text, raw);
    }
    // সব লেখা সোজা (upright) — akter: কোথাও বাঁকা লেখা নয়।
    final upright = isFunction ||
        _units.contains(word) ||
        (raw.length > 1 && raw == raw.toUpperCase());
    return _Item(
      TextSpan(text: raw, style: upright ? mathStyle : mathVarStyle),
      _Kind.operand,
      raw,
    );
  }

  void _absorbCombiningMarks() {
    while (i < s.length) {
      final unit = s.codeUnitAt(i);
      // 0300–036F: hat/bar/dot; 20D0–20FF: vector arrow (A⃗, ∇⃗)।
      // এগুলো আলাদা span-এ গেলে চিহ্নটা ভেঙে/সরে যেত।
      if ((unit >= 0x0300 && unit <= 0x036F) ||
          (unit >= 0x20D0 && unit <= 0x20FF)) {
        i++;
      } else {
        break;
      }
    }
  }

  // --- groups ---------------------------------------------------------------

  /// Parses `(...)`, `[...]` or `{...}` at [i]; null if unclosed.
  _Item? _tryGroup() {
    final start = i;
    final open = s[i];
    final close = open == '(' ? ')' : (open == '[' ? ']' : '}');
    final end = _matchingClose(start);
    if (end == null) return null;
    final innerRaw = s.substring(start + 1, end);
    i = end + 1;
    // Matrix: [a b; c d] / (a b; c d) — সারি ; দিয়ে, কলাম
    // space দিয়ে; এক লাইনে নয়, bracket-এর ভেতরে সারি-কলাম
    // আকারে (akter, ২০২৬-১২-২৩)।
    final _Item? matrix = _matrixItem(innerRaw, open, start);
    if (matrix != null) return matrix;
    final inner =
        _Parser(innerRaw, plainStyle,
                equationContext: equationContext, mathMaxWidth: mathMaxWidth).parse();
    return _Item(
      TextSpan(
        style: mathStyle,
        children: [
          TextSpan(text: open, style: mathStyle),
          ...inner,
          TextSpan(text: close, style: mathStyle),
        ],
      ),
      _Kind.operand,
      s.substring(start, i),
      innerRaw: innerRaw,
    );
  }

  /// Parses `|...|` (absolute value / determinant) at [i].
  _Item? _tryBarGroup() {
    final start = i;
    final end = s.indexOf('|', start + 1);
    if (end <= start + 1) return null;
    final innerRaw = s.substring(start + 1, end);
    i = end + 1;
    // Matrix: [a b; c d] / (a b; c d) — সারি ; দিয়ে, কলাম
    // space দিয়ে; এক লাইনে নয়, bracket-এর ভেতরে সারি-কলাম
    // আকারে (akter, ২০২৬-১২-২৩)।
    final _Item? matrix = _matrixItem(innerRaw, '|', start);
    if (matrix != null) return matrix;
    final inner =
        _Parser(innerRaw, plainStyle,
                equationContext: equationContext, mathMaxWidth: mathMaxWidth).parse();
    return _Item(
      TextSpan(
        style: mathStyle,
        children: [
          TextSpan(text: '|', style: mathStyle),
          ...inner,
          TextSpan(text: '|', style: mathStyle),
        ],
      ),
      _Kind.operand,
      s.substring(start, i),
      innerRaw: innerRaw,
    );
  }

  /// Index of the bracket closing the one at [start], honouring nesting of
  /// mixed bracket types (`[f(1/x²) + 1]`), or null if there is none.
  int? _matchingClose(int start) {
    const pairs = {'(': ')', '[': ']', '{': '}'};
    final stack = <String>[pairs[s[start]]!];
    for (var j = start + 1; j < s.length; j++) {
      final c = s[j];
      if (pairs.containsKey(c)) {
        stack.add(pairs[c]!);
      } else if (c == stack.last) {
        stack.removeLast();
        if (stack.isEmpty) return j;
      }
    }
    return null;
  }

  bool _hasBengali(String t) =>
      t.codeUnits.any((int u) => u >= 0x0980 && u <= 0x09FE);

  /// বাংলা শব্দের ভগ্নাংশ: sinθ=লম্ব/অতিভুজ, (লাভ/ক্রয়মূল্য)×100%,
  /// গড়=যোগফল/সংখ্যা — slash নয়, ওপরে-নিচে stacked।
  /// শুধু equation context-এ, যাতে সাধারণ লেখার তেল/চর্বি
  /// জাতীয় slash ভগ্নাংশ না হয়ে যায়।
  bool _tryBengaliFraction(List<_Item> items) {
    if (!equationContext) return false;
    // রাসায়নিক বিক্রিয়া (তেল/চর্বি+NaOH→...) ভগ্নাংশ নয়।
    if (s.contains('→') && !s.contains('=') && !s.contains('%')) {
      return false;
    }
    final int slash = i;
    var j = slash + 1;
    while (j < s.length && s[j] == ' ') {
      j++;
    }
    if (j >= s.length) return false;
    // Denominator: বাংলা/সংখ্যা/Latin মেশানো phrase, থামবে
    // ) × = , ; — ÷ + এ।
    var k = j;
    String denominatorRaw;
    if (s[j] == '(' || s[j] == '[') {
      final int? close = _matchingClose(j);
      if (close == null) return false;
      denominatorRaw = s.substring(j + 1, close).trim();
      k = close + 1;
      // [উচ্চতা (m)]² — বন্ধনীর গায়ের ঘাত denominator-এরই।
      final int scriptStart = k;
      while (k < s.length &&
          (_superscripts.containsKey(s[k]) || _subscripts.containsKey(s[k]))) {
        k++;
      }
      if (k > scriptStart) {
        denominatorRaw = '($denominatorRaw)${s.substring(scriptStart, k)}';
      }
    } else {
      while (k < s.length && !')]}\u00d7=,;—÷+−-/<>:≤≥\n'.contains(s[k])) {
        k++;
      }
      denominatorRaw = s.substring(j, k).trim();
    }
    if (denominatorRaw.isEmpty) return false;
    // Numerator: slash-এর ঠিক আগের phrase (operator-এ থামে)।
    var end = items.length;
    while (end > 0 && items[end - 1].kind == _Kind.space) {
      end--;
    }
    var begin = end;
    while (begin > 0 && items[begin - 1].kind != _Kind.operator) {
      begin--;
    }
    if (begin == end) return false;
    final List<_Item> numeratorItems = items.sublist(begin, end);
    String numeratorRaw = numeratorItems.length == 1
        ? (numeratorItems.single.innerRaw ?? numeratorItems.single.raw)
        : numeratorItems.map((_Item e) => e.raw).join().trim();
    // eh: numerator সীমা — আগের পুরো বাক্য ('উত্তর হলো
    // লম্ব') numerator হয়ে যেত। বাংলা phrase হলে শেষ
    // সর্বোচ্চ ৪ শব্দই numerator, আগের অংশ বাইরে থাকবে।
    String numeratorPrefix = '';
    if (_hasBengali(numeratorRaw)) {
      final List<String> words = numeratorRaw
          .split(_eoRe33)
          .where((String e) => e.isNotEmpty)
          .toList();
      if (words.length > 4) {
        numeratorPrefix = '${words.sublist(0, words.length - 4).join(' ')} ';
        numeratorRaw = words.sublist(words.length - 4).join(' ');
      }
    }
    final bool numBn = _hasBengali(numeratorRaw);
    final bool denBn = _hasBengali(denominatorRaw);
    if (!numBn && !denBn) return false;
    // Greek অক্ষরকে Latin ধরে যাচাই: উচ্চতা/sinθ, σ/প্রত্যাশিত আয়,
    // 360°/সর্বনিম্ন ঘূর্ণন কোণ — আগে এই তিন ধরনই slash থেকে যেত।
    String mathy(String t) => t.replaceAll(_eoRe19, 'x');
    if (!denBn &&
        denominatorRaw.length > 2 &&
        !_eoRe42.hasMatch(denominatorRaw) &&
        !_eoRe44.hasMatch(denominatorRaw) &&
        !_eoRe40.hasMatch(mathy(denominatorRaw))) {
      return false;
    }
    // 365/প্রাপ্য আবর্তন, EBIT/সুদ ব্যয় — numerator সংখ্যা/Latin
    // হলেও denominator বাংলা হলে ভগ্নাংশ।
    if (!numBn && !_eoRe41.hasMatch(mathy(numeratorRaw))) {
      return false;
    }
    // 'a/b=c/d হলে b/a' — numerator phrase-এ আগের গণিত আর
    // বাংলা prose মিশে গেলে (d হলে b) সেটা শব্দ-সূত্র নয়;
    // সাধারণ fraction parser-ই শুধু b নেবে।
    if (numBn &&
        _eoRe39.hasMatch(numeratorRaw.trim()) &&
        numeratorRaw.contains(' ')) {
      return false;
    }
    // Denominator-ও একই: 'c/d হলে (a+b)/b'-তে denominator
    // 'd হলে (a' গিলে ফেলত।
    if (denBn &&
        _eoRe39.hasMatch(denominatorRaw.trim()) &&
        denominatorRaw.contains(' ')) {
      return false;
    }
    // Denominator-এর শেষে বন্ধনীর ব্যাখ্যা থাকলে (সময় (মিনিট))
    // সেটা ভগ্নাংশের ভেতরেই থাকবে — বইয়েও তাই।
    i = k;
    final InlineSpan fraction =
        _fractionSpan(numeratorRaw.trim(), denominatorRaw);
    // raw ঠিক numerator-এর শুরু থেকে: আগে substring(0, i)
    // ছিল বলে পরের slash-এ offset হিসাব ভেঙে পুরো লেখাটাই
    // plain হয়ে যেত (a/b=c/d হলে b/a=d/c)।
    final int rawStart = _rawStartOf(items, begin).clamp(0, slash);
    items.removeRange(begin, items.length);
    if (numeratorPrefix.isNotEmpty) {
      items.add(_Item(TextSpan(text: numeratorPrefix, style: plainStyle),
          _Kind.text, numeratorPrefix));
    }
    items.add(_Item(fraction, _Kind.operand, s.substring(rawStart, i)));
    return true;
  }

  /// lim(x→0) — lim-এর নিচে ছোট করে (x→0), বইয়ের মতো।
  bool _tryLim(List<_Item> items) {
    if (!s.startsWith('lim', i)) return false;
    var j = i + 3;
    while (j < s.length && s[j] == ' ') {
      j++;
    }
    if (j >= s.length || s[j] != '(') return false;
    final int? end = _matchingClose(j);
    if (end == null) return false;
    final String inner = s.substring(j + 1, end);
    if (!inner.contains('→')) return false;
    final int start = i;
    i = end + 1;
    final TextStyle small =
        plainStyle.copyWith(fontSize: fontSize * 0.62, height: 1.0);
    items.add(_Item(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: _capped(Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('lim',
                style: mathStyle.copyWith(height: 1.0),
                textScaler: TextScaler.noScaling),
            RichText(
              text: TextSpan(
                style: small,
                children: _Parser(inner, small,
                    equationContext: true, mathMaxWidth: mathMaxWidth).parse(),
              ),
              softWrap: false,
              textScaler: TextScaler.noScaling,
            ),
          ],
        )),
      ),
      _Kind.text,
      s.substring(start, i),
    ));
    return true;
  }

  /// ⁿCᵣ — binomial coefficient বইয়ের মতো বন্ধনীতে ওপরে n,
  /// নিচে r (C ছাড়া)।
  bool _tryBinomial(List<_Item> items) {
    if (i + 2 >= s.length) return false;
    final String? top = _superscripts[s[i]];
    if (top == null || s[i + 1] != 'C') return false;
    final String? bottom = _subscripts[s[i + 2]];
    if (bottom == null) return false;
    final int start = i;
    i += 3;
    // ⁿCₙ₋ᵣ জাতীয় লম্বা subscript পুরোটা নাও।
    final StringBuffer b = StringBuffer(bottom);
    while (i < s.length && _subscripts.containsKey(s[i])) {
      b.write(_subscripts[s[i]]);
      i++;
    }
    final TextStyle cell =
        plainStyle.copyWith(fontSize: fontSize * 0.8, height: 1.05);
    Widget part(String raw) => RichText(
          text: TextSpan(
              style: cell,
              children: _Parser(raw, cell,
                    equationContext: true, mathMaxWidth: mathMaxWidth).parse()),
          softWrap: false,
          textScaler: TextScaler.noScaling,
        );
    items.add(_Item(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: _capped(Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Text('(',
                style:
                    mathStyle.copyWith(fontSize: fontSize * 1.5, height: 1.0),
                textScaler: TextScaler.noScaling),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[part(top), part(b.toString())],
            ),
            Text(')',
                style:
                    mathStyle.copyWith(fontSize: fontSize * 1.5, height: 1.0),
                textScaler: TextScaler.noScaling),
          ],
        )),
      ),
      _Kind.operand,
      s.substring(start, i),
    ));
    return true;
  }

  /// Matrix/determinant-এর সারি-কলাম বের করে। যেসব আকার ডেটায়
  /// আছে সবগুলোই: [a b; c d], (a b; c d), |a b; c d|,
  /// [a, b; c, d], [[a, b]; [c, d]], [[a, b], [c, d]],
  /// |[a, b]; [c, d]|, column vector [[6]; [1]] / [[x]; [y]]।
  /// Cell-এর ভেতরের comma ((a+b)x+(b+c)y-তে নেই, কিন্তু
  /// f(x, y) জাতীয়) bracket depth দেখে আলাদা করা হয়।
  /// Interval [0, 1] বা সাধারণ তালিকা matrix নয়।
  List<List<String>>? _matrixRows(String innerRaw) {
    List<String> cellsOf(String row) {
      final String r = row.trim();
      if (r.isEmpty) return const <String>[];
      // Top-level comma থাকলে cell comma দিয়ে (cell-এ space
      // থাকতে পারে: -a + 1), নইলে space দিয়ে।
      final List<String> byComma = <String>[];
      int depth = 0;
      int from = 0;
      for (int j = 0; j < r.length; j++) {
        final String c = r[j];
        if (c == '(' || c == '[' || c == '{') depth++;
        if (c == ')' || c == ']' || c == '}') depth--;
        if (c == ',' && depth == 0) {
          byComma.add(r.substring(from, j).trim());
          from = j + 1;
        }
      }
      if (byComma.isNotEmpty) {
        byComma.add(r.substring(from).trim());
        return byComma.where((String c) => c.isNotEmpty).toList();
      }
      return r
          .split(_eoRe33)
          .map((String c) => c.replaceAll(_eoRe6, ''))
          .where((String c) => c.isNotEmpty)
          .toList();
    }

    final String inner = innerRaw.trim();
    List<List<String>> rows;
    if (inner.startsWith('[')) {
      // [[সারি]; [সারি]] / [[সারি], [সারি]] — প্রতিটা সারি
      // নিজের bracket-এ। পুরো লেখাটাই এমন সারি হতে হবে।
      rows = <List<String>>[];
      int j = 0;
      while (j < inner.length) {
        while (j < inner.length && ' \t\n'.contains(inner[j])) {
          j++;
        }
        if (j >= inner.length) break;
        if (inner[j] != '[') return null;
        int depth = 0;
        int end = -1;
        for (int k = j; k < inner.length; k++) {
          if (inner[k] == '[') depth++;
          if (inner[k] == ']') {
            depth--;
            if (depth == 0) {
              end = k;
              break;
            }
          }
        }
        if (end < 0) return null;
        rows.add(cellsOf(inner.substring(j + 1, end)));
        j = end + 1;
        while (j < inner.length && ' \t\n'.contains(inner[j])) {
          j++;
        }
        if (j < inner.length) {
          if (inner[j] != ';' && inner[j] != ',') return null;
          j++;
        }
      }
    } else {
      if (!inner.contains(';')) return null;
      rows = inner.split(';').map(cellsOf).toList();
    }
    if (rows.length < 2 || rows.any((List<String> r) => r.isEmpty)) {
      return null;
    }
    final int cols = rows.first.length;
    if (rows.any((List<String> r) => r.length != cols)) return null;
    // এক কলামের column vector শুধু গণিতের cell হলেই — বাংলা
    // বাক্যের [ক; খ] জাতীয় তালিকা matrix হয়ে যাবে না।
    if (cols < 2 && rows.any((List<String> r) => _hasBengali(r.first))) {
      return null;
    }
    return rows;
  }

  /// Matrix/determinant: bracket-এর ভেতরে সারি-কলাম আকারে,
  /// এক লাইনে নয়, raw [[...];[...]]-ও নয়।
  _Item? _matrixItem(String innerRaw, String open, int start) {
    if (open == '{') return null;
    final List<List<String>>? parsed = _matrixRows(innerRaw);
    if (parsed == null) return null;
    final List<List<String>> rows = parsed;
    final TextStyle cellStyle =
        plainStyle.copyWith(fontSize: fontSize * 0.88, height: 1.15);
    Widget cell(String raw) => Padding(
          padding: EdgeInsets.symmetric(
              horizontal: fontSize * 0.32, vertical: fontSize * 0.08),
          child: RichText(
            text: TextSpan(
              style: cellStyle,
              children: _Parser(raw, cellStyle,
                    equationContext: true, mathMaxWidth: mathMaxWidth).parse(),
            ),
            softWrap: false,
            textScaler: TextScaler.noScaling,
          ),
        );
    final double thickness = (fontSize * 0.05).clamp(1.2, 2.4);
    Widget bracket({required bool left}) {
      if (open == '(') {
        return Text(left ? '(' : ')',
            style: mathStyle.copyWith(
                fontSize: fontSize * rows.length * 0.95, height: 1.0),
            textScaler: TextScaler.noScaling);
      }
      final BorderSide side = BorderSide(width: thickness, color: _barColor);
      return Container(
        width: fontSize * 0.28,
        decoration: BoxDecoration(
          border: Border(
            left: left ? side : BorderSide.none,
            right: left ? BorderSide.none : side,
            top: open == '[' ? side : BorderSide.none,
            bottom: open == '[' ? side : BorderSide.none,
          ),
        ),
      );
    }

    return _Item(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        // সরু কলামে (৩/৪ কলাম) বড় matrix কলামের চেয়ে চওড়া
        // হলে ডানদিকে উপচে কেটে যেত — এখন অনুপাতে ছোট হয়ে
        // কলামের ভেতরেই থাকে।
        child: _capped(IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              bracket(left: true),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final List<String> row in rows)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (final String c in row) cell(c),
                      ],
                    ),
                ],
              ),
              bracket(left: false),
            ],
          ),
        )),
      ),
      _Kind.operand,
      s.substring(start, i),
      innerRaw: innerRaw,
    );
  }

  // --- roots ----------------------------------------------------------------

  /// Parses `√5`, `√(16/9)`, `∛(8/27)` at [i]; null if no radicand follows.
  _Item? _tryRoot() {
    final start = i;
    final rootChar = s[i];
    var j = i + 1;
    while (j < s.length && (s[j] == ' ' || s[j] == '\t')) {
      j++; // ff M6: সব whitespace (√  5 / tab-ও)
    }
    if (j >= s.length || !_isOperandStart(s[j], j)) return null;
    i = j;
    final radicand = _parsePrimary();
    if (radicand == null) {
      i = start;
      return null;
    }
    // Radicand operand chain: √ab / √2x / √x²y² / √3π-তে
    // গায়ে লেগে থাকা পরের operand-গুলোও radicand-এরই
    // (আগে √2x-এ শুধু 2 দাগের নিচে, x বাইরে পড়ত)।
    // Space/operator এলে থামে: √2 + x, √2 x-এ x বাইরেই।
    // Bracketed radicand-এ chain নয়: √(a)b-তে b বাইরে।
    String chainRaw = radicand.innerRaw ?? radicand.raw;
    if (radicand.innerRaw == null) {
      chainRaw += _attachedScripts().map((_Item e) => e.raw).join();
      while (i < s.length &&
          (_isLatin(s[i]) ||
              _isDigit(s[i]) ||
              _greekAndSymbols.contains(s[i]) ||
              s[i] == '√' ||
              s[i] == '∛' ||
              s[i] == '∜')) {
        final int save = i;
        final _Item? extra = _parsePrimary();
        if (extra == null || extra.kind != _Kind.operand) {
          i = save;
          break;
        }
        // Long English word radicand-এ টানা নয় (√2x + word)।
        if (extra.raw.length > 3 &&
            extra.raw.split('').every(_isLatin) &&
            !_functions.any((String f) =>
                extra.raw.toLowerCase().startsWith(f) &&
                extra.raw.length <= f.length + 2)) {
          i = save;
          break;
        }
        chainRaw += extra.raw;
        chainRaw += _attachedScripts().map((_Item e) => e.raw).join();
      }
    }
    // A bracketed radicand drops its brackets under the overline:
    // √(16/9) shows the fraction itself under the vinculum.
    final radicandRaw = chainRaw;
    final radicandStyle = plainStyle.copyWith(height: 1.0);
    final thickness = (fontSize * 0.055).clamp(1.1, 2.2);
    // eh root-over (screenshot): আগে √ glyph ছোট/আলাদা,
    // vinculum ভাসমান, ভগ্নাংশ radicand-এর numerator
    // দাগের বাইরে পড়ত। এখন root sign CustomPaint-এ
    // radicand-এর পুরো উচ্চতায় টানা (hook → নিচের বিন্দু
    // → ওপরে), আর vinculum একই top থেকে পুরো radicand
    // (numerator+denominator) জুড়ে — দুটো একই দাগে মেশে।
    // IntrinsicHeight+stretch: sign-এর উচ্চতা = radicand
    // block-এর উচ্চতা (সাধারণ a, ab, ভগ্নাংশ, বড় radicand
    // সব ক্ষেত্রেই), তাই কোনোটাতেই ছোট/ভাসমান হয় না।
    final int rootIndex = rootChar == '∛' ? 3 : (rootChar == '∜' ? 4 : 0);
    final span = WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: _capped(IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: fontSize * 0.62,
              child: CustomPaint(
                painter: _RootSignPainter(
                  color: _barColor,
                  thickness: thickness,
                  index: rootIndex,
                  indexStyle: mathStyle.copyWith(
                    fontSize: fontSize * 0.52,
                    height: 1.0,
                  ),
                ),
              ),
            ),
            IntrinsicWidth(
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(width: thickness, color: _barColor),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                    fontSize * 0.06, fontSize * 0.16, fontSize * 0.08, 0),
                child: RichText(
                  text: TextSpan(
                    style: radicandStyle,
                    children: _Parser(radicandRaw, radicandStyle,
                            equationContext: equationContext,
                            mathMaxWidth: mathMaxWidth)
                        .parse(),
                  ),
                  softWrap: false,
                  textScaler: TextScaler.noScaling,
                ),
              ),
            ),
          ],
        ),
      )),
    );
    return _Item(span, _Kind.operand, s.substring(start, i));
  }

  // --- super / subscripts -----------------------------------------------------

  /// Parses `^...` / `_...` at [i] when it follows an operand.
  _Item? _tryScript(List<_Item> previous, {required bool superscript}) {
    // 2xyzs^3: xyzs গুণফল (লম্বা বলে plain text ধরা), তবু ^3
    // শেষ অক্ষর s-এর superscript হবে, raw ^ থেকে যাবে না।
    final bool latinProduct = previous.isNotEmpty &&
        previous.last.kind == _Kind.text &&
        _eoRe44.hasMatch(previous.last.raw);
    if (previous.isEmpty ||
        (previous.last.kind != _Kind.operand && !latinProduct)) {
      return null;
    }
    final start = i;
    i++; // consume ^ or _
    final content = _scriptContentRaw();
    if (content == null) {
      i = start;
      return null;
    }
    return _Item(
      _scriptSpan(content, superscript: superscript),
      _Kind.operand,
      s.substring(start, i),
    );
  }

  /// Source of a script body: `(group)`, `-1`, a digit run, one letter,
  /// a root, or a Greek letter. Advances [i] past it; null if none.
  String? _scriptContentRaw() {
    if (i >= s.length) return null;
    final c = s[i];
    if (c == '(' || c == '[' || c == '{') {
      final end = _matchingClose(i);
      if (end == null) return null;
      final inner = s.substring(i + 1, end);
      i = end + 1;
      return inner;
    }
    final start = i;
    // ef: '+' sign-ও — x^+2 আগে parse হতো না।
    if (c == '-' || c == '−' || c == '+') i++;
    if (i >= s.length) {
      i = start;
      return null;
    }
    final d = s[i];
    if (_isDigit(d)) {
      while (i < s.length && _isDigit(s[i])) {
        i++;
      }
    } else if (_isLatin(d) || _greekAndSymbols.contains(d)) {
      i++; // one letter only: x^ab is x^a then b; log_x25 is log_x then 25
    } else if (d == '√' || d == '∛' || d == '∜') {
      final root = _tryRoot();
      if (root == null) {
        i = start;
        return null;
      }
    } else {
      i = start;
      return null;
    }
    var raw = s.substring(start, i);
    if (raw.startsWith('-')) raw = '−${raw.substring(1)}';
    return raw;
  }

  InlineSpan _scriptSpan(String content, {required bool superscript}) {
    final scriptStyle = plainStyle.copyWith(
      fontSize: fontSize * 0.72,
      height: 1.0,
    );
    return WidgetSpan(
      // Align to the main alphabetic baseline first. Bottom alignment
      // anchored scripts to the bottom of the tall (height 1.55) line box,
      // so superscripts like tan²A / AC² sat low, almost like subscripts.
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(
        // From the shared baseline: raise superscript well above the
        // x-height, drop subscript slightly below. Paint-only shift, so
        // line height is undisturbed.
        offset: Offset(0, superscript ? -fontSize * 0.42 : fontSize * 0.14),
        child: RichText(
          text: TextSpan(
            style: scriptStyle,
            children:
                _Parser(content, scriptStyle,
                    equationContext: equationContext,
                    mathMaxWidth: mathMaxWidth)
                    .parse(),
          ),
          softWrap: false,
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }

  // --- fractions --------------------------------------------------------------

  /// Tries to turn `previous-items / next-operand` into a stacked fraction.
  /// On success [items] is updated and [i] moves past the denominator.
  bool _tryFraction(List<_Item> items) {
    final slash = i;
    // Denominator must start (after optional spaces) with a maths operand —
    // never a Bengali letter, so Bengali words stay plain.
    var j = slash + 1;
    while (j < s.length && s[j] == ' ') {
      j++;
    }
    if (j >= s.length || !_isOperandStart(s[j], j)) return false;

    // Numerator: the operand items immediately before the slash, including
    // space-separated products and function applications — `cos A / sin A`
    // must take the whole `cos A` (before, only `A` was taken and `cos`
    // stayed on the middle line, scrambling the fraction), likewise
    // `2 sin A / cos A`. Operators and plain text stop it, so in
    // `x⁴ + 4x²/y²` the numerator is only `4x²`, and in `sin A = 3/4`
    // only `3`. A mixed number keeps its whole part outside: in `1 2/3`
    // the numerator is only `2`.
    var end = items.length;
    while (end > 0 && items[end - 1].kind == _Kind.space) {
      end--;
    }
    var begin = end;
    while (begin > 0) {
      if (items[begin - 1].kind == _Kind.operand) {
        begin--;
      } else if (items[begin - 1].kind == _Kind.space &&
          begin >= 2 &&
          items[begin - 2].kind == _Kind.operand &&
          !(_isPlainNumber(items[begin - 2].raw) &&
              _isPlainNumber(items[begin].raw))) {
        // Space-separated product / function argument: `cos A`, `2 sin A`.
        // (The number checks keep `1 2/3` a mixed number, not `(1 2)/3`.)
        begin -= 2;
      } else {
        break;
      }
    }
    if (begin == end) return false;
    final numeratorItems = items.sublist(begin, end);

    if (_looksLikePlainText(numeratorItems, _rawStartOf(items, begin), j)) {
      return false;
    }

    // Parse the denominator: one primary (group, root, number, letter run)
    // plus any attached super/subscripts. A leading number may also pull in
    // one following letter/root (`a/2b`, `a/2√3`), but a following bracket
    // stays outside: `1/27(6a + b)` has denominator 27 only.
    final saved = i;
    i = j;
    final denominatorItems = <_Item>[];
    final first = _parsePrimary(allowSign: true);
    if (first == null) {
      i = saved;
      return false;
    }
    denominatorItems.add(first);
    denominatorItems.addAll(_attachedScripts());
    // A leading number pulls in one following letter/root (`a/2b`,
    // `a/2√3`); a leading function pulls in its argument, so the whole
    // `sin A` (also `sin²A`, `sin 30°`, `log x`) is the denominator —
    // before, only `sin` was taken and the `A` was left dangling after
    // the fraction. Chains work too: `a/2 sin A`.
    var lastPulled = first;
    // Glued denominator product: a/bc, h/mₑc — space ছাড়া
    // পরের অক্ষরও denominator-এর।
    while (i < s.length && _isLatin(s[i]) && lastPulled.kind == _Kind.operand) {
      final _Item? extra = _parsePrimary();
      if (extra == null) break;
      denominatorItems.add(extra);
      denominatorItems.addAll(_attachedScripts());
      lastPulled = extra;
    }
    while (_isPlainNumber(lastPulled.raw) ||
        _functions.contains(lastPulled.raw.toLowerCase())) {
      var k = i;
      while (k < s.length && s[k] == ' ') {
        k++;
      }
      if (k >= s.length ||
          !(_isLatin(s[k]) ||
              _isDigit(s[k]) ||
              s[k] == '(' ||
              s[k] == '√' ||
              s[k] == '∛' ||
              s[k] == '∜' ||
              _greekAndSymbols.contains(s[k]))) {
        break;
      }
      // A bracket after a number stays outside (`1/27(6a + b)`), but a
      // bracketed function argument belongs to the function (`sin(A+B)`).
      if (s[k] == '(' && _isPlainNumber(lastPulled.raw)) break;
      final savedI = i;
      i = k;
      final extra = _parsePrimary();
      if (extra == null) {
        i = savedI;
        break;
      }
      if (k > savedI) {
        denominatorItems.add(_Item(
          const TextSpan(text: ' '),
          _Kind.space,
          s.substring(savedI, k),
        ));
      }
      denominatorItems.add(extra);
      denominatorItems.addAll(_attachedScripts());
      lastPulled = extra;
      // Only a function argument may chain further (its own argument is
      // already taken); a plain letter after a number ends the pull.
      if (!_functions.contains(extra.raw.toLowerCase())) break;
    }

    final numeratorRaw = numeratorItems.length == 1
        ? (numeratorItems.single.innerRaw ?? numeratorItems.single.raw)
        : numeratorItems.map((e) => e.raw).join();
    var denominatorRaw = denominatorItems.length == 1
        ? (denominatorItems.single.innerRaw ?? denominatorItems.single.raw)
        : denominatorItems.map((e) => e.raw).join();
    if (denominatorRaw.startsWith('-')) {
      denominatorRaw = '−${denominatorRaw.substring(1)}';
    }

    final fraction = _fractionSpan(numeratorRaw, denominatorRaw);
    final rawStart = _rawStartOf(items, begin);
    items.removeRange(begin, items.length);
    items.add(_Item(
      fraction,
      _Kind.operand,
      s.substring(rawStart, i),
    ));
    return true;
  }

  /// Source offset where items[begin] started, reconstructed from raw
  /// lengths of everything parsed so far (items tile the source exactly,
  /// except spaces consumed around a slash — close enough for raw reuse,
  /// since the raw is only re-parsed, and spaces are harmless there).
  int _rawStartOf(List<_Item> items, int begin) {
    var length = 0;
    for (var k = 0; k < begin; k++) {
      length += items[k].raw.length;
    }
    return length;
  }

  /// Guards against turning dates, acronyms, words and units into fractions.
  bool _looksLikePlainText(
    List<_Item> numeratorItems,
    int numeratorStart,
    int denominatorStart,
  ) {
    final numeratorRaw = numeratorItems.length == 1
        ? (numeratorItems.single.innerRaw ?? numeratorItems.single.raw)
        : numeratorItems.map((e) => e.raw).join();

    // Denominator lookahead word / number, without consuming anything.
    var k = denominatorStart;
    while (k < s.length && (_isLatin(s[k]) || _isDigit(s[k]))) {
      k++;
    }
    final denominatorWord = s.substring(denominatorStart, k);

    // Date d/m/yyyy (Latin or Bengali digits): another /number follows.
    final numInt = _intValue(numeratorRaw);
    final denInt = _intValue(denominatorWord);
    if (numInt != null && denInt != null) {
      if (k < s.length && s[k] == '/') {
        var m = k + 1;
        while (m < s.length && _isDigit(s[m])) {
          m++;
        }
        if (m > k + 1 && numInt <= 31 && denInt <= 12) return true;
      }
      // Session/year like 2026/27.
      if (numInt >= 1900 && numInt <= 2100 && denominatorWord.length == 2) {
        return true;
      }
      // Second slash of a date: in 12/05/2026 the first slash is already
      // plain, so 05/2026 must not become a fraction either.
      if (numeratorStart >= 2 && s[numeratorStart - 1] == '/') {
        var m = numeratorStart - 2;
        while (m >= 0 && _isDigit(s[m])) {
          m--;
        }
        final day = _intValue(s.substring(m + 1, numeratorStart - 1));
        if (day != null && day <= 31 && numInt <= 12) return true;
      }
    }

    // সংখ্যা + unit/unit: 332 m/s, 11.2 km/s — numerator-এ
    // সংখ্যাটাও টেনে নেওয়া হয় বলে আলাদা করে plain রাখা।
    final RegExpMatch? numUnit = _eoRe43.firstMatch(numeratorRaw.trim());
    if (numUnit != null &&
        _units.contains(numUnit.group(1)) &&
        _units.contains(denominatorWord)) {
      return true;
    }

    // Word / acronym pairs: MCQ/CQ, and/or stay plain, while short
    // variable pairs (ab/cd, xy/zw) and function pairs (cos/sin,
    // cos A/sin A) still become fractions.
    bool functionish(String w) => _functions
        .any((f) => w == f || (w.startsWith(f) && w.length <= f.length + 2));
    if (functionish(numeratorRaw.trim().toLowerCase()) &&
        functionish(denominatorWord.toLowerCase())) {
      return false;
    }
    if (_isAllLatin(numeratorRaw) && _isAllLatin(denominatorWord)) {
      final bothAcronyms = numeratorRaw.length >= 2 &&
          denominatorWord.length >= 2 &&
          numeratorRaw == numeratorRaw.toUpperCase() &&
          denominatorWord == denominatorWord.toUpperCase();
      final wordPair = numeratorRaw.length >= 3 && denominatorWord.length >= 2;
      if (bothAcronyms || wordPair) return true;
      // Units: km/h, m/s, kg/m … সাধারণ লেখায় সবসময় plain;
      // সূত্রেও সংখ্যার পরের unit (332 m/s, 11.2 km/s) plain,
      // কিন্তু l/g, h/g জাতীয় চলক-ভগ্নাংশ stacked-ই থাকবে।
      if (_units.contains(numeratorRaw) && _units.contains(denominatorWord)) {
        if (!equationContext) return true;
        var p = numeratorStart - 1;
        while (p >= 0 && s[p] == ' ') {
          p--;
        }
        if (p >= 0 && _isDigit(s[p])) return true;
      }
    }
    return false;
  }

  InlineSpan _fractionSpan(String numeratorRaw, String denominatorRaw) {
    final fractionStyle = plainStyle.copyWith(
      fontSize: fontSize * 0.82,
      height: 1.0,
    );
    final thickness = (fontSize * 0.045).clamp(1.0, 2.0);
    Widget part(String raw) => Padding(
          padding: EdgeInsets.symmetric(
            horizontal: fontSize * 0.18,
            vertical: 1,
          ),
          child: RichText(
            text: TextSpan(
              style: fractionStyle,
              children:
                  _Parser(raw, fractionStyle,
                      equationContext: true, mathMaxWidth: mathMaxWidth).parse(),
            ),
            softWrap: false,
            textScaler: TextScaler.noScaling,
          ),
        );
    return WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: _capped(IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: part(numeratorRaw)),
            Container(height: thickness, color: _barColor),
            Center(child: part(denominatorRaw)),
          ],
        ),
      )),
    );
  }

  // --- primaries --------------------------------------------------------------

  /// Parses one denominator/radicand primary at [i]: bracket group, root,
  /// number, letter run, Greek/symbol, or `|...|`. Null if none starts here.
  _Item? _parsePrimary({bool allowSign = false}) {
    if (i >= s.length) return null;
    final start = i;
    if (allowSign && (s[i] == '-' || s[i] == '−')) {
      i++;
      if (i >= s.length || !_isOperandStart(s[i], i)) {
        i = start;
        return null;
      }
      final inner = _parsePrimary();
      if (inner == null) {
        i = start;
        return null;
      }
      return _Item(inner.span, _Kind.operand, s.substring(start, i));
    }
    final c = s[i];
    if (c == '(' || c == '[' || c == '{') return _tryGroup();
    if (c == '|') return _tryBarGroup();
    if (c == '√' || c == '∛' || c == '∜') return _tryRoot();
    if (_isDigit(c)) return _numberItem();
    if (_isLatin(c)) {
      final item = _letterItem();
      // A long English word is not a denominator.
      if (item.kind != _Kind.operand) {
        i = start;
        return null;
      }
      return item;
    }
    if (_greekAndSymbols.contains(c)) {
      i++;
      return _Item(
        TextSpan(text: c, style: mathStyle),
        _Kind.operand,
        c,
      );
    }
    if (_vulgarFractions.containsKey(c)) return _nextItem(const <_Item>[]);
    if (c == '.' && i + 1 < s.length && _isDigit(s[i + 1])) {
      // .5 style decimal
      i++;
      final rest = _numberItem();
      return _Item(rest.span, _Kind.operand, s.substring(start, i));
    }
    return null;
  }

  /// Super/subscripts directly attached after a primary (`y²`, `x^2`, `t₁`).
  List<_Item> _attachedScripts() {
    final attached = <_Item>[];
    while (i < s.length) {
      final c = s[i];
      if (c == '^' || c == '_') {
        final start = i;
        i++;
        final content = _scriptContentRaw();
        if (content == null) {
          i = start;
          break;
        }
        attached.add(_Item(
          _scriptSpan(content, superscript: c == '^'),
          _Kind.operand,
          s.substring(start, i),
        ));
      } else if (_superscripts.containsKey(c) || _subscripts.containsKey(c)) {
        attached.add(_nextItem(const []));
      } else {
        break;
      }
    }
    return attached;
  }

  // --- character classes ------------------------------------------------------

  bool _isOperandStart(String c, int index) =>
      _isDigit(c) ||
      _isLatin(c) ||
      c == '(' ||
      c == '[' ||
      c == '{' ||
      c == '|' ||
      c == '√' ||
      c == '∛' ||
      c == '∜' ||
      c == '-' ||
      c == '−' ||
      _greekAndSymbols.contains(c) ||
      _vulgarFractions.containsKey(c) ||
      (c == '.' && index + 1 < s.length && _isDigit(s[index + 1]));

  bool _isSpecial(String c) =>
      _isDigit(c) ||
      _isLatin(c) ||
      c == ' ' ||
      c == '\t' ||
      c == '\n' ||
      c == '/' ||
      c == '⁄' ||
      c == '∕' ||
      c == '^' ||
      c == '_' ||
      c == '(' ||
      c == ')' ||
      c == '[' ||
      c == ']' ||
      c == '{' ||
      c == '}' ||
      c == '|' ||
      c == '√' ||
      c == '∛' ||
      c == '∜' ||
      c == '!' ||
      _operators.contains(c) ||
      _punctuation.contains(c) ||
      _greekAndSymbols.contains(c) ||
      _vulgarFractions.containsKey(c) ||
      _superscripts.containsKey(c) ||
      _subscripts.containsKey(c);

  static bool _isLatin(String c) {
    final u = c.codeUnitAt(0);
    // À–ÿ: î ĵ (unit vector) জাতীয় অক্ষরও Latin — নাহলে ভেঙে যেত।
    return (u >= 0x41 && u <= 0x5A) ||
        (u >= 0x61 && u <= 0x7A) ||
        (u >= 0xC0 && u <= 0xFF && u != 0xD7 && u != 0xF7);
  }

  static bool _isDigit(String c) {
    final u = c.codeUnitAt(0);
    return (u >= 0x30 && u <= 0x39) || _isBengaliDigit(c);
  }

  static bool _isBengaliDigit(String c) {
    final u = c.codeUnitAt(0);
    return u >= 0x09E6 && u <= 0x09EF; // ০-৯
  }

  static bool _isAllLatin(String text) =>
      text.isNotEmpty && text.split('').every(_isLatin);

  static bool _isPlainNumber(String raw) =>
      raw.isNotEmpty &&
      raw.split('').every((c) => _isDigit(c) || c == '.' || c == ',');

  /// Integer value of a Latin/Bengali digit run, or null if not pure digits.
  static int? _intValue(String raw) {
    if (raw.isEmpty) return null;
    var value = 0;
    for (final c in raw.split('')) {
      final u = c.codeUnitAt(0);
      final int digit;
      if (u >= 0x30 && u <= 0x39) {
        digit = u - 0x30;
      } else if (u >= 0x09E6 && u <= 0x09EF) {
        digit = u - 0x09E6;
      } else {
        return null;
      }
      value = value * 10 + digit;
    }
    return value;
  }

  static const _operators = {
    '+',
    '-',
    '−',
    '=',
    '<',
    '>',
    '≤',
    '≥',
    '≠',
    '≈',
    '≡',
    '±',
    '∓',
    '×',
    '÷',
    '·',
    '⋅',
    '*',
    '–',
  };

  static const _punctuation = {'.', ',', ':', ';', '?', '°', '%'};

  /// ½ জাতীয় glyph: সূত্রে তির্যক glyph নয়, ওপরে-নিচে
  /// stacked ভগ্নাংশ (akter, ২০২৬-১২-২৮)। T½-এর মতো
  /// অক্ষরের গায়ে লেগে থাকলে subscript-ধাঁচে glyph-ই থাকে।
  static const _vulgarFractions = <String, (String, String)>{
    '½': ('1', '2'),
    '¼': ('1', '4'),
    '¾': ('3', '4'),
    '⅓': ('1', '3'),
    '⅔': ('2', '3'),
    '⅕': ('1', '5'),
    '⅖': ('2', '5'),
    '⅗': ('3', '5'),
    '⅘': ('4', '5'),
    '⅙': ('1', '6'),
    '⅚': ('5', '6'),
    '⅛': ('1', '8'),
    '⅜': ('3', '8'),
    '⅝': ('5', '8'),
    '⅞': ('7', '8'),
  };

  // পুরো Greek বর্ণমালা (κ/ι/ο/υ আগে ছিল না বলে √(I/κ)-এর
  // slash থেকে যেত, ২০২৬-১২-২৮ v17 audit)।
  static const _greekAndSymbols = {
    'α',
    'β',
    'γ',
    'δ',
    'ε',
    'ζ',
    'η',
    'θ',
    'ι',
    'κ',
    'λ',
    'μ',
    'ν',
    'ξ',
    'ο',
    'π',
    'ρ',
    'σ',
    'ς',
    'τ',
    'υ',
    'φ',
    'χ',
    'ψ',
    'ω',
    'ϑ',
    'ϕ',
    'ϖ',
    'Α',
    'Β',
    'Γ',
    'Δ',
    'Ε',
    'Ζ',
    'Η',
    'Θ',
    'Ι',
    'Κ',
    'Λ',
    'Μ',
    'Ν',
    'Ξ',
    'Ο',
    'Π',
    'Ρ',
    'Σ',
    'Τ',
    'Υ',
    'Φ',
    'Χ',
    'Ψ',
    'Ω',
    '∞',
    '∠',
    '△',
    '▲',
    '⊥',
    '∥',
    '∡',
    '∴',
    '∵',
    '∈',
    '∉',
    '⊂',
    '⊆',
    '∪',
    '∩',
    '∅',
    '∀',
    '∃',
    '→',
    '←',
    '↔',
    '⇒',
    '⇔',
    '′',
    '″',
    '∫',
    '∮',
    '∂',
    '∇',
    '∝',
    '⊕',
    '⇌',
    'ℝ',
    '∘',
  };

  static const _functions = {
    'sin',
    'cos',
    'tan',
    'cot',
    'sec',
    'csc',
    'cosec',
    'log',
    'ln',
    'lim',
    'exp',
    'max',
    'min',
    'gcd',
    'lcm',
    'det',
    'arg',
    'deg',
  };

  static const _units = {
    'km',
    'm',
    'cm',
    'mm',
    'kg',
    'g',
    'mg',
    's',
    'sec',
    'min',
    'h',
    'hr',
    'l',
    'ml',
    'tk',
  };

  static const _superscripts = {
    '⁰': '0',
    '¹': '1',
    '²': '2',
    '³': '3',
    '⁴': '4',
    '⁵': '5',
    '⁶': '6',
    '⁷': '7',
    '⁸': '8',
    '⁹': '9',
    '⁺': '+',
    '⁻': '−',
    '⁼': '=',
    '⁽': '(',
    '⁾': ')',
    'ⁿ': 'n',
    'ⁱ': 'i',
    'ˣ': 'x',
    'ᵃ': 'a',
    'ᵇ': 'b',
    'ᶜ': 'c',
    'ᵈ': 'd',
    'ᵉ': 'e',
    'ᵏ': 'k',
    'ᵐ': 'm',
    'ᵖ': 'p',
    'ᵗ': 't',
    'ʳ': 'r',
    'ᵍ': 'g',
    'ʰ': 'h',
    'ʲ': 'j',
    'ˡ': 'l',
    'ᵒ': 'o',
    'ˢ': 's',
    'ᵘ': 'u',
    'ᵛ': 'v',
    'ʷ': 'w',
    'ʸ': 'y',
    'ᶻ': 'z',
    'ᵠ': 'φ',
    'ᵡ': 'χ',
  };

  static const _subscripts = {
    '₀': '0',
    '₁': '1',
    '₂': '2',
    '₃': '3',
    '₄': '4',
    '₅': '5',
    '₆': '6',
    '₇': '7',
    '₈': '8',
    '₉': '9',
    '₊': '+',
    '₋': '−',
    '₌': '=',
    '₍': '(',
    '₎': ')',
    'ₐ': 'a',
    'ₑ': 'e',
    'ₕ': 'h',
    'ᵢ': 'i',
    'ⱼ': 'j',
    'ₖ': 'k',
    'ₗ': 'l',
    'ₘ': 'm',
    'ₙ': 'n',
    'ₒ': 'o',
    'ₚ': 'p',
    'ᵣ': 'r',
    'ₛ': 's',
    'ₜ': 't',
    'ᵤ': 'u',
    'ᵥ': 'v',
    'ₓ': 'x',
    '꜀': 'c',
    'ᵦ': 'b',
    'ₔ': 'e',
  };
}

/// প্রশ্নের চিত্র: stem-এ [figure:...] থাকলে ছবি/আঁকা চিত্র দেখায়।
/// [figure:https://...] ছবির link, [figure:data:image/png;base64,...]
/// [figure:triangle] [figure:right-triangle] [figure:circle]
/// [figure:rectangle] [figure:parallelogram] [figure:trapezium]
/// [figure:rhombus] [figure:quadrilateral] [figure:venn2]/[figure:venn3]
/// [figure:cylinder] [figure:cone] [figure:sphere] [figure:cuboid]
/// [figure:angle] [figure:circle-chord] [figure:circle-tangent]
/// [figure:graph:x,y,line-up] [figure:number-line:0,1,2] [figure:pie:A-45,B-55]
/// [figure:draw:L:x1,y1,x2,y2;T:x,y:text;...] (220x160 canvas redraw)
/// — label চাইলে [figure:triangle:A,B,C]। অজানা shape-এ triangle
/// আঁকা হয় না, শুধু 'চিত্র' label box দেখায়।
// ea: data-URI figure প্রতি build-এ base64 decode হতো —
// scroll-এ একই ছবি বারবার decode। Bytes + MemoryImage
// provider ছোট LRU cache-এ (সর্বোচ্চ ২৪টা; বড় ছবি cache নয়)।
final Map<String, MemoryImage> _figureDataUriCache = <String, MemoryImage>{};

MemoryImage? _figureDataUriImage(String spec) {
  final MemoryImage? hit = _figureDataUriCache.remove(spec);
  if (hit != null) {
    _figureDataUriCache[spec] = hit;
    return hit;
  }
  Uint8List? bytes;
  try {
    bytes = Uri.parse(spec).data?.contentAsBytes();
  } catch (_) {
    return null;
  }
  if (bytes == null || bytes.isEmpty) return null;
  final MemoryImage image = MemoryImage(bytes);
  // eo: ২৪টা × 2MB spec key + bytes memory চাপ দিত —
  // ছোট ছবিই cache, বড়টা প্রতি বার decode হলেও ঠিক।
  // ff M5: বড় data-URI-ও cache (প্রতি build decode নয়),
  // তবে মোট বাজেট ~6MB spec-অক্ষরে বাঁধা।
  if (spec.length <= 2 * 1024 * 1024) {
    _figureDataUriCache[spec] = image;
    int total = 0;
    for (final String k in _figureDataUriCache.keys) {
      total += k.length;
    }
    while (_figureDataUriCache.length > 24 || total > 6 * 1024 * 1024) {
      final String old = _figureDataUriCache.keys.first;
      total -= old.length;
      _figureDataUriCache.remove(old);
      if (_figureDataUriCache.isEmpty) break;
    }
  }
  return image;
}

/// ff H3: PDF precache-এর provider — render-এর
/// Image.network/ResizeImage-এর সঙ্গে হুবহু একই key,
/// নইলে পুরো বড় ছবি decode হয়ে resized-টা তৈরি থাকত না।
ImageProvider? figureImageProvider(String spec) {
  final String s = spec.trim();
  if (s.startsWith('http://') || s.startsWith('https://')) {
    return ResizeImage(NetworkImage(s), width: 480, height: 720);
  }
  if (s.startsWith('data:image')) {
    final MemoryImage? image = _figureDataUriImage(s);
    if (image == null) return null;
    return ResizeImage(image, width: 480, height: 720);
  }
  return null;
}

/// MCQ চিত্রের অনুপাত: CQ-র 220 প্রস্থের 60% = 132।
/// আঁকা চিত্র 160→96, ছবি 180→108 উচ্চতা — আকার/অনুপাত
/// একই, শুধু পুরোটা ছোট (akter, en)।
const double kMcqFigureScale = 0.60;

class QuestionFigure extends StatelessWidget {
  const QuestionFigure(this.spec, {super.key, this.ink, this.compact = false});
  final String spec;

  /// true = MCQ (ছোট), false = CQ/short/passage (আগের বড়)।
  final bool compact;

  /// কাগজে কালো (exactStyle) — dark palette-এর হালকা
  /// ink সাদা কাগজে অদৃশ্য হতো (eh)।
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final String s = spec.trim();
    final Color figureInk = ink ?? Theme.of(context).colorScheme.onSurface;
    // eh: ছবি load না হলে ফাঁকা জায়গা নয় — 'চিত্র'
    // placeholder box, যাতে বোঝা যায় চিত্র ছিল।
    Widget placeholder() => Container(
          width: 220,
          // eo: ছবি 220x180, placeholder 160 ছিল — load/error-এ
          // layout লাফ দিত।
          height: 180,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(color: figureInk.withValues(alpha: 0.5)),
            borderRadius: BorderRadius.circular(8),
          ),
          child:
              Text('চিত্র', style: TextStyle(color: figureInk, fontSize: 16)),
        );
    Widget child;
    if (s.startsWith('http://') || s.startsWith('https://')) {
      child = Image.network(
        s,
        width: 220,
        height: 180,
        // পুরো বড় ছবি decode নয় — দেখানো মাপেই সীমা,
        // scroll-এর মাঝে decode-এ frame আটকায় না।
        cacheWidth: 480,
        cacheHeight: 720, // ff M5: লম্বা ছবি পুরো উচ্চতায় decode নয়
        fit: BoxFit.contain,
        // ff M5: load হওয়ার আগে একই মাপের placeholder।
        loadingBuilder: (BuildContext c, Widget child,
                ImageChunkEvent? progress) =>
            progress == null ? child : placeholder(),
        errorBuilder: (_, __, ___) => placeholder(),
      );
    } else if (s.startsWith('data:image')) {
      final int comma = s.indexOf(',');
      final MemoryImage? image = comma < 0 ? null : _figureDataUriImage(s);
      child = image == null
          ? placeholder()
          : Image(
              image: ResizeImage(image, width: 480, height: 720), // ff M5/H3
              width: 220,
              height: 180,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => placeholder(),
            );
    } else {
      // ef: theme ink — Dark/AMOLED-এ কালো চিত্র অদৃশ্য হতো।
      child = CustomPaint(
        size: const Size(220, 160),
        painter: _FigurePainter(s, ink: figureInk),
      );
    }
    // eh responsive: সরু কলাম/ফোনে 220px চিত্র উপচে
    // কাটত — জায়গা অনুযায়ী অনুপাতে ছোট হবে, বড় জায়গায়
    // আগের মাপই (scaleDown, বড় করা নয়)।
    // en: MCQ (compact) হলে লক্ষ্য প্রস্থ 132 (60%) —
    // আঁকা চিত্রের coordinate 220×160 ধরেই বানানো, তাই
    // পুরো child-টাই FittedBox-এ অনুপাতে ছোট হয়, label
    // কাটে না/আকার বদলায় না। সরু জায়গায় তার চেয়েও ছোট।
    final double targetW = compact ? 220 * kMcqFigureScale : 220;
    // eo: screen reader-এ চিত্রের কোনো পরিচয় ছিল না।
    return Semantics(
      image: true,
      label: 'চিত্র',
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 5 : 8),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final double maxW = box.maxWidth.isFinite ? box.maxWidth : targetW;
            final double w = maxW < targetW ? maxW : targetW;
            return Center(
              child: SizedBox(
                width: w,
                // eo slow: চিত্র নিজের layer-এ, scroll-এ
                // আশপাশের লেখার সঙ্গে repaint নয়।
                child: RepaintBoundary(
                    child: FittedBox(fit: BoxFit.scaleDown, child: child)),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FigurePainter extends CustomPainter {
  _FigurePainter(this.spec, {this.ink = Colors.black87});
  final String spec;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final Paint thin = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final Paint fill = Paint()..color = ink;
    final int colon = spec.indexOf(':');
    final String kind =
        (colon < 0 ? spec : spec.substring(0, colon)).trim().toLowerCase();
    final String rest = colon < 0 ? '' : spec.substring(colon + 1).trim();
    final List<String> labels = rest.isEmpty
        ? <String>[]
        : rest.split(',').map((String e) => e.trim()).toList();
    String label(int i, String fallback) =>
        i < labels.length && labels[i].isNotEmpty ? labels[i] : fallback;
    void drawLabel(String text, Offset at, [double fontSize = 15]) {
      if (text.isEmpty) return;
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: ink,
            fontSize: fontSize,
            fontFamily: 'LiberationSerif',
            fontFamilyFallback: const <String>['SolaimanLipi'],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 210);
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }

    void poly(List<Offset> pts, List<String> names,
        {bool close = true, List<Offset>? labelAt}) {
      final Path path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final Offset p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      if (close) path.close();
      canvas.drawPath(path, line);
      final Offset centre =
          pts.fold<Offset>(Offset.zero, (Offset a, Offset b) => a + b) /
              pts.length.toDouble();
      for (int i = 0; i < pts.length && i < names.length; i++) {
        final Offset at = labelAt != null && i < labelAt.length
            ? labelAt[i]
            : pts[i] + (pts[i] - centre) * 0.16 + const Offset(0, -2);
        drawLabel(names[i], at);
      }
    }

    void arrow(Offset from, Offset to, [Paint? paint]) {
      canvas.drawLine(from, to, paint ?? line);
      final double ang = math.atan2(to.dy - from.dy, to.dx - from.dx);
      for (final double d in <double>[2.65, -2.65]) {
        canvas.drawLine(
            to,
            to + Offset(11 * math.cos(ang + d), 11 * math.sin(ang + d)),
            paint ?? line);
      }
    }

    void dashed(Offset from, Offset to) {
      final double len = (to - from).distance;
      if (len == 0) return;
      final Offset step = (to - from) / len * 7;
      Offset p = from;
      while ((p - from).distance < len) {
        final Offset q = (p + step - from).distance > len ? to : p + step;
        canvas.drawLine(p, q, thin);
        p = p + step * 1.8;
      }
    }

    // ---- generic redraw canvas -------------------------------------------
    // [figure:draw:L:x1,y1,x2,y2;LA:...;LD:...;PL:x,y,x,y...;PG:...;
    //  C:cx,cy,r;E:cx,cy,w,h;R:x,y,w,h;A:cx,cy,r,startDeg,endDeg;
    //  D:x,y;T:x,y:text;S:x,y,w,h:text]
    // Coordinates are on the 220x160 canvas. LA = arrow line,
    // LD = dashed line, PL = polyline, PG = closed polygon,
    // D = dot, T = centred text, S = shaded rect + text.
    if (kind == 'draw') {
      for (final String raw in rest.split(';')) {
        final String el = raw.trim();
        if (el.isEmpty) continue;
        final int c = el.indexOf(':');
        if (c < 0) continue;
        final String tag = el.substring(0, c).trim().toUpperCase();
        final String body = el.substring(c + 1);
        List<double> nums(String s) => s
            .split(',')
            .map((String e) => double.tryParse(e.trim()) ?? 0)
            .toList();
        switch (tag) {
          case 'L':
          case 'LA':
          case 'LD':
            final List<double> n = nums(body);
            if (n.length >= 4) {
              final Offset a = Offset(n[0], n[1]);
              final Offset b = Offset(n[2], n[3]);
              if (tag == 'LA') {
                arrow(a, b, thin);
              } else if (tag == 'LD') {
                dashed(a, b);
              } else {
                canvas.drawLine(a, b, thin);
              }
            }
          case 'PL':
          case 'PG':
            final List<double> n = nums(body);
            final List<Offset> pts = <Offset>[
              for (int i = 0; i + 1 < n.length; i += 2) Offset(n[i], n[i + 1]),
            ];
            if (pts.length >= 2) {
              final Path path = Path()..moveTo(pts.first.dx, pts.first.dy);
              for (final Offset p in pts.skip(1)) {
                path.lineTo(p.dx, p.dy);
              }
              if (tag == 'PG') path.close();
              canvas.drawPath(path, thin);
            }
          case 'C':
            final List<double> n = nums(body);
            if (n.length >= 3) {
              canvas.drawCircle(Offset(n[0], n[1]), n[2], thin);
            }
          case 'E':
            final List<double> n = nums(body);
            if (n.length >= 4) {
              canvas.drawOval(
                  Rect.fromCenter(
                      center: Offset(n[0], n[1]), width: n[2], height: n[3]),
                  thin);
            }
          case 'R':
            final List<double> n = nums(body);
            if (n.length >= 4) {
              canvas.drawRect(Rect.fromLTWH(n[0], n[1], n[2], n[3]), thin);
            }
          case 'A':
            final List<double> n = nums(body);
            if (n.length >= 5) {
              canvas.drawArc(
                  Rect.fromCircle(center: Offset(n[0], n[1]), radius: n[2]),
                  n[3] * math.pi / 180,
                  (n[4] - n[3]) * math.pi / 180,
                  false,
                  thin);
            }
          case 'D':
            final List<double> n = nums(body);
            if (n.length >= 2) {
              canvas.drawCircle(Offset(n[0], n[1]), 2.6, fill);
            }
          case 'T':
            final int c2 = body.indexOf(':');
            if (c2 > 0) {
              final List<double> n = nums(body.substring(0, c2));
              if (n.length >= 2) {
                drawLabel(body.substring(c2 + 1), Offset(n[0], n[1]),
                    n.length >= 3 && n[2] > 0 ? n[2] : 14);
              }
            }
          case 'S':
            final int c2 = body.indexOf(':');
            if (c2 > 0) {
              final List<double> n = nums(body.substring(0, c2));
              if (n.length >= 4) {
                final Rect r = Rect.fromLTWH(n[0], n[1], n[2], n[3]);
                canvas.drawRect(
                    r, Paint()..color = ink.withValues(alpha: 0.14));
                canvas.drawRect(r, thin);
                drawLabel(body.substring(c2 + 1), r.center, 13);
              }
            }
        }
      }
      return;
    }

    if (kind == 'circle' ||
        kind == 'circle-chord' ||
        kind == 'circle-tangent') {
      final Offset c = Offset(size.width / 2, size.height / 2);
      canvas.drawCircle(c, 62, line);
      canvas.drawCircle(c, 2.5, fill);
      drawLabel(label(0, 'O'), c + const Offset(-13, -12));
      if (kind == 'circle') {
        canvas.drawLine(c, c + const Offset(62, 0), line);
        drawLabel(label(1, 'r'), c + const Offset(31, -12));
      } else if (kind == 'circle-chord') {
        final Offset a = c + const Offset(-44, -44);
        final Offset b = c + const Offset(44, -44);
        final Offset d = c + const Offset(54, 31);
        final Offset e = c + const Offset(-54, 31);
        canvas.drawLine(a, d, line);
        canvas.drawLine(b, e, line);
        canvas.drawCircle(c + const Offset(0, -6), 2.5, fill);
        drawLabel(label(1, 'A'), a + const Offset(-10, -8));
        drawLabel(label(2, 'B'), b + const Offset(10, -8));
        drawLabel(label(3, 'C'), d + const Offset(12, 4));
        drawLabel(label(4, 'D'), e + const Offset(-12, 4));
        drawLabel(label(5, 'M'), c + const Offset(12, -14));
      } else {
        final Offset t = c + const Offset(0, 62);
        canvas.drawLine(c, t, line);
        canvas.drawLine(
            t + const Offset(-78, 0), t + const Offset(78, 0), line);
        canvas.drawRect(Rect.fromLTWH(t.dx, t.dy - 14, 14, 14), thin);
        drawLabel(label(1, 'T'), t + const Offset(-12, 12));
        drawLabel(label(2, ''), t + const Offset(84, 0));
      }
      return;
    }
    if (kind == 'rectangle' || kind == 'square') {
      final Rect r = kind == 'square'
          ? Rect.fromCenter(
              center: Offset(size.width / 2, size.height / 2),
              width: 104,
              height: 104)
          : Rect.fromLTWH(35, 25, size.width - 70, size.height - 50);
      canvas.drawRect(r, line);
      drawLabel(label(0, 'A'), r.topLeft + const Offset(-10, -10));
      drawLabel(label(1, 'B'), r.topRight + const Offset(10, -10));
      drawLabel(label(2, 'C'), r.bottomRight + const Offset(10, 10));
      drawLabel(label(3, 'D'), r.bottomLeft + const Offset(-10, 10));
      return;
    }
    if (kind == 'parallelogram' || kind == 'rhombus') {
      final List<Offset> pts = kind == 'rhombus'
          ? const <Offset>[
              Offset(110, 18),
              Offset(178, 80),
              Offset(110, 142),
              Offset(42, 80),
            ]
          : const <Offset>[
              Offset(62, 30),
              Offset(182, 30),
              Offset(158, 130),
              Offset(38, 130),
            ];
      poly(pts, <String>[
        label(0, 'A'),
        label(1, 'B'),
        label(2, 'C'),
        label(3, 'D'),
      ]);
      return;
    }
    if (kind == 'trapezium' || kind == 'trapezoid' || kind == 'quadrilateral') {
      final List<Offset> pts = kind == 'quadrilateral'
          ? const <Offset>[
              Offset(58, 32),
              Offset(168, 24),
              Offset(188, 128),
              Offset(40, 136),
            ]
          : const <Offset>[
              Offset(72, 32),
              Offset(150, 32),
              Offset(190, 130),
              Offset(32, 130),
            ];
      poly(pts, <String>[
        label(0, 'A'),
        label(1, 'B'),
        label(2, 'C'),
        label(3, 'D'),
      ]);
      return;
    }
    if (kind == 'pentagon' || kind == 'hexagon' || kind == 'polygon') {
      final int n = kind == 'pentagon'
          ? 5
          : kind == 'hexagon'
              ? 6
              : math.max(3, labels.length);
      final Offset c = Offset(size.width / 2, size.height / 2);
      final List<Offset> pts = <Offset>[
        for (int i = 0; i < n; i++)
          c +
              Offset(62 * math.cos(-math.pi / 2 + 2 * math.pi * i / n),
                  62 * math.sin(-math.pi / 2 + 2 * math.pi * i / n)),
      ];
      poly(pts, <String>[
        for (int i = 0; i < n; i++) label(i, String.fromCharCode(65 + i)),
      ]);
      return;
    }
    if (kind == 'venn' || kind == 'venn2' || kind == 'venn3') {
      canvas.drawRect(
          Rect.fromLTWH(18, 14, size.width - 36, size.height - 28), thin);
      if (kind == 'venn3') {
        canvas.drawCircle(const Offset(88, 66), 42, line);
        canvas.drawCircle(const Offset(132, 66), 42, line);
        canvas.drawCircle(const Offset(110, 100), 42, line);
        drawLabel(label(0, 'A'), const Offset(66, 44));
        drawLabel(label(1, 'B'), const Offset(154, 44));
        drawLabel(label(2, 'C'), const Offset(110, 132));
        drawLabel(label(3, 'U'), const Offset(32, 28));
      } else {
        canvas.drawCircle(const Offset(84, 80), 48, line);
        canvas.drawCircle(const Offset(136, 80), 48, line);
        drawLabel(label(0, 'A'), const Offset(62, 52));
        drawLabel(label(1, 'B'), const Offset(158, 52));
        drawLabel(label(2, 'U'), const Offset(32, 28));
      }
      return;
    }
    if (kind == 'cylinder') {
      canvas.drawOval(
          Rect.fromCenter(
              center: const Offset(110, 34), width: 104, height: 34),
          line);
      canvas.drawLine(const Offset(58, 34), const Offset(58, 126), line);
      canvas.drawLine(const Offset(162, 34), const Offset(162, 126), line);
      canvas.drawArc(
          Rect.fromCenter(
              center: const Offset(110, 126), width: 104, height: 34),
          0,
          math.pi,
          false,
          line);
      dashed(const Offset(58, 126), const Offset(162, 126));
      drawLabel(label(0, 'r'), const Offset(136, 22));
      drawLabel(label(1, 'h'), const Offset(176, 82));
      return;
    }
    if (kind == 'cone') {
      canvas.drawLine(const Offset(110, 18), const Offset(58, 126), line);
      canvas.drawLine(const Offset(110, 18), const Offset(162, 126), line);
      canvas.drawOval(
          Rect.fromCenter(
              center: const Offset(110, 126), width: 104, height: 34),
          line);
      dashed(const Offset(110, 18), const Offset(110, 126));
      drawLabel(label(0, 'h'), const Offset(124, 74));
      drawLabel(label(1, 'r'), const Offset(136, 140));
      return;
    }
    if (kind == 'sphere') {
      const Offset c = Offset(110, 80);
      canvas.drawCircle(c, 62, line);
      canvas.drawOval(Rect.fromCenter(center: c, width: 124, height: 36), thin);
      canvas.drawCircle(c, 2.5, fill);
      canvas.drawLine(c, c + const Offset(62, 0), thin);
      drawLabel(label(0, 'O'), c + const Offset(-13, -12));
      drawLabel(label(1, 'r'), c + const Offset(31, -12));
      return;
    }
    if (kind == 'cuboid' || kind == 'cube') {
      const Offset f = Offset(48, 52);
      final double w = kind == 'cube' ? 76 : 104;
      const double h = 76;
      const Offset d = Offset(34, -30);
      final Rect front = Rect.fromLTWH(f.dx, f.dy, w, h);
      canvas.drawRect(front, line);
      canvas.drawRect(front.shift(d), line);
      for (final Offset p in <Offset>[
        front.topLeft,
        front.topRight,
        front.bottomLeft,
        front.bottomRight,
      ]) {
        canvas.drawLine(p, p + d, line);
      }
      drawLabel(label(0, ''), Offset(f.dx + w / 2, f.dy + h + 14));
      drawLabel(label(1, ''), Offset(f.dx + w + 30, f.dy + h / 2 - 14));
      drawLabel(label(2, ''), Offset(f.dx - 14, f.dy + h / 2));
      return;
    }
    if (kind == 'angle') {
      const Offset o = Offset(62, 128);
      final Offset a = o + const Offset(128, 0);
      final Offset b = o + const Offset(78, -96);
      arrow(o, a);
      arrow(o, b);
      canvas.drawArc(Rect.fromCircle(center: o, radius: 42),
          -math.atan2(96, 78), math.atan2(96, 78), false, thin);
      drawLabel(label(0, 'O'), o + const Offset(-14, 8));
      drawLabel(label(1, 'A'), a + const Offset(12, 6));
      drawLabel(label(2, 'B'), b + const Offset(4, -14));
      drawLabel(label(3, 'θ'), o + const Offset(56, -20));
      return;
    }
    if (kind == 'axes' || kind == 'graph') {
      // graph:xLabel,yLabel,curve[,pointLabel]
      // curve: line-up|line-down|horizontal|curve-up|curve-down|sine|
      //        decay|parabola|vshape|cycle
      const Offset o = Offset(44, 132);
      arrow(o, const Offset(204, 132), thin);
      arrow(o, const Offset(44, 16), thin);
      drawLabel(label(0, 'x'), const Offset(210, 146));
      drawLabel(label(1, 'y'), const Offset(32, 18));
      final String curve = label(2, 'line-up').toLowerCase();
      final Path path = Path();
      switch (curve) {
        case 'line-down':
          path.moveTo(52, 34);
          path.lineTo(196, 124);
        case 'horizontal':
          path.moveTo(52, 72);
          path.lineTo(196, 72);
        case 'curve-down':
          path.moveTo(52, 30);
          path.quadraticBezierTo(96, 118, 196, 126);
        case 'sine':
          path.moveTo(44, 82);
          for (int i = 0; i <= 40; i++) {
            final double x = 44 + i * 3.9;
            path.lineTo(x, 82 - 42 * math.sin(i / 40 * 2 * math.pi));
          }
        case 'decay':
          path.moveTo(52, 28);
          path.quadraticBezierTo(84, 112, 196, 126);
        case 'parabola':
          path.moveTo(62, 28);
          path.quadraticBezierTo(124, 170, 188, 28);
        case 'vshape':
          path.moveTo(58, 30);
          path.lineTo(124, 124);
          path.lineTo(192, 30);
        case 'cycle':
          path.addOval(Rect.fromLTWH(76, 38, 104, 78));
        default: // line-up / curve-up
          if (curve == 'curve-up') {
            path.moveTo(52, 126);
            path.quadraticBezierTo(150, 118, 194, 30);
          } else {
            path.moveTo(52, 126);
            path.lineTo(194, 32);
          }
      }
      canvas.drawPath(path, line);
      if (labels.length > 3) drawLabel(labels[3], const Offset(150, 52));
      return;
    }
    if (kind == 'number-line') {
      arrow(const Offset(16, 84), const Offset(206, 84), thin);
      // eo: শত শত label আঁকা/জড়াজড়ি নয়।
      final int n =
          labels.isEmpty ? 6 : (labels.length > 21 ? 21 : labels.length);
      for (int i = 0; i < n; i++) {
        final double x = 30 + i * (160 / math.max(1, n - 1));
        canvas.drawLine(Offset(x, 76), Offset(x, 92), thin);
        drawLabel(label(i, '$i'), Offset(x, 108), 13);
      }
      return;
    }
    if (kind == 'pie') {
      // pie:label-percent,label-percent,... (percent may be omitted)
      const Offset c = Offset(96, 80);
      const double r = 60;
      final List<double> pct = <double>[];
      final List<String> names = <String>[];
      for (final String e in labels) {
        final int dash = e.lastIndexOf('-');
        final double? v =
            dash > 0 ? double.tryParse(e.substring(dash + 1)) : null;
        names.add(v == null ? e : e.substring(0, dash));
        // eo: negative/NaN/Infinity percent-এ sweep ভাঙত।
        pct.add(v != null && v.isFinite && v > 0 ? v : 0);
      }
      final double total = pct.fold<double>(0, (double a, double b) => a + b);
      double start = -math.pi / 2;
      canvas.drawCircle(c, r, line);
      for (int i = 0; i < names.length; i++) {
        final double sweep = total > 0
            ? pct[i] / total * 2 * math.pi
            : 2 * math.pi / names.length;
        final double mid = start + sweep / 2;
        canvas.drawLine(
            c, c + Offset(r * math.cos(start), r * math.sin(start)), thin);
        drawLabel(
            names[i], c + Offset(96 * math.cos(mid), 78 * math.sin(mid)), 12);
        start += sweep;
      }
      return;
    }
    if (kind == 'triangle' || kind == 'right-triangle') {
      final bool right = kind == 'right-triangle';
      final Offset a =
          right ? const Offset(45, 25) : Offset(size.width / 2, 22);
      const Offset b = Offset(45, 135);
      final Offset c = Offset(size.width - 45, 135);
      poly(<Offset>[
        a,
        b,
        c
      ], <String>[
        label(0, 'A'),
        label(1, 'B'),
        label(2, 'C')
      ], labelAt: <Offset>[
        a + const Offset(0, -13),
        b + const Offset(-13, 8),
        c + const Offset(13, 8),
      ]);
      if (right) {
        canvas.drawRect(Rect.fromLTWH(b.dx, b.dy - 16, 16, 16), thin);
      }
      return;
    }
    // Unknown shape: never silently draw a triangle — show a label box.
    final Rect box = Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2),
        width: 150,
        height: 84);
    dashed(box.topLeft, box.topRight);
    dashed(box.topRight, box.bottomRight);
    dashed(box.bottomRight, box.bottomLeft);
    dashed(box.bottomLeft, box.topLeft);
    drawLabel('চিত্র', box.center, 16);
  }

  @override
  bool shouldRepaint(_FigurePainter oldDelegate) =>
      oldDelegate.spec != spec || oldDelegate.ink != ink;
}

/// stem-কে (লেখা, চিত্র) segment-এ ভাগ করে আসল ক্রমেই:
/// fig != null হলে সেই segment চিত্র, নইলে লেখা।
/// [figure:...] আর [চিত্র: বর্ণনা] দুটোই অবস্থান অনুযায়ী।
List<(String, String?)> figureTextSegments(String text) {
  final RegExp re = _ffFigureRe;
  // eo slow: দুই pass + প্রতি match-এ description parse
  // দুবার নয় — এক pass-এ match/spec জমিয়ে রাখো।
  final List<RegExpMatch> matches = re.allMatches(text).toList();
  final List<String?> specs = <String?>[
    for (final RegExpMatch m in matches)
      m.group(1) ??
          (m.group(2) == null ? null : figureSpecFromDescription(m.group(2)!)),
  ];
  final bool hasFig = specs.any((String? e) => e != null);
  final List<(String, String?)> out = <(String, String?)>[];
  int cursor = 0;
  for (int mi = 0; mi < matches.length; mi++) {
    final RegExpMatch m = matches[mi];
    final String? spec = specs[mi];
    if (spec == null && hasFig) {
      // dc: আসল চিত্র থাকলে খালি/চেনা-না-যাওয়া placeholder
      // লেখা stem-এ দেখাবে না — চিত্রটাই থাকবে।
      if (m.start > cursor) out.add((text.substring(cursor, m.start), null));
      cursor = m.end;
      continue;
    }
    if (spec == null) continue; // placeholder লেখা হিসেবেই থাকে
    if (m.start > cursor) out.add((text.substring(cursor, m.start), null));
    out.add(('', spec));
    cursor = m.end;
  }
  if (cursor < text.length) out.add((text.substring(cursor), null));
  if (out.isEmpty) out.add((text, null));
  return out;
}

/// stem থেকে [figure:...] আলাদা করে (লেখা, figure spec list) দেয়।
/// ef: figure list আসল অবস্থানের ক্রমেই (আগে [figure:] সব
/// আগে, [চিত্র:] পরে আসত)।
(String, List<String>) splitFigures(String text) {
  final List<(String, String?)> segments = figureTextSegments(text);
  final List<String> figs = <String>[
    for (final (String _, String? fig) in segments)
      if (fig != null) fig,
  ];
  String clean = <String>[
    for (final (String segText, String? fig) in segments)
      if (fig == null) segText,
  ].join();
  if (figs.isNotEmpty) {
    clean = clean.replaceAll(_eoRe8, ' ').replaceAll(_eoRe29, '\n\n');
  }
  return (clean.trim(), figs);
}

/// চিত্রের বর্ণনা থেকে আঁকার spec; চেনা না গেলে null (লেখা থাকবে)।
String? figureSpecFromDescription(String desc) {
  // Simple guard সব shape-এর জন্যই (ত্রিভুজসহ): লম্বা/জটিল
  // বর্ণনায় অতিরিক্ত বিন্দু/মান থাকতে পারে — অনুমানে সরল
  // চিত্র আঁকলে সেগুলো হারাত। Placeholder লেখাই থাকবে,
  // আসল চিত্র data-তে [figure:draw:...] spec-এ আসবে।
  final bool simple = desc.length <= 60 && !desc.contains(';');
  if (!simple) return null;
  final RegExp tri = _eoRe3;
  final RegExpMatch? tm = tri.firstMatch(desc);
  final String labels =
      tm == null ? '' : ':${tm.group(1)},${tm.group(2)},${tm.group(3)}';
  final RegExpMatch? qm = _eoRe4.firstMatch(desc);
  final String quad = qm == null
      ? ''
      : ':${qm.group(1)},${qm.group(2)},${qm.group(3)},${qm.group(4)}';
  if (desc.contains('সমকোণী ত্রিভুজ')) return 'right-triangle$labels';
  if (desc.contains('ত্রিভুজ')) return 'triangle$labels';
  if (desc.contains('সামান্তরিক')) return 'parallelogram$quad';
  if (desc.contains('ট্রাপিজিয়াম')) return 'trapezium$quad';
  if (desc.contains('রম্বস')) return 'rhombus$quad';
  if (desc.contains('চতুর্ভুজ')) return 'quadrilateral$quad';
  if (desc.contains('ষড়ভুজ')) return 'hexagon';
  if (desc.contains('পঞ্চভুজ')) return 'pentagon';
  if (desc.contains('ভেন')) {
    // ef: তিন set-এর ভেন venn2 হয়ে যেত। 'তিন/৩' বা আলাদা
    // করে লেখা তিনটি set নাম (A, B ও C) থাকলে venn3।
    final List<String> sets = <String>[];
    for (final RegExpMatch m in _eoRe1.allMatches(desc)) {
      if (!sets.contains(m.group(1))) sets.add(m.group(1)!);
    }
    final bool three = desc.contains('তিন') ||
        desc.contains('৩') ||
        desc.toLowerCase().contains('three') ||
        sets.length >= 3;
    if (three) {
      return sets.length >= 3
          ? 'venn3:${sets[0]},${sets[1]},${sets[2]}'
          : 'venn3';
    }
    return sets.length == 2 ? 'venn2:${sets[0]},${sets[1]}' : 'venn2';
  }
  if (desc.contains('বেলন') || desc.contains('সিলিন্ডার')) return 'cylinder';
  if (desc.contains('শঙ্কু')) return 'cone';
  if (desc.contains('গোলক')) return 'sphere';
  if (desc.contains('আয়তঘন')) return 'cuboid';
  if (desc.contains('ঘনক')) return 'cube';
  if (desc.contains('বৃত্ত')) return 'circle';
  // ef: বর্গ rectangle হয়ে যেত, আর ABCD-র D হারাত (labels
  // ৩টা) — বর্গে square, দুটোতেই চার কোণার নাম quad।
  if (desc.contains('বর্গ') && !desc.contains('বর্গমূল')) {
    return 'square$quad';
  }
  if (desc.contains('আয়ত') && !desc.contains('আয়তন')) {
    return 'rectangle$quad';
  }
  return null;
}

/// সূত্রের নাম (title) সূত্রেরই অংশ হলে নামটা redundant —
/// যেমন নাম "sec²θ−tan²θ", সূত্র "sec²θ−tan²θ=1"; কিংবা
/// "sin²θ (cos দিয়ে)"। তখন নাম দেখালে একই লেখা দুইবার আসে
/// (akter screenshot ২০২৬-১২-২৯)। আসল নাম (বৃত্তের ক্ষেত্রফল,
/// যোগের বিনিময় বিধি) সূত্রে থাকে না — সেগুলো থাকে।
/// App card ও PDF দুটোই এই একই নিয়ম ব্যবহার করে।
// ej: card প্রতি rebuild/scroll-এ আবার regex-normalize নয় —
// ছোট LRU cache (সূত্র scroll slow-এর একটা অংশ ছিল)।
final Map<String, String> _formulaTitleCache = <String, String>{};
final Map<String, bool> _formulaFragmentCache = <String, bool>{};

String formulaDisplayTitle(String title, String formula) {
  final String cacheKey = '$title\u0001$formula';
  final String? hit = _formulaTitleCache.remove(cacheKey);
  if (hit != null) {
    _formulaTitleCache[cacheKey] = hit;
    return hit;
  }
  final String out = _formulaDisplayTitleInner(title, formula);
  if (_formulaTitleCache.length >= 512) {
    _formulaTitleCache.remove(_formulaTitleCache.keys.first);
  }
  _formulaTitleCache[cacheKey] = out;
  return out;
}

String _formulaDisplayTitleInner(String title, String formula) {
  final String t = title.trim();
  if (t.isEmpty) return '';
  String norm(String s) => s
      .toLowerCase()
      .replaceAll('−', '-')
      .replaceAll('–', '-')
      .replaceAll('×', '*')
      .replaceAll(_eoRe17, '')
      .replaceAll('²', '^2')
      .replaceAll('³', '^3')
      .replaceAll('₁', '1')
      .replaceAll('₂', '2');
  final String f = norm(formula);
  if (f.isEmpty) return t;
  // ef: এক-দুই অক্ষরের title (a/x/θ) সূত্রে থাকলেই লুকিয়ে
  // যেত — ছোট নাম আসল নামই, minimum দৈর্ঘ্য ছাড়া লুকানো নয়।
  if (norm(t).length < 3) return t;
  // পুরো নামটাই সূত্রের ভেতরে আছে কিনা।
  if (f.contains(norm(t))) return '';
  // নামের শেষে বন্ধনীতে qualifier থাকলে মূল অংশটা মেলাও:
  // "sin²θ (cos দিয়ে)" → "sin²θ" সূত্রে থাকলেই redundant।
  final String base = t.replaceFirst(_eoRe32, '').trim();
  if (base.isNotEmpty &&
      base != t &&
      norm(base).length >= 3 &&
      f.contains(norm(base))) {
    return '';
  }
  return t;
}

/// Topic হিসেবে সূত্রের টুকরো নয় — "(a+b)²", "sin", "a²+b²"
/// topic নয়, ওগুলো নিচের সূত্রেরই অংশ (akter ২০২৬-১২-২৯,
/// Class 6–Admission সব বিষয়ে)। শুধু আসল নামের topic থাকবে
/// (পিথাগোরাসের উপপাদ্য, বৃত্ত, SQL, pH…)। App ও PDF একই নিয়ম।
bool formulaTopicIsFragment(String topic) {
  final bool? hit = _formulaFragmentCache.remove(topic);
  if (hit != null) {
    _formulaFragmentCache[topic] = hit;
    return hit;
  }
  final bool out = _formulaTopicIsFragmentInner(topic);
  if (_formulaFragmentCache.length >= 512) {
    _formulaFragmentCache.remove(_formulaFragmentCache.keys.first);
  }
  _formulaFragmentCache[topic] = out;
  return out;
}

bool _formulaTopicIsFragmentInner(String topic) {
  final String t = topic.trim();
  if (t.isEmpty) return true;
  if (_eoRe13.hasMatch(t)) return true;
  if (_eoRe48.hasMatch(t)) return true;
  const Set<String> frag = <String>{
    'sin',
    'cos',
    'tan',
    'cot',
    'sec',
    'cosec',
    'sin2A',
    'cos2A',
    'tan2A',
    'বিস্তৃতি',
    'বর্গের সূত্র',
    'ঘন সূত্র',
    'বীজগাণিতিক সূত্র',
  };
  if (frag.contains(t)) return true;
  if (t.endsWith('বিস্তৃতি') && !t.contains('দ্বিপদী')) return true;
  return false;
}

/// সূত্রের আসল topic heading (akter, ২০২৬-১২-৩০): pack-এর
/// topic ঘরে ছাতা-নাম থাকলে (SSC পরিসংখ্যানে সবই 'কেন্দ্রীয়
/// প্রবণতা') গড়/মধ্যক/প্রচুরক-এর নিজের heading উপরে আসত
/// না। Title থেকে আসল textbook topic derive হয় — app
/// (screens) ও PDF দুটোই এই এক root ব্যবহার করবে, pack
/// data বদল ছাড়াই সব chapter-এ heading ঠিক হবে।
/// - 'কেন্দ্রীয় প্রবণতা' → গড় / মধ্যক / প্রচুরক
/// - 'বিস্তার পরিমাপ' → গড় ব্যবধান / পরিমিত ব্যবধান /
///   বিভেদাঙ্ক / পরিসর / চতুর্থক ব্যবধান / চতুর্থক / ভেদাঙ্ক
/// - topic ফাঁকা বা সূত্রের টুকরো (fragment) হলে title-ই
///   heading, তবে title নিজে টুকরো হলে (বর্গের সূত্রের
///   '(a+b)²') আগের মতোই heading নেই।
String formulaTopicOf(Map<dynamic, dynamic> f) {
  // topic খালি string হলে category চাপা পড়বে না।
  String topic = '${f['topic'] ?? ''}'.trim();
  if (topic.isEmpty) topic = '${f['category'] ?? ''}'.trim();
  final String title = '${f['title'] ?? ''}'.trim();
  if (topic == 'কেন্দ্রীয় প্রবণতা') {
    if (title.contains('প্রচুরক')) return 'প্রচুরক';
    if (title.contains('মধ্যক')) return 'মধ্যক';
    // ধাপ বিচ্যুতি গড় বের করারই পদ্ধতি।
    if (title.contains('গড়') || title.contains('ধাপ বিচ্যুতি')) {
      return 'গড়';
    }
    return topic;
  }
  if (topic == 'বিস্তার পরিমাপ') {
    // লম্বা নাম আগে: 'চতুর্থক ব্যবধান' যেন 'চতুর্থক' না হয়,
    // 'গড় ব্যবধান' যেন শুধু 'গড়' না হয়।
    for (final String name in const <String>[
      'চতুর্থক ব্যবধান',
      'গড় ব্যবধান',
      'পরিমিত ব্যবধান',
      'বিভেদাঙ্ক',
      'ভেদাঙ্ক',
      'পরিসর',
      'চতুর্থক',
    ]) {
      if (title.startsWith(name)) return name;
    }
    return topic;
  }
  if (topic.isNotEmpty && !formulaTopicIsFragment(topic)) return topic;
  // Topic নেই/টুকরো: title-এর মূল নামটাই heading
  // ('মধ্যক (শ্রেণিবদ্ধ)' → 'মধ্যক')। Title নিজে সূত্রের
  // টুকরো হলে heading নয় — আগের নিয়মই থাকে।
  final String base = title.replaceFirst(_eoRe32, '').trim();
  // শুধু আসল নামই heading: বাংলা নাম বা SQL/pH জাতীয়
  // পরিচিত নাম। '2(a²+b²)'→'2', 'ab (যোগ-বিয়োগ)'→'ab'
  // জাতীয় টুকরো heading হবে না।
  final bool realName = _eoRe21.hasMatch(base) ||
      const <String>{'SQL', 'pH', 'HTML', 'CSS'}.contains(base);
  if (base.isNotEmpty && realName && !formulaTopicIsFragment(base)) {
    return base;
  }
  return topic;
}

/// এক section-এর (শুধু সূত্র বা শুধু অনুসিদ্ধান্ত) ভেতরে
/// derived topic অনুযায়ী stable group: এক topic-এর সূত্র
/// পরপর একসঙ্গে, topic-এর ক্রম প্রথম দেখা দেওয়ার ক্রমেই।
/// Pack-এ গড়→মধ্যক→প্রচুরক→মধ্যক→গড় এলোমেলো থাকলেও
/// heading একবারই আসবে, সূত্র topic ধরে সাজানো থাকবে।
List<Map<dynamic, dynamic>> groupFormulasByTopic(
    List<Map<dynamic, dynamic>> formulas) {
  final Map<String, List<Map<dynamic, dynamic>>> byTopic =
      <String, List<Map<dynamic, dynamic>>>{};
  for (final Map<dynamic, dynamic> f in formulas) {
    byTopic
        .putIfAbsent(formulaTopicOf(f), () => <Map<dynamic, dynamic>>[])
        .add(f);
  }
  return <Map<dynamic, dynamic>>[
    for (final List<Map<dynamic, dynamic>> group in byTopic.values) ...group,
  ];
}

/// [groupFormulasByTopic]-এর index রূপ — app screen-এ
/// ordered index (সূত্র আগে, অনুসিদ্ধান্ত পরে) ধরে group
/// করতে, যাতে delete-selection-এর আসল index না বদলায়।
List<int> groupFormulaIndicesByTopic(
    List<Map<dynamic, dynamic>> formulas, List<int> ordered) {
  final Map<String, List<int>> byTopic = <String, List<int>>{};
  for (final int i in ordered) {
    byTopic.putIfAbsent(formulaTopicOf(formulas[i]), () => <int>[]).add(i);
  }
  return <int>[for (final List<int> group in byTopic.values) ...group];
}
