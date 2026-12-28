import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

// SSC English 2nd board preview (akter, 2026-12-27-br,
// Dhaka Board 2026): Part A Grammar 60 + Part B
// Composition 40 = 100, Subject Code 108, Q6 suffix
// 1×5=5 (a)-(e), box 5×2, substitution merged cell।
Question q(String id, String chapter, String stem) => Question(
      id: id,
      classNo: 9,
      division: '',
      subject: 'English 2nd Paper',
      chapter: chapter,
      type: 'short',
      stem: stem,
      options: const <String>[],
      answer: 'A',
      source: 'board',
      board: 'ঢাকা',
      year: '2026',
    );

void main() {
  test('marker -bu, slot section/marks/instruction board হুবহু', () {
    expect(kBuildMarker, 'build 2026.12.28-bx');
    final slots = englishPatternSlots(9, 'English 2nd Paper');
    expect(slots.map((s) => s.q).toList(), <String>[
      'Q1', 'Q2', 'Q3', 'Q4', 'Q5', 'Q6',
      'Q7', 'Q8', 'Q9', 'Q10', 'Q11', 'Q12'
    ]);
    final byQ = {for (final s in slots) s.q: s};
    expect(byQ['Q1']!.marksText, '1×10=10');
    expect(byQ['Q1']!.instruction, contains('use one word more than once'));
    expect(byQ['Q2']!.marksText, '1×5=5');
    expect(byQ['Q3']!.marksText, '1×10=10');
    expect(byQ['Q3']!.instruction, contains('right forms of the verbs'));
    expect(byQ['Q4']!.marksText, '1×10=10');
    expect(byQ['Q4']!.instruction, contains('given in the brackets'));
    expect(byQ['Q5']!.instruction, contains('these statements'));
    expect(byQ['Q6']!.marksText, '1×5=5');
    expect(byQ['Q6']!.instruction, contains('or the both'));
    expect(byQ['Q7']!.marksText, '1×5=5');
    expect(byQ['Q8']!.marksText, '1×5=5');
    expect(byQ['Q9']!.marks, 5);
    expect(byQ['Q9']!.marksText, '5');
    expect(byQ['Q10']!.marks, 10);
    expect(byQ['Q11']!.marks, 10);
    expect(byQ['Q12']!.marks, 20);
    for (int i = 1; i <= 9; i++) {
      expect(byQ['Q$i']!.section, 'Part A—Grammar', reason: 'Q$i');
    }
    for (int i = 10; i <= 12; i++) {
      expect(byQ['Q$i']!.section, 'Part B—Composition', reason: 'Q$i');
    }
    final partA = slots
        .where((s) => s.section.startsWith('Part A'))
        .fold<double>(0, (a, s) => a + s.marks);
    final partB = slots
        .where((s) => s.section.startsWith('Part B'))
        .fold<double>(0, (a, s) => a + s.marks);
    expect(partA, 60);
    expect(partB, 40);
    expect(partA + partB, 100);
    // Sample marks একই root pattern।
    final sample = englishSampleMarks(9, '2nd');
    expect(sample.fold<int>(0, (a, r) => a + r.marks), 100);
    expect(sample[5].item, contains('1×5'));
    expect(sample[8].item, isNot(contains('0.5')));
    expect(sample.first.section, 'Part A—Grammar');
    expect(sample.last.section, 'Part B—Composition');
    // HOLD old-pattern slot পাবে না।
    expect(
        englishPatternSlotFor(
            classNo: 9,
            subject: 'English 2nd Paper',
            chapter: 'HOLD — Old Pattern Suffix Prefix'),
        isNull);
  });

  test('box 5×2 / 3×3, paragraph lead, stem marks strip', () {
    expect(clozeBoxColumns(360, List<String>.filled(10, 'word')), 5);
    expect(clozeBoxColumns(360, List<String>.filled(9, 'word')), 3);
    expect(
        normalizeEnglishStem(
            'Load-Shedding has become a part of our life. '
            'Write a paragraph on "Load Shedding".',
            subject: 'English 2nd Paper',
            chapter: 'Paragraph'),
        'Load-Shedding has become a part of our life. '
        'Write a paragraph on "Load Shedding".');
    final String cloze = normalizeEnglishStem(
        'Fill in the blanks with the words from the box. 0.5×10=5\n'
        '| a | b | c | d | e |\n| f | g | h | i | j |\n'
        'Text (a) — more (b) — text.',
        subject: 'English 2nd Paper',
        chapter: 'Cloze Test with Clues');
    expect(cloze, isNot(contains('0.5×10')));
  });

  testWidgets('full standard paper Q1-Q12, total 100, header 108',
      (tester) async {
    final List<Question> paper = <Question>[
      q('q1', 'Cloze Test with Clues',
          'Fill in the blanks with the words from the box. You may need '
          'to change the forms of some of the words. 0.5×10=5\n'
          '| special | to | a | the | exchange |\n'
          '| alone | feeling | suit | any | in |\n'
          'Loneliness means staying alone without (a) — company. '
          'Man is (b) — social being. He cannot live (c) —.'),
      q('q2', 'Substitution Table',
          'Make five sentences using parts of sentences from each '
          'column of the table below :\n'
          "Column 1: Man's dignity; Man; He\n"
          'Column 2: be; depends; should\n'
          'Column 3: to work for others.; upon his words.; '
          'a rational being on earth.; not be proud if he is of blue '
          'blood.; be ready to help any class of man.'),
      q('q3', 'Right Form of Verbs',
          'Complete the following text with right forms of the verbs '
          'given in the box :\n'
          '| report | learn | replace | earn | come |\n'
          '| control | manipulate | paralyze | take | gallop |\n'
          'Price of essentials directly (a) — the life of people.'),
      q('q4', 'Changing Sentences',
          'Change the following sentences according to directions '
          'given in the brackets :\n'
          '(a) Success is the result of hard work. '
          '(Make Interrogative sentence)\n'
          '(b) Everyone wants success. (Make Negative sentence)'),
      q('q5', 'Tag Questions',
          'Make tag questions of these statements :\n'
          '(a) Life is very uncertain on earth ——?\n'
          '(b) Nobody knows when death comes ——?'),
      q('q6', 'Suffixes and Prefixes',
          'Complete the text adding suffixes, prefixes or the both '
          'to the root words given in the parenthesis :\n'
          'The true aim of education is the (a) — (harmony) — '
          'development of body, soul and mind. But (b) — (book) — '
          'knowledge is (c) — (sufficient) — in this regard. '
          'Without (d) — (curricular) — activities like debate, '
          '(e) — (public) — of magazine, education remains incomplete.'),
      q('q7', 'Preposition',
          'Fill in the gaps with appropriate prepositions :\n'
          'The Olympic Games were named (a) — the town of Olympia '
          'in Greece. It was (b) — Olympia where the games were '
          'first held.'),
      q('q8', 'Connectors',
          'Complete the passage using suitable connectors :\n'
          'Computer virus is a terror. (a) — it is not biological, '
          'it disturbs the operation of a computer.'),
      q('q9', 'Punctuation and Capitalization',
          'Use capitals and punctuation marks where necessary in '
          'the following text :\n'
          'the man said to mohsin my family have been starving.'),
      q('q10', 'Paragraph',
          'Load-Shedding has become a part of our life. '
          'Write a paragraph on "Load Shedding".'),
      q('q11', 'Formal Letter',
          'Suppose, you are Shamim, a student of class ten. '
          'Now write an application to your Headmaster for a seat '
          'in your school hostel.'),
      q('q12', 'Composition',
          'Write a composition about "Population Problem of Bangladesh".'),
    ];
    expect(paperTotalMarks(paper), 100);
    final pages = paperFlowPaginate(paper, PaperFormat(),
        headerHeight: paperHeaderHeight(paperHeaderDefaults(paper)));
    final blocks = pages.expand((p) => p).expand((c) => c).toList();
    final headings =
        blocks.where((b) => b.kind == 'heading').toList();
    expect(headings.first.text, 'Part A—Grammar');
    expect(headings.first.marks, 'Marks—60');
    expect(
        headings.any((b) =>
            b.text == 'Part B—Composition' && b.marks == 'Marks—40'),
        isTrue);
    final mains = headings
        .where((b) => RegExp(r'^\d+\.').hasMatch(b.text))
        .toList();
    expect(mains.map((b) => b.text.split('.').first).toList(),
        <String>['1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12']);
    expect(mains.map((b) => b.marks).toList(), <String>[
      '1×10=10', '1×5=5', '1×10=10', '1×10=10', '1×5=5', '1×5=5',
      '1×5=5', '1×5=5', '5', '10', '10', '20'
    ]);
    // Q4 instruction একবারই (heading-এ), main-এ আবার নয়।
    final q4main = blocks
        .where((b) => b.q.id == 'q4' && b.kind == 'main')
        .map((b) => b.text)
        .join('\n');
    expect(q4main, isNot(contains('Change the following sentences')));
    expect(q4main, contains('(a) Success is the result'));
    // Q10 lead + title heading-এ, main duplicate নয়।
    expect(mains[9].text, contains('Load-Shedding has become'));
    expect(mains[9].text, contains('Write a paragraph on'));
    expect(
        blocks.where((b) => b.q.id == 'q10' && b.kind == 'main'), isEmpty);
    // Substitution unequal column parse (merged render-এর data)।
    final sub = parseMatchingColumns(paper[1].stem);
    expect(sub, isNotNull);
    expect(sub!.columns.length, 3);
    // কোনো পুরো ফাঁকা page নয়, heading orphan নয়
    // (শেষ block heading হতে পারবে না)।
    expect(pages.every((p) => p.any((c) => c.isNotEmpty)), isTrue);
    // শেষ block Q12 prompt heading-ই (suppressMain, board রূপ)।
    expect(blocks.last.text, contains('Write a composition about'));
    // Header widget: SECOND PAPER / syllabus / 108 / N.B.
    final h = paperHeaderDefaults(paper);
    expect(isSscEnglishSecondHeader(h), isTrue);
    expect(isSscEnglishFirstHeader(h), isFalse);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 700, child: paperHeaderWidget(h)),
      ),
    ));
    expect(find.text('ENGLISH'), findsOneWidget);
    expect(find.text('SECOND PAPER'), findsOneWidget);
    expect(find.text('[According to the Syllabus of 2026]'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.textContaining('right margin indicate full marks'),
        findsOneWidget);
  });
}
