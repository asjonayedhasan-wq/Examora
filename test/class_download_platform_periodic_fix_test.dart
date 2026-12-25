import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/download_engine.dart';
import 'package:examelia/periodic_table.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// akter, ২০২৬-১২-২৫ build 147: অধ্যায় download চললেও
// author পুরো-class-এর সব subject 'PlatformException'
// (code/message ছাড়া) failed; periodic edit list-এ
// দেখা গেলেও cell-এ নয়; zoom out-এ পুরো সারণী ফিরত না।
class _MemoryPersistence implements DownloadQueuePersistence {
  String? raw;
  @override
  Future<String?> read() async => raw;
  @override
  Future<void> write(String value) async => raw = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('RPC ফাঁকা প্রথম page-এ direct query fallback হবে', () {
    expect(packRpcEmptyNeedsDirectFallback(<dynamic>[], ''), isTrue);
    expect(packRpcEmptyNeedsDirectFallback(<dynamic>[], 'abc'), isFalse);
    expect(
        packRpcEmptyNeedsDirectFallback(<dynamic>[<String, dynamic>{}], ''),
        isFalse);
    expect(packRpcEmptyNeedsDirectFallback(null, ''), isFalse);
  });

  test('PlatformException-এর code+message subject status-এ থাকবে',
      () async {
    final DownloadEngine engine = DownloadEngine(
      persistence: _MemoryPersistence(),
      probe: () async => true,
      executor: (DownloadJob job, DownloadUnit unit,
          DownloadProgressSink sink) async {
        throw PlatformException(
            code: 'channel-error', message: 'Unable to establish connection');
      },
    );
    final DownloadJob job = await engine
        .enqueue(DownloadJob(
          id: 'class-1',
          kind: 'class',
          label: 'ক্লাস ১',
          classNo: 1,
          units: <DownloadUnit>[
            DownloadUnit(
                id: '1|বাংলা',
                kind: 'subjectDb',
                label: 'বাংলা',
                classNo: 1,
                subject: 'বাংলা'),
          ],
        ))
        .timeout(const Duration(seconds: 5));
    expect(job.state, DownloadJobState.failed);
    expect(job.units.single.lastError, contains('channel-error'));
    expect(job.units.single.lastError,
        contains('Unable to establish connection'));
  });

  test('periodic edit করা ভর cell-এ হুবহু, zoom range fit-এর নিচে',
      () {
    expect(periodicCellMassLabel('Fe', 55.85, edited: true), '55.85');
    expect(periodicCellMassLabel('Fe', 55.845), '56');
    expect(periodicCellMassLabel('Cl', 35.45), '35.5');
    expect(periodicMinScale, lessThan(1));
    expect(periodicMaxScale, greaterThan(1));
  });

  test('periodic PDF: 118 মৌল, overrideসহ bytes তৈরি হয়', () async {
    expect(periodicElementCount, 118);
    final List<int> bytes = await buildPeriodicTablePdfBytes(
        <int, Map<String, dynamic>>{
          26: <String, dynamic>{'mass': 55.85, 'en': 'IronX'},
        });
    expect(bytes.length, greaterThan(5000));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('Home author Download card সবার শেষে, একটাই retry action',
      () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    final int recents = screens.indexOf("tr('সাম্প্রতিক সেট'");
    final int card = screens.indexOf('authorDownloadButton(context)', recents);
    expect(recents, greaterThan(0));
    expect(card, greaterThan(recents));
    expect(screens, contains('job.state == DownloadJobState.failed'));
    final String auth = File('lib/auth_service.dart').readAsStringSync();
    expect(auth, contains('DL-PLATFORM-'));
    expect(auth, contains('prefs = null;'));
  });
}
