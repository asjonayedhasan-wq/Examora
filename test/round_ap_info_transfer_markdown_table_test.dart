import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/math_text.dart';

void main() {
  test('screenshot Q4 blank pipe lines parse as grid', () {
    const text = '| No. | Information |\n|---|---|\n|\n'
        '(i) | Function of wisdom: Guides us ____ |\n|\n'
        '(ii) | Education ____ found in books |\n|\n'
        '(iii) | True education shows ____ |';
    final t = parsePipeTable(text);
    expect(t, isNotNull);
    expect(t!.header, isTrue);
    expect(t.rows.length, 4);
    expect(t.rows.first, ['No.', 'Information']);
    expect(t.rows[1].first, '(i)');
  });
  test('all info transfer variants parse', () {
    for (final text in [
      '| No. | Information |\n|---|---|---|\n| (i) | a ____ |\n| (ii) | b ____ |',
      'No. | Information\n(i) | a ____\n(ii) | b ____',
      '| Who | Event | When |\n|---|---|---|\n| x | y | z |\n| p | q | r |',
      '| No. | Information |\n\n| (i) | a | extra |\n| (ii) | b |',
    ]) {
      final t = parsePipeTable(text);
      expect(t, isNotNull, reason: text);
      expect(t!.rows.every((r) => r.length == t.rows.first.length), isTrue);
    }
  });
}
// writing swap + label tests in same file via imports below not possible; see data test
