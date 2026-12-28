import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/auth_service.dart';
import 'package:examelia/data.dart';
import 'package:examelia/math_text.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

Question q(String id, int classNo, String subject, String chapter, String stem,
        {String source = 'extra', String board = '', String year = ''}) =>
    Question(
      id: id,
      classNo: classNo,
      division: '',
      subject: subject,
      chapter: chapter,
      type: 'short',
      stem: stem,
      options: const <String>[],
      answer: 'A',
      source: source,
      board: board,
      year: year,
    );

void main() {
  test('marker bv, board order selection order নয়', () {
    expect(kBuildMarker, 'build 2026.12.28-bx');
    final List<Question> paper = <Question>[
      q('w', 9, 'English 1st Paper', 'Dialogue', 'Write a dialogue.'),
      for (int i = 0; i < 8; i++)
        q('p$i', 9, 'English 1st Paper', 'Poems', 'Poem q$i?'),
      q('m', 9, 'English 1st Paper', 'Matching',
          'Column A | Column B | Column C'),
    ];
    final List<String> ids =
        paperOrderedQuestions(paper).map((e) => e.id).toList();
    expect(ids.first, 'm');
    expect(ids.last, 'w');
    // Q8 any-five: 8টা থাকলেও marks 10, 16 নয়।
    expect(
        paperTotalMarks(<Question>[
          for (int i = 0; i < 8; i++)
            q('p$i', 9, 'English 1st Paper', 'Poems', 'Poem q$i?'),
          for (int i = 0; i < 8; i++)
            q('s$i', 9, 'English 1st Paper', 'Stories', 'Story q$i?'),
        ]),
        20);
  });

  test('old-pattern guard: ৯-gap suffix slot নয়, ৫-gap হয়', () {
    String gaps(int n) =>
        <String>[for (int i = 0; i < n; i++) '(${String.fromCharCode(97 + i)}) — word']
            .join(' ');
    expect(
        englishPatternSlotFor(
            classNo: 9,
            subject: 'English 2nd Paper',
            chapter: 'Suffixes and Prefixes',
            stem: gaps(9)),
        isNull);
    expect(
        englishPatternSlotFor(
                classNo: 9,
                subject: 'English 2nd Paper',
                chapter: 'Suffixes and Prefixes',
                stem: gaps(5))
            ?.q,
        'Q6');
    expect(
        englishPatternSlotFor(
            classNo: 11,
            subject: 'English 2nd Paper',
            chapter: 'Question No 1: Gap Filling Activities by Using Articles',
            stem: 'He is (a) — honest man.'),
        isNull);
  });

  test('HSC Seen Standard: শুধু MCQ+Answering, Flow/Summary নয়', () {
    final Map<String, dynamic> passage = <String, dynamic>{
      'kind': 'seen',
      'questions': <Map<String, dynamic>>[
        for (int i = 0; i < 6; i++)
          <String, dynamic>{'section': 'Q1A', 'type': 'mcq', 'stem': 'm$i'},
        for (int i = 0; i < 6; i++)
          <String, dynamic>{'section': 'Q1B', 'type': 'short', 'stem': 'a$i'},
        <String, dynamic>{'section': 'Q2', 'type': 'short', 'stem': 'flow'},
        <String, dynamic>{'section': 'Q3', 'type': 'short', 'stem': 'sum'},
      ],
    };
    final (List<int> idx, bool _) = standardPassageSelectPlan(11, passage);
    expect(idx.length, 10);
  });

  test('session মেয়াদের ৫ মিনিট আগে usable নয়', () {
    expect(
        packSessionUsable(
            hasSession: true,
            isExpired: false,
            expiresAtSec: 1000,
            nowSec: 800),
        isFalse);
    expect(
        packSessionUsable(
            hasSession: true,
            isExpired: false,
            expiresAtSec: 2000,
            nowSec: 800),
        isTrue);
  });

  test('board label Extra-র আগে, toggle OFF-এ ফাঁকা', () {
    final Question b = q('b', 9, 'English 1st Paper', 'Poems', 'Q?',
        source: 'school', board: 'Dhaka', year: '2026');
    expect(questionSourceTag(b), contains('2026'));
    expect(paperSourceTag(b, PaperFormat()..boardTag = false), '');
    final Question e = q('e', 9, 'English 1st Paper', 'Poems', 'Q?');
    expect(questionSourceTag(e), 'Extra');
  });

  test('table ফাঁকা row বাদ, normalize quote/stray', () {
    final PipeTable? t = parsePipeTable(
        '| Who | Event |\n|---|---|\n| | |\n| Mary | went |');
    expect(t?.rows.length, 2);
    expect(
        normalizeEnglishStem("What is ‘benna' in the story?\ni. []",
            subject: 'English 1st Paper', chapter: 'Stories'),
        isNot(contains('[]')));
  });

  test('HSC2 writing chapter mapping Q14-Q16', () {
    for (final (String, String) c in <(String, String)>[
      ('Question No 14: Writing Report', 'Q14'),
      ('Question No 15: Writing Paragraph', 'Q15'),
      ('Question No 16: Writing Composition', 'Q16'),
      ('Report Writing', 'Q14'),
      ('Paragraph Writing', 'Q15'),
      ('Composition', 'Q16'),
    ]) {
      expect(
          englishPatternSlotFor(
                  classNo: 11,
                  subject: 'English 2nd Paper',
                  chapter: c.$1,
                  stem: 'Write.')
              ?.q,
          c.$2,
          reason: c.$1);
    }
    final List<EnglishPatternSlot> slots =
        englishPatternSlots(11, 'English 2nd Paper');
    expect(slots.fold<double>(0, (a, s) => a + s.marks), 100);
    expect(
        slots
            .where((s) => s.section == 'Part B—Composition')
            .fold<double>(0, (a, s) => a + s.marks),
        40);
  });
}
