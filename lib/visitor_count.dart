// fo (akter, 2026-12-31): visitor শুধু সংখ্যা — পরিচয় নয়।
// প্রতি device/browser-এ একটা এলোমেলো key, দিনে একবারই
// server-এ পাঠানো হয়; server-এ (visitor_key, দিন) একটাই
// row, তাই আজকের visitor আর মোট visitor দুটোই সত্যি
// unique সংখ্যা। SQL: examelia-visitor-count-run-once.sql
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

bool _visitRecordStarted = false;

/// দিনে একবার visit record (background, ব্যর্থ হলে চুপ —
/// SQL চালানো না থাকলেও app-এর কিছু আটকাবে না)।
Future<void> recordAppVisitOnce({required bool isGuest}) async {
  if (_visitRecordStarted) return;
  _visitRecordStarted = true;
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final DateTime now = DateTime.now();
    final String today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    if (prefs.getString('examelia_visit_day_v1') == today) return;
    String? key = prefs.getString('examelia_visitor_key_v1');
    if (key == null || key.isEmpty) {
      final Random r = Random.secure();
      key = List<int>.generate(16, (_) => r.nextInt(256))
          .map((int b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      await prefs.setString('examelia_visitor_key_v1', key);
    }
    await Supabase.instance.client
        .rpc<dynamic>('record_app_visit', params: <String, dynamic>{
          'p_visitor_key': key,
          'p_is_guest': isGuest,
        })
        .timeout(const Duration(seconds: 10));
    await prefs.setString('examelia_visit_day_v1', today);
  } catch (_) {
    // SQL না চললে/ offline হলে পরেরবার আবার চেষ্টা হবে।
    _visitRecordStarted = false;
  }
}

/// পরিচালনার জন্য আজকের + মোট visitor (server RPC,
/// is_author যাচাই server-এই)। SQL না চললে null।
Future<({int today, int total})?> fetchVisitorStats() async {
  try {
    final dynamic res = await Supabase.instance.client
        .rpc<dynamic>('author_visit_stats')
        .timeout(const Duration(seconds: 15));
    if (res is Map) {
      final int today = (res['today'] as num?)?.toInt() ?? 0;
      final int total = (res['total'] as num?)?.toInt() ?? 0;
      return (today: today, total: total);
    }
  } catch (_) {}
  return null;
}
