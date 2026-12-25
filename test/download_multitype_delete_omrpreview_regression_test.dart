import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String paper = File('lib/paper_pdf.dart').readAsStringSync();
  final String periodic = File('lib/periodic_table.dart').readAsStringSync();

  test('formula download streams with percent, retries, apikey only', () {
    expect(auth, contains('Future<String?> downloadFormulaPack('));
    expect(auth, contains('downloadPackFileViaEngine'));
    expect(auth, contains('Range'));
    expect(auth, contains('DownloadNetworkException'));
    expect(auth, isNot(contains("Bearer \$kSupabaseAnonKey")));
  });

  test('chapter download exact-index first, regex/RPC fallback', () {
    // ২০২৬-১২-২৫: ভারী RPC/regex query timeout-এ network
    // failure হতো; এখন exact chapter eq index ধরে আগে।
    expect(auth, contains("q.inFilter('chapter', <String>{"));
    expect(auth, contains('chapterFilterRegex(chapterFilter)'));
    expect(auth, contains("cq = cq.eq('chapter', chapter)"));
    expect(auth, contains('chapter.isNotEmpty ? 100 : 400'));
  });

  test('question type multi-select in Practice/Make and Search', () {
    expect(screens, contains('final Set<String> _types = <String>{};'));
    expect(screens, contains('types: Set<String>.of(_types)'));
    expect(auth, contains("query.inFilter('type', effectiveTypes.toList())"));
    expect(auth, contains('effectiveTypes.length <= 1'));
  });

  test('author delete beside edit, confirm, server update', () {
    expect(screens, contains('Icons.delete_outline'));
    expect(screens, contains('authorDeleteQuestion(q.id)'));
    expect(screens, contains('_authorDeleted'));
    expect(auth, contains("'is_deleted': true"));
    expect(auth, contains(".select('id')"));
  });

  test('OMR Generate only, then in-app preview with Download', () {
    expect(screens, contains("const Text('Generate')"));
    expect(screens, isNot(contains('Generate / Download')));
    expect(paper, contains('_omrPreview'));
    expect(paper, contains('_startOmrDownload'));
    expect(paper, contains('Icons.download_outlined'));
    // Options (incl. english) pass straight to the vector builder.
    expect(paper, contains('options: widget.omrOptions'));
  });

  test('periodic legend English on top, Bangla below, tap highlight', () {
    expect(periodic, contains("('Alkali metals', 'ক্ষার ধাতু')"));
    expect(periodic, contains("('Alkaline earth metals', 'মৃৎক্ষার ধাতু')"));
    expect(periodic, contains("('Transition metals', 'অবস্থান্তর ধাতু')"));
    expect(periodic, contains('_catNames(cat).\$1'));
    expect(periodic, contains('_catNames(cat).\$2'));
    expect(periodic, contains('_cat = _cat == cat ? null : cat'));
    expect(periodic, contains('fitCell'));
    expect(periodic, contains('_toggleRotate'));
    expect(periodic, contains('DeviceOrientation.landscapeLeft'));
    expect(periodic, contains('DeviceOrientation.portraitUp'));
    expect(periodic,
        contains('setPreferredOrientations(DeviceOrientation.values)'));
  });
}
