import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/english_sample.dart';
import 'package:examelia/i18n.dart';

Question q(String id, String chapter, String stem,
        {String type = 'short', int classNo = 9}) =>
    Question(
      id: id,
      classNo: classNo,
      division: '',
      subject: 'English 1st Paper',
      chapter: chapter,
      source: 'board',
      type: type,
      stem: stem,
      options: const <String>[],
      board: '',
      year: '',
      institution: '',
      answer: '',
      explanation: '',
    );

void main() {
  test('SSC slots Q1-Q11 total 100, poem/story 7 any five', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(9, 'English 1st Paper');
    expect(slots.map((EnglishPatternSlot s) => s.q).toList(),
        <String>['Q1','Q2','Q3','Q4','Q5','Q6','Q7','Q8','Q9','Q10','Q11']);
    expect(slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks), 100);
    expect(slots[0].count, 7);
    expect(slots[1].count, 5);
    expect(slots[3].wholeTable, isTrue);
    expect(slots[3].count, 1);
    expect(slots[7].count, 7);
    expect(slots[8].count, 7);
    expect(slots[7].instruction, contains('Any five'));
  });

  test('HSC slots total 100, no unseen, Q1 two groups', () {
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(11, 'English 1st Paper');
    expect(slots.fold<double>(0, (double a, EnglishPatternSlot s) => a + s.marks), 100);
    expect(slots.any((EnglishPatternSlot s) => s.passageKind == 'unseen'), isFalse);
    expect(slots.where((EnglishPatternSlot s) => s.q == 'Q1').length, 2);
  });

  test('paragraph sub-questions removed at root', () {
    const String stem = "Write a paragraph on 'Smartphone' by answering "
        'the following questions:\n(a) What is a smartphone?\n(b) How is it used?';
    expect(
        normalizeEnglishStem(stem,
            subject: 'English 1st Paper', chapter: 'Paragraph'),
        "Write a paragraph on 'Smartphone'.");
  });

  test('rearranging items each on own line', () {
    const String stem = '(a) He lost his father. (b) He was fond of music. '
        '(c) He spent his early life in hardship.';
    final String out = normalizeEnglishStem(stem,
        subject: 'English 1st Paper', chapter: 'Rearranging');
    expect(out.split('\n').length, 3);
  });

  test('information transfer whole table one question, clean rows', () {
    final Map<dynamic, dynamic> passage = <dynamic, dynamic>{
      'id': 'p1',
      'kind': 'unseen',
      'passage': 'Salman Khan was born in 1976.',
      'questions': <Map<dynamic, dynamic>>[
        <String, dynamic>{
          'section': 'Q4',
          'stem': 'Salman Khan was born in 1976 — Place/reason: (i) —',
          'answer': 'Barishal',
        },
        <String, dynamic>{
          'section': 'Q4',
          'stem': "Khan's father (ii) — Barishal",
          'answer': 'was from',
        },
      ],
    };
    final Question whole =
        informationTransferWholeQuestion(passage, 9, 'English 1st Paper');
    expect(whole.stem, contains('| (i) |'));
    expect(whole.stem, isNot(contains('(ii) —')));
    expect(passageEffectiveTotal(passage, 9), 1);
  });

  test('paper order Q1..Q11 with section headings', () {
    final List<Question> qs = <Question>[
      q('d', 'Q11 · Dialogue', 'Write a dialogue.'),
      q('m', 'Q6 · Matching', 'Match the parts.'),
      q('a', 'Q1 · MCQ', 'What?', type: 'mcq'),
    ];
    final List<Question> ordered = paperOrderedQuestions(qs);
    expect(ordered.map((Question e) => e.id).toList(), <String>['d', 'm', 'a']); // selection order serial
    expect(englishPatternSlotFor(
            classNo: 9, subject: 'English 1st Paper', chapter: 'Q11 · Dialogue')
        ?.section, 'Writing Test');
  });

  test('mcq long options one per line, short two per line', () {
    expect(
        mcqOptionColumns(<String>['a', 'b', 'c', 'd'], 320), 2);
    expect(
        mcqOptionColumns(
            <String>[
              'To show responsibility of human beings is strengthening greenhouse effect',
              'b', 'c', 'd'
            ],
            320),
        1);
  });

  test('sample Q4 table and no cut-off marker', () {
    const String sample = '4. Complete the table below with the information '
        'from the passage: (1×5=5)\nPurpose\nTo reach the top\nStarting\n'
        'Started in (i)\nWho/What\nEvent\nYear/When\nWhere/Place\n'
        'Mount Everest\n(ii)\n1841\nthe Himalayas\nThey\nhave gone down\n'
        'in the world (v)\n7. Rearrange. (d) This carbo (text cut off) (e) Next.';
    final List<SampleBlock> blocks = parseSampleBlocks(sample);
    expect(blocks.any((SampleBlock b) => (b.rows?.length ?? 0) >= 3), isTrue);
    expect(blocks.map((SampleBlock b) => b.text).join(' '),
        isNot(contains('text cut off')));
  });

  test('duplicate passage entries merge questions', () {
    Map<dynamic, dynamic> entry(String src, String stem) =>
        <dynamic, dynamic>{
          'kind': 'seen',
          'lesson': 'Lesson 4',
          'passage':
              'Civic engagement means working to make a difference in the '
                  'civic life of our communities and developing the combination '
                  'of knowledge skills values and motivation to make that '
                  'difference happen for everyone around us today. $src',
          'questions': <Map<dynamic, dynamic>>[
            <String, dynamic>{'section': 'Q1A', 'stem': stem},
          ],
        };
    final List<Map<dynamic, dynamic>> out = dedupePassageEntries(
        <Map<dynamic, dynamic>>[
          entry('[Dhaka Board 2024]', 'What is civic engagement?'),
          entry('[Rajshahi College]', 'Why is it important?'),
        ]);
    expect(out.length, 1);
    expect((out.first['questions'] as List<dynamic>).length, 2);
  });

  test('board/source OFF hides tag in paper/PDF', () {
    final Question bq = Question(
      id: 'b', classNo: 9, division: '', subject: 'English 1st Paper',
      chapter: 'Matching', source: 'board', type: 'short', stem: 'Match.',
      options: const <String>[], board: 'Dhaka', year: '2024',
      institution: '', answer: '', explanation: '',
    );
    final PaperFormat f = PaperFormat()..boardTag = false;
    expect(paperSourceTag(bq, f), '');
    expect(paperSourceTag(bq, PaperFormat()), isNotEmpty);
  });

  test('textbook type known', () {
    expect(questionTypes['textbook'], isNotNull);
  });

  test('English MCQ options Roman i. ii. iii. iv., others unchanged', () {
    expect(optionLettersForSubject('English 1st Paper'),
        <String>['i', 'ii', 'iii', 'iv', 'v']);
    expect(optionLettersForSubject('Chemistry 1st Paper'),
        <String>['a', 'b', 'c', 'd', 'e']);
    expect(optionLettersForSubject('বাংলা ১ম পত্র'),
        <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ']);
    expect(displayOptionAnswer('c', 'English 1st Paper'), 'iii.');
    expect(displayOptionAnswer('ক', 'English 2nd Paper'), 'i.');
  });
}
