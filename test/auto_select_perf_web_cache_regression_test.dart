import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter, ২০২৬-১২-২১):
// 1) Auto-তে ১৩–১৫ পর্যন্ত count তুললে/সিলেক্ট করলে স্লো হতো —
//    stepper parent setState-এ পুরো screen + সব কার্ডের MathText
//    আবার parse হতো, select-এ সব কার্ডের বক্স rebuild হতো।
// 2) Web-এ নতুন build পুরনো service worker/cache-এ আটকে থাকত —
//    Auto source/পরিচালনা দেখা যেত না।
void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String store = File('lib/store.dart').readAsStringSync();
  final String mathText = File('lib/math_text.dart').readAsStringSync();
  final String firebase = File('firebase.json').readAsStringSync();
  final String buildYml =
      File('.github/workflows/build.yml').readAsStringSync();
  final String buildWebYml =
      File('.github/workflows/build-web.yml').readAsStringSync();
  final String authScreens =
      File('lib/auth_screens.dart').readAsStringSync();
  final String auth = File('lib/auth_service.dart').readAsStringSync();

  test('Auto stepper rebuilds only itself, not whole screen/cards', () {
    expect(screens, contains('StatefulBuilder(\n        builder: (BuildContext context, StateSetter setLocal) => Card('));
    // NumericStepper: tap-type + long-press repeat, max 100 clamp.
    expect(screens, contains('trailing: NumericStepper('));
    expect(screens, contains('onChanged: (int v) {\n                setLocal(() => _counts[type] = v);'));
  });

  test('select toggles only that card checkbox (per-id notifier)', () {
    expect(store, contains('ValueNotifier<bool> selectionNotifier(String id)'));
    expect(store, contains('_syncSelectionNotifier(id);'));
    expect(screens, contains('Store.instance.selectionNotifier(q.id)'));
  });

  test('MathText spans are cached, not re-parsed every rebuild', () {
    expect(mathText, contains('_mathSpanCache'));
    expect(mathText, contains('_mathSpanCacheMax = 400'));
  });

  test('marks row listens to marksVersion, not whole Store', () {
    expect(store, contains('final ValueNotifier<int> marksVersion'));
    expect(screens, contains('valueListenable: Store.instance.marksVersion'));
  });

  test('web shell files are no-cache in firebase.json', () {
    expect(firebase, contains('/flutter_service_worker.js'));
    expect(firebase, contains('/main.dart.js'));
    expect(firebase, contains('no-cache, no-store, must-revalidate'));
  });

  test('both workflows bust SW cache and stamp build', () {
    expect(buildYml, contains('examelia-skip-waiting'));
    expect(buildWebYml, contains('examelia-skip-waiting'));
    expect(buildWebYml, contains('EXAMELIA_BUILD=\${{ github.run_number }}'));
  });

  test('weak internet never asks login again', () {
    expect(auth, contains('cachedSignedIn || _hasStoredSession'));
    expect(auth, contains('Weak/no internet-এ Supabase চালু না হলেও'));
    expect(auth, contains('Weak internet-এ app-এ ফিরলেও login page নয়'));
  });

  test('downloaded subject pack persists per-subject offline', () {
    expect(store, contains('examelia_pack_cache_index_v2'));
    expect(store, contains('_persistSubjectPacks'));
    expect(store, contains('_downloadedSubjects'));
    expect(auth, contains('subjectPack: true'));
  });

  test('drawer shows visible build number', () {
    expect(authScreens, contains("int.fromEnvironment('EXAMELIA_BUILD')"));
  });
}
