import 'package:examelia/data.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Item 2 (akter, ২০২৬-১২-২৫): SSC/HSC/Admission filter-এ
// ক্লাস আর বিভাগ/গ্রুপ দুটোই প্রথম render থেকে একসঙ্গে
// দেখাবে, যেকোনো 순서ে বাছা যাবে। আগে শুধু 'Choose a class'
// দেখাত, ক্লাস বাছার পর গ্রুপ box আসত।
void main() {
  setUp(() {
    homeJuniorSection.value = false; // SSC/HSC/Admission
    Store.instance.language = 'bn';
  });
  tearDown(() {
    homeJuniorSection.value = false;
    Store.instance.language = 'bn';
  });

  Future<List<(int, String)>> pumpFilter(WidgetTester tester) async {
    final List<(int, String)> picked = <(int, String)>[];
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: FilterCascade(
              onContinue: (int c, String d) => picked.add((c, d)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return picked;
  }

  Future<void> pickFrom<T>(WidgetTester tester, String label) async {
    await tester.tap(find.byType(DropdownButtonFormField<T>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('senior: group options render before any class selection',
      (WidgetTester tester) async {
    final List<(int, String)> picked = await pumpFilter(tester);

    // ক্লাস না বাছতেই দুটো box-ই আছে।
    expect(find.text('ক্লাস'), findsOneWidget);
    expect(find.text('বিভাগ / গ্রুপ'), findsOneWidget);
    expect(find.text('ক্লাস বেছে নাও'), findsWidgets);
    expect(find.text('বিভাগ বেছে নাও'), findsWidgets);
    expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);

    // গ্রুপ আগে বাছা যায়, সব গ্রুপ option-সহ।
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    for (final String d in divisions) {
      expect(find.text(d), findsWidgets, reason: d);
    }
    await tester.tap(find.text('বিজ্ঞান').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // তারপর ক্লাস বাছলেই continue চালু, গ্রুপ হারায় না।
    await pickFrom<int>(tester, 'SSC');
    await tester.tap(find.text('বিষয় দেখো'));
    await tester.pumpAndSettle();
    expect(picked, <(int, String)>[(9, 'বিজ্ঞান')]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('senior: class first, then group; class change keeps group',
      (WidgetTester tester) async {
    final List<(int, String)> picked = await pumpFilter(tester);

    await pickFrom<int>(tester, 'HSC');
    // ক্লাস বাছার পরও গ্রুপ box একই জায়গায়, নতুন করে আসে না।
    expect(find.text('বিভাগ বেছে নাও'), findsWidgets);
    await pickFrom<String>(tester, 'মানবিক');
    // ক্লাস বদলালে বাছা গ্রুপ মুছে যাবে না।
    await pickFrom<int>(tester, 'SSC');
    await tester.tap(find.text('বিষয় দেখো'));
    await tester.pumpAndSettle();
    expect(picked, <(int, String)>[(9, 'মানবিক')]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('junior Class 1-8: no group box, class alone continues',
      (WidgetTester tester) async {
    homeJuniorSection.value = true;
    final List<(int, String)> picked = await pumpFilter(tester);

    expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('বিভাগ / গ্রুপ'), findsNothing);

    await pickFrom<int>(tester, 'ক্লাস ৫');
    await tester.tap(find.text('বিষয় দেখো'));
    await tester.pumpAndSettle();
    expect(picked, <(int, String)>[(5, '')]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('English mode: class and group labels all English',
      (WidgetTester tester) async {
    Store.instance.language = 'en';
    final List<(int, String)> picked = await pumpFilter(tester);

    expect(find.text('Class'), findsOneWidget);
    expect(find.text('Division / Group'), findsOneWidget);
    expect(find.text('Choose a class'), findsWidgets);
    expect(find.text('Choose a division'), findsWidgets);
    expect(find.text('বিভাগ / গ্রুপ'), findsNothing);
    expect(find.text('ক্লাস'), findsNothing);

    await pickFrom<String>(tester, 'Science');
    await pickFrom<int>(tester, 'HSC');
    await tester.tap(find.text('See subjects'));
    await tester.pumpAndSettle();
    expect(picked, <(int, String)>[(11, 'বিজ্ঞান')]);
    expect(tester.takeException(), isNull);
  });

  test('division subjects: other division absent, common present', () {
    // Negative cell: বিজ্ঞানের বিষয় মানবিকে নয়, common বিষয় দুটোতেই।
    expect(subjectsFor(11, 'বিজ্ঞান'), contains('পদার্থবিজ্ঞান ১ম পত্র'));
    expect(subjectsFor(11, 'মানবিক'),
        isNot(contains('পদার্থবিজ্ঞান ১ম পত্র')));
    // Common বিষয় 'সাধারণ' তালিকায় থাকে, সব বিভাগেই visible।
    expect(subjectsFor(11, 'সাধারণ'), contains('বাংলা ১ম পত্র'));
    expect(
        subjectVisibleInDivision(11, 'বাংলা ১ম পত্র', 'সাধারণ', 'বিজ্ঞান'),
        isTrue);
    expect(
        subjectVisibleInDivision(
            11, 'পদার্থবিজ্ঞান ১ম পত্র', 'বিজ্ঞান', 'মানবিক'),
        isFalse);
    expect(
        subjectVisibleInDivision(11, 'বাংলা ১ম পত্র', 'সাধারণ', 'মানবিক'),
        isTrue);
    expect(
        subjectVisibleInDivision(
            11, 'হিসাববিজ্ঞান ১ম পত্র', 'ব্যবসায় শিক্ষা', 'বিজ্ঞান'),
        isFalse);
  });
}
