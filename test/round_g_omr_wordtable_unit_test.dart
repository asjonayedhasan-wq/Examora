import 'dart:io';
import 'dart:typed_data';

import 'package:examelia/data.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('OMR count stops only 30/40/50, snap up, clamp ends', () {
    expect(kOmrCountStops, <int>[30, 40, 50]);
    expect(snapOmrCount(1), 30);
    expect(snapOmrCount(30), 30);
    expect(snapOmrCount(37), 40);
    expect(snapOmrCount(40), 40);
    expect(snapOmrCount(41), 50);
    expect(snapOmrCount(50), 50);
    expect(snapOmrCount(120), 50);
  });

  test('OMR row metrics shrink for 40/50, 30 unchanged', () {
    expect(omrPdfRowMetrics(30), (15.0, 4.2));
    expect(omrPdfRowMetrics(40).$1, lessThan(15));
    expect(omrPdfRowMetrics(50).$1, lessThan(omrPdfRowMetrics(40).$1));
    expect(omrPdfRowMetrics(50).$2, lessThan(omrPdfRowMetrics(40).$2));
    // 25 rows/column at 50 must fit the 15-row height budget
    // roughly (one page): row height * rows stays bounded.
    final (double b50, double v50) = omrPdfRowMetrics(50);
    expect((b50 + v50 * 2) * 25, lessThan(430));
    expect(omrPreviewRowMetrics(30), (21.0, 4.0));
    expect(omrPreviewRowMetrics(50).$1,
        lessThan(omrPreviewRowMetrics(40).$1));
  });

  test('OMR PDF 30/40/50 each exactly one page', () async {
    for (final int count in <int>[30, 40, 50]) {
      final Uint8List bytes = await buildOmrPdfBytes(
        options: OmrOptions(count: count),
        numbers: List<int>.generate(count, (int i) => i + 1),
      );
      final String head = String.fromCharCodes(bytes.take(5));
      expect(head, '%PDF-');
      // Count page objects (not the /Pages tree node).
      final String body = String.fromCharCodes(bytes);
      final int pages = RegExp(r'/Type\s*/Page[^s]').allMatches(body).length;
      expect(pages, 1, reason: 'count $count must be one page');
    }
  });

  test('dialog stepper only, red min/max note, no count typing', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    expect(s, contains('সর্বনিম্ন ৩০, সর্বোচ্চ ৫০'));
    expect(s, contains('snapOmrCount(widget.initialCount)'));
    expect(s, isNot(contains('parseOmrCount(_count.text')));
    expect(s, contains('rajonayed@gmail.com'));
    expect(s, isNot(contains('asjonayedhasan@gmail.com')));
  });

  test('word meaning two tables side by side, all surfaces', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    expect(s, contains('Widget wordMeaningTables('));
    expect(s, contains('TableBorder.all'));
    // Reading screen + fullscreen both use it.
    expect('wordMeaningTables('.allMatches(s).length,
        greaterThanOrEqualTo(3));
  });

  test('class 1-5 English unit passage entry, honest empty', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    expect(s, contains('normalizeClassNo(classNo) <= 5'));
    expect(s, contains('Unit বেছে Passage পড়ো'));
    expect(s, contains('passage এখনো আপলোড হয়নি — শীঘ্রই আসবে'));
  });

  test('SSC English 1st/2nd sources board+testpaper+extra only', () {
    for (final int c in <int>[6, 7, 8, 9, 11]) {
      for (final String sub in <String>[
        'English 1st Paper',
        'English 2nd Paper'
      ]) {
        expect(sourcesForSubject(c, sub),
            <String>['board', 'school', 'college', 'extra'],
            reason: 'class $c $sub');
        expect(isEnglishPaperSubject(c, sub), isTrue);
      }
    }
    // Class 1-5 unit textbook questions remain.
    expect(isEnglishPaperSubject(5, 'English'), isFalse);
    expect(sourcesForSubject(5, 'English'), contains('textbook'));
    // Other subjects unchanged.
    expect(sourcesForSubject(9, 'গণিত'), contains('textbook'));
    expect(isTextbookInternalSource('textbook'), isTrue);
    expect(isTextbookInternalSource('board'), isFalse);
  });

  test('English 1st shelf only Seen|Unseen, no All Chapters', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    expect(s, contains("box(\n                    'Seen Passage'"));
    expect(s, contains("'Unseen Passage'"));
    expect(s, contains('initialUnseen: unseen'));
    // All-chapters list guarded off for English 1st.
    expect(
        s,
        contains(
            'if (!isEnglishFirstPaper(classNo, subject)) ...<Widget>['));
    // Hard filter in question list too.
    expect(s, contains('isTextbookInternalSource(e.source)'));
  });

  test('about mail replaced in auth_screens, marker -i', () {
    final String a = File('lib/auth_screens.dart').readAsStringSync();
    expect(a, contains('rajonayed@gmail.com'));
    expect(a, isNot(contains('asjonayedhasan@gmail.com')));
    expect(File('lib/theme.dart').readAsStringSync(),
        contains('build 2026.12.25-i'));
  });
}
