import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('english mode: language change rebuilds const tab subtrees', () {
    final String main = File('lib/main.dart').readAsStringSync();
    // const HomeTab থাকলে ভাষা বদলেও Practice/Make/Download
    // কার্ড বাংলাতেই আটকে থাকত।
    expect(main, isNot(contains('const HomeTab()')));
    expect(main, contains('Store.instance.addListener(_onStoreChanged)'));
    expect(main, contains('e.markNeedsBuild()'));
    final String screens = File('lib/screens.dart').readAsStringSync();
    expect(screens, contains("tr('প্র্যাকটিস', 'Practice')"));
    expect(screens, contains("tr('প্রশ্ন বানানো', 'Make questions')"));
    expect(screens, contains("'Download & read offline'"));
    // সূত্রে ক্লাসের নাম English mode-এ Class, ক্লাস নয়।
    expect(screens, isNot(contains('className(')));
    final String i18n = File('lib/i18n.dart').readAsStringSync();
    expect(i18n, contains('String subjectLabel('));
    expect(i18n, contains("'রসায়ন': 'Chemistry'"));
  });
}
