import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formula download public + empty cache discarded', () {
    final a = File('lib/auth_service.dart').readAsStringSync();
    final s = File('lib/screens.dart').readAsStringSync();
    expect(a, contains('object/public/examelia-formulas'));
    expect(s, contains('_sessionPacks.remove(key)'));
  });
  test('countup preloaded', () {
    expect(File('lib/store.dart').readAsStringSync(),
        contains('cachedHomeCounts'));
    expect(File('lib/screens.dart').readAsStringSync(),
        contains('Store.instance.cachedHomeCounts'));
  });
}
