import 'package:flutter_test/flutter_test.dart';
// ignore: avoid_relative_lib_imports
import '../lib/screens.dart';
// ignore: avoid_relative_lib_imports
import '../lib/paper_pdf.dart';
// ignore: avoid_relative_lib_imports
import '../lib/data.dart';
// ignore: avoid_relative_lib_imports
import '../lib/math_text.dart';
// ignore: avoid_relative_lib_imports
import '../lib/i18n.dart';

void main() {
  test('long English options stack full width, short stay 2 columns', () {
    const List<String> short = <String>['Dhaka', 'Khulna', 'Rajshahi', 'Sylhet'];
    expect(mcqOptionColumns(short, 330), 2);
    const List<String> long = <String>[
      'The man who came here yesterday is my elder brother',
      'He has been living in this city since his childhood days',
      'We should always speak the truth in every situation',
      'Honesty is the best policy for every student in life',
    ];
    // জাতীয় বিশ্ববিদ্যালয় মানবিক ধরনের লম্বা English option:
    // অর্ধেক বক্সে চাপা নয়, পুরো প্রস্থে নিচে নিচে।
    expect(mcqOptionColumns(long, 330), 1);
    expect(mcqOptionWidth(long, 330), 330);
    // mini/split window সরু হলেও ১ কলাম।
    expect(mcqOptionColumns(short, 260), 1);
    // বড় screen-এ লম্বা option-ও পাশাপাশি ধরলে ২ কলাম ঠিক আছে।
    expect(mcqOptionColumns(long, 900), 1); // এক লাইনে না ধরলে ১টা করে লাইনে
  });

  test('paper: long options reduce per-row, short keep format choice', () {
    final PaperFormat f = PaperFormat();
    expect(
        paperOptionsPerRowFor(
            const <String>['Dhaka', 'Khulna', 'Rajshahi', 'Sylhet'], f),
        2);
    expect(
        paperOptionsPerRowFor(const <String>[
          'The man who came here yesterday is my elder brother and teacher',
          'He has been living in this city since his early childhood days',
          'We should always speak the truth in every situation of our life',
          'Honesty is the best policy for every student in his whole life',
        ], f),
        1);
  });

  test('SSC Rearrangement selectable, real chapter name wins', () {
    final List<EnglishSection> sections =
        englishSectionsFor(9, 'English 1st Paper');
    final List<EnglishTopic> topics = <EnglishTopic>[
      for (final EnglishSection sec in sections) ...sec.topics,
    ];
    final EnglishTopic rearrange =
        topics.firstWhere((EnglishTopic t) => t.title == 'Rearranging');
    expect(rearrange.chapterFilter, 'Rearranging');
    // taxonomy না থাকলেও section নামটাই filter option হবে।
    expect(resolveEnglishTopicChapter(rearrange, const <String>[]),
        'Rearranging');
    // DB-তে আসল লম্বা নাম থাকলে synthetic exact-এর বদলে সেটাই।
    expect(
        resolveEnglishTopicChapter(rearrange,
            const <String>['Rearranging', 'Rearranging Sentences (Q.7)']),
        'Rearranging Sentences (Q.7)');
    // সব English section-এর topic-এরই chapter filter আছে।
    for (final int c in <int>[6, 9, 11, 13]) {
      for (final String sub in <String>[
        'English 1st Paper',
        'English 2nd Paper',
        'English'
      ]) {
        for (final EnglishSection sec in englishSectionsFor(c, sub)) {
          for (final EnglishTopic t in sec.topics) {
            expect(t.chapterFilter.isNotEmpty, isTrue,
                reason: '$c $sub ${t.title}');
          }
        }
      }
    }
  });

  test('rearrange items each on own line, alpha and roman', () {
    const String alpha =
        'Rearrange the sentences. (a) First sentence here. (b) Second sentence here. (c) Third sentence here. (d) Fourth sentence here. (e) Fifth sentence here.';
    final String outA = formatCqStem(alpha);
    expect(outA.split('\n').length, 6);
    expect(outA.contains('\n(a) First'), isTrue);
    expect(outA.contains('\n(e) Fifth'), isTrue);
    // আবার চালালে একই (idempotent)।
    expect(formatCqStem(outA), outA);
    const String roman =
        'Rearrange them. (i) One here. (ii) Two here. (iii) Three here. (iv) Four here. (v) Five here. (vi) Six here.';
    final String outR = formatCqStem(roman);
    expect(outR.split('\n').length, 7);
    expect(outR.contains('\n(iii) Three'), isTrue);
    // ছোট subpart (a)(b) ভাঙবে না।
    const String sub = 'Answer (a) first part and (b) second part.';
    expect(formatCqStem(sub), sub);
  });

  test('rearrange instruction strip + board short + answer arrows', () {
    const String stem =
        'Rearrange the following sentences to make a coherent order. (a) One. (b) Two. (c) Three. (d) Four.';
    expect(stripRearrangeInstruction(stem).startsWith('(a) One.'), isTrue);
    expect(isRearrangeChapter('Rearranging'), isTrue);
    expect(boardShortName('ঢাকা'), 'DB');
    expect(boardShortName('চট্টগ্রাম'), 'CTGB');
    expect(boardShortName('কুমিল্লা'), 'CB');
    expect(boardShortName('দিনাজপুর'), 'DinB');
    expect(boardTitle('ঢাকা'), 'DB');
    expect(rearrangeOrderDisplay('উত্তর: c-i-g'), 'উত্তর: c  →  i  →  g');
    expect(formatAnswerSteps('Answer: iv-vii-iii'),
        'Answer: iv  →  vii  →  iii');
    expect(isRearrangeOrderText('c-i-g'), isTrue);
    expect(isRearrangeOrderText('Dhaka is the capital'), isFalse);
  });
}
