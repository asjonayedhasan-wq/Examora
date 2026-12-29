// Speed meter (akter, 2026-12-29): কোন screen-এ scroll
// কতটা আটকায় মাপা হয়, আন্দাজে fix নয়। শুধু যোগফল
// রাখা হয় (কোনো বড় buffer নয়), তাই meter নিজে app
// ধীর করে না। Settings → Speed report থেকে copy করে
// Muse-কে paste করা যায়।
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';
import 'theme.dart';

class _Agg {
  int frames = 0;
  double sumMs = 0;
  double worstMs = 0;
  double buildSumMs = 0;
  double rasterSumMs = 0;
  int over16 = 0;
  int over32 = 0;
  int over100 = 0;
}

class SpeedMeter {
  SpeedMeter._();
  static final SpeedMeter instance = SpeedMeter._();

  String _screen = 'Home';
  bool _started = false;
  final DateTime _since = DateTime.now();
  final Map<String, _Agg> _byScreen = <String, _Agg>{};

  void start() {
    if (_started) return;
    _started = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  /// বর্তমান screen-এর নাম; একই নাম বারবার এলে কিছু হয় না।
  void mark(String screen) {
    if (screen.isNotEmpty) _screen = screen;
  }

  void _onTimings(List<ui.FrameTiming> timings) {
    // Cap: একবারে বেশি এলে শেষ 120টাই হিসাব — meter
    // নিজে ভারী হবে না।
    final List<ui.FrameTiming> list =
        timings.length > 120 ? timings.sublist(timings.length - 120) : timings;
    final _Agg agg = _byScreen.putIfAbsent(_screen, () => _Agg());
    for (final ui.FrameTiming t in list) {
      final double total = t.totalSpan.inMicroseconds / 1000.0;
      agg.frames++;
      agg.sumMs += total;
      agg.buildSumMs += t.buildDuration.inMicroseconds / 1000.0;
      agg.rasterSumMs += t.rasterDuration.inMicroseconds / 1000.0;
      if (total > agg.worstMs) agg.worstMs = total;
      if (total > 16) agg.over16++;
      if (total > 32) agg.over32++;
      if (total > 100) agg.over100++;
    }
  }

  Future<String> report() async {
    final StringBuffer b = StringBuffer();
    b.writeln('Examelia speed report');
    b.writeln('marker: $kBuildMarker');
    b.writeln('platform: ${kIsWeb ? 'web' : 'mobile'}');
    b.writeln(
        'measured for: ${DateTime.now().difference(_since).inSeconds}s since app start');
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      int bytes = 0;
      String biggestKey = '';
      int biggest = 0;
      for (final String k in prefs.getKeys()) {
        final Object? v = prefs.get(k);
        final int n = v is String
            ? v.length
            : v is List
                ? v.join().length
                : 8;
        bytes += n + k.length;
        if (n > biggest) {
          biggest = n;
          biggestKey = k;
        }
      }
      b.writeln(
          'prefs: ${(bytes / 1024).toStringAsFixed(0)} KB, ${prefs.getKeys().length} keys, biggest: $biggestKey ${(biggest / 1024).toStringAsFixed(0)} KB');
    } catch (_) {
      b.writeln('prefs: read failed');
    }
    b.writeln('cached questions in memory: ${Store.instance.questions.length}');
    b.writeln('saved sets: ${Store.instance.sets.length}');
    b.writeln('');
    b.writeln('screen | frames | avg ms | worst ms | >16 | >32 | >100 | build avg | raster avg');
    final List<MapEntry<String, _Agg>> rows = _byScreen.entries.toList()
      ..sort((a, c) => c.value.over32.compareTo(a.value.over32));
    if (rows.isEmpty) {
      b.writeln('(no frames measured yet — scroll some screens first)');
    }
    for (final MapEntry<String, _Agg> e in rows) {
      final _Agg a = e.value;
      if (a.frames == 0) continue;
      b.writeln('${e.key} | ${a.frames} | '
          '${(a.sumMs / a.frames).toStringAsFixed(1)} | '
          '${a.worstMs.toStringAsFixed(0)} | ${a.over16} | ${a.over32} | '
          '${a.over100} | ${(a.buildSumMs / a.frames).toStringAsFixed(1)} | '
          '${(a.rasterSumMs / a.frames).toStringAsFixed(1)}');
    }
    return b.toString();
  }
}
