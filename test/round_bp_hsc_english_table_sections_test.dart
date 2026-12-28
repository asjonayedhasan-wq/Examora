import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// HSC/Intermediate English table sections (akter,
// 2026-12-27-bp, marker -bo-এর ওপরে): HSC pattern-এ
// Matching/Substitution নেই — table-like হলো English 1st
// Q2 Flow Chart বাক্স, Q4 Cloze-with-clues box, English
// 2nd Q3 Special Phrases box, Q11 Synonym/Antonym তালিকা।
// Marks heading-এ একবার ডানদিকে, board+year একবার,
// SSC Matching Q6 / Substitution Q2 regress নয়।
const String flowChapter = 'Q2: Flow Chart';
const String clozeChapter = 'Part B: Cloze Test with Clues';
const String q3Chapter =
    'Question No 3: Gap Filling with Clues by Using Some Special Phrases/Words';
const String q11Chapter = 'Question No 11: Use of Synonym and Antonym';

const String flowStem =
    'Based on your reading of the passage, make short notes in '
    'each of the boxes in the flow chart showing the functions '
    'of education. (No. 1 has been done for you.)\n'
    'Passage: Education not only enriches us with knowledge, '
    'abilities and skills, it also teaches us values.\n'
    'Flow chart: 1. Enriches us with knowledge → 2 → 3 → 4 → 5 → 6';
const String q3Stem =
    'Complete the sentences with suitable words/phrases given '
    'in the box.\n'
    'Box: let alone; have to; it; was born; as soon as; there; '
    "what's....like; what does....look like; had better; would rather\n"
    '(a) You — not touch the crocodile.\n'
    '(b) She has never boiled an egg, — prepared a meal.\n'
    '(j) — the journey —? It was enjoyable.';
const String clozeStem = 'Read the following text and fill in the blanks with '
    'suitable words from the box. There are more words than '
    'necessary. Make any grammatical change if necessary.\n'
    'Box: scarce, educate, value, go, bring, study, waste, '
    'married, decide, work, be, that, who, worry\n'
    '(a) — is about to finish school but she has no hopes of '
    '(b) — on to college.';
const String q11Stem = 'Read the passage and then write the synonym or antonym '
    'of the words as directed below.\n'
    'There can be no progress without efforts. Life loses its '
    'interest if there is no struggle.\n'
    '(a) progress (synonym); (b) efforts (synonym); '
    '(c) struggle (Antonym); (d) dull (ant); (e) win (antonym)';

Question q(String id, String stem, String chapter, String subject) => Question(
    id: id,
    classNo: 11,
    division: '',
    subject: subject,
    chapter: chapter,
    type: 'short',
    stem: stem,
    options: const <String>[],
    answer: '(a) had better; (b) let alone',
    board: 'ঢাকা',
    year: '2025',
    source: 'board');

List<PaperBlock> blocksOf(List<Question> qs) =>
    paperFlowPaginate(qs, PaperFormat(), withAnswers: true)
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();

