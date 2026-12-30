/// একটাই shared DownloadEngine — সব download-এর জন্য
/// (akter, ২০২৬-১২-২৫): author পুরো-class, সাধারণ login-এর
/// অধ্যায় download, সূত্র/grammar/passage pack — সব একই
/// durable queue দিয়ে যায়।
///
/// বড় app-গুলোর কৌশল: download ছোট ছোট unit-এ ভাগ, প্রতি
/// unit শেষ হলেই disk-এ লেখা, queue-র state
/// `download_queue.json` file-এ (SharedPreferences-এ নয়)।
/// Net মাঝপথে গেলে state `waitingNetwork`, percent যেখানে
/// ছিল সেখানেই থাকে; net ফিরলে probe করে ঠিক ওই জায়গা
/// থেকে resume — কখনো ০ থেকে নয়। App বন্ধ/kill হলে
/// download থামে, আবার খুললে queue file থেকে নিজে resume
/// হয়। (App বন্ধ থাকলেও চলা = পরের round, akter-এর
/// সিদ্ধান্ত ২০২৬-১২-২৫; এই engine-এর storage/UI বদল
/// ছাড়াই তখন background transfer বসানো যাবে।)
///
/// এই file pure logic + queue persistence; আসল transfer
/// (HTTP/DB) executor callback দিয়ে আসে (auth_service),
/// তাই test-এ fake executor দিয়ে network-cut/restart
/// simulation চলে।
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pack_file_stub.dart' if (dart.library.io) 'pack_file_io.dart';

enum DownloadJobState {
  queued,
  active,
  paused,
  waitingNetwork,
  verifying,
  done,
  failed,
  cancelled,
}

enum DownloadUnitState { pending, active, done, failed, skipped }

/// Transfer-এ network গেছে — engine এটাকে failure নয়,
/// waitingNetwork ধরে probe/resume করে।
class DownloadNetworkException implements Exception {
  const DownloadNetworkException([this.code = 'DL-NET']);
  final String code;
  @override
  String toString() => code;
}

/// User pause চেপেছে — executor মাঝপথে থামলে এটা ছোড়ে;
/// হয়ে যাওয়া অংশ disk-এই থাকে, resume ওখান থেকে।
class DownloadPausedException implements Exception {
  const DownloadPausedException();
  @override
  String toString() => 'DL-PAUSED';
}

class DownloadUnit {
  DownloadUnit({
    required this.id,
    required this.kind,
    this.label = '',
    this.classNo = 0,
    this.subject = '',
    this.chapter = '',
    this.division = '',
    this.path = '',
    this.destName = '',
    this.count = 0,
    this.bytes = 0,
    this.version = '',
    this.etag = '',
    this.state = DownloadUnitState.pending,
    this.doneQuestions = 0,
    this.partBytes = 0,
    this.cursor = '',
    this.attempts = 0,
    this.lastError = '',
    this.warning = '',
  });

  final String id;

  /// subjectPack | chapter | packFile
  final String kind;
  String label;
  int classNo;
  String subject;
  String chapter;
  String division;

  /// Storage path (subjectPack/packFile)।
  String path;

  /// packFile শেষ হলে কোন নামে pack folder-এ থাকবে।
  String destName;

  /// Manifest/server অনুযায়ী মোট প্রশ্ন ও transfer byte।
  int count;
  int bytes;
  String version;

  /// ed: .part file কোন server file-এর অংশ তার validator
  /// (ETag/Last-Modified)। Range resume-এ If-Range হিসেবে
  /// যায় — server file বদলে গেলে 200 পুরোটা আসে, পুরনো
  /// .part-এর সঙ্গে নতুন tail জোড়া লাগে না। Queue file-এ
  /// থাকে, তাই kill-এর পরেও resume নিরাপদ।
  String etag;
  DownloadUnitState state;

  /// এই unit-এ হয়ে যাওয়া প্রশ্ন (persisted — resume-এর ভিত্তি)।
  int doneQuestions;

  /// .part file-এ ইতিমধ্যে থাকা byte (Range resume)।
  int partBytes;

  /// DB keyset cursor / শেষ page নম্বর ইত্যাদি।
  String cursor;
  int attempts;
  String lastError;

  /// সফল হলেও সতর্কতা (যেমন উত্তর pack নেই)।
  String warning;

