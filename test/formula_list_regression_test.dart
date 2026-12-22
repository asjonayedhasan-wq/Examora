import 'dart:io';

import 'package:examelia/auth_service.dart' show packDownloadPercent;
import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter 2026-12-21): সূত্র screen যেন
// "কোন বিষয়ের সূত্র আপলোড হয়েছে দেখা হচ্ছে…" loading-এ
// চিরকাল আটকে না থাকে। List ধীর/ব্যর্থ হলেও বিষয় দেখাবে।
void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();

  // ২০২৬-১২-২২: মেয়াদ-শেষ session token public bucket-এ
  // গিয়ে 401 দিত, list ব্যর্থ হলে সব বিষয় (বাংলা ১ম পত্রসহ)
  // দেখাত আর সূত্র আসত না। এখন list/download সবসময় anon
  // key-তে, আর সূত্রে শুধু সূত্র আছে এমন বিষয়ই থাকে।
  test('formula list uses anon key with timeout and retry', () {
    expect(auth, contains('uploadedFormulaPackNames'));
    expect(auth, contains("'Authorization': 'Bearer \$kSupabaseAnonKey'"));
    expect(auth, contains('timeout(const Duration(seconds: 15))'));
  });

  test('formula screen shows only subjects with formulas', () {
    expect(screens, contains('শুধু সূত্র আছে এমন বিষয়'));
    expect(screens, isNot(contains('final bool listFallback')));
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
