import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';

const stem = '''Match the parts of sentences given in columns A, B and C to write five complete sentences.
Column A:
(a) Patriotism is a great virtue
(b) It is such a virtue
(c) Patriotism inspires us
(d) So, we all should encourage our children
(e) Radio and television should telecast programmes
Column B:
(i) to be ready to fight against
(ii) to be patriotic and devoted
(iii) that inspire children to prepare
(iv) without which we cannot
(v) for which a citizen does not hesitate
Column C:
(i) themselves to work for the country.
(ii) all oppressions that can hinder our progress.
(iii) dream of a developed nation.
(iv) to their respective duties and responsibilities.
(v) to shed the last drop of his blood.''';

void main() {
  test('SSC matching parses A B C, five rows each', () {
    final m = parseMatchingColumns(stem)!;
    expect(m.columns.length, 3);
    expect(m.columns.every((c) => c.length == 5), isTrue);
    expect(m.columns[0].first, startsWith('(a) Patriotism'));
    expect(m.columns[2].last, contains('last drop'));
  });
  testWidgets('matching renders a real 3-column table', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: SizedBox(width: 360, child: MathText(stem))))));
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('Column A'), findsOneWidget);
    expect(find.text('Column B'), findsOneWidget);
    expect(find.text('Column C'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('paper height covers matching table', () {
    final f = PaperFormat();
    final q = Question(
        id: 'm1',
        classNo: 9,
        division: 'সাধারণ',
        subject: 'English 1st Paper',
        chapter: 'Matching',
        source: 'board',
        type: 'short',
        stem: stem,
        options: const [],
        answer: '');
    expect(paperQuestionHeight(q, f), greaterThan(180));
  });
}
