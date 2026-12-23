import 'dart:io';

import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// akter ২০২৬-১২-২৪: Intermediate Higher Math সিলেক্ট করে Class 3
// প্রশ্ন বানানোতে গেলে সেগুলো ওখানে দেখাত + দুই বিষয় মেশানোর
// সতর্কতা আসত। Draft এখন প্রতি class+subject আলাদা।
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Store.instance.clearSelected();
  });

  test('selection draft is separate per class and subject', () {
    final Store store = Store.instance;
    store.toggleSelected('hm1', classNo: 11, subject: 'উচ্চতর গণিত ১ম পত্র');
    store.toggleSelected('hm2', classNo: 11, subject: 'উচ্চতর গণিত ১ম পত্র');

    // Class 3-তে গেলে Higher Math draft দেখাবে না।
    expect(store.selectedCountFor(3, 'গণিত'), 0);
    expect(store.selectedIdsFor(3, 'গণিত'), isEmpty);
    // একই ক্লাসের অন্য বিষয়েও নয়।
    expect(store.selectedCountFor(11, 'পদার্থবিজ্ঞান ১ম পত্র'), 0);
    // ফিরে এলে আগের draft-ই আছে।
    expect(store.selectedIdsFor(11, 'উচ্চতর গণিত ১ম পত্র'),
        <String>['hm1', 'hm2']);

    store.toggleSelected('c3a', classNo: 3, subject: 'গণিত');
    expect(store.selectedIdsFor(3, 'গণিত'), <String>['c3a']);
    expect(store.selectedCountFor(11, 'উচ্চতর গণিত ১ম পত্র'), 2);
  });

  test('clearing one draft keeps the other draft', () {
    final Store store = Store.instance;
    store.selectAll(<String>['hm1'], classNo: 11, subject: 'উচ্চতর গণিত');
    store.selectAll(<String>['c3a', 'c3b'], classNo: 3, subject: 'গণিত');
    // সেট সেভের পর শুধু ওই draft মোছে।
    store.clearSelected(classNo: 3, subject: 'গণিত');
    expect(store.selectedCountFor(3, 'গণিত'), 0);
    expect(store.selectedIdsFor(11, 'উচ্চতর গণিত'), <String>['hm1']);
  });

  test('reordering one draft does not touch the other', () {
    final Store store = Store.instance;
    store
        .selectAll(<String>['hm1', 'hm2'], classNo: 11, subject: 'উচ্চতর গণিত');
    store.selectAll(<String>['c3a'], classNo: 3, subject: 'গণিত');
    store.setSelectedOrder(<String>['hm2', 'hm1'],
        classNo: 11, subject: 'উচ্চতর গণিত');
    expect(store.selectedIdsFor(11, 'উচ্চতর গণিত'), <String>['hm2', 'hm1']);
    expect(store.selectedIdsFor(3, 'গণিত'), <String>['c3a']);
  });

  test('active draft is the last touched one', () {
    final Store store = Store.instance;
    store.selectAll(<String>['hm1'], classNo: 11, subject: 'উচ্চতর গণিত');
    store.selectAll(<String>['c3a'], classNo: 3, subject: 'গণিত');
    expect(store.activeSelectionScope(), '3|গণিত');
    expect(store.selectedIdsForScopeKey(store.activeSelectionScope()),
        <String>['c3a']);
  });

  test('screens count and sort only the current draft', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    expect(s, contains('selectedCountFor(_classNo, _subject)'));
    expect(
        s,
        contains(
            'SortScreen(\n                                          classNo: _classNo,'));
    expect(s, contains('selectedIdsFor(_scopeClass!, _scopeSubject!)'));
    expect(s, contains('clearSelected(classNo: _scopeClass'));
    // পুরনো global count বার আর নেই।
    expect(
        s, isNot(contains('final int n = Store.instance.selectedIds.length')));
  });

  test('Live Exam create has Auto questions option', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    expect(s, contains("AutoQuestionScreen(pickForExam: true)"));
    expect(s, contains("'Auto প্রশ্ন"));
    expect(s, contains("if (_source == 'auto') return _autoQuestions;"));
    expect(s, contains('পরীক্ষায় যোগ করো'));
  });

  test('paper screen has no watermark notice, Settings keeps toggle', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    expect(s,
        isNot(contains('এটা শুধু Settings থেকে বদলানো যায়, এখান থেকে নয়')));
    expect(s, contains("title: Text('Examelia watermark'"));
    expect(s, contains('value: store.watermarkEnabled'));
  });
}
