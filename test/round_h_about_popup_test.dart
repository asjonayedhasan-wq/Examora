import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hamburger About opens intro popup, not Settings', () {
    final String src = File('lib/auth_screens.dart').readAsStringSync();
    expect(src, contains('showAboutIntroDialog(context)'));
    expect(src, contains('rajonayed@gmail.com'));
    expect(src, contains('kBuildMarker'));
    // About tile আর Settings-এ যায় না
    expect(src, isNot(contains('go(const SettingsScreen())')));
  });

  test('marker -h', () {
    final String theme = File('lib/theme.dart').readAsStringSync();
    expect(theme, contains('build 2026.12.25-h'));
  });
}
