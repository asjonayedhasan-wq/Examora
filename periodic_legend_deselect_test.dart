import 'package:examelia/periodic_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Item 9: legend category select হলে deselect করা যেত না,
// বাইরে click করলেও সব মৌল ফিরত না (mobile + laptop)।
// akter override: deselect শুধু selected category-তে আবার
// tap করলেই। বাইরে/table-এ tap-এ selection ওঠে না,
// 'সব দেখাও' chip নেই। অন্য category-তে tap = switch।
Finder _legend(String cat) =>
    find.byKey(ValueKey<String>('periodic-legend-$cat'));

double _opacity(WidgetTester tester, int z) {
  final Finder cell = find.byKey(ValueKey<String>('periodic-cell-$z'));
  final Opacity o = tester.widget<Opacity>(
      find.ancestor(of: cell, matching: find.byType(Opacity)).first);
  return o.opacity;
}

// Li=3 alkali, Cl=17 halogen, Fe=26 transition, H=1 nonmetal।
void _expectAllFull(WidgetTester tester) {
  for (final int z in <int>[1, 3, 17, 26]) {
    expect(_opacity(tester, z), 1, reason: 'z=$z full colour');
  }
  expect(find.byKey(const ValueKey<String>('periodic-legend-clear')),
      findsNothing);
}

Future<void> _pumpAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: PeriodicTableScreen()));
  await tester.pump();
  expect(tester.takeException(), isNull);
  _expectAllFull(tester);
}

Future<void> _runFlow(WidgetTester tester, Size size) async {
  await _pumpAt(tester, size);

  // Alkali select: alkali full, বাকি dim।
  await tester.tap(_legend('alkali'));
  await tester.pump();
  expect(_opacity(tester, 3), 1);
  expect(_opacity(tester, 17), closeTo(0.18, 0.001));
  expect(_opacity(tester, 26), closeTo(0.18, 0.001));
  expect(_opacity(tester, 1), closeTo(0.18, 0.001));
  expect(find.byKey(const ValueKey<String>('periodic-legend-clear')),
      findsNothing);

  // (c) অন্য category (Halogens) tap = switch, clear নয়।
  // এক লাইনের row: chip আগে scroll করে আনতে হয়।
  await tester.ensureVisible(_legend('halogen'));
  await tester.pumpAndSettle();
  await tester.tap(_legend('halogen'));
  await tester.pump();
  expect(_opacity(tester, 17), 1);
  expect(_opacity(tester, 3), closeTo(0.18, 0.001));
  expect(_opacity(tester, 26), closeTo(0.18, 0.001));

  // (a) selected category-তে আবার tap = deselect, সব full।
  await tester.tap(_legend('halogen'));
  await tester.pump();
  _expectAllFull(tester);

  // Alkali select করে table/বাইরে tap: selection ওঠে না।
  await tester.ensureVisible(_legend('alkali'));
  await tester.pumpAndSettle();
  await tester.tap(_legend('alkali'));
  await tester.pump();
  expect(_opacity(tester, 26), closeTo(0.18, 0.001));
  final Rect tableRect =
      tester.getRect(find.byKey(const ValueKey<String>('periodic-table-area')));
  await tester.tapAt(Offset(tableRect.center.dx, tableRect.top + 20));
  await tester.pump();
  expect(_opacity(tester, 26), closeTo(0.18, 0.001),
      reason: 'outside tap must not deselect');
  expect(_opacity(tester, 3), 1);
  // শুধু selected-এ আবার tap = সব ফিরে।
  await tester.tap(_legend('alkali'));
  await tester.pump();
  _expectAllFull(tester);
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('phone 360x740: legend re-tap deselect only / switch',
      (WidgetTester tester) async {
    await _runFlow(tester, const Size(360, 740));
  });

  testWidgets('laptop 1280x800: legend re-tap deselect only / switch',
      (WidgetTester tester) async {
    await _runFlow(tester, const Size(1280, 800));
  });

  testWidgets('pan/pinch drag does not clear selection or throw',
      (WidgetTester tester) async {
    await _pumpAt(tester, const Size(360, 740));
    await tester.tap(_legend('alkali'));
    await tester.pump();
    expect(_opacity(tester, 26), closeTo(0.18, 0.001));

    final Rect tableRect = tester
        .getRect(find.byKey(const ValueKey<String>('periodic-table-area')));

    // এক আঙুলে pan drag: tap নয়, selection থাকে।
    await tester.dragFrom(tableRect.center, const Offset(-70, -30));
    await tester.pump();
    expect(_opacity(tester, 26), closeTo(0.18, 0.001));
    expect(_opacity(tester, 3), 1);

    // দুই আঙুলে pinch-out: tap নয়, selection থাকে, error নেই।
    final Offset c = tableRect.center;
    final TestGesture g1 =
        await tester.startGesture(c + const Offset(-40, 0));
    final TestGesture g2 =
        await tester.startGesture(c + const Offset(40, 0));
    await g1.moveBy(const Offset(-35, 0));
    await g2.moveBy(const Offset(35, 0));
    await tester.pump();
    await g1.up();
    await g2.up();
    await tester.pump();
    expect(_opacity(tester, 26), closeTo(0.18, 0.001));
    expect(_opacity(tester, 3), 1);
    expect(tester.takeException(), isNull);
  });
}
