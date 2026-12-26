import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/main.dart' show WebZoomCentre, webPinchScale;

void main() {
  test('web/index.html-e ashol viewport lock, comment-e noy', () {
    final String s = File('web/index.html').readAsStringSync();
    expect(
        s.contains(
            '<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover">'),
        isTrue);
    expect(s.contains('<!-- <meta name="viewport"'), isFalse);
    expect(s.contains('touch-action:none'), isTrue);
  });

  test('workflow commented viewport muchhe, meta na thakle fail', () {
    for (final String f in <String>[
      '.github/workflows/build.yml',
      '.github/workflows/build-web.yml',
    ]) {
      final String s = File(f).readAsStringSync();
      expect(s.contains(r"<!--\s*<meta name="), isTrue, reason: f);
      expect(s.contains('viewport meta nai'), isTrue, reason: f);
    }
  });

  test('pinch out-e full fit-er niche name na', () {
    expect(
        webPinchScale(startScale: 2, startDistance: 200, currentDistance: 10),
        1.0);
  });

  testWidgets('default-e content puro viewport bhore, chhoto noy',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: WebZoomCentre(
        background: Colors.white,
        enabled: true,
        child: SizedBox.expand(key: Key('content')),
      ),
    ));
    expect(tester.getSize(find.byKey(const Key('content'))),
        const Size(400, 800));
    expect(tester.getTopLeft(find.byKey(const Key('content'))), Offset.zero);
  });
}
