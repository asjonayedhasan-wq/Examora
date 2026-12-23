import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/math_text.dart';

String spanText(InlineSpan s) {
  if (s is TextSpan) {
    return (s.text ?? '') + (s.children ?? []).map(spanText).join();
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
  if (w is Container) return w.child == null ? '-' : widgetText(w.child!);
  if (w is Row) return w.children.map(widgetText).join();
  if (w is Transform) return widgetText(w.child!);
  return w.runtimeType.toString();
}
String render(String t) =>
    mathSpans(t, const TextStyle(fontSize: 16)).map(spanText).join();

void main() {
  test('trig fraction whole function+arg both sides', () {
    expect(render('cot A = cos A / sin A'), 'cot A = <cos A|-|sin A>');
    expect(render('cosA/sinA'), '<cosA|-|sinA>');
    expect(render('2 sin A / cos A'), '<2 sin A|-|cos A>');
    expect(render('sin 30°/cos 30°'), '<sin 30°|-|cos 30°>');
    expect(render('a/2 sin A'), '<a|-|2 sin A>');
    expect(render('cos/sin'), '<cos|-|sin>');
  });
  test('existing behaviour preserved', () {
    expect(render('sin A = 3/4'), 'sin A = <3|-|4>');
    expect(render('1 2/3'), '1 <2|-|3>');
    expect(render('x⁴ + 4x²/y²'), contains('<4x<2>|-|y<2>>'));
    expect(render('MCQ/CQ'), 'MCQ/CQ');
    expect(render('12/05/2026'), '12/05/2026');
    expect(render('(2x + 1)/(2x − 1)'), '<2x + 1|-|2x − 1>');
    expect(render('√(16/9)'), contains('<16|-|9>'));
    expect(render('1/27(6a + b)'), '<1|-|27>(6a + b)');
  });

  test('matrix and determinant render rows/columns, not one line', () {
    final String det = render('|a b; c d|=ad−bc');
    expect(det, contains('a'));
    expect(det, contains('d'));
    expect(det, isNot(contains(';')));
    final String mat = render('[a b; c d]');
    expect(mat, isNot(contains(';')));
    expect(render('|a₁ b₁ c₁; a₂ b₂ c₂; a₃ b₃ c₃|=0'), isNot(contains(';')));
  });
  test('Bengali word fractions stack in equation/formula context', () {
    expect(render('sinθ=লম্ব/অতিভুজ'), contains('<লম্ব|-|অতিভুজ>'));
    expect(render('(লাভ/ক্রয়মূল্য)×100%'), contains('<লাভ|-|ক্রয়মূল্য>'));
    expect(
        mathSpans('চলতি সম্পদ/চলতি দায়', const TextStyle(fontSize: 36),
                equationContext: true)
            .map(spanText)
            .join(),
        contains('<চলতি সম্পদ|-|চলতি দায়>'));
    // Reaction / plain slash stays plain.
    expect(render('তেল/চর্বি+NaOH→সাবান'), contains('তেল/চর্বি'));
  });
  test('lim, binomial, integral, subscript letters', () {
    expect(render('lim(x→0) sinx/x=1'), contains('lim'));
    expect(render('lim(x→0) sinx/x=1'), contains('<sinx|-|x>'));
    expect(render('ⁿCᵣ=n!/[r!(n−r)!]'), contains('(n'));
    expect(render('β = I꜀/Iᵦ'), contains('<I<c>|-|I<b>>'));
    expect(render('n=m/M_m'), contains('<m|-|M<m>>'));
  });
}
