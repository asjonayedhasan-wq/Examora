import 'package:flutter_test/flutter_test.dart';

import 'dart:async';

import 'package:examelia/data.dart';
import 'package:examelia/download_engine.dart';
import 'package:examelia/store.dart';

class _MemoryPersistence implements DownloadQueuePersistence {
  String? raw;
  @override
  Future<String?> read() async => raw;
  @override
  Future<void> write(String value) async => raw = value;
}

DownloadJob _job(String id, int units) => DownloadJob(
      id: id,
      kind: 'class',
      label: id,
      classNo: 3,
      units: <DownloadUnit>[
        for (int i = 0; i < units; i++)
          DownloadUnit(
            id: 'u$i',
            kind: 'subjectPack',
            label: 'Subject $i',
            classNo: 3,
            subject: 'Subject $i',
            count: 10,
            bytes: 100,
            version: 'v1',
          ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('chapter taxonomy (akter 2026-12-25)', () {
    test('school source in Class 1-8 defaults', () {
      expect(sourcesForClass(3), contains('school'));
      expect(sourcesForClass(8), contains('school'));
    });

    test('পাঠ digit variants match', () {
      expect(chapterMatches('পাঠ ১: সততা', 'পাঠ 1'), isTrue);
      expect(chapterMatches('পাঠ 1: সততা', 'পাঠ ১'), isTrue);
      expect(chapterMatches('পাঠ ১০', 'পাঠ ১'), isFalse);
      expect(normalizeChapterDigits('অধ্যায় ৩'), 'অধ্যায় 3');
    });

    test('taxonomy chapters show, no invented অধ্যায় list', () {
      final Store store = Store.instance;
      store.setChapterTaxonomy(3, 'বাংলা', <String, int>{
        'পাঠ ২: গল্প': 10,
        'পাঠ ১: কবিতা': 5,
        'পাঠ 10: শেষ': 3,
      });
      final List<String> chapters = store.chaptersWithRemote('বাংলা', 3);
      expect(chapters.first, 'পাঠ ১: কবিতা');
      expect(chapters, contains('পাঠ ২: গল্প'));
      expect(chapters.any((String c) => c == 'অধ্যায় ১'), isFalse);
      expect(store.chapterTaxonomyCounts(3, 'বাংলা')['পাঠ ২: গল্প'], 10);
    });
  });

  group('parallel download units', () {
    test('3 units run in parallel, percent reaches 100', () async {
      int active = 0;
      int peak = 0;
      final DownloadEngine engine = DownloadEngine(
        persistence: _MemoryPersistence(),
        executor: (DownloadJob job, DownloadUnit unit,
            DownloadProgressSink sink) async {
          active++;
          if (active > peak) peak = active;
          await Future<void>.delayed(const Duration(milliseconds: 60));
          active--;
        },
      );
      final DownloadJob job = await engine.enqueue(_job('class-3', 6));
      expect(job.state, DownloadJobState.done);
      expect(job.percent, 100);
      expect(peak, greaterThan(1));
      expect(peak, lessThanOrEqualTo(DownloadEngine.maxParallelUnits));
      engine.disposeEngine();
    });

    test('network loss keeps percent, waiting not failed', () async {
      final DownloadEngine engine = DownloadEngine(
        persistence: _MemoryPersistence(),
        executor: (DownloadJob job, DownloadUnit unit,
            DownloadProgressSink sink) async {
          if (unit.id == 'u1') {
            throw const DownloadNetworkException('offline');
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        },
      );
      final DownloadJob job = _job('class-4', 4);
      unawaited(engine.enqueue(job));
      for (int i = 0;
          i < 200 && job.state != DownloadJobState.waitingNetwork;
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(job.state, DownloadJobState.waitingNetwork);
      expect(job.highWaterPercent, greaterThan(0));
      engine.disposeEngine();
    });
  });
}
