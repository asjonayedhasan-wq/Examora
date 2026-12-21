import 'dart:io';

import 'package:examelia/auth_service.dart'
    show packDivisionsFor, packZeroIsFailure;
import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter-এর video, ২০২৬-১২-২২): Intermediate
// বিষয়ে download popup -> সব অধ্যায়ে 'Download করলেই প্রশ্ন
// আসবে' -> মোট ০টি -> আবার download, loop। কারণের পথ:
// session না থাকলে RLS 0 row দেয় / বড় বিষয়ে পুরো-subject
// query timeout, আর code 0 row-কে সফল ধরে ফাঁকা খুলত।
void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String main = File('lib/main.dart').readAsStringSync();
  final String workflow =
      File('.github/workflows/build.yml').readAsStringSync();

  test('common subject downloads from any division entry point', () {
    // বাংলা ১ম পত্র সাধারণ বিষয়: বিজ্ঞান screen থেকে খুললেও
    // সাধারণ/ফাঁকা/সব বিভাগের row আসবে, 0 row হবে না।
    final List<String>? divs = packDivisionsFor(11, 'বাংলা ১ম পত্র', 'বিজ্ঞান');
    expect(divs, isNotNull);
    expect(divs, containsAll(<String>['বিজ্ঞান', 'সাধারণ', '', 'মানবিক']));
    // উচ্চতর গণিত ২য় পত্রও একইভাবে সব বিভাগ ধরে।
    final List<String>? hm =
        packDivisionsFor(11, 'উচ্চতর গণিত ২য় পত্র', 'বিজ্ঞান');
    expect(hm, containsAll(<String>['বিজ্ঞান', 'সাধারণ', '']));
    // Admission বাংলা সব বিভাগের নামে আছে: যেকোনো বিভাগ
    // থেকে খুললেও সব row আসবে।
    expect(packDivisionsFor(13, 'বাংলা', 'বিজ্ঞান'),
        containsAll(<String>['মানবিক', 'ব্যবসায় শিক্ষা', 'সাধারণ']));
    // SSC সাধারণ বিষয় ব্যবসায় screen থেকেও।
    expect(packDivisionsFor(9, 'বাংলা ১ম পত্র', 'ব্যবসায় শিক্ষা'),
        containsAll(<String>['সাধারণ', 'বিজ্ঞান', 'মানবিক']));
    // Class 12 এলেও HSC (11) হিসেবেই।
    expect(packDivisionsFor(12, 'বাংলা ১ম পত্র', 'মানবিক'),
        contains('সাধারণ'));
  });

  test('zero questions is a failure, never silent success', () {
    expect(
        packZeroIsFailure(fetched: 0, alreadyFetched: 0, hasCache: false),
        isTrue);
    expect(
        packZeroIsFailure(fetched: 0, alreadyFetched: 0, hasCache: true),
        isFalse);
    expect(
        packZeroIsFailure(fetched: 5, alreadyFetched: 0, hasCache: false),
        isFalse);
    expect(auth, contains('throw PackDownloadException('));
    expect(auth, contains('zeroFailure = true;'));
    // Session ছাড়া download শুরুই হবে না (RLS 0 row loop নয়)।
    expect(auth, contains('_ensurePackSession'));
    expect(auth, contains("throw const PackDownloadException('session')"));
  });

  test('chapter-by-chapter is the primary structural path', () {
    expect(auth, contains('<int>[2, 0, 1]'));
    expect(auth, contains('chapterStageDone'));
    // RPC আগে, না থাকলে সরাসরি query fallback।
    expect(auth, contains('examelia_pack_page'));
    expect(auth, contains('_packRpcUsable = false'));
    final String sql =
        File('supabase/examelia-pack-rpc-run-once.sql').readAsStringSync();
    expect(sql, contains('create or replace function public.examelia_pack_page'));
    expect(sql, contains('auth.uid() is not null'));
    expect(sql, contains('questions_speed_pack_chapter_idx'));
  });

  test('failure shows plain message with retry, no empty loop', () {
    expect(screens, contains('প্রশ্ন download হয়নি'));
    expect(screens, contains('আবার চেষ্টা করো'));
    expect(screens, contains('Future<bool> showPackDownloading'));
    // একটাও প্রশ্ন না নামলে ফাঁকা অধ্যায়-তালিকায় ঢোকে না।
    expect(screens, contains('hasSubjectQuestions(classNo, sub)'));
    expect(screens, contains('hasSubjectQuestions(classNo, subject)'));
  });

  test('dashboard large classes are not silently dropped on timeout', () {
    // SSC/HSC dashboard-এ ০টি দেখাত: ভারী RPC ২০s-এ timeout
    // হয়ে [] ফিরত। এখন sequential + ৫৫s + retry।
    expect(auth, contains('const Duration(seconds: 55)'));
    final String sql =
        File('supabase/speed_indexes.sql').readAsStringSync();
    expect(sql, contains('p_class = 9 and q.class_no = 10'));
    expect(sql, contains('p_class = 11 and q.class_no = 12'));
  });

  test('in-app update cannot serve a stale fixed-name APK', () {
    expect(main, contains("url = '\$url?v=\$build'"));
    expect(workflow, contains('vf="\${f%.apk}-\$RUN_NUMBER.apk"'));
    expect(workflow, contains('app-arm64-v8a-release-'));
    expect(workflow, contains('conn.useCaches = false'));
  });
}
