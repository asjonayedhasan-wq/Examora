import 'dart:io';

import 'package:examelia/auth_service.dart' show packDownloadPercent;
import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter 2026-12-21): সূত্র screen যেন
// "কোন বিষয়ের সূত্র আপলোড হয়েছে দেখা হচ্ছে…" loading-এ
// চিরকাল আটকে না থাকে। List ধীর/ব্যর্থ হলেও বিষয় দেখাবে।
void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();

  test('formula list call has short timeout', () {
    expect(auth, contains(".list(path: '\$classNo')"));
    expect(auth, contains('timeout(const Duration(seconds: 5))'));
  });

  test('formula screen has overall loading watchdog', () {
    expect(screens, contains('timeout(const Duration(seconds: 6),'));
    expect(screens, contains('onTimeout: () => <void>[]'));
    expect(screens, contains('_loadingList = false'));
  });

  test('list failure falls back to downloadable subjects', () {
    expect(screens, contains('final bool listFallback'));
    expect(screens, contains('_allSubjects(_classNo)'));
  });

  test('pack download percent is real, never faked', () {
    expect(packDownloadPercent(0, 1000), 0);
    expect(packDownloadPercent(500, 1000), 50);
    expect(packDownloadPercent(1000, 1000), 100);
    expect(packDownloadPercent(1500, 1000), 100);
    // মোট size জানা না থাকলে percent নয় (KB দেখাবে)।
    expect(packDownloadPercent(500, null), isNull);
    expect(packDownloadPercent(500, 0), isNull);
  });

  test('formula and passage download report byte progress', () {
    expect(auth, contains('PackDownloadProgress'));
    expect(auth, contains('response.contentLength'));
    expect(auth, contains('onProgress?.call(bytes.length, total)'));
    // Streaming ব্যর্থ হলে আগের download fallback থাকবে।
    expect(auth, contains('.download(path)'));
    expect(screens, contains('showFilePackDownloading'));
    expect(screens, contains('downloadFormulaPack('));
    expect(screens, contains('onProgress: onProgress'));
  });
}
