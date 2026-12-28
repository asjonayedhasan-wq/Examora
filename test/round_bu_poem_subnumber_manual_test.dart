import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// akter 2026-12-28 screenshot: SSC Eng1 poem manual select
// (The Sands of Dee 6 questions) paper-এ sequential 8–13,
// poem text ছাপা, half-blank page। Root: _passageQuestion
// poem flag ছাড়া slot খুঁজত, Q8 section Seen slot-এ null
// হয়ে chapter lesson নামে যেত। Manual + standard + legacy
// saved set — সব path-এই Q8 (a)–(h), poem text নয়।
Question q(String id, String chapter, String stem,
        {String type = 'short', String passageId = ''}) =>
    Question(
      id: id,
      classNo: 9,
      division: '',
      subject: 'English 1st Paper',
      chapter: chapter,
      type: type,
      stem: stem,
      options: const <String>[],
      answer: 'A',
      source: 'extra',
      passageId: passageId,
    );

void main() {
  test('marker -bu, poem passage slot Q8', () {
    expect(kBuildMarker, 'build 2026.12.28-bw');
    expect(
        passageQuestionSlot(9, false,
            <String, dynamic>{'section': 'Q8', 'type': 'short'},
            poem: true),
        'Q8 · Poems');
    expect(
        passageIsPoem(<String, dynamic>{
          'kind': 'poem',
          'title': 'The Sands of Dee',
          'chapter': 'Unit 11: Reading from English Literature',
          'lesson': 'Lesson 3',
        }),
        isTrue);
  });

  test('legacy manual poem select: Q8 (a)-(f), poem text নয়', () {
    const List<String> stems = <String>[
      'Who is the main character in the poem "The Sands of Dee"?',
      'What task was Mary asked to do?',
      'What was the condition of the western wind?',
      'What happened to the land as the mist came down?',
      'What did the boatman find in the nets?',
      'Did Mary return home?',
    ];
    final List<Question> paper = <Question>[
      q('poem-block', 'Unit 11: Reading from English Literature: Lesson 3',
          'O Mary, go and call the cattle home\nAcross the sands of Dee.\nCharles Kingsley',
          type: 'passage', passageId: 'poem-block'),
      for (int i = 0; i < stems.length; i++)
        q('poem$i', 'Unit 11: Reading from English Literature: Lesson 3',
            stems[i],
            passageId: 'poem-block'),
    ];
    final pages = paperFlowPaginate(paper, PaperFormat()..columns = 1);
    final blocks = <PaperBlock>[
      for (final page in pages)
        for (final col in page) ...col,
    ];
    final texts = blocks.map((b) => b.text).join('\n');
    expect(texts, contains('8. Answer any five'));
    expect(texts, isNot(contains('Charles Kingsley')));
    expect(texts, isNot(contains('call the cattle home')));
    final labels = blocks
        .where((b) => b.kind == 'main')
        .map((b) => b.serialLabel)
        .toList();
    expect(labels, <String>['(a)', '(b)', '(c)', '(d)', '(e)', '(f)']);
    // Half-blank নয়: 6টা ছোট প্রশ্ন এক page-এই।
    expect(pages.length, 1);
  });

  test('standard Q8/Q9: (a)-(h) দুটোই, text নয়', () {
    final List<Question> paper = <Question>[
      for (int i = 0; i < 8; i++)
        q('p$i', 'Q8 · Poems', 'Poem question ${i + 1}?'),
      for (int i = 0; i < 8; i++)
        q('s$i', 'Q9 · Stories', 'Story question ${i + 1}?'),
    ];
    final pages = paperFlowPaginate(paper, PaperFormat()..columns = 1);
    final blocks = <PaperBlock>[
      for (final page in pages)
        for (final col in page) ...col,
    ];
    final texts = blocks.map((b) => b.text).join('\n');
    expect(texts, contains('8. Answer any five'));
    expect(texts, contains('9. Answer any five'));
    final labels = blocks
        .where((b) => b.kind == 'main')
        .map((b) => b.serialLabel)
        .toList();
    expect(labels, <String>[
      '(a)', '(b)', '(c)', '(d)', '(e)', '(f)', '(g)', '(h)',
      '(a)', '(b)', '(c)', '(d)', '(e)', '(f)', '(g)', '(h)',
    ]);
  });

  test('HSC Flow Chart passage-এ graph শব্দ থাকলেও Q2, Q10 নয়', () {
    final slot = englishPatternSlotFor(
        classNo: 11,
        subject: 'English 1st Paper',
        chapter: 'Q2: Flow Chart',
        stem: 'Read the text and make a flow chart. The graph '
            'below describe the change in detail over the years.');
    expect(slot?.q, 'Q2');
  });
}
