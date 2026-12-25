import 'package:examelia/auth_service.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Progressive loading (akter, ২০২৬-১২-২৫): প্রথম ৫টা প্রশ্ন
// সঙ্গে সঙ্গে, বাকিটা পেছনে এসে নিচে যোগ — পুরো পেজের
// অপেক্ষায় ফাঁকা screen নয়। Pagination/total অপরিবর্তিত।
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first 5 render before rest, then full 25',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Store.instance.language = 'bn';
    await Store.instance
        .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
    questionPageFetcherOverride = ({
      required int classNo,
      required String division,
      required String subject,
      required String chapter,
      required Set<String> sources,
      required Set<String> types,
      required Set<String> boards,
      required String year,
      required String search,
      required int page,
      required String subChapter,
    }) async {
      return QuestionPageResult(
        questions: <Question>[
          for (int i = 1; i <= 25; i++)
            Question(
              id: 'prog-$i',
              classNo: 11,
              division: 'বিজ্ঞান',
              subject: 'উচ্চতর গণিত ১ম পত্র',
              chapter: 'অধ্যায় ৪',
              source: 'textbook',
              type: 'mcq',
              stem: 'প্রশ্ন $i',
              options: const <String>['ক', 'খ'],
              answer: 'ক',
            ),
        ],
        total: 1347,
        page: page,
      );
    };
    addTearDown(() => questionPageFetcherOverride = null);

    await tester.pumpWidget(
      const MaterialApp(
        home: QuestionScreen(
          classNo: 11,
          division: 'বিজ্ঞান',
          subject: 'উচ্চতর গণিত ১ম পত্র',
          chapter: 'অধ্যায় ৪',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    int cards() =>
        tester.widgetList<QuestionCard>(find.byType(QuestionCard)).length;
    // প্রথম chunk-ই শুধু (ListView viewport-এ যতটা ধরে তার
    // বেশি নয়, আর ২৫টা একসঙ্গে নয়)।
    expect(cards(), greaterThan(0));
    expect(cards(), lessThanOrEqualTo(5));
    expect(find.textContaining('১৩৪৭'), findsWidgets);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    // বাকিটা এসে গেছে: scroll করলে শেষের প্রশ্নও আছে।
    for (int i = 0;
        i < 12 && tester.widgetList<QuestionCard>(find.byType(QuestionCard)).every((QuestionCard c) => c.question.id != 'prog-25');
        i++) {
      await tester.fling(find.byType(QuestionCard).first, const Offset(0, -800), 2000);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.widgetList<QuestionCard>(find.byType(QuestionCard)).map((QuestionCard c) => c.question.id), contains('prog-25'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });
}