  bool get isDone =>
      state == DownloadUnitState.done || state == DownloadUnitState.skipped;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind,
        'label': label,
        'classNo': classNo,
        'subject': subject,
        'chapter': chapter,
        'division': division,
        'path': path,
        'destName': destName,
        'count': count,
        'bytes': bytes,
        'version': version,
        'etag': etag,
        'state': state.name,
        'doneQuestions': doneQuestions,
        'partBytes': partBytes,
        'cursor': cursor,
        'attempts': attempts,
        'lastError': lastError,
        'warning': warning,
      };

  static DownloadUnit fromJson(Map<String, dynamic> j) => DownloadUnit(
        id: '${j['id'] ?? ''}',
        kind: '${j['kind'] ?? ''}',
        label: '${j['label'] ?? ''}',
        classNo: (j['classNo'] as num?)?.toInt() ?? 0,
        subject: '${j['subject'] ?? ''}',
        chapter: '${j['chapter'] ?? ''}',
        division: '${j['division'] ?? ''}',
        path: '${j['path'] ?? ''}',
        destName: '${j['destName'] ?? ''}',
        count: (j['count'] as num?)?.toInt() ?? 0,
        bytes: (j['bytes'] as num?)?.toInt() ?? 0,
        version: '${j['version'] ?? ''}',
        etag: '${j['etag'] ?? ''}',
        state: DownloadUnitState.values.firstWhere(
          (DownloadUnitState s) => s.name == '${j['state'] ?? ''}',
          orElse: () => DownloadUnitState.pending,
        ),
        doneQuestions: (j['doneQuestions'] as num?)?.toInt() ?? 0,
        partBytes: (j['partBytes'] as num?)?.toInt() ?? 0,
        cursor: '${j['cursor'] ?? ''}',
        attempts: (j['attempts'] as num?)?.toInt() ?? 0,
        lastError: '${j['lastError'] ?? ''}',
        warning: '${j['warning'] ?? ''}',
      );
}

class DownloadJob {
  DownloadJob({
    required this.id,
    required this.kind,
    this.label = '',
    this.classNo = 0,
    this.state = DownloadJobState.queued,
    this.units = const <DownloadUnit>[],
    this.createdAt = 0,
    this.highWaterPercent = 0,
    this.updateMode = '',
    this.newQuestions = 0,
  });

  final String id;

  /// class | chapter | formula | grammar | passage
  final String kind;
  String label;
  int classNo;
  DownloadJobState state;
  List<DownloadUnit> units;
  int createdAt;

  /// Percent কখনো পেছনে যাবে না (বিশ্বাস) — এক subject
  /// restart হলেও দেখানো percent আগের জায়গায় থাকে।
  int highWaterPercent;

  /// '' | 'delta' | 'full' — update হলে কোন পথে নামছে।
  String updateMode;

  /// Update-এ নতুন/বদলানো প্রশ্নের সংখ্যা (জানা থাকলে)।
  int newQuestions;

  int get totalQuestions =>
      units.fold<int>(0, (int a, DownloadUnit u) => a + u.count);
  int get doneQuestions => units.fold<int>(
      0,
      (int a, DownloadUnit u) =>
          a + (u.isDone ? u.count : u.doneQuestions.clamp(0, u.count)));
  int get totalBytes =>
      units.fold<int>(0, (int a, DownloadUnit u) => a + u.bytes);
  int get doneBytes => units.fold<int>(
      0,
      (int a, DownloadUnit u) =>
          a + (u.isDone ? u.bytes : u.partBytes.clamp(0, u.bytes)));
  int get doneUnits => units.where((DownloadUnit u) => u.isDone).length;
  int get failedUnits => units
      .where((DownloadUnit u) => u.state == DownloadUnitState.failed)
      .length;

  bool get isRunning =>
      state == DownloadJobState.active ||
      state == DownloadJobState.queued ||
      state == DownloadJobState.waitingNetwork ||
      state == DownloadJobState.verifying;

  int get percent {
    final int total = totalQuestions;
    int pct;
    if (total > 0) {
      pct = (doneQuestions * 100) ~/ total;
    } else if (units.isNotEmpty) {
      pct = (doneUnits * 100) ~/ units.length;
    } else {
      pct = state == DownloadJobState.done ? 100 : 0;
    }
    if (state == DownloadJobState.done) return 100;
    pct = pct.clamp(0, 100);
    final int shown = pct > highWaterPercent ? pct : highWaterPercent;
    // eh: মোট সংখ্যা অজানা (কোনো unit-এর count ০) বা job
    // সত্যিই done না হলে ১০০% নয় — জানা অংশ শেষ হলেই
    // আগে ১০০ দেখিয়ে তারপর আবার কাজ চলত।
    return shown > 99 ? 99 : shown;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'kind': kind,
        'label': label,
        'classNo': classNo,
        'state': state.name,
        'createdAt': createdAt,
        'highWaterPercent': highWaterPercent,
        'updateMode': updateMode,
        'newQuestions': newQuestions,
        'units': units.map((DownloadUnit u) => u.toJson()).toList(),
      };

  static DownloadJob fromJson(Map<String, dynamic> j) {
    final Object? rawUnits = j['units'];
    return DownloadJob(
      id: '${j['id'] ?? ''}',
      kind: '${j['kind'] ?? ''}',
      label: '${j['label'] ?? ''}',
      classNo: (j['classNo'] as num?)?.toInt() ?? 0,
      state: DownloadJobState.values.firstWhere(
        (DownloadJobState s) => s.name == '${j['state'] ?? ''}',
        orElse: () => DownloadJobState.queued,
      ),
      createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      highWaterPercent: (j['highWaterPercent'] as num?)?.toInt() ?? 0,
      updateMode: '${j['updateMode'] ?? ''}',
      newQuestions: (j['newQuestions'] as num?)?.toInt() ?? 0,
      units: rawUnits is List
          ? rawUnits
              .whereType<Map<dynamic, dynamic>>()
              .map((Map<dynamic, dynamic> u) =>
                  DownloadUnit.fromJson(Map<String, dynamic>.from(u)))
              .toList()
          : <DownloadUnit>[],
    );
  }
}

