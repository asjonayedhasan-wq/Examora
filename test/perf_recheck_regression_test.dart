import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/math_text.dart';

void main() {
  test('formatCqStem cached path same output', () {
    const String s = 'উদ্দীপক। ক. প্রথম? খ. দ্বিতীয়? গ. তৃতীয়?';
    final String a = formatCqStem(s);
    expect(formatCqStem(s), a);
    expect(a.contains('\nক.'), isTrue);
    expect(formatCqStem('সাধারণ লেখা'), 'সাধারণ লেখা');
  });
}