void main() {
  test('marker bp', () {
    expect(kBuildMarker, 'build 2026.12.27-bs');
  });

  test('HSC pattern: no Matching/Substitution, table slots whole', () {
    for (final String subject in <String>[
      'English 1st Paper',
      'English 2nd Paper'
    ]) {
      final List<EnglishPatternSlot> slots = englishPatternSlots(11, subject);
      expect(
          slots.any((EnglishPatternSlot s) =>
              s.label.toLowerCase().contains('matching') ||
              s.label.toLowerCase().contains('substitution')),
          isFalse,
          reason: subject);
      expect(
          slots.fold<double>(
              0, (double a, EnglishPatternSlot s) => a + s.marks),
          100,
          reason: subject);
    }
    final EnglishPatternSlot flow = englishPatternSlots(11, 'English 1st Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q2');
    expect(flow.marks, 10);
    expect(flow.wholeTable, isTrue);
    final EnglishPatternSlot cloze =
        englishPatternSlots(11, 'English 1st Paper')
            .firstWhere((EnglishPatternSlot s) => s.q == 'Q4');
    expect(cloze.marks, 5);
    expect(cloze.wholeTable, isTrue);
    final EnglishPatternSlot q3 = englishPatternSlots(11, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q3');
    expect(q3.marks, 5);
    expect(q3.wholeTable, isTrue);
    expect(q3.instruction,
        'Complete the sentences with suitable words/phrases given in the box.');
    final EnglishPatternSlot q11 = englishPatternSlots(11, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q11');
    expect(q11.marks, 5);
    expect(q11.wholeTable, isTrue);
    // SSC regress নয়: Matching Q6 (5) + Substitution Q2 (5) অক্ষত।
    final EnglishPatternSlot sscMatch =
        englishPatternSlots(9, 'English 1st Paper')
            .firstWhere((EnglishPatternSlot s) => s.q == 'Q6');
    expect(sscMatch.label, contains('Matching'));
    expect(sscMatch.marks, 5);
    expect(sscMatch.wholeTable, isTrue);
    final EnglishPatternSlot sscSub =
        englishPatternSlots(9, 'English 2nd Paper')
            .firstWhere((EnglishPatternSlot s) => s.q == 'Q2');
    expect(sscSub.label, contains('Substitution'));
    expect(sscSub.marks, 5);
    expect(sscSub.wholeTable, isTrue);
  });

  test('Q3 semicolon phrase box parses as table, phrases intact', () {
    final ClozeBox? box = parseClozeBox(q3Stem);
    expect(box, isNotNull);
    expect(box!.words.length, 10);
    expect(box.words.first, 'let alone');
    expect(box.words, contains("what's....like"));
    expect(box.words.last, 'would rather');
    expect(box.after, startsWith('(a) You'));
    expect(clozeBoxColumns(360, box.words), 2);
    expect(canonicalChapterInstruction(q3Chapter),
        'Complete the sentences with suitable words/phrases given in the box.');
    expect(practiceInstructionFor(q3Chapter, <Question>[]),
        canonicalChapterInstruction(q3Chapter));
    final String s = normalizeEnglishStem(
        '3. Complete the sentences with suitable phrases/words '
        'given in the box: 0.5×10=5 [Dhaka Board-2025]\n'
        'Box: let alone; have to; it; was born; as soon as\n'
        '(a) You — not touch it. (b) She — boiled an egg.',
        subject: 'English 2nd Paper',
        chapter: q3Chapter);
    expect(s, isNot(contains('0.5')));
    expect(s, isNot(contains('Dhaka Board')));
    expect(s, contains('Box: let alone; have to'));
    expect(s, contains('\n(b) She'));
  });

  test('Q4 cloze comma box without Text: parses, bracket box intact', () {
    final ClozeBox? box = parseClozeBox(clozeStem);
    expect(box, isNotNull);
    expect(box!.words.length, 14);
    expect(box.words.first, 'scarce');
    expect(box.after, startsWith('(a)'));
    final ClozeBox? bracket =
        parseClozeBox('Fill in the gaps using suitable words from the box.\n'
            '[prosper | be | so | help | idealism | hence | immortal | '
            'positive | country | welfare | materialism | quality]\n'
            'Good citizens are (a) — people.');
    expect(bracket?.words.length, 12);
  });

  test('Q2 flow chart boxes parse, topic never split away', () {
    final FlowChartBoxes? flow = parseFlowChartBoxes(flowStem);
    expect(flow, isNotNull);
    expect(flow!.boxes.length, 6);
    expect(flow.boxes.first, '1. Enriches us with knowledge');
    expect(flow.boxes.last, '6');
    expect(flow.before, contains('functions of education'));
    expect(splitQuestionInstruction(flowStem), isNull);
    final String s = normalizeEnglishStem('2. $flowStem [Dhaka Board-2025]',
        subject: 'English 1st Paper', chapter: flowChapter);
    expect(s, isNot(contains('Dhaka Board')));
    expect(s, contains('functions of education'));
    expect(parseFlowChartBoxes(s)?.boxes.length, 6);
    expect(practiceInstructionFor(flowChapter, <Question>[]),
        contains('flow chart'));
  });

  test('Q11 synonym list lines, numbering exact, syn/ant expanded', () {
    final String s = normalizeEnglishStem(q11Stem,
        subject: 'English 2nd Paper', chapter: q11Chapter);
    expect(s, contains('\n(a) progress (synonym)'));
    expect(s, contains('\n(b) efforts (synonym)'));
    expect(s, contains('\n(c) struggle (antonym)'));
    expect(s, contains('\n(d) dull (antonym)'));
    expect(s, isNot(contains(';')));
    expect(s, contains('There can be no progress'));
    expect(canonicalChapterInstruction(q11Chapter),
        contains('synonym or antonym'));
  });

  test('paper: heading marks+board once, whole, no split of tables', () {
    final List<PaperBlock> blocks = blocksOf(<Question>[
      q('f1', flowStem, flowChapter, 'English 1st Paper'),
      q('f1b', flowStem, flowChapter, 'English 1st Paper'),
    ]);
    final List<PaperBlock> mains =
        blocks.where((PaperBlock b) => b.kind == 'main').toList();
    expect(mains.length, 1);
    expect(mains.single.text, contains('functions of education'));
    expect(mains.single.text, contains('Flow chart: 1.'));
    expect(paperSplitBlock(mains.single, 60, PaperFormat()), isNull);

    final List<PaperBlock> q3Blocks =
        blocksOf(<Question>[q('q3', q3Stem, q3Chapter, 'English 2nd Paper')]);
    final PaperBlock head = q3Blocks.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Complete the sentences'));
    expect(head.marks, '0.5×10=5');
    expect(head.boardTag, contains('2025'));
    final PaperBlock main =
        q3Blocks.firstWhere((PaperBlock b) => b.kind == 'main');
    expect(main.text, contains('Box: let alone'));
    expect(main.hideBoardTag, isTrue);
    expect(paperSplitBlock(main, 60, PaperFormat()), isNull);
  });

  test('sample: Box semicolon table + flow arrow boxes', () {
    final List<SampleBlock> blocks = parseSampleBlocks(
        '3. Complete the sentences with suitable words/phrases '
        'given in the box. 0.5×10=5\n'
        'Box: let alone; have to; was born; as soon as; '
        "what's....like; would rather\n"
        '(a) You — not touch it.');
    expect(
        blocks.any((SampleBlock b) =>
            b.rows != null &&
            b.rows!.expand((List<String> r) => r).contains('let alone')),
        isTrue);
    final List<SampleBlock> flowBlocks = parseSampleBlocks(
        'Flow chart: 1. Enriches us with knowledge → 2 → 3 → 4 → 5 → 6');
    expect(
        flowBlocks.any((SampleBlock b) =>
            b.rows != null &&
            b.rows!.expand((List<String> r) => r).contains('6') &&
            b.rows!
                .expand((List<String> r) => r)
                .any((String c) => c.contains('Enriches'))),
        isTrue);
  });

  testWidgets('widget: phrase box + flow boxes are tables',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SizedBox(width: 360, child: MathText(q3Stem))))));
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('let alone'), findsOneWidget);
    expect(find.textContaining('Box:', findRichText: true), findsNothing);

    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SizedBox(width: 360, child: MathText(flowStem))))));
    expect(find.byType(Table), findsOneWidget);
    expect(find.textContaining('Enriches us with knowledge'), findsOneWidget);
    expect(find.textContaining('functions of education', findRichText: true),
        findsWidgets);
  });
}
