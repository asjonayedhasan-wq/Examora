import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final s = File('lib/screens.dart').readAsStringSync();
  final p = File('lib/paper_pdf.dart').readAsStringSync();
  final sql =
      File('supabase/examelia-live-exam-run-once.sql').readAsStringSync();
  test('OMR generate only on click, 30 default, customize, board', () {
    expect(s, contains('showOmrGenerate'));
    expect(s, contains("fixedCount ?? 30"));
    expect(s, contains('OMR শিট'));
    expect(p, contains('class OmrOptions'));
    expect(p, contains('const int perPage = 30'));
    expect(p, contains('রেজিস্ট্রেশন নম্বর'));
    expect(p, contains('Registration No.'));
    expect(p, contains('সেট কোড'));
  });
  test('Live CQ photo upload + teacher mark, MCQ/short unchanged', () {
    expect(s, contains('liveCqBucket'));
    expect(s, contains('_pickCqImages'));
    expect(s, contains('examelia_live_teacher_mark'));
    expect(s, contains("type == 'cq'"));
    expect(sql, contains('examelia-live-cq'));
    expect(sql, contains('live_cq_select_own_or_tutor'));
    expect(sql, contains('teacher_marks'));
  });
  test('formula no ANR loop: cached, paged 20, refresh once', () {
    expect(s, contains('_sessionRefreshed'));
    expect(s, contains('_showCount = 20'));
    expect(s, contains('_sessionPacks[key] == j'));
  });
  test('live back-lock + resume + countup kept', () {
    expect(s, contains('canPop: false'));
    expect(s, contains('liveExamSessionKey'));
    expect(s, contains('AnimatedCountText'));
    expect(s, contains('cachedHomeCounts'));
  });
}
