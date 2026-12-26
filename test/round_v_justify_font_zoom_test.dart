import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/main.dart';
import 'package:examelia/math_text.dart';

void main() {
  test('long Bangla and English both justified, short stays start', () {
    expect(
        mathTextAlignFor(
            'এটি একটি অনেক লম্বা বাংলা বাক্য যা পড়ার সময় দুই পাশ সমান করে সুন্দরভাবে সাজানো থাকবে সবসময়।'),
        TextAlign.justify);
    expect(
        mathTextAlignFor(
            'This is a long English sentence that should be justified like Word.'),
        TextAlign.justify);
    expect(mathTextAlignFor('ছোট'), TextAlign.start);
    expect(mathTextAlignFor('x + y = 10 and this is a formula text here',
        formula: true), TextAlign.start);
  });
  test('web zoom keeps exact ratio and fits viewport', () {
    const base = Size(1200, 800);
    for (final vp in const [Size(600, 400), Size(2400, 1600), Size(900, 400)]) {
      final c = webZoomContentSize(base: base, viewport: vp);
      expect(c.width / c.height, closeTo(1.5, 0.0001));
      expect(c.width, lessThanOrEqualTo(vp.width));
      expect(c.height, lessThanOrEqualTo(vp.height));
    }
    expect(webZoomContentSize(base: base, viewport: const Size(2400, 1600)),
        base);
  });
}
