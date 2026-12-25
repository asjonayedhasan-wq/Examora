import 'dart:io';

import 'package:examelia/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// akter, ২০২৬-১২-২৫ 13:44 screenshot: 1347/1347 এসেও
// 'could not be saved ... (DL-SAVE-MARKER)' — pack file সেভ
// হলেও marker শুধু SharedPreferences-এ লিখতে গিয়ে ব্যর্থ।
// এখন marker/index pack folder-এর index file-এ, prefs শুধু
// cache; prefs ব্যর্থ হলেও download সফল, restart-এ offline
// marker/count index file থেকে ফিরবে।
Question _q(int i) => Question(
      id: 'hm-$i',
      classNo: 11,
      division: 'বিজ্ঞান',
      subject: 'উচ্চতর গণিত ১ম পত্র',
      chapter: 'অধ্যায় ৪',
      source: 'textbook',
      type: i % 2 == 0 ? 'cq' : 'mcq',
      stem: 'প্রশ্ন $i',
      options: const <String>['ক', 'খ', 'গ', 'ঘ'],
      answer: 'সমাধান $i',
      explanation: '',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('examelia_marker_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => tmp.path,
    );
    // পুরনো বিশাল prefs cache string-এর অনুকরণ।
    SharedPreferences.setMockInitialValues(<String, Object>{
      'examelia_remote_cache_v1': 'x' * (2 * 1024 * 1024),
      'examelia_pack_cache_v2_11|উচ্চতর গণিত ১ম পত্র':
          'y' * (2 * 1024 * 1024),
    });
    Store.instance.debugFailMarkerPrefs = false;
    Store.instance.packWriteOverride = null;
    await Store.instance
        .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
  });
  tearDown(() async {
    Store.instance.debugFailMarkerPrefs = false;
    Store.instance.packWriteOverride = null;
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('marker prefs ব্যর্থ হলেও index file-এ download সফল + offline',
      () async {
    // ৬০ প্রশ্ন stream করে pack file-এ সেভ (আসল পথের মতো)।
    final String stream = await Store.instance.beginChapterPackStream(
        11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪');
    await Store.instance.appendChapterPackStream(
        stream, <Question>[for (int i = 1; i <= 60; i++) _q(i)]);
    final (bool ok, String code, int stored) =
        await Store.instance.finishChapterPackStream(
      stream,
      11,
      'উচ্চতর গণিত ১ম পত্র',
      'অধ্যায় ৪',
      expectedTotal: 60,
    );
    expect(ok, isTrue, reason: code);
    expect(stored, 60);

    // Marker-এর prefs লেখা ব্যর্থ করানো — তবু সফল হতে হবে।
    Store.instance.debugFailMarkerPrefs = true;
    final (bool marked, String markerCode) = await Store.instance
        .markChapterDownloaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪');
    expect(marked, isTrue, reason: markerCode);
    expect(
        Store.instance
            .isChapterDownloaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪'),
        isTrue);

    // পুরনো বিশাল cache string পরিষ্কার হয়েছে।
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('examelia_remote_cache_v1'), isNull);
    expect(
        prefs.getString('examelia_pack_cache_v2_11|উচ্চতর গণিত ১ম পত্র'),
        isNull);

    // Restart অনুকরণ: memory marker/count ফাঁকা, index file
    // থেকে ফিরবে; প্রশ্ন pack file থেকে lazy load।
    await Store.instance.reloadPackIndexForTest();
    expect(
        Store.instance
            .isChapterDownloaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪'),
        isTrue);
    expect(
        Store.instance.chapterPackStoredCount(
            11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪'),
        60);
    await Store.instance
        .applyRemoteQuestions(<Question>[], <String>{}, persist: false);
    final int loaded = await Store.instance.ensureChapterPackLoaded(
        11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪');
    expect(loaded, 60);
    // Offline CQ filter + page 2 (25/page): CQ ৩০টা, page 2-তে ৫টা।
    final List<Question> cq = Store.instance
        .questionsForSubject(11, 'উচ্চতর গণিত ১ম পত্র')
        .where((Question q) => q.type == 'cq')
        .toList();
    expect(cq.length, 30);
    expect(cq.sublist(25).length, 5);
  });

  test('index file + prefs দুটোই ব্যর্থ হলে কারণসহ code', () async {
    Store.instance.debugFailMarkerPrefs = true;
    Store.instance.packWriteOverride =
        (String name, String contents) async =>
            (false, 'DL-SAVE-FileSystem13');
    final (bool marked, String markerCode) = await Store.instance
        .markChapterDownloaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৯');
    expect(marked, isFalse);
    expect(markerCode, contains('DL-SAVE-MARKER'));
    expect(
        Store.instance
            .isChapterDownloaded(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৯'),
        isFalse);
  });
}
