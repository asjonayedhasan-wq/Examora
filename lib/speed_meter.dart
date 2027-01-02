// Speed meter (akter, 2026-12-29): কোন screen-এ scroll
// কতটা আটকায় মাপা হয়, আন্দাজে fix নয়। শুধু যোগফল
// রাখা হয় (কোনো বড় buffer নয়), তাই meter নিজে app
// ধীর করে না। Settings → Speed report থেকে copy করে
// Muse-কে paste করা যায়।
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:shared_preferences/shared_preferences.dart';

import 'pack_file_stub.dart' if (dart.library.io) 'pack_file_io.dart';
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

  // hh: main.dart ডাকত, method ছিল না — build ভাঙত।
  final List<String> _errors = <String>[];
  void recordError(String type) {
    if (_errors.length < 20) _errors.add(type);
  }

  void _onTimings(List<ui.FrameTiming> timings) {
    // Cap: একবারে বেশি এলে শেষ 120টাই হিসাব — meter
    // নিজে ভারী হবে না।
    final List<ui.FrameTiming> list =
        timings.length > 120 ? timings.sublist(timings.length - 120) : timings;
    final _Agg agg = _byScreen.putIfAbsent(_screen, () => _Agg());
    for (final ui.FrameTiming t in list) {
      // eo: totalSpan-এ vsync অপেক্ষা (idle) থাকে — 60Hz-এ
      // মসৃণ frame-ও ~16.7ms দেখিয়ে সব screen-ই janky
      // মনে হতো। আসল কাজ = build + raster।
      final double total =
          (t.buildDuration.inMicroseconds + t.rasterDuration.inMicroseconds) /
              1000.0;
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
    // cz: আগে একটা key পড়তে ব্যর্থ হলেই পুরো prefs লাইন
    // "read failed" হতো, আর বড় List join() করে মাপা হতো।
    // এখন key ধরে ধরে try, join ছাড়া দৈর্ঘ্য যোগ, ব্যর্থ
    // হলে আসল error-এর ধরনটাও report-এ থাকে।
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 5));
      int bytes = 0;
      String biggestKey = '';
      int biggest = 0;
      int failedKeys = 0;
      // ey: সবচেয়ে বড় ৩ key — কোন copy prefs ভারী করছে
      // report-এই দেখা যাবে (মান নয়, শুধু নাম+আকার)।
      final List<(String, int)> sizes = <(String, int)>[];
      final Set<String> keys = prefs.getKeys();
      for (final String k in keys) {
        int n = 8;
        try {
          final Object? v = prefs.get(k);
          if (v is String) {
            n = v.length;
          } else if (v is List) {
            n = 0;
            for (final Object? e in v) {
              n += e is String ? e.length : 8;
            }
          }
        } catch (_) {
          failedKeys++;
        }
        bytes += n + k.length;
        if (n > biggest) {
          biggest = n;
          biggestKey = k;
        }
        if (n > 32 * 1024) sizes.add((k, n));
      }
      sizes.sort(((String, int) a, (String, int) b) => b.$2.compareTo(a.$2));
      // eo: String.length অক্ষর-সংখ্যা, byte নয় (বাংলা
      // UTF-8-এ ৩ byte) — 'KB' বলে কম দেখাত, এখন K chars।
      b.writeln(
          'prefs: ${(bytes / 1024).toStringAsFixed(0)} K chars, ${keys.length} keys, biggest: $biggestKey ${(biggest / 1024).toStringAsFixed(0)} K chars'
          '${failedKeys > 0 ? ', unreadable keys: $failedKeys' : ''}');
      for (final (String k, int n) in sizes.take(3)) {
        b.writeln(
            'prefs large key: $k ${(n / 1024).toStringAsFixed(0)} K chars');
      }
    } catch (e) {
      // ey: শুধু type নয়, আসল code/message-ও (মান/secret
      // নয়, 120 অক্ষরে কাটা) — size/binder, corrupt, নাকি
      // timeout, report দেখেই বোঝা যাবে।
      String detail = '';
      if (e is PlatformException) {
        final String msg = (e.message ?? '').replaceAll('\n', ' ');
        detail =
            ' code=${e.code}${msg.isEmpty ? '' : ' msg=${msg.length > 120 ? msg.substring(0, 120) : msg}'}';
      }
      b.writeln('prefs: read failed (${e.runtimeType}$detail)');
    }
    b.writeln(Store.prefsHealthReport);
    b.writeln('cached questions in memory: ${Store.instance.questions.length}');
    b.writeln('saved sets: ${Store.instance.sets.length}');
    // en: না ঢুকলেও সব জায়গার ঝুঁকি detect — pack file
    // সংখ্যা/আকার, memory data; বড় হলে কোন screen ধীর
    // হবে তার কারণসহ নিচে।
    try {
      final List<String> packs =
          await listPackFileNames().timeout(const Duration(seconds: 5));
      // eo: প্রতি file পরপর await নয় (শত শত pack-এ report
      // ঝুলত), timeout-সহ parallel।
      final List<int> lengths =
          await Future.wait<int>(packs.map((String n) => packFileLength(n)))
              .timeout(const Duration(seconds: 5));
      int packBytes = 0;
      for (final int len in lengths) {
        packBytes += len;
      }
      b.writeln(
          'pack files: ${packs.length}, ${(packBytes / 1048576).toStringAsFixed(1)} MB');
    } catch (e) {
      b.writeln('pack files: read failed (${e.runtimeType})');
    }
    b.writeln('');
    b.writeln('risk probe (not visited screens included):');
    final int cachedQ = Store.instance.questions.length;
    b.writeln(cachedQ > 20000
        ? '- memory questions $cachedQ: subject scan/filter slow risk (Make/Auto/Search)'
        : '- memory questions $cachedQ: ok');
    b.writeln(Store.instance.sets.length > 100
        ? '- saved sets ${Store.instance.sets.length}: Saved/Sort slow risk'
        : '- saved sets ${Store.instance.sets.length}: ok');
    b.writeln('');
    b.writeln(
        'screen | frames | avg ms | worst ms | >16 | >32 | >100 | build avg | raster avg');
    final List<MapEntry<String, _Agg>> rows = _byScreen.entries.toList()
      ..sort((a, c) {
        final int byJank = c.value.over32.compareTo(a.value.over32);
        // eo: সমান jank-এ নামের ক্রম — report প্রতি বার
        // একই রকম, তুলনা করা যায়।
        return byJank != 0 ? byJank : a.key.compareTo(c.key);
      });
    if (rows.isEmpty) {
      b.writeln('(no frames measured yet — scroll some screens first)');
    }
    const List<String> knownScreens = <String>[
      'Home',
      'Bookshelf',
      'Board',
      'Make',
      'Saved',
      'Settings',
      'Subject',
      'Chapter shelf',
      'Make Question',
      'Practice list',
      'Practice',
      'Make Auto Question',
      'Sort set',
      'Saved set',
      'Paper preview',
      'Answer key',
      'Self Test setup',
      'Self Test',
      'Search',
      'Board paper',
      'Live Exam home',
      'Live Exam take',
      'Live Exam results',
      'Download centre',
      'Notifications',
      'Passage pack',
      'Formula home',
      'Formula pack',
      'Formula chapter',
    ];
    for (final MapEntry<String, _Agg> e in rows) {
      final _Agg a = e.value;
      if (a.frames == 0) continue;
      final double avg = a.sumMs / a.frames;
      final double buildAvg = a.buildSumMs / a.frames;
      final double rasterAvg = a.rasterSumMs / a.frames;
      // en: কারণ অনুমান মাপ থেকেই — raster বেশি = paint/
      // shadow/image/math; build বেশি = rebuild/scan;
      // worst বিশাল = network/decode/prefs block।
      final String cause = avg <= 16.7 && a.worstMs <= 100
          ? 'ok'
          : rasterAvg > buildAvg * 1.5 && rasterAvg > 8
              ? 'raster/paint heavy (shadow/image/math figure)'
              : buildAvg > 8
                  ? 'build/rebuild or data scan heavy'
                  : a.worstMs > 500
                      ? 'long block (network/decode/prefs write)'
                      : 'mixed jank';
      b.writeln('${e.key} | ${a.frames} | '
          '${avg.toStringAsFixed(1)} | '
          '${a.worstMs.toStringAsFixed(0)} | ${a.over16} | ${a.over32} | '
          '${a.over100} | ${buildAvg.toStringAsFixed(1)} | '
          '${rasterAvg.toStringAsFixed(1)} | cause: $cause');
    }
    final List<String> notVisited = <String>[
      for (final String name in knownScreens)
        if (!_byScreen.containsKey(name)) name,
    ];
    if (notVisited.isNotEmpty) {
      b.writeln('');
      b.writeln(
          'not visited yet (frame data নেই, risk probe ওপরে): ${notVisited.join(', ')}');
    }
    return b.toString();
  }
}
