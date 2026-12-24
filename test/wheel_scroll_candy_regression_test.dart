import 'dart:io';

import 'package:examelia/periodic_table.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web mouse wheel scrolls, never zooms; zoom buttons remain', () {
    final String periodic = File('lib/periodic_table.dart').readAsStringSync();
    final String screens = File('lib/screens.dart').readAsStringSync();
    // InteractiveViewer turns mouse wheel into zoom on web: gone everywhere.
    expect(periodic, isNot(contains('InteractiveViewer')));
    expect(screens, isNot(contains('InteractiveViewer')));
    // Periodic: vertical outer + horizontal inner scroll views.
    expect(periodic, contains('SingleChildScrollView('));
    expect(periodic, contains('scrollDirection: Axis.horizontal'));
    // Zoom +/- buttons remain on periodic and passage screens.
    expect(periodic, contains('Icons.remove_circle_outline'));
    expect(periodic, contains('Icons.add_circle_outline'));
    expect(screens, contains('Icons.text_decrease'));
    expect(screens, contains('Icons.text_increase'));
    // Paper preview zoom buttons remain too.
    expect(screens, contains('Icons.zoom_out'));
    expect(screens, contains('Icons.zoom_in'));
  });

  test('periodic Candy Bright palette (preview 4)', () {
    final String periodic = File('lib/periodic_table.dart').readAsStringSync();
    for (final String hex in <String>[
      '0xFFFF8FAB',
      '0xFFFFB26B',
      '0xFFFFD93D',
      '0xFF8CE99A',
      '0xFF63E6BE',
      '0xFF74C0FC',
      '0xFFB197FC',
      '0xFFDA77F2',
      '0xFFFAA2C1',
      '0xFFFFA8A8',
    ]) {
      expect(periodic, contains(hex));
    }
    expect(periodic, contains('_candyInk'));
  });

  testWidgets('mouse wheel scrolls periodic table down, no zoom',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        const MaterialApp(home: PeriodicTableScreen()));
    await tester.pump();
    final Finder vertical = find.byWidgetPredicate((Widget w) =>
        w is SingleChildScrollView && w.scrollDirection == Axis.vertical);
    expect(vertical, findsOneWidget);
    final ScrollableState state =
        tester.state<ScrollableState>(find.descendant(
            of: vertical, matching: find.byType(Scrollable)).first);
    expect(state.position.pixels, 0);
    final double feBefore = tester.getSize(find.text('Fe')).width;
    final TestPointer pointer =
        TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(
        tester.getCenter(vertical)));
    await tester.sendEventToBinding(
        pointer.scroll(const Offset(0, 240)));
    await tester.pump();
    expect(state.position.pixels, greaterThan(0));
    expect(tester.getSize(find.text('Fe')).width, feBefore);
  });
}
