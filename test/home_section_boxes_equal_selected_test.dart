import 'package:examelia/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Item 1 (akter, ২০২৬-১২-২৫): Home-এর দুই section box
// ('Class 1–8' mint, 'SSC · HSC · Admission' peach) হুবহু সমান
// width/height হবে; selected-টা scale/border/shadow/check দিয়ে
// স্পষ্ট বড় দেখাবে, কিন্তু layout মাপ/অবস্থান বদলাবে না।
void main() {
  const ValueKey<String> juniorKey = ValueKey<String>('home-section-junior');
  const ValueKey<String> seniorKey = ValueKey<String>('home-section-senior');

  setUp(() => homeJuniorSection.value = false);
  tearDown(() => homeJuniorSection.value = false);

  Future<void> pumpHome(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ShelfHome(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double scaleOf(WidgetTester tester, ValueKey<String> key) => tester
      .widget<AnimatedScale>(find.descendant(
          of: find.byKey(key), matching: find.byType(AnimatedScale)))
      .scale;

  BoxDecoration decorationOf(WidgetTester tester, ValueKey<String> key) =>
      tester
          .widget<AnimatedContainer>(find.descendant(
              of: find.byKey(key), matching: find.byType(AnimatedContainer)))
          .decoration! as BoxDecoration;

  Finder checkIn(ValueKey<String> key) => find.descendant(
      of: find.byKey(key), matching: find.byIcon(Icons.check_rounded));

  testWidgets('both boxes equal size, senior selected by default',
      (WidgetTester tester) async {
    await pumpHome(tester, const Size(360, 900));

    expect(homeJuniorSection.value, isFalse);
    final Size juniorSize = tester.getSize(find.byKey(juniorKey));
    final Size seniorSize = tester.getSize(find.byKey(seniorKey));
    expect(juniorSize.width, seniorSize.width);
    expect(juniorSize.height, seniorSize.height);
    expect(tester.getTopLeft(find.byKey(juniorKey)).dy,
        tester.getTopLeft(find.byKey(seniorKey)).dy);

    // Selected (senior) zoomed + strong border/shadow/check;
    // unselected smaller-looking, thin border, no check.
    expect(scaleOf(tester, seniorKey), greaterThan(1.0));
    expect(scaleOf(tester, juniorKey), lessThan(1.0));
    expect(decorationOf(tester, seniorKey).border!.top.width,
        greaterThan(decorationOf(tester, juniorKey).border!.top.width));
    expect(decorationOf(tester, seniorKey).boxShadow, isNotEmpty);
    expect(decorationOf(tester, juniorKey).boxShadow, isEmpty);
    expect(checkIn(seniorKey), findsOneWidget);
    expect(checkIn(juniorKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping junior switches highlight without layout jump',
      (WidgetTester tester) async {
    // সরু ফোনেও লম্বা নাম wrap/overflow করে মাপ বদলাবে না।
    await pumpHome(tester, const Size(320, 900));

    final Size juniorBefore = tester.getSize(find.byKey(juniorKey));
    final Size seniorBefore = tester.getSize(find.byKey(seniorKey));
    final Offset juniorTopBefore = tester.getTopLeft(find.byKey(juniorKey));
    final Offset seniorTopBefore = tester.getTopLeft(find.byKey(seniorKey));
    expect(juniorBefore, seniorBefore);

    await tester.tap(find.byKey(juniorKey));
    await tester.pumpAndSettle();

    expect(homeJuniorSection.value, isTrue);
    expect(scaleOf(tester, juniorKey), greaterThan(1.0));
    expect(scaleOf(tester, seniorKey), lessThan(1.0));
    expect(checkIn(juniorKey), findsOneWidget);
    expect(checkIn(seniorKey), findsNothing);
    // Layout হুবহু আগের মতোই — কোনো jump নেই।
    expect(tester.getSize(find.byKey(juniorKey)), juniorBefore);
    expect(tester.getSize(find.byKey(seniorKey)), seniorBefore);
    expect(tester.getTopLeft(find.byKey(juniorKey)), juniorTopBefore);
    expect(tester.getTopLeft(find.byKey(seniorKey)), seniorTopBefore);
    expect(tester.takeException(), isNull);

    // আবার senior-এ ফিরলেও একই।
    await tester.tap(find.byKey(seniorKey));
    await tester.pumpAndSettle();
    expect(homeJuniorSection.value, isFalse);
    expect(checkIn(seniorKey), findsOneWidget);
    expect(tester.getSize(find.byKey(juniorKey)), juniorBefore);
    expect(tester.getSize(find.byKey(seniorKey)), seniorBefore);
    expect(tester.takeException(), isNull);
  });
}
