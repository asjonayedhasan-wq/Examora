import 'dart:io';

import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';

Question q(String id, String stem,
        {String type = 'mcq', String passageId = ''}) =>
    Question(
      id: id,
      classNo: 9,
      division: '',
      subject: 'English 1st Paper',
      chapter: 'Unit 1',
      source: 'textbook',
      type: type,
      stem: stem,
      options: type == 'mcq'
          ? const <String>['a', 'b', 'c', 'd']
          : const <String>[],
      passageId: passageId,
    );

void main() {
  const String passage =
      'Mr Moti is a rickshaw puller who works from dawn to dusk every day '
      'to support his family and send his children to school.';

  test('passage select না থাকলে paper-এ passage নেই, শুধু প্রশ্ন', () {
    final List<List<List<PaperBlock>>> pages = paperFlowPaginate(
        <Question>[
          q('q1', 'What does Moti do?', passageId: 'passage-block-x'),
          q('q2', 'Why does he work?', passageId: 'passage-block-x'),
        ],
        PaperFormat());
    final List<PaperBlock> blocks =
        pages.expand((e) => e).expand((e) => e).toList();
    expect(blocks.any((PaperBlock b) => b.text.contains('rickshaw puller')),
        isFalse);
    expect(blocks.where((PaperBlock b) => b.kind == 'main').length, 2);
  });

  test('passage select থাকলে একবারই, প্রশ্নের আগে, নম্বর ছাড়া', () {
    // Passage পরে select করা (তালিকার শেষে) হলেও আগে বসবে।
    final List<Question> ordered = paperDedupePassages(<Question>[
      q('q1', 'What does Moti do?', passageId: 'passage-block-x'),
      q('q2', 'Why does he work?', passageId: 'passage-block-x'),
      q('passage-block-x', passage,
          type: 'passage', passageId: 'passage-block-x'),
    ]);
    expect(ordered.first.type, 'passage');
    final List<List<List<PaperBlock>>> pages =
        paperFlowPaginate(ordered, PaperFormat());
    final List<PaperBlock> blocks =
        pages.expand((e) => e).expand((e) => e).toList();
    expect(
        blocks.where((PaperBlock b) => b.text.contains('rickshaw')).length, 1);
    final List<PaperBlock> stems =
        blocks.where((PaperBlock b) => b.kind == 'main').toList();
    expect(stems.map((PaperBlock b) => b.serial).toList(), <int>[1, 2]);
  });

  test('select batch: stem-এ passage নয়, একবারই notify পথ', () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    final String store = File('lib/store.dart').readAsStringSync();
    expect(screens.contains('togglePassageInclusion'), isTrue);
    expect(screens.contains('Passage প্রশ্নপত্রে যাবে'), isTrue);
    expect(screens.contains(r"stem: text.isEmpty ? stem : '$text\n\n$stem'"),
        isFalse);
    expect(store.contains('addQuestionsBatch'), isTrue);
    expect(store.contains('setSelectedBatch'), isTrue);
    expect(store.contains('deleteQuestionsBatch'), isTrue);
  });
}
