import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// HSC English 2nd Q5 Right Form of Verbs (akter,
// 2026-12-27-bo, SSC -bn-এর ওপরে): sample অনুযায়ী
// 0.5×10=5, পুরো item একটাই select, top verb box
// (pipe-row / Box: pipe / bracket) আসল টেবিলে
// Practice/Make/paper/PDF-এ, board+year heading-এর
// ডানদিকে একবার, SSC Q3 (marks 10) regress নয়।
const String hscChapter =
    'Question No 5: Filling in the Gaps by Using Right Form of Verbs';
const String passage = 'In this world truth (a) — (reign) over falsehood. '
    'Those who are in the habit of (b) — (speak) the truth '
    '(c) — (respect) everywhere. But those who tell lies '
    '(d) — (shine) in life. Great men used to (e) — (preach) '
    'truth. (f) — (be) truthful is essential. It (g) — (hold) '
    'the highest value in (h) — (make) society better. This '
    'quality (i) — (consider) essential. A truthful man is a '
    '(j) — (trust) person. Trust (k) — (build) confidence. '
    'Confidence makes us (l) — (feel) better. When we start '
    '(m) — (get) comfortable, we prosper. So we should try '
    '(n) — (stay) away from lies.';
const String stem = '5. Read the text and fill in the gaps with the correct '
    'form of verbs as per subject and context. 0.5×10=5 '
    '[Dhaka Board-2025]\n$passage';
// আসল HSC guide রূপ: Box: verb | verb | … এক লাইনে।
const String boxStem = 'Fill in the gaps with the correct form of verbs '
    'from the box as per subject and context: 0.5×10=5\n'
    'Box: reign | speak | respect | shine | preach | be | hold | '
    'make | consider | trust\n'
    '$passage';
// আসল HSC guide রূপ ২: a.–e. বাক্য, প্রতি বাক্যে board tag।
const String sentenceStem =
    'Rewrite the following sentences using the right forms of '
    'verbs given in the brackets. 0.5×10=5\n'
    'a. In this world truth — (reign) over falsehood. [DB-2025]\n'
    'b. Those who speak the truth — (respect) everywhere. [DB-2025]\n'
    'c. But those who tell lies — (shine) in life. [DB-2025]\n'
    'd. Professor Yunus — (visit) a poor village. [MB-2025]\n'
    'e. He — (meet) a poor woman there. [MB-2025]';
const String answer = '(a) reigns; (b) speaking; (c) are respected; '
    '(d) cannot shine; (e) preach; (f) Being; (g) holds; '
    '(h) making; (i) is considered; (j) trusted; (k) builds; '
    '(l) feel; (m) getting; (n) to stay.';

