import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/data.dart';
import 'package:flutter_test/flutter_test.dart';

// Round -m (akter, ২০২৬-১২-২৫): English preview sections
// Seen/Unseen box-এর নিচে, passage pack error code, আর
// সব list-এ slowness audit (grammar card scroll, lazy list)।
void main() {
  List<String> titles(int c, String s) => englishSectionsFor(c, s)
      .expand((EnglishSection e) => e.topics)
      .map((EnglishTopic t) => t.title)
      .toList();
  List<String> sections(int c, String s) =>
      englishSectionsFor(c, s).map((EnglishSection e) => e.title).toList();

  test('class 1-5 and 7-8 english 1st use unit list, no extra sections', () {
    for (final int c in <int>[1, 2, 3, 4, 5]) {
      expect(englishSectionsFor(c, 'English'), isEmpty, reason: 'class $c');
    }
    for (final int c in <int>[7, 8]) {
      expect(englishSectionsFor(c, 'English 1st Paper'), isEmpty,
          reason: 'class $c');
    }
  });

  test('class 6 english 1st preview sections', () {
    expect(sections(6, 'English 1st Paper'),
        <String>['Matching & Re-arrange', 'Writing', 'Textbook Lessons']);
    expect(titles(6, 'English 1st Paper'), contains('Lesson 1 – 33'));
    expect(titles(6, 'English 1st Paper'), contains('Dialogue Writing'));
  });

  test('ssc english 1st pattern order and marks', () {
    final List<EnglishSection> s = englishSectionsFor(9, 'English 1st Paper');
    expect(s.map((EnglishSection e) => e.title),
        <String>['Cloze Test & Rearranging', 'Written']);
    expect(s.first.topics.first.title, 'Matching');
    expect(s.first.topics.first.marks, 'Q6 · 5');
    expect(s.first.topics[1].marks, 'Q7 · 8');
    expect(s.last.topics.first.title, 'Completing Story');
    expect(s.last.topics.first.marks, 'Q10 · 15');
    expect(s.last.topics[1].marks, 'Q11 · 15');
  });

  test('hsc english 1st preview sections', () {
    expect(sections(11, 'English 1st Paper'),
        <String>['Cloze Test & Rearranging', 'Writing Part']);
    expect(titles(11, 'English 1st Paper'),
        containsAll(<String>['Theme Writing', 'Summarize', 'Report']));
  });

  test('class 6-8 english 2nd unit grammar and writing', () {
    expect(sections(6, 'English 2nd Paper'),
        <String>['Unit 1 — Grammar', 'Unit 2 — Writing']);
    expect(titles(6, 'English 2nd Paper'),
        containsAll(<String>['Substitution Table', 'Letters and E-mails']));
    expect(titles(7, 'English 2nd Paper'),
        containsAll(<String>['Letter', 'E-mail', 'Composition']));
    expect(titles(8, 'English 2nd Paper'), contains('Suffix & Prefix'));
  });

  test('ssc english 2nd grammar and written', () {
    final List<String> t = titles(9, 'English 2nd Paper');
    expect(t.first, 'Preposition');
    expect(
        t,
        containsAll(<String>[
          'Narration',
          'Tag Question',
          'Use of Connectors',
          'Completing Sentence',
          'Formal Letter / Email',
          'Composition',
        ]));
    expect(t.length, 17);
  });

  test('hsc english 2nd admission plus board q1-q16 marks', () {
    final List<EnglishSection> s = englishSectionsFor(11, 'English 2nd Paper');
    expect(s.length, 4);
    expect(s[0].topics.length, 24);
    expect(s[1].topics.length, 8);
    expect(s[2].topics.length, 12);
    expect(s[2].topics.first.title, 'Q1 Articles');
    expect(s[2].topics.first.marks, '0.5×10=5');
    expect(s[2].topics[5].marks, '1×5=5');
    expect(s[2].topics[6].marks, '5');
    expect(s[2].topics.last.title, 'Q12 Punctuation');
    expect(s[3].topics.map((EnglishTopic t) => t.marks),
        <String>['8', '8', '10', '14']);
  });

  test('admission english grammar and vocabulary only', () {
    final List<EnglishSection> s = englishSectionsFor(13, 'English');
    expect(s.length, 2);
    expect(s[0].topics.length, 24);
    expect(s[1].topics.length, 8);
  });

  test('non-english subjects unchanged', () {
    expect(englishSectionsFor(9, 'গণিত'), isEmpty);
    expect(englishSectionsFor(11, 'পদার্থবিজ্ঞান ১ম পত্র'), isEmpty);
  });

  test('topic chapter resolution exact prefix keyword fallback', () {
    const EnglishTopic prep = EnglishTopic('Prepositions',
        chapter: 'Question No 2: Gap Filling Activities by Using '
            'Suitable Prepositions',
        keywords: <String>['question no 2', 'preposition']);
    expect(
        resolveEnglishTopicChapter(prep, <String>[
          'Question No 1: Gap Filling Activities by Using Articles',
          'Question No 2: Gap Filling Activities by Using Suitable '
              'Prepositions',
        ]),
        'Question No 2: Gap Filling Activities by Using Suitable '
        'Prepositions');
    const EnglishTopic adm = EnglishTopic('Prepositions',
        chapter: 'Preposition', keywords: <String>['preposition']);
    expect(
        resolveEnglishTopicChapter(adm, <String>['Vocabulary', 'Preposition']),
        'Preposition');
    const EnglishTopic vocab = EnglishTopic('Synonym & Antonym',
        chapter: 'Vocabulary', keywords: <String>['synonym', 'antonym']);
    expect(resolveEnglishTopicChapter(vocab, <String>['Vocabulary']),
        'Vocabulary');
    const EnglishTopic none =
        EnglishTopic('Analogy', keywords: <String>['analogy']);
    expect(resolveEnglishTopicChapter(none, <String>['Vocabulary']), 'Analogy');
  });

  test('passage error codes distinguish causes', () {
    expect(passagePackErrorInfo(Exception('DL-HTTP-404')).$1, 'P404');
    expect(passagePackErrorInfo(Exception('DL-NET socket')).$1, 'PNET');
    expect(passagePackErrorInfo(Exception('empty')).$1, 'PEMPTY');
    expect(passagePackErrorInfo(Exception('DL-HTTP-403')).$1, 'P403');
    expect(passagePackErrorInfo(Exception('weird')).$1, 'PERR');
  });

  test('pack paths canonical class and english slug', () {
    expect(passagePackPath(9, 'English 1st Paper'),
        'passages/9/english-1st-paper.json');
    expect(passagePackPath(12, 'ইংরেজি ১ম পত্র'),
        'passages/11/english-1st-paper.json');
    expect(grammarRulesPackPath(9, 'English 2nd Paper'),
        'grammar/9/english-2nd-paper.json');
    expect(grammarRulesPackPath(13, 'English'), 'grammar/13/english.json');
  });

  test('slowness fixes present in source', () {
    final String src = File('lib/screens.dart').readAsStringSync();
    final String author = File('lib/author_screens.dart').readAsStringSync();
    // Grammar card প্রশ্ন list-এর ভেতরে, top bar-এ নয়।
    expect(src, contains('showGrammar && rawI == 0'));
    expect(src, isNot(contains('AnimatedSize(')));
    expect(src, contains('cachedHit'));
    // Seen/Unseen pattern label + error retry।
    expect(src, contains('Seen Passage · Q1–Q3'));
    expect(src, contains('Unseen Passage · Q4–Q5'));
    expect(src, contains('passagePackErrorInfo(e)'));
    // Chapter searching state, কখনো blank নয়।
    expect(src, contains('অধ্যায় খুঁজছি…'));
    // Lazy list-গুলো।
    expect('ListView.builder'.allMatches(src).length, greaterThan(15));
    expect(author, contains('_dashChildrenCache'));
    expect(File('lib/theme.dart').readAsStringSync(),
        contains('build 2026.12.25-m'));
    // Web zoom: interface মাঝখানে একই অনুপাতে, কোণায় নয়।
    final String main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('_WebZoomCentre'));
    expect(main, contains('devicePixelRatio'));
    expect(main, contains('Center(child: centred)'));
    for (final String wf in <String>[
      '.github/workflows/build.yml',
      '.github/workflows/build-web.yml',
    ]) {
      final String y = File(wf).readAsStringSync();
      expect(y, contains('examelia-zoom'), reason: wf);
      expect(y, contains('overscroll-behavior:none'), reason: wf);
      expect(y, contains('user-scalable=yes'), reason: wf);
    }
    // Live MCQ lock instant + CQ ছবি upload সাময়িক বন্ধ।
    expect(src, contains('liveCqImageUploadEnabled = false'));
    expect(src, contains('if (liveCqImageUploadEnabled) ...<Widget>['));
    expect(src, contains('ছবি পাঠানো এখন বন্ধ আছে'));
    // শিক্ষকের marking-এ আগের ছবি আগের মতোই।
    expect(src, contains('liveCqThumb(path, size: 130)'));
    expect(src, contains('liveExamSessionDataKey'));
    expect(src, contains('splashColor: Colors.transparent'));
    // Watermark print-এ একটু গাঢ়/দৃশ্যমান (alpha 0.08 -> 0.14)।
    expect(File('lib/paper_pdf.dart').readAsStringSync(),
        contains('alpha: 0.14'));
  });

}
