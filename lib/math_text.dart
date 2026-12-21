import 'dart:typed_data';

import 'package:flutter/material.dart';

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
class MathText extends StatelessWidget {
  const MathText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    // চিত্র: [figure:...] থাকলে লেখার নিচে চিত্র দেখায়।
    if ((text.contains('[figure:') || text.contains('[চিত্র:')) &&
        maxLines == null) {
      final (String clean, List<String> figs) = splitFigures(text);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (clean.isNotEmpty)
            MathText(clean, style: style, textAlign: textAlign),
          for (final String f in figs) QuestionFigure(f),
        ],
      );
    }
    // CQ stem: উদ্দীপক first, then ক./খ./গ./ঘ. each on its own line.
    // Code fences are left alone here; the non-code parts recurse into
    // MathText below and get formatted there.
    final String displayText =
        text.contains('```') ? text : formatCqStem(text);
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
          children.add(Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(
                code,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: (style?.fontSize ?? 14) - 1,
                  height: 1.4,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ));
        } else if (part.trim().isNotEmpty) {
          children.add(MathText(part.trim(),
              style: style, textAlign: textAlign));
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: children,
      );
    }
    final base = DefaultTextStyle.of(context).style.merge(style);
    // The maths widgets inside the spans are laid out at a fixed size, so
    // bake the system text scaling into the font size once here and turn
    // scaling off for the RichText itself (otherwise it would apply twice).
    final fontSize =
        MediaQuery.textScalerOf(context).scale(base.fontSize ?? 14);
    // প্রশ্নপত্রের মতো সুন্দর বাংলা: SolaimanLipi (SIL OFL),
    // English Times-like LiberationSerif — Bangla glyph
    // fallback-এ SolaimanLipi। স্বাভাবিক ওজন, line height বেশি।
    final FontWeight w = base.fontWeight ?? FontWeight.normal;
    final effective = base.copyWith(
      fontStyle: FontStyle.normal,
      fontSize: fontSize,
      fontFamily: 'LiberationSerif',
      fontFamilyFallback: const <String>[
        'SolaimanLipi',
        'HindSiliguri',
        'Noto Serif Bengali',
        'Noto Sans Bengali',
        'serif',
      ],
      fontWeight: w.value > FontWeight.w500.value ? FontWeight.w500 : w,
      height: base.height ?? 1.55,
      color: base.color ?? Theme.of(context).colorScheme.onSurface,
    );
    return RichText(
      text: TextSpan(
          style: effective, children: mathSpans(displayText, effective)),
      maxLines: maxLines,
      overflow: overflow ?? TextOverflow.clip,
      textAlign: textAlign ?? TextAlign.start,
      textDirection: Directionality.of(context),
      textScaler: TextScaler.noScaling,
    );
  }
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
String formatCqStem(String text) {
  final marker = RegExp(r'(\([কখগঘ]\)|[কখগঘ][.)])(?=\s|$)');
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
    final isBarePrefix = RegExp(r'^[০-৯0-9]+[.)]$').hasMatch(wholeBefore) ||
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
const int _mathSpanCacheMax = 400;

List<InlineSpan> mathSpans(String text, TextStyle style) {
  final String key = '${style.fontSize}|${style.color?.toARGB32()}|'
      '${style.fontWeight?.value}|${style.fontFamily}|${style.height}|$text';
  final List<InlineSpan>? hit = _mathSpanCache.remove(key);
  if (hit != null) {
    _mathSpanCache[key] = hit; // সবচেয়ে নতুন হিসেবে রাখা
    return hit;
  }
  List<InlineSpan> spans;
  try {
    spans = _Parser(text, style).parse();
  } catch (_) {
    // Never throw on weird input — plain text is always acceptable.
    spans = [TextSpan(text: text, style: style)];
  }
  if (_mathSpanCache.length >= _mathSpanCacheMax) {
    _mathSpanCache.remove(_mathSpanCache.keys.first);
  }
  _mathSpanCache[key] = spans;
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

class _Parser {
  _Parser(this.s, TextStyle style)
      : plainStyle = style.copyWith(fontSize: style.fontSize ?? 14),
        fontSize = style.fontSize ?? 14 {
    mathStyle = _mathStyle(plainStyle);
    mathVarStyle = mathStyle.copyWith(fontStyle: FontStyle.normal);
  }

  final String s;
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

  List<InlineSpan> parse() {
    final items = <_Item>[];
    while (i < s.length) {
      final c = s[i];
      if (c == '/' || c == '⁄' || c == '∕') {
        if (!_tryFraction(items)) {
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

    if (c == '|' && (previous.isEmpty || previous.last.kind != _Kind.operand)) {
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
      return _Item(TextSpan(text: raw, style: mathStyle), _Kind.operand, raw);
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
      final prevOperand =
          previous.isNotEmpty && previous.last.kind == _Kind.operand;
      final nextOperand = i < s.length && _isOperandStart(s[i], i);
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
    final inner = _Parser(innerRaw, plainStyle).parse();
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
    final inner = _Parser(innerRaw, plainStyle).parse();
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

  // --- roots ----------------------------------------------------------------

  /// Parses `√5`, `√(16/9)`, `∛(8/27)` at [i]; null if no radicand follows.
  _Item? _tryRoot() {
    final start = i;
    final rootChar = s[i];
    var j = i + 1;
    if (j < s.length && s[j] == ' ') j++; // tolerate "√ 5"
    if (j >= s.length || !_isOperandStart(s[j], j)) return null;
    i = j;
    final radicand = _parsePrimary();
    if (radicand == null) {
      i = start;
      return null;
    }
    // A bracketed radicand drops its brackets under the overline:
    // √(16/9) shows the fraction itself under the vinculum.
    final radicandRaw = radicand.innerRaw ?? radicand.raw;
    final radicandStyle = plainStyle.copyWith(height: 1.0);
    final thickness = (fontSize * 0.045).clamp(1.0, 2.0);
    final span = WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            rootChar,
            style: mathStyle.copyWith(
              fontSize: fontSize * 1.08,
              height: 1.0,
            ),
            textScaler: TextScaler.noScaling,
          ),
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(width: thickness, color: _barColor),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(1, 2, 2, 0),
            child: RichText(
              text: TextSpan(
                style: radicandStyle,
                children: _Parser(radicandRaw, radicandStyle).parse(),
              ),
              softWrap: false,
              textScaler: TextScaler.noScaling,
            ),
          ),
        ],
      ),
    );
    return _Item(span, _Kind.operand, s.substring(start, i));
  }

  // --- super / subscripts -----------------------------------------------------

  /// Parses `^...` / `_...` at [i] when it follows an operand.
  _Item? _tryScript(List<_Item> previous, {required bool superscript}) {
    if (previous.isEmpty || previous.last.kind != _Kind.operand) return null;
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
    if (c == '-' || c == '−') i++;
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
            children: _Parser(content, scriptStyle).parse(),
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

    // Word / acronym pairs: MCQ/CQ, and/or stay plain, while short
    // variable pairs (ab/cd, xy/zw) and function pairs (cos/sin,
    // cos A/sin A) still become fractions.
    bool functionish(String w) => _functions.any((f) =>
        w == f || (w.startsWith(f) && w.length <= f.length + 2));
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
      // Units: km/h, m/s, kg/m …
      if (_units.contains(numeratorRaw.toLowerCase()) &&
          _units.contains(denominatorWord.toLowerCase())) {
        return true;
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
              children: _Parser(raw, fractionStyle).parse(),
            ),
            softWrap: false,
            textScaler: TextScaler.noScaling,
          ),
        );
    return WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: part(numeratorRaw)),
            Container(height: thickness, color: _barColor),
            Center(child: part(denominatorRaw)),
          ],
        ),
      ),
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

  static const _greekAndSymbols = {
    'π',
    'θ',
    'α',
    'β',
    'γ',
    'δ',
    'ε',
    'ζ',
    'η',
    'λ',
    'μ',
    'ν',
    'ξ',
    'ρ',
    'σ',
    'τ',
    'φ',
    'χ',
    'ψ',
    'ω',
    'Γ',
    'Δ',
    'Θ',
    'Λ',
    'Π',
    'Σ',
    'Φ',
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
  };
}

