import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';

Question q(String id, String stem,
        {String board = 'ঢাকা', String year = '2025', String type = 'mcq'}) =>
    Question(
      id: id,
      classNo: 9,
      division: '',
      subject: 'বাংলাদেশ ও বিশ্বপরিচয়',
      chapter: 'অধ্যায় ১',
      source: 'board',
      type: type,
      stem: stem,
      options: const <String>['ক', 'খ', 'গ', 'ঘ'],
      board: board,
      year: year,
    );

const String stim =
    'কোনো একটি দেশের এক বছরের উৎপাদিত দ্রব্য ও সেবার মান ২০,০০০ কোটি ইউএস ডলার, '
    'রেমিটেন্স ৫,০০০ কোটি ইউএস ডলার, ওই দেশে অবস্থানরত বিদেশিদের আয় ৪০০ কোটি ইউএস ডলার।';

void main() {
  group('উদ্দীপক MCQ grouping (akter, 2026-12-25)', () {
    test('heading format 2 and 3', () {
      expect(stimulusHeading(<int>[5, 6]),
          'উদ্দীপকটি পড়ে ৫ ও ৬ নম্বর প্রশ্নের উত্তর দাও');
      expect(stimulusHeading(<int>[10, 11, 12]),
          'উদ্দীপকটি পড়ে ১০, ১১ ও ১২ নম্বর প্রশ্নের উত্তর দাও');
    });

    test('two linked MCQs group once, stimulus once, questions split', () {
      final List<Object> items = groupStimulusItems(<Question>[
        q('a', 'সাধারণ প্রশ্ন কোনটি?'),
        q('b', 'নিচের উদ্দীপকটি পড়ে ১১ ও ১২ নম্বর প্রশ্নের উত্তর দাও:\n$stim\nদেশটির GNP কত?'),
        q('c', 'নিচের উদ্দীপকটি পড়ে ১১ ও ১২ নম্বর প্রশ্নের উত্তর দাও:\n$stim\nদেশটির GDP কত?'),
        q('d', 'আরেকটি সাধারণ প্রশ্ন?'),
      ]);
      expect(items.length, 3);
      final StimulusMcqGroup g = items[1] as StimulusMcqGroup;
      expect(g.questions.map((Question x) => x.id), <String>['b', 'c']);
      expect(g.stimulus, contains('২০,০০০ কোটি'));
      expect(g.questionTexts, <String>['দেশটির GNP কত?', 'দেশটির GDP কত?']);
    });

    test('three linked, inline heading, members pulled together', () {
      const String s2 =
          'রহিম প্রতিদিন সকালে মাঠে খেলতে যায় এবং বিকেলে পড়তে বসে। তার বন্ধু করিমও তার সঙ্গে থাকে সবসময়।';
      final List<Object> items = groupStimulusItems(<Question>[
        q('1', 'অনুচ্ছেদটি পড়ে নিচের প্রশ্নের উত্তর দাও। $s2\nরহিম কখন খেলে?'),
        q('x', 'মাঝখানের সাধারণ প্রশ্ন?'),
        q('2', 'অনুচ্ছেদটি পড়ে নিচের প্রশ্নের উত্তর দাও। $s2\nকরিম কার বন্ধু?'),
        q('3', 'অনুচ্ছেদটি পড়ে নিচের প্রশ্নের উত্তর দাও। $s2\nরহিম বিকেলে কী করে?'),
      ]);
      final StimulusMcqGroup g = items.first as StimulusMcqGroup;
      expect(g.questions.length, 3);
      expect(items.length, 2);
      expect((items[1] as Question).id, 'x');
    });

    test('different board/year never merges; non-stimulus untouched', () {
      final List<Object> items = groupStimulusItems(<Question>[
        q('b', 'নিচের উদ্দীপকটি পড়ে ১১ ও ১২ নম্বর প্রশ্নের উত্তর দাও:\n$stim\nপ্রশ্ন এক?'),
        q('c', 'নিচের উদ্দীপকটি পড়ে ১১ ও ১২ নম্বর প্রশ্নের উত্তর দাও:\n$stim\nপ্রশ্ন দুই?',
            board: 'রাজশাহী'),
      ]);
      expect(items.whereType<StimulusMcqGroup>(), isEmpty);
      expect(items.length, 2);
    });

    test('paper: stimulus block once with actual numbers, group together',
        () {
      final List<Question> qs = <Question>[
        for (int i = 0; i < 4; i++) q('n$i', 'সাধারণ প্রশ্ন $i কোনটি সঠিক?'),
        q('b', 'নিচের উদ্দীপকটি পড়ে ১১ ও ১২ নম্বর প্রশ্নের উত্তর দাও:\n$stim\nদেশটির GNP কত?'),
        q('c', 'নিচের উদ্দীপকটি পড়ে ১১ ও ১২ নম্বর প্রশ্নের উত্তর দাও:\n$stim\nদেশটির GDP কত?'),
      ];
      final List<List<List<PaperBlock>>> pages =
          paperFlowPaginate(qs, PaperFormat());
      final List<PaperBlock> blocks = <PaperBlock>[
        for (final List<List<PaperBlock>> page in pages)
          for (final List<PaperBlock> col in page) ...col,
      ];
      final List<PaperBlock> stimBlocks =
          blocks.where((PaperBlock b) => b.kind == 'stimulus').toList();
      expect(stimBlocks.length, 1);
      expect(stimBlocks.single.text,
          contains('উদ্দীপকটি পড়ে ৫ ও ৬ নম্বর প্রশ্নের উত্তর দাও'));
      // প্রশ্নের stem-এ উদ্দীপক আবার নয়।
      final List<PaperBlock> mains =
          blocks.where((PaperBlock b) => b.kind == 'main').toList();
      expect(
          mains.where((PaperBlock b) => b.text.contains('২০,০০০')), isEmpty);
    });
  });
}
