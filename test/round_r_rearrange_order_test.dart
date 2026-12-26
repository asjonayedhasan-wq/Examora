import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/store.dart';
void main() {
  test('rearrange answer order only', () {
    expect(rearrangeOrderOnly('Rearranging Sentences', 'Rearrange',
        '(j) → (e) → (h) → (c). You have heard the name.'), 'j-e-h-c');
    expect(rearrangeOrderOnly('Part B: Rearranging Sentences', '',
        '(iv) → (vii) → (v). Dr Nobel was born.'), 'iv-vii-v');
    expect(rearrangeOrderOnly('Grammar: Rearranging Words', '',
        'A cat is on a mat.'), 'A cat is on a mat.');
    expect(rearrangeOrderOnly('Paragraph', '', 'c-a-b. Text'), 'c-a-b. Text');
  });
}