/// Executor-কে দেওয়া progress/pause হাতল।
class DownloadProgressSink {
  DownloadProgressSink(this._engine, this.job, this.unit)
      : _generation = _engine._jobGenerations[job.id] ?? 0;
  final DownloadEngine _engine;
  final DownloadJob job;
  final DownloadUnit unit;

  /// eh: removeJob-এর পর একই id-তে নতুন job এলে পুরনো
  /// executor-এর generation মিলবে না — সে নিজেকে cancelled
  /// ধরে থামবে, নতুন job-এর flag/waiter ছোঁবে না।
  final int _generation;

  bool get _stale => (_engine._jobGenerations[job.id] ?? 0) != _generation;

  bool get pauseRequested =>
      !_stale && _engine._pauseRequested.contains(job.id);

  /// ed: queue state এখনই disk-এ (validator বসানোর পর —
  /// kill হলেও .part কোন version-এর তা জানা থাকবে)।
  Future<void> persistNow() => _engine._persistNow();
  bool get cancelRequested =>
      _stale || _engine._cancelRequested.contains(job.id);

  /// Pause/cancel চাওয়া হলে executor এখান থেকে থামবে —
  /// হয়ে যাওয়া অংশ disk-এ আছে, resume ওখান থেকে।
  void throwIfStopped() {
    if (cancelRequested) throw const DownloadPausedException();
    if (pauseRequested) throw const DownloadPausedException();
  }

  void report({
    int? doneQuestions,
    int? partBytes,
    String? cursor,
    int? totalQuestions,
    int? totalBytes,
  }) {
    if (doneQuestions != null) unit.doneQuestions = doneQuestions;
    if (partBytes != null) unit.partBytes = partBytes;
    if (cursor != null) unit.cursor = cursor;
    if (totalQuestions != null && totalQuestions > 0) {
      unit.count = totalQuestions;
    }
    if (totalBytes != null && totalBytes > 0) unit.bytes = totalBytes;
    _engine._onProgress(job);
  }
}

typedef DownloadUnitExecutor = Future<void> Function(
    DownloadJob job, DownloadUnit unit, DownloadProgressSink sink);

/// Queue state কোথায় থাকবে — mobile-এ pack folder-এর
/// `download_queue.json` file (atomic), web-এ ছোট prefs
/// JSON (শুধু state, প্রশ্ন নয় — KB মাপের)।
abstract class DownloadQueuePersistence {
  Future<String?> read();
  Future<void> write(String raw);
}

/// eh: corrupt queue backup করার ক্ষমতা (সব persistence-এ
/// নেই বলে আলাদা interface — পুরনো implementation ভাঙে না)।
abstract class CorruptQueueBackup {
  /// Corrupt/unreadable queue সরিয়ে backup রাখো; সফল হলে
  /// true। ব্যর্থ হলে engine queue overwrite করবে না।
  Future<bool> backupCorruptQueue(String? raw);
}

class FileDownloadQueuePersistence
    implements DownloadQueuePersistence, CorruptQueueBackup {
  static const String fileName = 'download_queue.json';
  static const String _prefsKey = 'examelia_download_queue_v1';

  @override
  Future<String?> read() async {
    if (packFilesSupported) {
      // eh: missing আর unreadable আলাদা — file আছে (আকার
      // >০) অথচ পড়া যাচ্ছে না মানে খালি queue নয়; throw
      // হলে engine backup-এর চেষ্টা করে, overwrite নয়।
      final bool? exists = await packFileExists(fileName);
      if (exists == false) return null;
      final String? raw = await readPackFile(fileName);
      if (raw == null || raw.isEmpty) {
        final int len = await packFileLength(fileName);
        if (len > 0 || exists == null) {
          throw StateError('DL-QUEUE-UNREADABLE');
        }
        return null;
      }
      return raw;
    }
    // eh: prefs read error-ও missing নয় — throw, engine
    // backup/block সিদ্ধান্ত নেবে।
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefsKey);
  }

  @override
  Future<bool> backupCorruptQueue(String? raw) async {
    final String stamp =
        DateTime.now().millisecondsSinceEpoch.toString();
    try {
      if (packFilesSupported) {
        // Rename-ই backup: আসল corrupt byte অক্ষত, নতুন
        // queue তার ওপরে লেখা হয় না।
        final (bool ok, String _) = await renamePackFile(
            fileName, 'download_queue.corrupt-$stamp.json');
        if (ok) return true;
        if (raw != null && raw.isNotEmpty) {
          final (bool wrote, String _) = await writePackFileAtomic(
              'download_queue.corrupt-$stamp.json', raw);
          return wrote;
        }
        return false;
      }
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? current = raw ?? prefs.getString(_prefsKey);
      if (current == null || current.isEmpty) return true;
      return await prefs.setString(
          '${_prefsKey}_corrupt_$stamp', current);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> write(String raw) async {
    // ef: write result যাচাই — disk-এ না লিখলে throw, যাতে
    // engine retry/surface করতে পারে (আগে নীরবে সফল ধরা
    // হতো, kill-এ job হারাত)।
    if (packFilesSupported) {
      final (bool ok, String code) =
          await writePackFileAtomic(fileName, raw);
      if (!ok) throw StateError('DL-QUEUE-PERSIST-$code');
      return;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_prefsKey, raw)) {
      throw StateError('DL-QUEUE-PERSIST-PrefsFalse');
    }
  }
}

