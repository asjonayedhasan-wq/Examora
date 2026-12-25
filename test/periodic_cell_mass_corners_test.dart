import 'package:examelia/periodic_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'cell: atomic number top-left, mass top-right, symbol centre',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        const MaterialApp(home: PeriodicTableScreen()));
    await tester.pump();

    // Hydrogen: '1' top-left, round figure '1' top-right
    // (akter, ২০২৬-১২-২৫: cell-এ round figure, পূর্ণ
    // decimal detail/list-এ), 'H' centre.
    final Finder hCell =
        find.byKey(const ValueKey<String>('periodic-cell-1'));
    final Finder hOnes =
        find.descendant(of: hCell, matching: find.text('1'));
    expect(hOnes, findsNWidgets(2));
    expect(find.text('H'), findsOneWidget);

    final Rect cell = tester.getRect(hCell);
    final Offset zTopLeft = tester.getTopLeft(hOnes.first);
    final Offset massTopLeft = tester.getTopLeft(hOnes.last);
    final Offset massTopRight = tester.getTopRight(hOnes.last);
    final Offset symbolCentre = tester.getCenter(find.text('H'));

    // Atomic number sits in the top-left corner of the cell.
    expect(zTopLeft.dx, lessThan(cell.center.dx));
    expect(zTopLeft.dy, lessThan(cell.center.dy));
    expect(zTopLeft.dx - cell.left, lessThan(cell.width * 0.25));
    expect(zTopLeft.dy - cell.top, lessThan(cell.height * 0.25));

    // Mass number is right-aligned into the top-right corner
    // (its centre in the right half, right edge at the corner),
    // on the same top line as the atomic number, not overlapping it.
    expect(tester.getCenter(hOnes.last).dx,
        greaterThan(cell.center.dx));
    expect(massTopLeft.dx,
        greaterThan(tester.getTopRight(hOnes.first).dx));
    expect(massTopLeft.dy, lessThan(cell.center.dy));
    expect(cell.right - massTopRight.dx, lessThan(cell.width * 0.25));
    expect((massTopLeft.dy - zTopLeft.dy).abs(), lessThan(2));

    // Symbol is centred in the cell, below the corner numbers.
    expect((symbolCentre.dx - cell.center.dx).abs(),
        lessThan(cell.width * 0.1));
    expect((symbolCentre.dy - cell.center.dy).abs(),
        lessThan(cell.height * 0.1));
    expect(symbolCentre.dy, greaterThan(zTopLeft.dy));

    // Heavy element: iron mass present in its cell, top-right.
    expect(find.text('Fe'), findsOneWidget);
    final Finder feMass = find.descendant(
        of: find.byKey(const ValueKey<String>('periodic-cell-26')),
        matching: find.text('56'));
    expect(feMass, findsOneWidget);
    final Rect feCell = tester
        .getRect(find.byKey(const ValueKey<String>('periodic-cell-26')));
    final Offset feMassTopLeft = tester.getTopLeft(feMass);
    final Offset feSymbolCentre = tester.getCenter(find.text('Fe'));
    expect(tester.getCenter(feMass).dx,
        greaterThan(feCell.center.dx));
    expect(feCell.right - tester.getTopRight(feMass).dx,
        lessThan(feCell.width * 0.25));
    expect(feMassTopLeft.dy, lessThan(feCell.center.dy));
    expect((feSymbolCentre.dx - feCell.center.dx).abs(),
        lessThan(feCell.width * 0.1));
    expect((feSymbolCentre.dy - feCell.center.dy).abs(),
        lessThan(feCell.height * 0.1));

    // Round figure: Pb 207, Cl/Cu .5 থাকে।
    expect(find.text('207'), findsOneWidget); // Pb
    expect(find.text('35.5'), findsOneWidget); // Cl
    expect(find.text('63.5'), findsOneWidget); // Cu
    expect(find.text('294'), findsNWidgets(2)); // Ts + Og
    // No cell text overflows at fit-to-screen size.
    expect(tester.takeException(), isNull);
  });

  testWidgets('cell corners fit a small phone screen, no overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        const MaterialApp(home: PeriodicTableScreen()));
    await tester.pump();
    expect(find.text('56'), findsNWidgets(2));
    expect(find.text('35.5'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