/// প্রশ্নের চিত্র: stem-এ [figure:...] থাকলে ছবি/আঁকা চিত্র দেখায়।
/// [figure:https://...] ছবির link, [figure:data:image/png;base64,...]
/// [figure:triangle] [figure:right-triangle] [figure:circle]
/// [figure:rectangle] — label চাইলে [figure:triangle:A,B,C]
class QuestionFigure extends StatelessWidget {
  const QuestionFigure(this.spec, {super.key});
  final String spec;

  @override
  Widget build(BuildContext context) {
    final String s = spec.trim();
    Widget child;
    if (s.startsWith('http://') || s.startsWith('https://')) {
      child = Image.network(
        s,
        height: 180,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    } else if (s.startsWith('data:image')) {
      final int comma = s.indexOf(',');
      child = comma < 0
          ? const SizedBox.shrink()
          : Image.memory(
              Uri.parse(s).data?.contentAsBytes() ??
                  Uint8List.fromList(const <int>[]),
              height: 180,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            );
    } else {
      child = CustomPaint(
        size: const Size(220, 160),
        painter: _FigurePainter(s),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(child: child),
    );
  }
}

class _FigurePainter extends CustomPainter {
  _FigurePainter(this.spec);
  final String spec;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint line = Paint()
      ..color = Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final List<String> parts = spec.split(':');
    final String kind = parts.first.trim().toLowerCase();
    final List<String> labels = parts.length > 1
        ? parts[1].split(',').map((String e) => e.trim()).toList()
        : <String>[];
    String label(int i, String fallback) =>
        i < labels.length && labels[i].isNotEmpty ? labels[i] : fallback;
    void drawLabel(String text, Offset at) {
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 15,
            fontFamily: 'LiberationSerif',
            fontFamilyFallback: <String>['SolaimanLipi'],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }

    if (kind == 'circle') {
      final Offset c = Offset(size.width / 2, size.height / 2);
      canvas.drawCircle(c, 62, line);
      canvas.drawLine(c, c + const Offset(62, 0), line);
      canvas.drawCircle(c, 2.5, Paint()..color = Colors.black87);
      drawLabel(label(0, 'O'), c + const Offset(-12, -12));
      drawLabel(label(1, 'r'), c + const Offset(31, -12));
      return;
    }
    if (kind == 'rectangle' || kind == 'square') {
      final Rect r = Rect.fromLTWH(35, 25, size.width - 70, size.height - 50);
      canvas.drawRect(r, line);
      drawLabel(label(0, 'A'), r.topLeft + const Offset(-10, -10));
      drawLabel(label(1, 'B'), r.topRight + const Offset(10, -10));
      drawLabel(label(2, 'C'), r.bottomRight + const Offset(10, 10));
      drawLabel(label(3, 'D'), r.bottomLeft + const Offset(-10, 10));
      return;
    }
    // triangle / right-triangle (default)
    final bool right = kind.contains('right');
    final Offset a = right
        ? const Offset(45, 25)
        : Offset(size.width / 2, 22);
    final Offset b = const Offset(45, 135);
    final Offset c = Offset(size.width - 45, 135);
    final Path path = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy)
      ..close();
    canvas.drawPath(path, line);
    if (right) {
      canvas.drawRect(
          Rect.fromLTWH(b.dx, b.dy - 16, 16, 16), line);
    }
    drawLabel(label(0, 'A'), a + const Offset(0, -13));
    drawLabel(label(1, 'B'), b + const Offset(-13, 8));
    drawLabel(label(2, 'C'), c + const Offset(13, 8));
  }

