import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q3 Right Form of Verbs (akter,
// 2026-12-27-be): Q1 clue box / Q2 substitution-এর মতোই
// পুরো passage এক item, heading-এ marks 5 একবার,
// board+year heading-এর ডানদিকে একবার, top box থাকলে
// আসল টেবিল, (a) — (verb) gap passage-এর ভেতরে হুবহু
// (rearrange-এর মতো লাইন ভেঙে নয়), উত্তর পুরোটা।
const String passage = 'Health is wealth. A healthy man (a) — (be) happy. '
    'He (b) — (can) work hard. He (c) — (not suffer) from '
    'diseases. But an unhealthy man (d) — (lead) a miserable '
    'life. He (e) — (suffer) from various diseases. He '
    '(f) — (not enjoy) life. So we should (g) — (follow) '
    'the rules of health. We (h) — (take) regular exercise. '
    'We (i) — (eat) a balanced diet. We (j) — (keep) our '
    'body fit.';
const String stem = '3. Read the text and fill in the gaps with the correct '
    'form of verbs as per subject and context. 0.5×10=5 '
    '[Dhaka Board-2025]\n$passage';
const String boxStem = 'Read the text and fill in the gaps with the correct '
    'form of verbs. 0.5×10=5\n'
    '| be | can | suffer | lead | enjoy |\n'
    '| follow | take | eat | keep | work |\n'
    '$passage';
const String answer = '(a) is; (b) can; (c) does not suffer; (d) leads; '
    '(e) suffers; (f) cannot enjoy; (g) follow; (h) should '
    'take; (i) should eat; (j) should keep.';

Question q(String id, String s, {String chapter = 'Right Form of Verbs'}) =>
    Question(
        id: id,
        classNo: 9,
        division: '',
        subject: 'English 2nd Paper',
        chapter: chapter,
        type: 'short',
        stem: s,
        options: const <String>[],
        answer: answer,
        board: 'ঢাকা',
        year: '2025',
        source: 'board');

List<PaperBlock> blocksOf(List<Question> qs, {bool withAnswers = false}) =>
    paperFlowPaginate(qs, PaperFormat(), withAnswers: withAnswers)
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();

void main() {
  test('marker be', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });

  test('Q3 slot: marks 5, whole item, canonical instruction', () {
    final EnglishPatternSlot q3 = englishPatternSlots(9, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q3');
    expect(q3.marks, 10);
    expect(q3.count, 1);
    expect(q3.wholeTable, isTrue);
    expect(
        q3.instruction,
        'Read the text and fill in the gaps with the correct '
        'form of verbs as per subject and context.');
    final EnglishTopic topic = englishSectionsFor(9, 'English 2nd Paper')
        .expand((EnglishSection s) => s.topics)
        .firstWhere((EnglishTopic t) => t.title.contains('Right Form'));
    expect(topic.marks, 'Q3 · 10');
    final SampleMarkRow row = englishSampleMarks(9, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '3');
    expect(row.marks, 10);
    expect(row.item, contains('1×10'));
    // Class 6–8 Q3 আর HSC Q5-ও whole item, marks আগের মতোই।
    expect(
        englishPatternSlots(8, 'English 2nd Paper')
            .firstWhere((EnglishPatternSlot s) => s.q == 'Q3')
            .wholeTable,
        isTrue);
    final EnglishPatternSlot hsc = englishPatternSlots(11, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q5');
    expect(hsc.marks, 5);
    expect(hsc.wholeTable, isTrue);
    expect(hsc.instruction, q3.instruction);
  });

  test('chapter name variants map to Q3 slot', () {
    for (final String chapter in <String>[
      'Right Form of Verbs',
      'Right Form of Verb',
      'Right Forms of Verbs',
      'Correct Form of Verbs',
      'Use of Right Form of Verbs',
      'Filling in the Gaps by Using Right Form of Verbs',
      'Q3 · Right Forms of Verbs',
      'Right Form of Verbs (Q.3)',
    ]) {
      final EnglishPatternSlot? slot = englishPatternSlotFor(
          classNo: 9,
          subject: 'English 2nd Paper',
          chapter: chapter,
          stem: stem);
      expect(slot?.q, 'Q3', reason: chapter);
      expect(slot?.marks, 10, reason: chapter);
    }
    // Topic tap: DB-তে variant নাম থাকলেও সেটাই resolve হবে।
    final EnglishTopic topic = englishSectionsFor(9, 'English 2nd Paper')
        .expand((EnglishSection s) => s.topics)
        .firstWhere((EnglishTopic t) => t.title.contains('Right Form'));
    expect(
        resolveEnglishTopicChapter(
            topic, <String>['Changing Sentences', 'Right Forms of Verbs']),
        'Right Forms of Verbs');
  });

  test('normalize + split + practice header: no board/marks dup', () {
    final String s = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper', chapter: 'Right Forms of Verbs');
    expect(s, isNot(contains('Board')));
    expect(s, isNot(contains('0.5')));
    expect(s, contains('(a) — (be) happy'));
    expect(s, contains('(j) — (keep)'));
    final QuestionInstruction? split = splitQuestionInstruction(s);
    expect(split, isNotNull);
    expect(split!.body, startsWith('Health is wealth.'));
    expect(split.body, contains('(a) — (be)'));
    expect(canonicalChapterInstruction('Right Forms of Verbs'),
        startsWith('Read the text and fill in the gaps'));
    expect(
        practiceInstructionFor('Right Form of Verbs', <Question>[q('x', stem)]),
        canonicalChapterInstruction('Right Form of Verbs'));
    // Box-ওয়ালা stem: split body box দিয়েই শুরু, box অক্ষত।
    final QuestionInstruction? boxSplit = splitQuestionInstruction(
        normalizeEnglishStem(boxStem,
            subject: 'English 2nd Paper', chapter: 'Right Form of Verbs'));
    expect(boxSplit, isNotNull);
    expect(boxSplit!.body, startsWith('| be | can |'));
    expect(boxSplit.body, contains('(j) — (keep)'));
  });

  test('top box is a real box table, gaps stay inline in passage', () {
    final ClozeBox? box = parseClozeBox(boxStem);
    expect(box, isNotNull);
    expect(box!.words.length, 10);
    expect(box.words.first, 'be');
    expect(box.after, startsWith('Health is wealth.'));
    // Gap passage rearrange-এর মতো প্রতি gap-এ লাইন ভাঙবে না।
    expect(formatCqStem(passage), passage);
    expect(
        formatCqStem('I am fond (a) — angling. I go (b) — '
            'angling. I took (c) — rod. A fish (d) — bait. '
            'I pulled (e) — it.'),
        contains('(b) — angling. I took'));
    // আসল rearranging আগের মতোই প্রতি item আলাদা লাইনে।
    final String rearranged =
        formatCqStem('Rearrange the sentences. (a) First sentence here. '
            '(b) Second sentence here. (c) Third sentence here. '
            '(d) Fourth sentence here.');
    expect(rearranged.split('\n').length, 5);
  });

  test('paper: heading marks 5 + board once, whole item, dedupe, answer', () {
    final List<PaperBlock> blocks =
        blocksOf(<Question>[q('a', stem), q('a2', stem)], withAnswers: true);
    final PaperBlock head = blocks.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Read the text'));
    expect(head.marks, '10');
    expect(head.boardTag, contains('2025'));
    final List<PaperBlock> mains =
        blocks.where((PaperBlock b) => b.kind == 'main').toList();
    expect(mains.length, 1);
    expect(mains.single.text, startsWith('Health is wealth.'));
    expect(mains.single.text, contains('(a) — (be)'));
    expect(mains.single.text, contains('(j) — (keep)'));
    expect(mains.single.text, isNot(contains('Read the text')));
    expect(mains.single.text, isNot(contains('0.5')));
    expect(mains.single.groupKey, isNotEmpty);
    expect(mains.single.hideBoardTag, isTrue);
    final List<PaperBlock> answers =
        blocks.where((PaperBlock b) => b.kind == 'answer').toList();
    expect(answers.length, 1);
    expect(answers.single.text, contains('(a) is'));
    expect(answers.single.text, contains('(j) should keep'));
    // Answer display formatting-এ কোনো gap উত্তর হারাবে না।
    final String shown = formatAnswerSteps('Answer: $answer');
    for (final String part in <String>[
      '(a) is',
      '(c) does not suffer',
      '(j) should keep'
    ]) {
      expect(shown, contains(part));
    }
  });

  test('paper split never cuts between gap marker and verb', () {
    final PaperBlock main = blocksOf(<Question>[q('a', stem)])
        .firstWhere((PaperBlock b) => b.kind == 'main');
    for (final double h in <double>[40, 60, 80, 100, 130]) {
      final (PaperBlock, PaperBlock)? split =
          paperSplitBlock(main, h, PaperFormat());
      if (split == null) continue;
      expect(split.$1.text.trim(), isNot(matches(RegExp(r'\([a-j]\)$'))),
          reason: 'h=$h head=${split.$1.text}');
      expect(split.$2.text.trim(), isNot(startsWith('—')),
          reason: 'h=$h tail=${split.$2.text}');
    }
    // Box+passage whole item শব্দ ধরে ভাঙা যাবে না।
    final PaperBlock boxMain = blocksOf(<Question>[q('b', boxStem)])
        .firstWhere((PaperBlock b) => b.kind == 'main');
    expect(boxMain.text, contains('| be | can |'));
    expect(paperSplitBlock(boxMain, 40, PaperFormat()), isNull);
  });

  test('sample: Q3 instruction marks right, box table, passage intact', () {
    final List<SampleBlock> blocks = parseSampleBlocks(
        '3. Read the text and fill in the gaps with the correct '
        'form of verbs as per subject and context. 0.5×10=5\n'
        '| be | can | suffer | lead | enjoy | follow | take | '
        'eat | keep | work |\n'
        '$passage');
    final SampleBlock head =
        blocks.firstWhere((SampleBlock b) => b.text.contains('Read the text'));
    expect(head.marks, contains('10'));
    expect(
        blocks.any((SampleBlock b) =>
            b.rows != null &&
            b.rows!.expand((List<String> r) => r).contains('be')),
        isTrue);
    expect(
        blocks.any((SampleBlock b) => b.text.contains('(a) — (be)')), isTrue);
    expect(blocks.any((SampleBlock b) => b.text.contains('| be |')), isFalse);
    // 'words from the box' instruction + ছোট passage লাইন:
    // box chunk-এ passage ঢুকে flatten হবে না।
    final List<SampleBlock> boxed =
        parseSampleBlocks('3. Fill in the gaps with the words from the box. '
            'Use the right form of verbs. 0.5×10=5\n'
            '| be | can | suffer | lead | enjoy | follow | take | '
            'eat | keep | work |\n'
            'Health is wealth. A healthy man (a) — (be) happy.');
    expect(
        boxed.any((SampleBlock b) =>
            b.rows != null &&
            b.rows!.expand((List<String> r) => r).contains('be')),
        isTrue);
    expect(boxed.any((SampleBlock b) => b.text.contains('| be |')), isFalse);
    expect(boxed.any((SampleBlock b) => b.text.contains('(a) — (be)')), isTrue);
  });

  testWidgets('widget: top box table + gap passage inline',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SizedBox(width: 360, child: MathText(boxStem))))));
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('be'), findsOneWidget);
    expect(find.textContaining('(a) — (be)', findRichText: true), findsWidgets);
  });
}
