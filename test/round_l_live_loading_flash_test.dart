import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// akter ২০২৬-১২-২৫: Live Exam screen-এ প্রথমে লাল
// "Supabase ... run করতে হবে" লেখা flash হয়ে তারপর বানানো
// পরীক্ষা আসত। Load চলাকালীন শুধু loading, লাল setup লেখা
// শুধু load শেষ + তালিকা খালি + সত্যিকারের error হলে।
void main() {
  final String src = File('lib/screens.dart').readAsStringSync();

  test('live lists use patient rpc, no setup flash', () {
    expect(src, contains('_liveRpcPatient'));
    expect(src, contains("_liveRpcPatient('examelia_live_my_exams')"));
    expect(src, contains("_liveRpcPatient('examelia_live_my_results')"));
    expect(src, contains('পরীক্ষাগুলো আসছে…'));
    expect(src, contains('Loading exams…'));
    // error শুধু loading শেষ + দুই তালিকাই খালি হলে
    expect(src, contains('} else if (_listError != null &&'));
    expect(src, contains('_myExams.isEmpty &&'));
    // load শুরুর মুহূর্তে আগের error মুছে যায়
    expect(src, contains('_loadingLists = true;'));
  });

  test('live results loading state before error', () {
    expect(src, contains('ফলাফল আসছে…'));
    expect(src, contains('_loading && data == null'));
    expect(src, contains('_error != null && data == null'));
  });

  test('created exam code visible with copy', () {
    expect(src, contains('liveCodeCopyButton'));
    expect(src, contains('Code copy করো'));
    expect(src, contains('পরীক্ষার code:'));
    expect(src, contains('Exam code:'));
  });

  test('live management: delete all, new-only rules', () {
    final String sql = File('supabase/examelia-live-management-run-once.sql')
        .readAsStringSync();
    expect(sql, contains('examelia_live_delete_exam'));
    expect(sql, contains('examelia_live_rename'));
    expect(sql, contains('examelia_live_cleanup_expired'));
    // আগের পরীক্ষা সুরক্ষিত: auto-delete/edit শুধু managed
    expect(sql, contains('managed boolean not null default false'));
    expect(sql, contains('where managed and created_at'));
    expect(src, contains("raw['managed'] == true"));
    expect(src, contains('examelia-live-exams'));
    expect(src, contains('_liveCleanupExpired'));
    expect(src, contains('_deleteSelected'));
    expect(sql, contains("interval '15 days'"));
  });

  test('marker -l', () {
    expect(File('lib/theme.dart').readAsStringSync(),
        contains('build 2026.12.25-l'));
  });
}
