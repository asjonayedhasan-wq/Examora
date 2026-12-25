import 'package:examelia/periodic_table.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// akter override ২০২৬-১২-২৫: legend এক লাইনেই থাকবে
// (Wrap জায়গা খেয়ে সারণী ছোট করে)। এক row, mouse drag /
// wheel / touch swipe-এ পাশে scroll করে সব category
// পৌঁছানো ও select করা যায়; selected-এ আবার tap বা
// বাইরে tap = deselect। সারণীর জায়গা কমে না।
const Map<String, (String, String)> _cats = <String, (String, String)>{
  'alkali': ('Alkali metals', 'ক্ষার ধাতু'),
  'alkaline': ('Alkaline earth metals', 'মৃৎক্ষার ধাতু'),
  'transition': ('Transition metals', 'অবস্থান্তর ধাতু'),
  'post': ('Post-transition metals', 'অবস্থান্তর-পরবর্তী ধাতু'),
  'metalloid': ('Metalloids', 'অপধাতু'),
  'nonmetal': ('Non-metals', 'অধাতু'),
  'halogen': ('Halogens', 'হ্যালোজেন'),
  'noble': ('Noble gases', 'নিষ্ক্রিয় গ্যাস'),
  'lanthanide': ('Lanthanides', 'ল্যান্থানাইড'),
  'actinide': ('Actinides', 'অ্যাক্টিনাইড'),
};

Finder _legend(String cat) =>
    find.byKey(ValueKey<String>('periodic-legend-$cat'));

Finder _row() => find.byKey(const ValueKey<String>('periodic-legend-row'));

BoxDecoration _deco(WidgetTester tester, String cat) {
  final Container box = tester.widget<Container>(
      find.descendant(of: _legend(cat), matching: find.byType(Container)));
  return box.decoration! as BoxDecoration;
}

Future<void> _checkAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: PeriodicTableScreen()));
  await tester.pump();
  expect(tester.takeException(), isNull);

  // এক লাইন: সব chip একই top-এ, row-এর উচ্চতা ছোট।
  expect(_row(), findsOneWidget);
  final double top0 = tester.getTopLeft(_legend('alkali')).dy;
  for (final String cat in _cats.keys) {
    expect(find.text(_cats[cat]!.$1), findsOneWidget, reason: cat);
    expect(tester.getTopLeft(_legend(cat)).dy, closeTo(top0, 1),
        reason: cat);
  }
  expect(tester.getSize(_row()).height, lessThanOrEqualTo(43));

  // Mouse drag: row পাশে scroll হয়, শেষ category আসে।
  // Mouse drag (web): row-এর ওপর ধরে বাঁয়ে টানা।
  await tester.drag(_row(), const Offset(-900, 0),
      kind: PointerDeviceKind.mouse);
  await tester.pumpAndSettle();
  await tester.drag(_row(), const Offset(-900, 0),
      kind: PointerDeviceKind.mouse);
  await tester.pumpAndSettle();
  expect(tester.getRect(_legend('actinide')).right,
      lessThanOrEqualTo(size.width + 0.5));

  // শেষ category select, আবার tap = deselect।
  await tester.tap(_legend('actinide'));
  await tester.pump();
  Border border = _deco(tester, 'actinide').border! as Border;
  expect(border.top.color, const Color(0xFF2B2D42));
  await tester.tap(_legend('actinide'));
  await tester.pump();
  border = _deco(tester, 'actinide').border! as Border;
  expect(border.top.color, Colors.transparent);
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('laptop 1280x800: one-line legend, mouse drag reaches '
      'Actinides, select + deselect', (WidgetTester tester) async {
    await _checkAt(tester, const Size(1280, 800));
  });

  testWidgets('phone 360x740: one-line legend, drag reaches '
      'Actinides, select + deselect', (WidgetTester tester) async {
    await _checkAt(tester, const Size(360, 740));
  });
}
