import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/screens.dart'
    show cleanPassageHead, passagePatternSlots, passageQuestionSlot;

void main() {
  test('matching heading variants become table', () {
    for (final String stem in <String>[
      'Match.\nColumn-A:\n(a) one\n(b) two\n(c) three\nColumn-B:\n(i) x\n(ii) y\n(iii) z',
      'Match.\nColumn A Column B\n(a) one (i) x\n(b) two (ii) y\n(c) three (iii) z',
      'Match.\nColumn: A\n(a) one\n(b) two\n(c) three\n(d) four\nColumn: B\n(i) x\n(ii) y\n(iii) z',
    ]) {
      final m = parseMatchingColumns(stem);
      expect(m, isNotNull, reason: stem);
      expect(m!.columns.length, 2);
    }
  });

  test('flow chart semicolon pipe becomes table', () {
    final t = parsePipeTable(
        'Complete the table below with the information from the passage. '
        'Who/What | Event | When; The King | went | (i)—; '
        'Teachers | (ii)— | morning; King | asked | (iii)—');
    expect(t, isNotNull);
    expect(t!.rows.length, 4);
    expect(t.rows.first, ['Who/What', 'Event', 'When']);
  });

  test('unseen title never blank', () {
    expect(cleanPassageHead('Salman Khan (Model Test 01 unseen passage)'),
        'Salman Khan');
  });

  test('SSC unseen only Q4 Q5, seen only Q1-Q3', () {
    expect(passagePatternSlots(9, true),
        ['Q4 · Information Transfer', 'Q5 · Summary']);
    expect(
        passageQuestionSlot(9, true, {'section': 'Q3', 'type': 'short'}),
        isNull);
    expect(
        passageQuestionSlot(9, true, {'section': 'Q4', 'type': 'short'}),
        'Q4 · Information Transfer');
    expect(
        passageQuestionSlot(9, false, {'section': 'Q8', 'type': 'short'}),
        isNull);
    expect(
        passageQuestionSlot(11, false, {'section': 'Q2', 'type': 'short'}),
        'Q2 · Flow Chart');
    expect(
        passageQuestionSlot(7, true, {'section': 'Q8', 'type': 'table'}),
        isNull);
  });

  test('class 6-8 sections follow sample order', () {
    final first = englishSectionsFor(7, 'English 1st Paper');
    expect(first.first.topics.map((t) => t.title).toList(),
        ['Matching', 'Re-arranging', 'Questions from Poems']);
    final second = englishSectionsFor(8, 'English 2nd Paper');
    expect(second.first.topics.length, 6);
    expect(second.first.topics[3].title, contains('Reported'));
  });

  test('sample information transfer flattened becomes table', () {
    final blocks = parseSampleBlocks(
        '4. Complete the table below with the information from the passage: (1×5=5)\n'
        'Purpose\nTo reach the top\nStarting\nHillary started in (i)\n'
        'Who/What\nEvent\nYear/When\nWhere\n'
        'Mount Everest\n(ii)\n1841\nthe Himalayas\n'
        'Hillary and Tenzing\n(iii)\n1953\n(iv)\n'
        '5. Write a summary of the above passage. (10)');
    final table = blocks.firstWhere((b) => b.rows != null);
    expect(table.rows!.length, greaterThanOrEqualTo(4));
    expect(blocks.first.marks, '1×5=5');
  });

  test('sample passage lines merge into justified paragraph', () {
    final blocks = parseSampleBlocks(
        'Read the passage carefully:\n'
        'Mount Everest is the highest mountain\n'
        'in the world. It is over 29,000 feet\n'
        'above the sea level.\n'
        '1. Choose the best answer: (1×7=7)');
    final para = blocks.firstWhere((b) => b.text.contains('Mount Everest'));
    expect(para.text, contains('highest mountain in the world'));
  });

  test('sample substitution flattened and word box slash tables', () {
    final sub = parseSampleBlocks(
        '2. Make five sentences from the following substitution table. 1×5=5\n'
        'Child labour\nshould\nbe stopped.\n'
        'Children\nare\ndeprived of rights.\n'
        'Government\nmust\nensure rehabilitation.\n'
        '3. Fill in the blanks with suitable words: 1×5=5');
    expect(sub.any((b) => b.rows != null && b.rows!.first.length == 3),
        isTrue);
    final box = parseSampleBlocks(
        '1. Complete the text using the words in the box. 0.5×10=5\n'
        'gives / last / are / but / cultivation / the / symbol\n'
        'A flower is (a) —— best gift of nature and it is a long passage line here.');
    expect(box.any((b) => b.rows != null), isTrue);
  });
}
