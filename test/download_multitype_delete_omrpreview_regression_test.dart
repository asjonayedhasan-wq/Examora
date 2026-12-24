import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String paper = File('lib/paper_pdf.dart').readAsStringSync();
  final String periodic = File('lib/periodic_table.dart').readAsStringSync();

  test('formula download streams with percent, retries, apikey only', () {
    expect(auth, contains('Future<String?> downloadFormulaPack('));
    expect(auth, contains('attempt < 4'));
    expect(auth, contains('onProgress?.call(bytes.length, total)'));
    expect(auth, isNot(contains("Bearer \$kSupabaseAnonKey")));
  });

  test('chapter download count uses prefix match like the download', () {
    expect(auth, contains('chapterFilterRegex(chapter)'));
    expect(auth, isNot(contains("cq = cq.eq('chapter', chapter)")));
    expect(auth, contains('chapter.isNotEmpty ? 200 : 400'));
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
    expect(screens, contains("tr('Generate', 'Generate')"));
    expect(screens, isNot(contains('Generate / Download')));
    expect(paper, contains('_omrPreview'));
    expect(paper, contains('_startOmrDownload'));
    expect(paper, contains('Icons.download_outlined'));
    expect(paper, contains('english: o.english'));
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
