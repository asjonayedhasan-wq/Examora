import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd Q1 Fill gaps with clues (akter,
// 2026-12-27-bc): marks 5 (0.5×10), canonical box
// instruction, clue box pipe/bracket রূপে আসল টেবিল,
// heading+box+passage পুরো এক item, board+year ও marks
// heading-এ একবার ডানদিকে, dedupe। English 1st অপরিবর্তিত।
const String stem9 =
    'Fill in the blanks with the words from the box. You may need to '
    'change the form of some of the words. You may need to use one '
    'word more than once. 0.5×10=5\n'
    '| of | out | anglers | into | on | fortunate | an | the | refresh |\n'
    'I am fond (a) — angling. Whenever I get time, I go (b) — angling. '
    'I took (c) — angling rod, bait, (d) — umbrella, light (e) — and '
    'other things. I threw the hook (f) — the lake. A big fish '
    'devoured (g) — bait. I pulled it (h) —. Other (i) — gathered '
    'round. (j) — I returned home with a happy mood.';

const String stem2x5 =
    'Fill in the blanks with the words from the box. 0.5×10=5\n'
    '| added | brought | later | origin | When |\n'
    '| seeds | chocolate | tree | vanilla | produce |\n'
    'Chocolate comes from the Cacao (a) — that grows near the '
    'equator. (b) — the trees are seen to (c) — pods, farmers '
    'collect the (d) —. Sugar, cinnamon, (e) — and milk are '
    '(f) — to the seeds. The (g) — of chocolate is interesting. '
    'Colombus (h) — beans to Spain. (i) —, people changed '
    '(j) — from liquid to solid.';

Question q(String id, String stem) => Question(
    id: id,
    classNo: 9,
    division: '',
    subject: 'English 2nd Paper',
    chapter: 'Cloze Test with Clues',
    type: 'short',
    stem: stem,
    options: const <String>[],
    answer: '(a) of; (b) out; (c) an; (d) an; (e) refreshment; '
        '(f) into; (g) the; (h) on; (i) anglers; (j) Fortunately.',
    board: 'ঢাকা',
    year: '2025',
    source: 'board');

List<PaperBlock> blocksOf(List<Question> qs) =>
    paperFlowPaginate(qs, PaperFormat())
        .expand((List<List<PaperBlock>> p) => p)
        .expand((List<PaperBlock> c) => c)
        .toList();

void main() {
  test('marker bc', () {
    expect(kBuildMarker, 'build 2026.12.27-bl');
  });

  test('Q1 slot: marks 5, whole item, canonical box instruction', () {
    final EnglishPatternSlot q1 = englishPatternSlots(9, 'English 2nd Paper')
        .firstWhere((EnglishPatternSlot s) => s.q == 'Q1');
    expect(q1.marks, 10);
    expect(q1.count, 1);
    expect(q1.wholeTable, isTrue);
    expect(
        q1.instruction,
        'Fill in the gaps using suitable words from the box. '
        'There are more words than necessary. Make any '
        'grammatical change if necessary.');
    // Topic card-এও Q1 · 5 (Q1 · 10 নয়)।
    final EnglishTopic topic = englishSectionsFor(9, 'English 2nd Paper')
        .expand((EnglishSection s) => s.topics)
        .firstWhere((EnglishTopic t) => t.chapterFilter.contains('Cloze'));
    expect(topic.marks, 'Q1 · 10');
    // Sample marks distribution-এও 0.5×10=5।
    final SampleMarkRow row = englishSampleMarks(9, '2nd')
        .firstWhere((SampleMarkRow r) => r.q == '1');
    expect(row.marks, 10);
    expect(row.item, contains('1×10'));
    // English 1st regression নয়: Q1–Q6 marks আগের মতোই।
    expect(
        englishPatternSlots(9, 'English 1st Paper')
            .take(6)
            .map((EnglishPatternSlot s) => s.marks)
            .toList(),
        <double>[7, 10, 5, 5, 10, 5]);
  });

  test('clue parser: 1-row 9-word and 2x5 pipe box, bracket rows', () {
    final ClozeBox? a = parseClozeBox(stem9);
    expect(a, isNotNull);
    expect(a!.words.length, 9);
    expect(a.words.first, 'of');
    expect(a.after, startsWith('I am fond (a)'));
    final ClozeBox? b = parseClozeBox(stem2x5);
    expect(b, isNotNull);
    expect(b!.words.length, 10);
    expect(b.words.last, 'produce');
    final ClozeBox? c =
        parseClozeBox('Fill in the blanks with the words from the box.\n'
            '[added brought later origin When\n'
            '[seeds chocolate tree vanilla produce]\n'
            'Chocolate comes from the Cacao (a) — tree.');
    expect(c, isNotNull);
    expect(c!.words.length, 10);
    // Substitution pipe টেবিল clue box হয়ে যাবে না।
    expect(
        parseClozeBox('Make five sentences using parts of sentences '
            'from each column of the table below:\n'
            '| The Taj | built | it as a tomb for his wife. |\n'
            '| It | stands | at Agra in India. |'),
        isNull);
  });

  test('normalize + split: no embedded board/marks, box intact', () {
    final String s = normalizeEnglishStem(
        '1. Fill in the blanks with the words from the box. '
        '0.5×10=5 [Dhaka Board-2025]\n'
        '| of | out | anglers | into | on | fortunate | an | the | refresh |\n'
        'I am fond (a) — angling.',
        subject: 'English 2nd Paper',
        chapter: 'Cloze Test with Clues');
    expect(s, isNot(contains('Board')));
    expect(s, isNot(contains('0.5')));
    expect(s, contains('| of | out |'));
    expect(s, contains('(a) — angling'));
    final QuestionInstruction? split = splitQuestionInstruction(stem9);
    expect(split, isNotNull);
    expect(split!.instruction, isNot(contains('0.5')));
    expect(split.body, startsWith('| of |'));
    // Practice header canonical instruction-ই।
    expect(
        practiceInstructionFor(
            'Cloze Test with Clues', <Question>[q('x', stem9)]),
        canonicalChapterInstruction('Cloze Test with Clues'));
    expect(canonicalChapterInstruction('Cloze Test with Clues'),
        startsWith('Fill in the gaps using suitable words from the box.'));
  });

  test('paper: heading marks 5 + board once, whole item, dedupe', () {
    final List<PaperBlock> blocks =
        blocksOf(<Question>[q('a', stem9), q('a2', stem9)]);
    final List<PaperBlock> headings =
        blocks.where((PaperBlock b) => b.kind == 'heading').toList();
    final PaperBlock q1Head = headings
        .firstWhere((PaperBlock b) => b.text.contains('Fill in the gaps'));
    expect(q1Head.marks, '10');
    expect(q1Head.boardTag, contains('2025'));
    // একই stem দুবার select হলেও paper-এ একবারই।
    final List<PaperBlock> mains =
        blocks.where((PaperBlock b) => b.kind == 'main').toList();
    expect(mains.length, 1);
    expect(mains.single.text, contains('| of | out |'));
    expect(mains.single.text, contains('(j) —'));
    expect(mains.single.text, isNot(contains('Fill in the blanks')));
    expect(mains.single.groupKey, isNotEmpty);
    // Box+passage block শব্দ ধরে ভাঙা যাবে না।
    expect(paperSplitBlock(mains.single, 40, PaperFormat()), isNull);
  });
}
