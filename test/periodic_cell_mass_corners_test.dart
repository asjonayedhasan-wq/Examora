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

    // Hydrogen: '1' top-left, '1.008' top-right, 'H' centre.
    expect(find.text('1'), findsOneWidget);
    expect(find.text('1.008'), findsOneWidget);
    expect(find.text('H'), findsOneWidget);

    final Rect cell =
        tester.getRect(find.byKey(const ValueKey<String>('periodic-cell-1')));
    final Offset zTopLeft = tester.getTopLeft(find.text('1'));
    final Offset massTopLeft = tester.getTopLeft(find.text('1.008'));
    final Offset massTopRight = tester.getTopRight(find.text('1.008'));
    final Offset symbolCentre = tester.getCenter(find.text('H'));

    // Atomic number sits in the top-left corner of the cell.
    expect(zTopLeft.dx, lessThan(cell.center.dx));
    expect(zTopLeft.dy, lessThan(cell.center.dy));
    expect(zTopLeft.dx - cell.left, lessThan(cell.width * 0.25));
    expect(zTopLeft.dy - cell.top, lessThan(cell.height * 0.25));

    // Mass number is right-aligned into the top-right corner
    // (its centre in the right half, right edge at the corner),
    // on the same top line as the atomic number, not overlapping it.
    expect(tester.getCenter(find.text('1.008')).dx,
        greaterThan(cell.center.dx));
    expect(massTopLeft.dx,
        greaterThan(tester.getTopRight(find.text('1')).dx));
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
    expect(find.text('55.845'), findsOneWidget);
    final Rect feCell = tester
        .getRect(find.byKey(const ValueKey<String>('periodic-cell-26')));
    final Offset feMassTopLeft = tester.getTopLeft(find.text('55.845'));
    final Offset feSymbolCentre = tester.getCenter(find.text('Fe'));
    expect(tester.getCenter(find.text('55.845')).dx,
        greaterThan(feCell.center.dx));
    expect(feCell.right - tester.getTopRight(find.text('55.845')).dx,
        lessThan(feCell.width * 0.25));
    expect(feMassTopLeft.dy, lessThan(feCell.center.dy));
    expect((feSymbolCentre.dx - feCell.center.dx).abs(),
        lessThan(feCell.width * 0.1));
    expect((feSymbolCentre.dy - feCell.center.dy).abs(),
        lessThan(feCell.height * 0.1));

    // Large masses: 1 decimal / integer as in the data.
    expect(find.text('207.2'), findsOneWidget); // Pb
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
    expect(find.text('1.008'), findsOneWidget);
    expect(find.text('55.845'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
