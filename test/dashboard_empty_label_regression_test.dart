import 'dart:io';

import 'package:examelia/screens.dart' show emptyChapterLabel;
import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter, ২০২৬-১২-২১): download না থাকলে
// 'প্রশ্ন নেই' লেখা আসবে না; Dashboard server timeout-এ
// পুরোপুরি error হবে না — আগের হিসাব + নিজে থেকে retry।
void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String author = File('lib/author_screens.dart').readAsStringSync();
  final String sql = File('supabase/speed_indexes.sql').readAsStringSync();

  test('not downloaded chapter never says no questions', () {
    expect(emptyChapterLabel(false), isNot(contains('প্রশ্ন নেই')));
    // Pagination যুগে (২০২৬-১২-২২): download না থাকলেও
    // খুললেই database থেকে প্রশ্ন আসে, তাই label-এ download নয়।
    expect(emptyChapterLabel(false), contains('খুললেই প্রশ্ন আসবে'));
    expect(emptyChapterLabel(true), contains('প্রশ্ন নেই'));
    expect(screens, contains('emptyQuestionsView(context'));
    expect(screens, contains('অধ্যায় download'));
  });

  test('dashboard survives server timeout: cache, retry, per-class', () {
    expect(auth, contains('cachedDashboardRows'));
    expect(auth, contains('_dashboardRpcByClass'));
    expect(auth, contains('examelia_dashboard_counts_class'));
    expect(auth, contains('_authorCountsCacheKey'));
    // আগের সেভ করা হিসাব merge-এ থাকে, error throw শুধু
    // একদম কিছুই না থাকলে।
    expect(auth, contains('savedRows'));
    expect(author, contains('cachedDashboardRows()'));
    expect(author, isNot(contains('Dashboard আসেনি')));
    expect(author, contains('Duration(seconds: 20)'));
  });

  test('speed sql is safe to run again', () {
    expect(sql, contains('create index if not exists'));
    expect(sql, contains('create or replace function'));
    expect(sql, contains('drop policy if exists'));
    expect(sql, contains('examelia_dashboard_counts_class'));
    expect(sql, isNot(contains('drop table')));
    expect(sql, isNot(contains('delete from')));
  });
}