Question q(String id, String s,
        {String chapter = hscChapter, int classNo = 11}) =>
    Question(
        id: id,
        classNo: classNo,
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
  test('marker bo', () {
    expect(kBuildMarker, 'build 2026.12.27-bs');
  });

  test('HSC Q5 slot: sample marks 5, whole item, total 100', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(11, 'English 2nd Paper');
    final EnglishPatternSlot q5 =
        slots.firstWhere((EnglishPatternSlot s) => s.q == 'Q5');
    expect(q5.label, contains('Right Form'));
    expect(q5.marks, 5);
    expect(q5.count, 1);
    expect(q5.wholeTable, isTrue);
    expect(
        q5.instruction,
        'Read the text and fill in the gaps with the correct '
        'form of verbs as per subject and context.');
    expect(
        slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks),
        100);
    final EnglishTopic topic = englishSectionsFor(11, 'English 2nd Paper')
        .expand((EnglishSection s) => s.topics)
        .firstWhere((EnglishTopic t) => t.title.contains('Right Form'));
    expect(topic.marks, '0.5×10=5');
    expect(topic.chapterFilter, hscChapter);
    final SampleMarkRow row = englishSampleMarks(11, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '5');
    expect(row.marks, 5);
    expect(row.item, contains('0.5×10'));
    expect(
        englishSampleMarks(11, '2nd')
            .fold<int>(0, (int a, SampleMarkRow r) => a + r.marks),
        100);
    // SSC Q3 regress নয়: marks 10, whole item।
    final EnglishPatternSlot ssc = englishPatternSlots(9, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q3');
    expect(ssc.marks, 10);
    expect(ssc.wholeTable, isTrue);
    expect(ssc.instruction, contains('right forms of the verbs given in the box'));
  });

  test('chapter variants map to HSC Q5, topic resolves stored chapter', () {
    for (final String chapter in <String>[
      hscChapter,
      'Right Form of Verbs',
      'Q5 Right Form of Verbs',
      'Q5 · Right Form of Verbs [5]',
      'Filling in the Gaps by Using Right Form of Verbs',
    ]) {
      final EnglishPatternSlot? slot = englishPatternSlotFor(
          classNo: 11,
          subject: 'English 2nd Paper',
          chapter: chapter,
          stem: stem);
      expect(slot?.q, 'Q5', reason: chapter);
      expect(slot?.marks, 5, reason: chapter);
      expect(slot?.wholeTable, isTrue, reason: chapter);
    }
    final EnglishTopic topic = englishSectionsFor(11, 'English 2nd Paper')
        .expand((EnglishSection s) => s.topics)
        .firstWhere((EnglishTopic t) => t.title.contains('Right Form'));
    expect(resolveEnglishTopicChapter(topic, <String>[hscChapter]), hscChapter);
    expect(
        canonicalChapterInstruction(hscChapter),
        englishPatternSlots(11, 'English 2nd Paper')
            .firstWhere((EnglishPatternSlot s) => s.q == 'Q5')
            .instruction);
    expect(practiceInstructionFor(hscChapter, <Question>[q('x', stem)]),
        canonicalChapterInstruction(hscChapter));
  });

  test('normalize: no source no/marks/board dup, passage intact', () {
    final String s = normalizeEnglishStem(stem,
        subject: 'English 2nd Paper', chapter: hscChapter);
    expect(s, isNot(contains('Board')));
    expect(s, isNot(contains('0.5')));
    expect(s, isNot(startsWith('5.')));
    expect(s, contains('(a) — (reign)'));
    expect(s, contains('(n) — (stay)'));
    final QuestionInstruction? split = splitQuestionInstruction(s);
    expect(split, isNotNull);
    expect(split!.body, startsWith('In this world truth'));
    expect(split.body, contains('(n) — (stay)'));
    // Box রূপ: split body box দিয়েই শুরু, box অক্ষত।
    final QuestionInstruction? boxSplit = splitQuestionInstruction(
        normalizeEnglishStem(boxStem,
            subject: 'English 2nd Paper', chapter: hscChapter));
    expect(boxSplit, isNotNull);
    expect(boxSplit!.body, contains('Box: reign | speak'));
    expect(boxSplit.body, contains('(n) — (stay)'));
    expect(boxSplit.instruction, isNot(contains('0.5')));
  });

  test('normalize sentence form: per-sentence board tags gone', () {
    final String s = normalizeEnglishStem(sentenceStem,
        subject: 'English 2nd Paper', chapter: hscChapter);
    expect(s, isNot(contains('[DB-2025]')));
    expect(s, isNot(contains('[MB-2025]')));
    expect(s, isNot(contains('0.5')));
    expect(s, contains('a. In this world truth — (reign)'));
    expect(s, contains('e. He — (meet)'));
    final QuestionInstruction? split = splitQuestionInstruction(s);
    expect(split, isNotNull);
    expect(split!.body, startsWith('a. In this world'));
    expect(split.body, isNot(contains('DB-2025')));
  });

  test('top verb box: Box: pipe + pipe-row + bracket all parse', () {
    final ClozeBox? box = parseClozeBox(boxStem);
    expect(box, isNotNull);
    expect(box!.words.length, 10);
    expect(box.words.first, 'reign');
    expect(box.words.last, 'trust');
    expect(box.after, startsWith('In this world truth'));
    expect(box.after, contains('(n) — (stay)'));
    // split body (Practice/Make/paper main) থেকেও box টেবিল।
    final String body = splitQuestionInstruction(normalizeEnglishStem(boxStem,
            subject: 'English 2nd Paper', chapter: hscChapter))!
        .body;
    expect(parseClozeBox(body)?.words.length, 10);
    // Pipe-row রূপ।
    const String pipeStem = 'Read the text and fill in the gaps with the '
        'correct form of verbs.\n'
        '| reign | speak | respect | shine | preach |\n'
        '| be | hold | make | consider | trust |\n'
        '$passage';
    expect(parseClozeBox(pipeStem)?.words.length, 10);
    // Bracket pipe রূপ।
    const String bracketStem = 'Fill in the gaps with the correct form of '
        'verbs from the box.\n'
        '[reign | speak | respect | shine | preach | be | hold | '
        'make | consider | trust]\n'
        '$passage';
    expect(parseClozeBox(bracketStem)?.words.length, 10);
    // Gap passage rearrange-এর মতো লাইন ভাঙবে না (a)–(n)।
    expect(formatCqStem(passage), passage);
  });

  test('paper: heading marks 5 + board once, whole, dedupe, answer', () {
    final List<PaperBlock> blocks =
        blocksOf(<Question>[q('a', stem), q('a2', stem)], withAnswers: true);
    final PaperBlock head = blocks.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Read the text'));
    expect(head.marks, '0.5×10=5');
    expect(head.boardTag, contains('2025'));
    final List<PaperBlock> mains =
        blocks.where((PaperBlock b) => b.kind == 'main').toList();
    expect(mains.length, 1);
    expect(mains.single.text, startsWith('In this world truth'));
    expect(mains.single.text, contains('(n) — (stay)'));
    expect(mains.single.text, isNot(contains('Read the text')));
    expect(mains.single.text, isNot(contains('0.5')));
    expect(mains.single.text, isNot(contains('Board')));
    expect(mains.single.groupKey, isNotEmpty);
    expect(mains.single.hideBoardTag, isTrue);
    final List<PaperBlock> answers =
        blocks.where((PaperBlock b) => b.kind == 'answer').toList();
    // উত্তর column-এ ভাঙতে পারে, কিন্তু একই group-এ পুরোটাই।
    expect(answers, isNotEmpty);
    expect(answers.every((PaperBlock b) => b.groupKey == mains.single.groupKey),
        isTrue);
    final String allAnswers = answers.map((PaperBlock b) => b.text).join(' ');
    expect(allAnswers, contains('(a) reigns'));
    expect(allAnswers, contains('(n) to stay'));
  });

  test('paper box stem: box stays in main, never word-split', () {
    final List<PaperBlock> blocks = blocksOf(<Question>[q('b', boxStem)]);
    final PaperBlock head = blocks.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Read the text'));
    expect(head.marks, '0.5×10=5');
    expect(head.boardTag, contains('2025'));
    final PaperBlock main =
        blocks.firstWhere((PaperBlock b) => b.kind == 'main');
    expect(main.text, contains('Box: reign | speak'));
    expect(main.text, contains('(n) — (stay)'));
    expect(main.hideBoardTag, isTrue);
    expect(paperSplitBlock(main, 40, PaperFormat()), isNull);
  });

  test('paper sentence form: heading once, no per-sentence tags', () {
    final List<PaperBlock> blocks = blocksOf(<Question>[q('c', sentenceStem)]);
    final PaperBlock head = blocks.firstWhere((PaperBlock b) =>
        b.kind == 'heading' && b.text.contains('Read the text'));
    expect(head.marks, '0.5×10=5');
    expect(head.boardTag, contains('2025'));
    final PaperBlock main =
        blocks.firstWhere((PaperBlock b) => b.kind == 'main');
    expect(main.text, startsWith('a. In this world'));
    expect(main.text, contains('e. He — (meet)'));
    expect(main.text, isNot(contains('DB-2025')));
    expect(main.text, isNot(contains('MB-2025')));
    expect(main.text, isNot(contains('Rewrite')));
  });

  test('paper split never cuts between gap marker and verb (a)-(n)', () {
    final PaperBlock main = blocksOf(<Question>[q('a', stem)])
        .firstWhere((PaperBlock b) => b.kind == 'main');
    for (final double h in <double>[40, 60, 80, 100, 130, 170]) {
      final (PaperBlock, PaperBlock)? split =
          paperSplitBlock(main, h, PaperFormat());
      if (split == null) continue;
      expect(split.$1.text.trim(), isNot(matches(RegExp(r'\([a-n]\)$'))),
          reason: 'h=$h head=${split.$1.text}');
      expect(split.$2.text.trim(), isNot(startsWith('—')),
          reason: 'h=$h tail=${split.$2.text}');
    }
  });

  test('sample: Q5 instruction marks right, Box: table, passage intact', () {
    final List<SampleBlock> blocks = parseSampleBlocks(
        '5. Read the text and fill in the gaps with the correct '
        'form of verbs as per subject and context. 0.5×10=5\n'
        'Box: reign | speak | respect | shine | preach | be | '
        'hold | make | consider | trust\n'
        '$passage');
    final SampleBlock head =
        blocks.firstWhere((SampleBlock b) => b.text.contains('Read the text'));
    expect(head.marks, contains('5'));
    expect(
        blocks.any((SampleBlock b) =>
            b.rows != null &&
            b.rows!.expand((List<String> r) => r).contains('reign') &&
            !b.rows!
                .expand((List<String> r) => r)
                .any((String c) => c.toLowerCase().contains('box:'))),
        isTrue);
    expect(blocks.any((SampleBlock b) => b.text.contains('(a) — (reign)')),
        isTrue);
    expect(
        blocks.any((SampleBlock b) => b.text.contains('| reign |')), isFalse);
  });

  testWidgets('widget: top verb box table + gap passage inline',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SizedBox(width: 360, child: MathText(boxStem))))));
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('reign'), findsOneWidget);
    expect(
        find.textContaining('(a) — (reign)', findRichText: true), findsWidgets);
    expect(find.textContaining('Box:', findRichText: true), findsNothing);
  });
}