  @override
  bool shouldRepaint(_FigurePainter oldDelegate) => oldDelegate.spec != spec;
}

/// stem থেকে [figure:...] আলাদা করে (লেখা, figure spec list) দেয়।
(String, List<String>) splitFigures(String text) {
  final RegExp re = RegExp(r'\[figure:([^\]]+)\]');
  final List<String> figs =
      re.allMatches(text).map((RegExpMatch m) => m.group(1)!).toList();
  String clean = text.replaceAll(re, '');
  // Data-তে থাকা [চিত্র: ABC সমকোণী ত্রিভুজ, B বিন্দুতে সমকোণ...]
  // বর্ণনা থেকে আসল চিত্র আঁকা হয় (trigonometry/geometry)।
  final RegExp bn = RegExp(r'\[চিত্র:\s*([^\]]+)\]');
  clean = clean.replaceAllMapped(bn, (Match m) {
    final String desc = m.group(1)!;
    final String? spec = figureSpecFromDescription(desc);
    if (spec == null) return m.group(0)!;
    figs.add(spec);
    return '';
  });
  return (clean.trim(), figs);
}

/// চিত্রের বর্ণনা থেকে আঁকার spec; চেনা না গেলে null (লেখা থাকবে)।
String? figureSpecFromDescription(String desc) {
  final RegExp tri = RegExp(r'([A-Z])([A-Z])([A-Z])');
  final RegExpMatch? tm = tri.firstMatch(desc);
  final String labels =
      tm == null ? '' : ':${tm.group(1)},${tm.group(2)},${tm.group(3)}';
  if (desc.contains('সমকোণী ত্রিভুজ')) return 'right-triangle$labels';
  if (desc.contains('ত্রিভুজ')) return 'triangle$labels';
  if (desc.contains('বৃত্ত')) return 'circle';
  if (desc.contains('আয়ত') || desc.contains('বর্গ')) {
    return 'rectangle$labels';
  }
  return null;
}
