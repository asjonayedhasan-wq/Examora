import 'dart:io';

import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// akter, 2026-12-25: build 142 APK-তে 317KB ZIP-এর file ছিল
// না (পুরনো build install হয়েছিল)। এই round: file save
// ব্যর্থ হলেও chunked storage fallback-এ download সফল,
// duplicate id থাকলেও unique count-ই মাপ, build marker
// চোখে দেখা যায়।
Question _q(int i) => Question(
      id: 'hm-$i',
      classNo: 11,
      division: 'বিজ্ঞান',
      subject: 'উচ্চতর গণিত ১ম পত্র',
      chapter: 'অধ্যায় ৪',
      source: 'textbook',
      type: i % 3 == 0 ? 'cq' : 'mcq',
      stem: 'প্রশ্ন $i: x² + 2x + 1 = 0 হলে x = ? [figure:fig$i.png]',
      options: const <String>['ক', 'খ', 'গ', 'ঘ'],
      answer: 'পূর্ণ সমাধান $i',
      explanation: '',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('examelia_fb_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => tmp.path,
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await Store.instance
        .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
  });
  tearDown(() async {
    Store.instance.packWriteOverride = null;
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('build marker আছে', () {
    expect(kBuildMarker, 'build 2026.12.25-d');
  });

  test('file write ব্যর্থ হলেও stream chunked fallback-এ 1347 সেভ',
      () async {
    // path_provider/plugin ব্যর্থ অনুকরণ: সব file write fail।
    Store.instance.packWriteOverride =
        (String name, String contents) async =>
            (false, 'DL-SAVE-MissingPluginException');
    final String stream = await Store.instance.beginChapterPackStream(
        11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪');
    // 1347 unique + duplicate id আবার (server total-এ থাকতে পারে)।
    final List<Question> all = <Question>[
      for (int i = 1; i <= 1347; i++) _q(i),
    ];
    final Set<String> seen = <String>{};
    for (int i = 0; i < all.length; i += 100) {
      final int end = i + 100 > all.length ? all.length : i + 100;
      final List<Question> fresh = <Question>[
        for (final Question q in <Question>[
          ...all.sublist(i, end),
          if (i == 0) _q(1), // duplicate
        ])
          if (seen.add(q.id)) q,
      ];
      await Store.instance.appendChapterPackStream(stream, fresh);
    }
    expect(seen.length, 1347);
    final (bool ok, String code, int stored) =
        await Store.instance.finishChapterPackStream(
      stream,
      11,
      'উচ্চতর গণিত ১ম পত্র',
      'অধ্যায় ৪',
      expectedTotal: seen.length,
    );
    expect(ok, isTrue, reason: code);
    expect(stored, 1347);

    // Restart: memory ফাঁকা, chunked storage থেকে ফিরবে।
    await Store.instance
        .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
    final int loaded = await Store.instance.ensureChapterPackLoaded(
        11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪');
    expect(loaded, 1347);
  });
}
