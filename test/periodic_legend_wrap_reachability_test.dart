import 'package:examelia/periodic_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Item 8: web/laptop-এ legend horizontal scroll-এ ছিল বলে
// 'Transition metals'-এর পরের category mouse দিয়ে পৌঁছানো/
// select করা যেত না। এখন Wrap: সব ১০ category একসাথে visible,
// laptop (1280x800) ও phone (360x740) দুটোতেই hittable।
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

  // সব ১০ category: EN ওপরে + BN নিচে, screen-এর ভেতরে পুরোপুরি
  // (clip/scroll ছাড়াই), কোনো horizontal legend scroll নেই।
  expect(_cats.length, 10);
  for (final MapEntry<String, (String, String)> e in _cats.entries) {
    expect(find.text(e.value.$1), findsOneWidget, reason: e.value.$1);
    expect(find.text(e.value.$2), findsOneWidget, reason: e.value.$2);
    // EN লেখা BN-এর ওপরে, একই box-এ।
    expect(tester.getTopLeft(find.text(e.value.$1)).dy,
        lessThan(tester.getTopLeft(find.text(e.value.$2)).dy),
        reason: e.key);
    final Rect r = tester.getRect(_legend(e.key));
    expect(r.left, greaterThanOrEqualTo(0), reason: e.key);
    expect(r.top, greaterThanOrEqualTo(0), reason: e.key);
    expect(r.right, lessThanOrEqualTo(size.width + 0.5), reason: e.key);
    expect(r.bottom, lessThanOrEqualTo(size.height), reason: e.key);
  }

  // প্রতিটা category tap করা যায় (শেষের Actinides সহ) এবং
  // highlight state বদলায়: selected box-এ গাঢ় border, বাকিগুলো dim।
  for (final String cat in _cats.keys) {
    await tester.tap(_legend(cat));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: cat);
    final Border border = _deco(tester, cat).border! as Border;
    expect(border.top.color, const Color(0xFF2B2D42), reason: cat);
    expect(_deco(tester, cat).color!.a, closeTo(0.95, 0.01), reason: cat);
    final String other = _cats.keys.firstWhere((String c) => c != cat);
    final Border otherBorder = _deco(tester, other).border! as Border;
    expect(otherBorder.top.color, Colors.transparent, reason: other);
    expect(_deco(tester, other).color!.a, closeTo(0.35, 0.01),
        reason: other);
  }
}

void main() {
  testWidgets('laptop 1280x800: all 10 legend categories visible, '
      'Actinides tappable, highlight changes, no overflow',
      (WidgetTester tester) async {
    await _checkAt(tester, const Size(1280, 800));
  });

  testWidgets('phone 360x740: all 10 legend categories visible, '
      'Actinides tappable, highlight changes, no overflow',
      (WidgetTester tester) async {
    await _checkAt(tester, const Size(360, 740));
  });
}
