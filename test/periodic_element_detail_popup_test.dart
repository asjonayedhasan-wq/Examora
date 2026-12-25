import 'package:examelia/periodic_table.dart';
import 'package:examelia/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Item 7: element detail = centred popup card in the element's
// category Candy Bright colour, never a bottom sheet.
Future<void> _openIron(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: PeriodicTableScreen()));
  await tester.pump();
  // Search narrows the list; tapping the result opens the detail.
  await tester.enterText(find.byType(TextField), 'Fe');
  await tester.pump();
  await tester.tap(find.text(
      Store.instance.language == 'en' ? 'View elements' : 'মৌল দেখা'));
  await tester.pump();
  await tester.tap(find.text(
      Store.instance.language == 'en' ? '26. Iron · লোহা' : '২৬. Iron · লোহা'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'View elements tap -> Dialog popup card (no BottomSheet), '
      'category colour, full info, close button works',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openIron(tester);

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);

    // Card background is the transition-metal Candy Bright yellow
    // (gradient tint -> the exact category colour).
    final Container card = tester.widget<Container>(
        find.byKey(const ValueKey<String>('periodic-element-detail-card')));
    final BoxDecoration deco = card.decoration! as BoxDecoration;
    final LinearGradient gradient = deco.gradient! as LinearGradient;
    expect(gradient.colors, contains(const Color(0xFFFFD93D)));
    // Centred popup, not anchored to the bottom edge.
    final Rect dialogRect = tester.getRect(find.byType(Dialog));
    expect((dialogRect.center.dy - 740 / 2).abs(), lessThan(80));

    final Finder inDialog = find.byType(Dialog);
    Finder textIn(String s) =>
        find.descendant(of: inDialog, matching: find.text(s));
    expect(textIn('Fe'), findsOneWidget); // big symbol
    expect(textIn('Iron'), findsOneWidget); // English name
    expect(textIn('লোহা'), findsOneWidget); // Bangla name
    expect(textIn('Transition metals · অবস্থান্তর ধাতু'),
        findsOneWidget); // category EN + BN
    expect(textIn('২৬'), findsOneWidget); // atomic number
    expect(textIn('55.845'), findsOneWidget); // mass number
    expect(textIn('[Ar] 3d⁶ 4s²'), findsOneWidget); // electron config

    await tester.tap(find.descendant(
        of: inDialog, matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('320-wide phone: no overflow, tap outside closes; '
      'English mode labels are English', (WidgetTester tester) async {
    Store.instance.language = 'en';
    addTearDown(() => Store.instance.language = 'bn');
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openIron(tester);

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
    final Finder inDialog = find.byType(Dialog);
    for (final String label in <String>[
      'Atomic number',
      'Mass number',
      'Group',
      'Period',
      'Electron configuration',
      '26',
      '55.845',
      '[Ar] 3d⁶ 4s²',
    ]) {
      expect(find.descendant(of: inDialog, matching: find.text(label)),
          findsOneWidget,
          reason: label);
    }

    // Tap on the barrier (top-left corner, outside the card).
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });
}
