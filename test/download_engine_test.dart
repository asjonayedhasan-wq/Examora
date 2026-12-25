import 'package:examelia/auth_service.dart';
import 'package:examelia/download_engine.dart';
import 'package:examelia/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// akter, ২০২৬-১২-২৫: বড় download মাঝপথে net গেলে হয়ে
// যাওয়া অংশ + percent থাকে, net এলে নিজে ওখান থেকে resume
// — কখনো ০ থেকে নয়। সব download একই engine queue দিয়ে।
class _MemoryPersistence implements DownloadQueuePersistence {
  String? raw;
  @override
  Future<String?> read() async => raw;
  @override
  Future<void> write(String value) async => raw = value;
}

DownloadJob _classJob() => DownloadJob(
      id: 'class-9',
      kind: 'class',
      label: 'SSC',
      classNo: 9,
      units: <DownloadUnit>[
        for (int i = 1; i <= 4; i++)
          DownloadUnit(
            id: '9|subject$i',
            kind: 'subjectPack',
            label: 'subject$i',
            classNo: 9,
            subject: 'subject$i',
            count: 100,
            bytes: 1000,
            version: 'v1',
          ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('25% net-cut: percent থাকে, probe-এ resume, ০ থেকে নয়', () async {
    final _MemoryPersistence persistence = _MemoryPersistence();
    final List<String> executed = <String>[];
    bool netDown = true;
    final DownloadEngine engine = DownloadEngine(
      persistence: persistence,
      probeDelays: const <Duration>[Duration(milliseconds: 10)],
      probe: () async => !netDown,
      executor: (DownloadJob job, DownloadUnit unit,
          DownloadProgressSink sink) async {
        executed.add(unit.id);
        if (unit.id == '9|subject2' && netDown) {
          // অর্ধেক এসে net গেল।
          sink.report(doneQuestions: 50, partBytes: 500);
          throw const DownloadNetworkException();
        }
        sink.report(doneQuestions: unit.count, partBytes: unit.bytes);
      },
    );
    final Future<DownloadJob> done = engine.enqueue(_classJob());
    // waitingNetwork পর্যন্ত অপেক্ষা।
    for (int i = 0;
        i < 100 &&
            engine.jobById('class-9')?.state !=
                DownloadJobState.waitingNetwork;
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final DownloadJob waiting = engine.jobById('class-9')!;
    expect(waiting.state, DownloadJobState.waitingNetwork);
    // Parallel (akter 2026-12-25 speed): অন্য subject-গুলো
    // শেষ হয়ে percent আরও এগিয়ে থাকতে পারে, কমেনি কখনো।
    expect(waiting.percent, greaterThanOrEqualTo(37));
    expect(waiting.units.first.isDone, isTrue);
    expect(persistence.raw, contains('waitingNetwork'));
    expect(persistence.raw, contains('"doneQuestions":50'));

    netDown = false;
    final DownloadJob job = await done.timeout(const Duration(seconds: 5));
    expect(job.state, DownloadJobState.done);
    expect(job.percent, 100);
    // হয়ে যাওয়া subject আবার download হয়নি।
    expect(executed.where((String id) => id == '9|subject1').length, 1);
    expect(executed.where((String id) => id == '9|subject2').length, 2);
    engine.disposeEngine();
  });

  test('queue restart-এ বাঁচে: নতুন engine নিজে resume করে', () async {
    final _MemoryPersistence persistence = _MemoryPersistence();
    final DownloadEngine first = DownloadEngine(
      persistence: persistence,
      executor: (DownloadJob job, DownloadUnit unit,
          DownloadProgressSink sink) async {
        if (unit.id == '9|subject2') {
          sink.report(doneQuestions: 25, partBytes: 250);
          throw const DownloadPausedException();
        }
      },
    );
    await first.enqueue(_classJob());
    for (int i = 0;
        i < 100 &&
            first.jobById('class-9')?.state != DownloadJobState.paused;
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(first.jobById('class-9')!.state, DownloadJobState.paused);
    first.disposeEngine();

    // App kill/reopen অনুকরণ: একই persistence, নতুন engine।
    final List<String> executed = <String>[];
    final DownloadEngine second = DownloadEngine(
      persistence: persistence,
      executor: (DownloadJob job, DownloadUnit unit,
          DownloadProgressSink sink) async {
        executed.add(unit.id);
        // Resume-এ আগের progress unit-এই থাকবে।
        if (unit.id == '9|subject2') {
          expect(unit.doneQuestions, 25);
          expect(unit.partBytes, 250);
        }
        sink.report(doneQuestions: unit.count);
      },
    );
    await second.ensureLoaded();
    expect(second.jobById('class-9'), isNotNull);
    expect(second.jobById('class-9')!.units.first.isDone, isTrue);
    await second.resume('class-9');
    for (int i = 0;
        i < 100 &&
            second.jobById('class-9')?.state != DownloadJobState.done;
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(second.jobById('class-9')!.state, DownloadJobState.done);
    expect(executed.contains('9|subject1'), isFalse);
    second.disposeEngine();
  });

  test('update plan: delta শুধু বদলানো, বেশি বদলালে full', () {
    final List<DownloadUnit> units = _classJob().units;
    final DownloadUpdatePlan none = planDownloadUpdate(
      manifestUnits: units,
      downloadedVersions: <String, String>{
        for (final DownloadUnit u in units) u.id: 'v1'
      },
      downloadedCounts: <String, int>{
        for (final DownloadUnit u in units) u.id: 100
      },
    );
    expect(none.mode, '');

    final List<DownloadUnit> oneChanged = _classJob().units;
    oneChanged[1].version = 'v2';
    oneChanged[1].count = 130;
    final DownloadUpdatePlan delta = planDownloadUpdate(
      manifestUnits: oneChanged,
      downloadedVersions: <String, String>{
        for (final DownloadUnit u in units) u.id: 'v1'
      },
      downloadedCounts: <String, int>{
        for (final DownloadUnit u in units) u.id: 100
      },
    );
    expect(delta.mode, 'delta');
    expect(delta.changedUnitIds, <String>{'9|subject2'});
    expect(delta.newQuestions, 30);

    final List<DownloadUnit> allChanged = _classJob().units;
    for (final DownloadUnit u in allChanged) {
      u.version = 'v2';
    }
    final DownloadUpdatePlan full = planDownloadUpdate(
      manifestUnits: allChanged,
      downloadedVersions: <String, String>{
        for (final DownloadUnit u in units) u.id: 'v1'
      },
      downloadedCounts: <String, int>{
        for (final DownloadUnit u in units) u.id: 100
      },
    );
    expect(full.mode, 'full');
    expect(full.changedUnitIds.length, 4);
  });

  test('ordinary chapter job engine queue দিয়েই যায়', () async {
    final _MemoryPersistence persistence = _MemoryPersistence();
    String? seenKind;
    final DownloadEngine engine = DownloadEngine(
      persistence: persistence,
      executor: (DownloadJob job, DownloadUnit unit,
          DownloadProgressSink sink) async {
        seenKind = unit.kind;
        sink.report(doneQuestions: 1347, totalQuestions: 1347);
      },
    );
    final DownloadJob job = await engine.enqueue(DownloadJob(
      id: AuthController.chapterJobId(11, 'উচ্চতর গণিত ১ম পত্র', 'অধ্যায় ৪'),
      kind: 'chapter',
      classNo: 11,
      units: <DownloadUnit>[
        DownloadUnit(
          id: '11|উচ্চতর গণিত ১ম পত্র|অধ্যায় ৪',
          kind: 'chapter',
          classNo: 11,
          subject: 'উচ্চতর গণিত ১ম পত্র',
          chapter: 'অধ্যায় ৪',
        ),
      ],
    ));
    expect(seenKind, 'chapter');
    expect(job.state, DownloadJobState.done);
    expect(job.doneQuestions, 1347);
    engine.disposeEngine();
  });

  testWidgets('author Download মেনু: সাধারণ user দেখে না, author দেখে',
      (WidgetTester tester) async {
    AuthController.instance.isAuthor = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
            builder: (BuildContext c) => authorDownloadButton(c)),
      ),
    ));
    await tester.pump();
    expect(find.textContaining('পুরো class'), findsNothing);

    AuthController.instance.isAuthor = true;
    AuthController.instance.notifyListeners();
    await tester.pump();
    expect(find.textContaining('পুরো class'), findsOneWidget);
    AuthController.instance.isAuthor = false;
  });

  test('failure injection: server 500/timeout -> waiting, পরে resume',
      () async {
    final _MemoryPersistence persistence = _MemoryPersistence();
    int attempts = 0;
    bool serverOk = false;
    final DownloadEngine engine = DownloadEngine(
      persistence: persistence,
      probeDelays: const <Duration>[Duration(milliseconds: 10)],
      probe: () async => serverOk,
      executor: (DownloadJob job, DownloadUnit unit,
          DownloadProgressSink sink) async {
        attempts++;
        if (!serverOk) {
          sink.report(doneQuestions: 10, partBytes: 100);
          throw const DownloadNetworkException('DL-NET');
        }
        // Partial file-এর progress resume-এ থাকবে।
        expect(unit.partBytes, 100);
        sink.report(doneQuestions: unit.count, partBytes: unit.bytes);
      },
    );
    final Future<DownloadJob> done = engine.enqueue(DownloadJob(
      id: 'class-11',
      kind: 'class',
      classNo: 11,
      units: <DownloadUnit>[
        DownloadUnit(
            id: '11|subject',
            kind: 'subjectPack',
            classNo: 11,
            subject: 'subject',
            count: 100,
            bytes: 1000),
      ],
    ));
    for (int i = 0;
        i < 100 &&
            engine.jobById('class-11')?.state !=
                DownloadJobState.waitingNetwork;
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    // Silent failure নয়: waiting state + percent দেখা যায়।
    expect(engine.jobById('class-11')!.state,
        DownloadJobState.waitingNetwork);
    expect(engine.jobById('class-11')!.percent, 10);
    serverOk = true;
    final DownloadJob job = await done.timeout(const Duration(seconds: 5));
    expect(job.state, DownloadJobState.done);
    expect(attempts, 2);
    engine.disposeEngine();
  });

  test('whole-class simulation: 30 subject, percent একমুখী, সব শেষ',
      () async {
    final _MemoryPersistence persistence = _MemoryPersistence();
    final List<int> percents = <int>[];
    late DownloadEngine engine;
    engine = DownloadEngine(
      persistence: persistence,
      executor: (DownloadJob job, DownloadUnit unit,
          DownloadProgressSink sink) async {
        sink.report(doneQuestions: unit.count, partBytes: unit.bytes);
        percents.add(job.percent);
      },
    );
    final DownloadJob job = await engine.enqueue(DownloadJob(
      id: 'class-9',
      kind: 'class',
      label: 'SSC',
      classNo: 9,
      units: <DownloadUnit>[
        for (int i = 0; i < 30; i++)
          DownloadUnit(
            id: '9|subject$i',
            kind: 'subjectPack',
            classNo: 9,
            subject: 'subject$i',
            count: 1000,
            bytes: 600000,
            version: 'v1',
          ),
      ],
    ));
    expect(job.state, DownloadJobState.done);
    expect(job.totalQuestions, 30000);
    expect(job.doneQuestions, 30000);
    expect(job.doneUnits, 30);
    for (int i = 1; i < percents.length; i++) {
      expect(percents[i] >= percents[i - 1], isTrue);
    }
    engine.disposeEngine();
  });
}
