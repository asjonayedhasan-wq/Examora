import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/paper_pdf.dart';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('watermark alpha darker than before', () {
    expect(kExameliaWatermarkAlpha, greaterThan(0.14));
    expect(kExameliaWatermarkAlpha, lessThan(0.3));
  });
  test('note text cleans math markup', () {
    expect(notePdfCleanText(r'$\frac{a+b}{c}$'), '(a+b)/(c)');
  });
  test('grammar items keep every topic and rule', () {
    final items = grammarNoteItems(<dynamic>[
      <String, dynamic>{'title': 'Articles', 'rules': <dynamic>[
        <String, dynamic>{'rule': 'r1', 'example': 'e1', 'note': ''},
        <String, dynamic>{'rule': 'r2', 'example': '', 'note': 'n'},
      ]},
      <String, dynamic>{'title': 'Preposition', 'rules': <dynamic>[
        <String, dynamic>{'rule': 'r3', 'example': 'e3', 'note': ''},
      ]},
    ]);
    expect(items.length, 5); // 2 headings + 3 rules
    expect(paginateNoteItems(items).length, 1);
  });
  test('formula items keep every chapter and formula', () {
    final items = formulaNoteItems(<(String, List<Map<dynamic, dynamic>>)>[
      ('অধ্যায় ১', <Map<dynamic, dynamic>>[
        <dynamic, dynamic>{'title': 't', 'formula': 'a+b', 'symbols': <dynamic>[]},
        <dynamic, dynamic>{'title': 't2', 'formula': 'a-b', 'symbols': <dynamic>[]},
      ]),
    ]);
    expect(items.length, 3);
  });
  test('omr pdf builds', () async {
    final Uint8List bytes = await buildOmrPdfBytes(
      options: const OmrOptions(english: true, count: 50),
      numbers: List<int>.generate(50, (int i) => i + 1),
    );
    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