/// Update সিদ্ধান্ত (pure, testable): manifest-এর নতুন
/// entry বনাম ফোনে থাকা version/count।
/// - কিছুই বদলায়নি: mode '' (কোনো download নয়)
/// - অল্প subject বদলেছে: 'delta' — শুধু বদলানো unit
/// - বেশিরভাগ/সব বদলেছে বা version-এর ধরনই বদলেছে:
///   'full' — পুরো re-download (akter: যে সময় যেটা লাগে)
class DownloadUpdatePlan {
  const DownloadUpdatePlan(this.mode, this.changedUnitIds, this.newQuestions);
  final String mode;
  final Set<String> changedUnitIds;
  final int newQuestions;
}

DownloadUpdatePlan planDownloadUpdate({
  required List<DownloadUnit> manifestUnits,
  required Map<String, String> downloadedVersions,
  required Map<String, int> downloadedCounts,
  // eh: caller জানালে কোন unit-এর pack file সত্যিই আছে —
  // version/count মিললেও file না থাকলে changed (আবার
  // নামবে)। না জানালে আগের version/count সিদ্ধান্তই।
  Set<String>? presentUnitIds,
}) {
  final Set<String> changed = <String>{};
  int newQuestions = 0;
  for (final DownloadUnit u in manifestUnits) {
    final String? haveVersion = downloadedVersions[u.id];
    final int haveCount = downloadedCounts[u.id] ?? 0;
    if (presentUnitIds != null && !presentUnitIds.contains(u.id)) {
      changed.add(u.id);
      newQuestions += u.count;
    } else if (haveVersion == null) {
      changed.add(u.id);
      newQuestions += u.count;
    } else if (haveVersion != u.version || haveCount != u.count) {
      changed.add(u.id);
      if (u.count > haveCount) newQuestions += u.count - haveCount;
    }
  }
  if (changed.isEmpty) {
    return const DownloadUpdatePlan('', <String>{}, 0);
  }
  // অর্ধেকের বেশি unit বদলে গেলে delta-র সাশ্রয় নেই —
  // পুরো re-download-ই পরিষ্কার পথ।
  final bool full =
      manifestUnits.isNotEmpty && changed.length * 2 > manifestUnits.length;
  return DownloadUpdatePlan(full ? 'full' : 'delta', changed, newQuestions);
}

