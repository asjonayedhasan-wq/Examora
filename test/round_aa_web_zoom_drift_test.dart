import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/main.dart' show webPinchPanClamp, webPinchScale;

void main() {
  const Size vp = Size(400, 800);

  test('scale 1: offset always zero, exactly centred', () {
    expect(
        webPinchPanClamp(
            offset: const Offset(120, -300), scale: 1, viewport: vp),
        Offset.zero);
  });

  test('zoomed pan clamped at edges, no corner drift', () {
    // scale 2: max offset = half viewport each axis.
    expect(
        webPinchPanClamp(
            offset: const Offset(9999, -9999), scale: 2, viewport: vp),
        const Offset(200, -400));
    expect(
        webPinchPanClamp(
            offset: const Offset(50, 60), scale: 2, viewport: vp),
        const Offset(50, 60));
  });

  test('pinch scale clamped 1-3, never below full fit', () {
    expect(
        webPinchScale(startScale: 1, startDistance: 100, currentDistance: 1000),
        3.0);
    expect(
        webPinchScale(startScale: 1, startDistance: 100, currentDistance: 1),
        1.0);
  });

  test('workflow locks browser zoom, never unlocks it', () {
    for (final String f in <String>[
      '.github/workflows/build.yml',
      '.github/workflows/build-web.yml',
    ]) {
      final String s = File(f).readAsStringSync();
      expect(s.contains('maximum-scale=5'), isFalse, reason: f);
      expect(s.contains('user-scalable=yes'), isFalse, reason: f);
      expect(s.contains('maximum-scale=1.0, user-scalable=no'), isTrue,
          reason: f);
      expect(s.contains('touch-action:none'), isTrue, reason: f);
    }
  });
}
