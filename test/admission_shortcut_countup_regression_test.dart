import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/screens.dart';

void main() {
  test('shortcut entry চেনা, সূত্র আলাদা', () {
    expect(isShortcutEntry(<String, dynamic>{'kind': 'shortcut'}), isTrue);
    expect(isShortcutEntry(<String, dynamic>{'kind': 'trick'}), isTrue);
    expect(isShortcutEntry(<String, dynamic>{'formula': 'v=u+at'}), isFalse);
  });
  test('Admission দুই option + count-up + upload kind থাকে', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    final String a = File('lib/auth_service.dart').readAsStringSync();
    expect(s, contains('শর্টকাট/ট্রিকস'));
    expect(s, contains('এখনো শর্টকাট/ট্রিকস যোগ হয়নি'));
    expect(s, contains('AnimatedCountText'));
    expect(s, contains('animated: true'));
    expect(a, contains("'kind': kind"));
    expect(s, contains('poolCap'));
    final String store = File('lib/store.dart').readAsStringSync();
    final String main = File('lib/main.dart').readAsStringSync();
    expect(store, contains('loadSettingsFast'));
    expect(store, contains('examelia_language_v1'));
    expect(main, contains('loadSettingsFast'));
    expect(store, contains('prefs.remove(_remoteCacheKey)'));
  });
}