class DownloadEngine extends ChangeNotifier {
  DownloadEngine({
    DownloadQueuePersistence? persistence,
    this.executor,
    this.probe,
    this.probeDelays = const <Duration>[
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 30),
      Duration(seconds: 60),
    ],
  }) : _persistence = persistence ?? FileDownloadQueuePersistence();

  static final DownloadEngine instance = DownloadEngine();

  final DownloadQueuePersistence _persistence;

  /// আসল transfer (auth_service বসায়)। Test-এ fake।
  DownloadUnitExecutor? executor;

  /// Net ফিরেছে কিনা যাচাই (ছোট request)। true হলে resume।
  Future<bool> Function()? probe;
  final List<Duration> probeDelays;

  final List<DownloadJob> jobs = <DownloadJob>[];
  final Set<String> _pauseRequested = <String>{};
  final Set<String> _cancelRequested = <String>{};
  final Map<String, (DownloadJob, Completer<DownloadJob>)> _waiters =
      <String, (DownloadJob, Completer<DownloadJob>)>{};

  /// eh: প্রতি enqueue-তে নতুন generation; removeJob
  /// generation বাতিল করে — পুরনো executor নতুন job-এর
  /// state/waiter/flag ছুঁতে পারে না।
  final Map<String, int> _jobGenerations = <String, int>{};
  int _generationCounter = 0;

  /// eh: corrupt queue backup ব্যর্থ হলে disk-এর queue
  /// overwrite বন্ধ (data আগে, নতুন job পরে)।
  bool _queuePersistBlocked = false;

  bool _loaded = false;
  // eb: চলমান load-এর shared Future — আগে _loaded আগেই
  // true হয়ে যেত, দ্বিতীয় caller খালি queue দেখে নতুন
  // job বসিয়ে দিত, তারপর load শেষে পুরনো job-ও যোগ
  // হয়ে duplicate/হারানো job হতো।
  Future<void>? _loadJob;
  bool _running = false;
  Timer? _probeTimer;
  int _probeStep = 0;
  DateTime _lastPersist = DateTime.fromMillisecondsSinceEpoch(0);
  bool _persistQueued = false;

  DownloadJob? jobById(String id) {
    for (final DownloadJob j in jobs) {
      if (j.id == id) return j;
    }
    return null;
  }

  /// Startup: queue file পড়ে, মাঝপথে থামা job নিজে resume।
  /// একবারই চলে; বারবার ডাকলে একই কাজ।
  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loadJob ??= _loadQueue().whenComplete(() {
      _loaded = true;
      _loadJob = null;
    });
  }

  Future<void> _loadQueue() async {
    String? raw;
    try {
      raw = await _persistence.read();
      if (raw != null && raw.isNotEmpty) {
        final Object? decoded = jsonDecode(raw);
        if (decoded is! Map || decoded['jobs'] is! List) {
          throw const FormatException('DL-QUEUE-CORRUPT');
        }
        if (decoded is Map && decoded['jobs'] is List) {
          for (final Object? e in decoded['jobs'] as List) {
            if (e is Map) {
              final DownloadJob job =
                  DownloadJob.fromJson(Map<String, dynamic>.from(e));
              if (job.id.isEmpty) continue;
              // eh: queue-তে একই id দুবার থাকলে প্রথমটাই —
              // duplicate job একসঙ্গে চলবে না।
              if (jobs.any((DownloadJob j) => j.id == job.id)) continue;
              // App বন্ধ থাকা অবস্থায় active/verifying ছিল
              // মানে মাঝপথে থেমেছে — queued করে resume।
              if (job.state == DownloadJobState.active ||
                  job.state == DownloadJobState.verifying) {
                job.state = DownloadJobState.queued;
              }
              for (final DownloadUnit u in job.units) {
                if (u.state == DownloadUnitState.active) {
                  u.state = DownloadUnitState.pending;
                }
              }
              jobs.add(job);
            }
          }
        }
      }
    } catch (_) {
      // ভাঙা/unreadable queue: download করা data (index/pack)
      // অক্ষত, queue খালি থেকে শুরু — crash নয়। eh: তবে
      // corrupt file backup (rename) না করে তার ওপরে নতুন
      // queue লেখা নয়; backup ব্যর্থ হলে persist বন্ধ।
      jobs.clear();
      final DownloadQueuePersistence persistence = _persistence;
      bool backedUp = false;
      if (persistence is CorruptQueueBackup) {
        try {
          backedUp =
              await (persistence as CorruptQueueBackup).backupCorruptQueue(raw);
        } catch (_) {
          backedUp = false;
        }
      } else {
        // Backup-ক্ষমতা ছাড়া persistence (test/memory):
        // আগের আচরণই, overwrite-এ আসল data নেই।
        backedUp = true;
      }
      if (!backedUp) {
        _queuePersistBlocked = true;
        queuePersistFailed = true;
      }
    }
    _pruneFinishedJobs();
    notifyListeners();
    _kick();
    // eg: restart-এর আগে waitingNetwork ছিল এমন job queue-তে
    // queued নয় বলে _kick চালায় না, probe-ও বসত না — net
    // থাকলেও চিরকাল অপেক্ষা। Load-এর পর probe বসাও।
    if (jobs.any((DownloadJob j) =>
        j.state == DownloadJobState.waitingNetwork)) {
      _scheduleProbe();
    }
  }

  /// eb: শেষ হওয়া (done/cancelled) job queue file-এ
  /// চিরকাল জমত — file বড়, load ধীর। সাম্প্রতিক ১০টা
  /// রেখে বাকি বাদ (download করা data-তে হাত নয়)।
  void _pruneFinishedJobs() {
    final List<DownloadJob> finished = jobs
        .where((DownloadJob j) =>
            j.state == DownloadJobState.done ||
            j.state == DownloadJobState.cancelled)
        .toList()
      ..sort((DownloadJob a, DownloadJob b) =>
          b.createdAt.compareTo(a.createdAt));
    if (finished.length <= 10) return;
    final Set<String> drop =
        finished.skip(10).map((DownloadJob j) => j.id).toSet();
    jobs.removeWhere((DownloadJob j) => drop.contains(j.id));
    for (final String id in drop) {
      _pauseRequested.remove(id);
      _cancelRequested.remove(id);
    }
  }

  /// Job queue-তে বসাও (একই id থাকলে সেটাই ফেরত —
  /// double tap-এ দুটো download নয়)। শেষ হলে Future
  /// complete হয় (done/failed/cancelled যাই হোক)।
  Future<DownloadJob> enqueue(DownloadJob job) async {
    await ensureLoaded();
    final DownloadJob? existing = jobById(job.id);
    if (existing != null && existing.isRunning) {
      return _waiterFor(existing).future;
    }
    if (existing != null) {
      // ef: paused/failed/cancelled job একই id-তে আবার
      // enqueue হলে cursor/progress বহন হবে — আগে পুরনোটা
      // সরিয়ে সব হারাত। Done job-এ আগের মতোই fresh।
      if (existing.state == DownloadJobState.paused ||
          existing.state == DownloadJobState.failed ||
          existing.state == DownloadJobState.cancelled) {
        final Map<String, DownloadUnit> oldById = <String, DownloadUnit>{
          for (final DownloadUnit u in existing.units) u.id: u,
        };
        for (final DownloadUnit u in job.units) {
          final DownloadUnit? old = oldById[u.id];
          if (old == null) continue;
          // Version/path বদলে গেলে পুরনো cursor নিরাপদ নয়।
          if (old.version != u.version || old.path != u.path) continue;
          u.cursor = old.cursor;
          u.doneQuestions = old.doneQuestions;
          u.partBytes = old.partBytes;
          u.etag = old.etag;
          u.attempts = old.attempts;
          if (old.isDone && old.count == u.count) {
            u.state = old.state;
          } else {
            u.state = DownloadUnitState.pending;
          }
        }
        if (existing.highWaterPercent > job.highWaterPercent) {
          job.highWaterPercent = existing.highWaterPercent;
        }
      }
      jobs.remove(existing);
    }
    if (job.createdAt == 0) {
      job.createdAt = DateTime.now().millisecondsSinceEpoch;
    }
    job.state = DownloadJobState.queued;
    _jobGenerations[job.id] = ++_generationCounter;
    jobs.add(job);
    _pauseRequested.remove(job.id);
    _cancelRequested.remove(job.id);
    await _persistNow();
    notifyListeners();
    // eh: বদলানো পুরনো job-এর waiter নতুন job-এ হস্তান্তর —
    // আগের caller-এর Future ঝুলে থাকবে না।
    final (DownloadJob, Completer<DownloadJob>)? oldWaiter =
        _waiters[job.id];
    final Future<DownloadJob> done;
    if (oldWaiter != null &&
        !identical(oldWaiter.$1, job) &&
        !oldWaiter.$2.isCompleted) {
      _waiters[job.id] = (job, oldWaiter.$2);
      done = oldWaiter.$2.future;
    } else {
      done = _waiterFor(job).future;
    }
    _kick();
    return done;
  }

  Completer<DownloadJob> _waiterFor(DownloadJob job) {
    final (DownloadJob, Completer<DownloadJob>)? hit = _waiters[job.id];
    if (hit != null && identical(hit.$1, job)) return hit.$2;
    final Completer<DownloadJob> c = Completer<DownloadJob>();
    _waiters[job.id] = (job, c);
    return c;
  }

  Future<void> pause(String jobId) async {
    final DownloadJob? job = jobById(jobId);
    // eg: terminal (done/cancelled/failed) job pause করলে
    // state উল্টে paused হয়ে যেত — guard।
    if (job != null &&
        (job.state == DownloadJobState.done ||
            job.state == DownloadJobState.cancelled ||
            job.state == DownloadJobState.failed)) {
      return;
    }
    _pauseRequested.add(jobId);
    // eh: queued/waitingNetwork job এখনই paused — আগে
    // waitingNetwork-ই থেকে যেত, restart-এ pause flag
    // হারিয়ে net এলেই নিজে resume হয়ে যেত।
    if (job != null &&
        (job.state == DownloadJobState.queued ||
            job.state == DownloadJobState.waitingNetwork ||
            !job.isRunning)) {
      job.state = DownloadJobState.paused;
    }
    await _persistNow();
    notifyListeners();
  }

  Future<void> resume(String jobId) async {
    await ensureLoaded();
    _pauseRequested.remove(jobId);
    _cancelRequested.remove(jobId);
    final DownloadJob? job = jobById(jobId);
    if (job == null) return;
    if (job.state == DownloadJobState.paused ||
        job.state == DownloadJobState.failed ||
        job.state == DownloadJobState.waitingNetwork) {
      // Failed unit আবার চেষ্টা হবে।
      for (final DownloadUnit u in job.units) {
        if (u.state == DownloadUnitState.failed) {
          u.state = DownloadUnitState.pending;
          u.attempts = 0;
        }
      }
      job.state = DownloadJobState.queued;
    }
    await _persistNow();
    notifyListeners();
    _kick();
  }

  /// Cancel: job থামবে, .part পরিষ্কার executor/UI-র দায়িত্ব;
  /// হয়ে যাওয়া unit-এর data থাকে (Delete আলাদা)।
  Future<void> cancel(String jobId) async {
    final DownloadJob? job = jobById(jobId);
    // eg: done/cancelled job cancel করলে done উল্টে
    // cancelled দেখাত — terminal guard।
    if (job != null &&
        (job.state == DownloadJobState.done ||
            job.state == DownloadJobState.cancelled)) {
      return;
    }
    _cancelRequested.add(jobId);
    _pauseRequested.remove(jobId);
    if (job != null && job.state != DownloadJobState.active) {
      job.state = DownloadJobState.cancelled;
      _completeWaiter(job);
    }
    await _persistNow();
    notifyListeners();
  }

  /// Job তালিকা থেকে সরাও (data মোছা caller-এর কাজ)।
  Future<void> removeJob(String jobId) async {
    final DownloadJob? job = jobById(jobId);
    // eh: generation বাতিল — চলমান পুরনো executor পরের
    // ধাপে নিজেকে cancelled দেখবে, একই id-র নতুন job
    // এলেও তার flag/waiter ছোঁবে না।
    _jobGenerations[jobId] = ++_generationCounter;
    jobs.removeWhere((DownloadJob j) => j.id == jobId);
    _pauseRequested.remove(jobId);
    // eg: active job সরালে executor পেছনে চলতেই থাকত
    // (flag-ও মুছে যেত)। Cancel flag রেখে দাও — executor
    // পরের throwIfStopped/worker ধাপে থামবে।
    if (job != null && job.isRunning) {
      _cancelRequested.add(jobId);
      job.state = DownloadJobState.cancelled;
    } else {
      _cancelRequested.remove(jobId);
    }
    // ed: সরানো job-এর waiter complete করো — নাহলে
    // enqueue-এর Future (যেমন pack download-এর caller)
    // চিরকাল ঝুলে থাকত, বিশেষ করে waitingNetwork job
    // সরালে probe আর সেটাকে খুঁজেই পেত না।
    if (job != null) _completeWaiter(job);
    await _persistNow();
    notifyListeners();
  }

  void _completeWaiter(DownloadJob job) {
    final (DownloadJob, Completer<DownloadJob>)? hit = _waiters[job.id];
    // eh: waiter শুধু একই job object-এর হলেই complete —
    // পুরনো job নতুন job-এর waiter শেষ করতে পারবে না।
    if (hit == null || !identical(hit.$1, job)) return;
    _waiters.remove(job.id);
    if (!hit.$2.isCompleted) hit.$2.complete(job);
  }

  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastProgressPct = -1;

  void _onProgress(DownloadJob job) {
    final int pct = job.percent;
    if (pct > job.highWaterPercent) job.highWaterPercent = pct;
    // প্রতি HTTP chunk-এ পুরো Download Centre rebuild নয়:
    // percent বদলালে বা ২৫০ms পেরোলেই notify।
    final DateTime nowNotify = DateTime.now();
    if (pct != _lastProgressPct ||
        nowNotify.difference(_lastProgressNotify) >=
            const Duration(milliseconds: 250)) {
      _lastProgressPct = pct;
      _lastProgressNotify = nowNotify;
      notifyListeners();
    }
    // Percent persistence: প্রতি ~২ সেকেন্ডে একবার disk-এ —
    // kill হলেও percent প্রায় হুবহু ফিরবে, disk thrash নয়।
    final DateTime now = DateTime.now();
    if (now.difference(_lastPersist) > const Duration(seconds: 2)) {
      unawaited(_persistNow());
    } else if (!_persistQueued) {
      _persistQueued = true;
      Timer(const Duration(seconds: 2), () {
        _persistQueued = false;
        unawaited(_persistNow());
      });
    }
  }

  Future<void> _persistChain = Future<void>.value();

  /// ef: queue disk-এ লেখা ব্যর্থ হলে true (UI সতর্কতা)।
  bool queuePersistFailed = false;

  Future<bool> _persistNow() {
    if (_queuePersistBlocked) {
      queuePersistFailed = true;
      return Future<bool>.value(false);
    }
    // Parallel unit-এর persist একসঙ্গে file-এ লিখলে queue
    // file নষ্ট হতে পারে — chain দিয়ে serial।
    final Future<bool> result = _persistChain.then((_) async {
      _lastPersist = DateTime.now();
      // ef: ব্যর্থ হলে retry (সর্বশেষ অবস্থা দিয়ে), তবু
      // ব্যর্থ হলে flag + notify — নীরবে সফল নয়।
      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          await _persistence.write(jsonEncode(<String, dynamic>{
            'v': 1,
            'jobs': jobs.map((DownloadJob j) => j.toJson()).toList(),
          }));
          if (queuePersistFailed) {
            queuePersistFailed = false;
            notifyListeners();
          }
          return true;
        } catch (_) {
          if (attempt < 2) {
            await Future<void>.delayed(
                Duration(milliseconds: 300 * (attempt + 1)));
          }
        }
      }
      queuePersistFailed = true;
      notifyListeners();
      return false;
    });
    _persistChain = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @visibleForTesting
  Future<bool> persistForTest() => _persistNow();

  void _kick() {
    if (_running) return;
    _running = true;
    unawaited(_runLoop().whenComplete(() {
      _running = false;
      // Loop শেষের মুহূর্তে নতুন job এলে আবার চলুক।
      if (jobs.any((DownloadJob j) =>
          j.state == DownloadJobState.queued && executor != null)) {
        _kick();
      }
    }));
  }

  Future<void> _runLoop() async {
    while (true) {
      DownloadJob? next;
      for (final DownloadJob j in jobs) {
        if (j.state == DownloadJobState.queued) {
          next = j;
          break;
        }
      }
      if (next == null || executor == null) {
        // eg: probe পরে বসলে (load-এর সময় ছিল না) এখান
        // থেকেও waitingNetwork-এর probe বসুক।
        if (jobs.any((DownloadJob j) =>
            j.state == DownloadJobState.waitingNetwork)) {
          _scheduleProbe();
        }
        return;
      }
      await _runJob(next);
    }
  }

  /// একসঙ্গে সর্বোচ্চ কয়টা unit (subject) নামবে — author
  /// পুরো-class download একটার পর একটা বলে খুব slow ছিল
  /// (akter, 2026-12-25)। 3টা parallel, তার বেশি নয়
  /// (server/phone দুটোই চাপমুক্ত), resume/percent নিয়ম একই।
  static const int maxParallelUnits = 3;

  Future<void> _runJob(DownloadJob job) async {
    final int generation = _jobGenerations[job.id] ?? 0;
    bool stale() => (_jobGenerations[job.id] ?? 0) != generation;
    job.state = DownloadJobState.active;
    await _persistNow();
    notifyListeners();
    bool stopTaking = false;
    String stopState = '';
    // ef: stop priority cancelled > paused > waiting —
    // parallel worker পরে waiting বসালে cancel হারিয়ে
    // waiter complete হতো না, job আবার চলতে পারত।
    void setStop(String state) {
      const Map<String, int> priority = <String, int>{
        'waiting': 1,
        'paused': 2,
        'cancelled': 3,
      };
      if ((priority[state] ?? 0) >= (priority[stopState] ?? 0)) {
        stopState = state;
      }
      stopTaking = true;
    }

    Future<void> worker() async {
      while (!stopTaking) {
        if (stale()) {
          setStop('cancelled');
          return;
        }
        if (_cancelRequested.contains(job.id)) {
          setStop('cancelled');
          return;
        }
        if (_pauseRequested.contains(job.id)) {
          setStop('paused');
          return;
        }
        DownloadUnit? unit;
        for (final DownloadUnit u in job.units) {
          if (u.state == DownloadUnitState.pending) {
            unit = u;
            break;
          }
        }
        if (unit == null) return;
        unit.state = DownloadUnitState.active;
        unit.attempts++;
        await _persistNow();
        notifyListeners();
        try {
          await executor!(job, unit, DownloadProgressSink(this, job, unit));
          if (stale()) {
            unit.state = DownloadUnitState.pending;
            setStop('cancelled');
            return;
          }
          unit.state = DownloadUnitState.done;
          unit.doneQuestions = unit.count;
          unit.lastError = '';
        } on DownloadPausedException {
          unit.state = DownloadUnitState.pending;
          setStop(
              _cancelRequested.contains(job.id) ? 'cancelled' : 'paused');
        } on DownloadNetworkException catch (e) {
          // ২৫% rule: হয়ে যাওয়া অংশ + percent থাকে, failure
          // নয় — waitingNetwork, net এলে নিজে resume।
          unit.state = DownloadUnitState.pending;
          unit.lastError = e.code;
          setStop('waiting');
        } catch (e) {
          unit.state = DownloadUnitState.failed;
          final String full = e is StateError ? e.message : e.toString();
          unit.lastError = full.length > 180 ? full.substring(0, 180) : full;
        }
        final int pct = job.percent;
        if (pct > job.highWaterPercent) job.highWaterPercent = pct;
        await _persistNow();
        notifyListeners();
      }
    }

    final int workers = job.units.length < maxParallelUnits
        ? (job.units.isEmpty ? 1 : job.units.length)
        : maxParallelUnits;
    await Future.wait<void>(
        List<Future<void>>.generate(workers, (_) => worker()));
    // eh: removeJob হয়ে থাকলে পুরনো run নতুন job-এর
    // state/waiter/persist কিছুই ছোঁবে না।
    if (stale()) return;
    // ef: শেষ মুহূর্তের cancel/pause flag-ও জিতবে (সব unit
    // done হয়ে গেলে অবশ্য done-ই সত্য)।
    final bool allDone = job.units.every((DownloadUnit u) => u.isDone);
    if (!allDone && _cancelRequested.contains(job.id)) {
      stopState = 'cancelled';
    } else if (!allDone &&
        _pauseRequested.contains(job.id) &&
        stopState != 'cancelled') {
      stopState = 'paused';
    }
    if (stopState == 'cancelled') {
      job.state = DownloadJobState.cancelled;
    } else if (stopState == 'paused') {
      job.state = DownloadJobState.paused;
    } else if (stopState == 'waiting') {
      job.state = DownloadJobState.waitingNetwork;
      _scheduleProbe();
    } else {
      job.state =
          job.failedUnits > 0 ? DownloadJobState.failed : DownloadJobState.done;
      if (job.state == DownloadJobState.done) {
        job.highWaterPercent = 100;
      }
    }
    _pruneFinishedJobs();
    await _persistNow();
    notifyListeners();
    // waitingNetwork-এ waiter শেষ নয়: probe resume-এর পর
    // job সত্যিই শেষ হলে তবেই enqueue future complete।
    if (stopState != 'waiting') _completeWaiter(job);
  }

  void _scheduleProbe() {
    _probeTimer?.cancel();
    if (probe == null || probeDelays.isEmpty) return;
    final Duration delay =
        probeDelays[_probeStep.clamp(0, probeDelays.length - 1)];
    _probeTimer = Timer(delay, () async {
      final bool anyWaiting = jobs
          .any((DownloadJob j) => j.state == DownloadJobState.waitingNetwork);
      if (!anyWaiting) {
        _probeStep = 0;
        return;
      }
      // eh: pause চাওয়া waiting job paused-ই হবে, probe-এর
      // অপেক্ষায় ঝুলে থাকবে না।
      bool pausedAny = false;
      for (final DownloadJob j in jobs) {
        if (j.state == DownloadJobState.waitingNetwork &&
            _pauseRequested.contains(j.id)) {
          j.state = DownloadJobState.paused;
          pausedAny = true;
        }
      }
      if (pausedAny) {
        await _persistNow();
        notifyListeners();
      }
      bool ok = false;
      try {
        ok = await probe!();
      } catch (_) {
        ok = false;
      }
      if (ok) {
        _probeStep = 0;
        for (final DownloadJob j in jobs) {
          if (j.state == DownloadJobState.waitingNetwork &&
              !_cancelRequested.contains(j.id) &&
              !_pauseRequested.contains(j.id)) {
            j.state = DownloadJobState.queued;
          }
        }
        await _persistNow();
        notifyListeners();
        _kick();
      } else {
        if (_probeStep < probeDelays.length - 1) _probeStep++;
        _scheduleProbe();
      }
    });
  }

  /// Test/বন্ধ করার জন্য timer থামাও।
  void disposeEngine() {
    _probeTimer?.cancel();
  }
}
