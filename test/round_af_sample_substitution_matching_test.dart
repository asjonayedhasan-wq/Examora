import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';

void main() {
  test('sample instruction bold, marks separate for right margin', () {
    final blocks = parseSampleBlocks(
        'Read the following passage and answer the questions:\n'
        'Passage text here.\n'
        '1. Choose the best answer from the alternatives: 1×7=7\n'
        '2. Make five sentences from the substitution table.\n'
        '\$.5x10=05\$');
    expect(blocks[0].bold, isTrue);
    expect(blocks[2].bold, isTrue);
    expect(blocks[2].marks, '1×7=7');
    expect(blocks[2].text, isNot(contains('1×7')));
    expect(blocks[3].marks, '.5×10=05');
  });

  test('sample matching Column A B C becomes table', () {
    final blocks = parseSampleBlocks(
        '6. Match the parts of sentences given in columns A, B and C: (1×5=5)\n'
        'Column A\nColumn B\nColumn C\n'
        '(a) Education means\n(i) conscious\n(i) the individual.\n'
        '(b) The purpose\n(ii) frees\n(ii) removing darkness.\n'
        '(c) Education\n(iii) is to enlighten\n(iii) from restriction.\n'
        '7. Put the following parts in correct order: (1×8=8)');
    final table = blocks.firstWhere((b) => b.rows != null);
    expect(table.rows!.length, 4);
    expect(table.rows!.first, ['Column A', 'Column B', 'Column C']);
    expect(table.rows![1][0], '(a) Education means');
    expect(blocks.last.marks, '1×8=8');
  });

  test('sample substitution pipe table columns', () {
    final blocks = parseSampleBlocks(
        '2. Make five meaningful sentences from the following substitution table.\n'
        '| I | play | my homework in the evening. |\n'
        '| My mother | go | early in the morning. |');
    final table = blocks.firstWhere((b) => b.rows != null);
    expect(table.rows!.length, 2);
    expect(table.rows!.first.length, 3);
  });

  test('database substitution slash cells become columns', () {
    final t = parsePipeTable(
        'Make five sentences from the following substitution table. 1×5=5\n'
        '| Water / It / We | cook / is / drink | our food. / a liquid. / water. |');
    expect(t, isNotNull);
    expect(t!.rows.length, 3);
    expect(t.rows.first, ['Water', 'cook', 'our food.']);
  });

  test('matching consecutive headings row-major', () {
    final m = parseMatchingColumns(
        'Match the parts.\nColumn A\nColumn B\nColumn C\n'
        '(a) one\n(i) two\n(i) three\n'
        '(b) four\n(ii) five\n(ii) six\n'
        '(c) seven\n(iii) eight\n(iii) nine');
    expect(m, isNotNull);
    expect(m!.columns.length, 3);
    expect(m.columns[0], ['(a) one', '(b) four', '(c) seven']);
  });
}
