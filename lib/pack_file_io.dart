/// Download করা অধ্যায়/বিষয়ের pack ফোনের নিজের file-এ
/// (app support directory) — SharedPreferences-এর একটা বিশাল
/// XML string-এ নয়। বড় অধ্যায় (১৩৪৭ প্রশ্ন) prefs-এ লিখতে
/// গিয়ে ব্যর্থ হচ্ছিল (akter, ২০২৬-১২-২৫ screenshot:
/// 'Questions arrived (1347/1347) but could not be saved')।
/// প্রতি pack আলাদা file, atomic write (temp + rename), তাই
/// মাঝপথে app বন্ধ হলেও আগের ভালো file নষ্ট হয় না।
/// App-এর নিজের internal support directory — Android-এ এর
/// জন্য কোনো storage permission লাগে না, চাওয়াও হয় না
/// (akter, ২০২৬-১২-২৫: ফোনে জায়গা যথেষ্ট, permission-ও
/// সমস্যা ছিল না; সমস্যা ছিল বিশাল prefs string)।
import 'dart:io';

import 'package:path_provider/path_provider.dart';

bool get packFilesSupported => true;

// ed: প্রতি pack file operation-এ platform channel +
// exists check চলত (chapter download-এ শত শত বার)।
// Directory একবারই বের করে cache; ব্যর্থ হলে cache
// ছেড়ে পরের call-এ আবার চেষ্টা।
Future<Directory>? _packDirJob;

Future<Directory> _packDir() async {
  final Future<Directory> job = _packDirJob ??= () async {
    try {
      final Directory base = await getApplicationSupportDirectory();
      final Directory dir = Directory('${base.path}/examelia_packs');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      _packDirJob = null;
      rethrow;
    }
  }();
  final Directory dir = await job;
  // ef: directory বাইরে থেকে মুছে গেলে cached job-এর
  // path-এ সব operation ENOENT-এ fail হতো restart
  // পর্যন্ত। না থাকলে cache বাতিল করে recreate।
  if (!await dir.exists()) {
    if (identical(_packDirJob, job)) _packDirJob = null;
    final Directory fresh = await _packDir();
    return fresh;
  }
  return dir;
}

String _codeFor(Object e) {
  if (e is FileSystemException) {
    final int? errno = e.osError?.errorCode;
    // 28 = ENOSPC (জায়গা সত্যিই শেষ) — শুধু তখনই জায়গার কথা।
    if (errno == 28) return 'DL-SAVE-NOSPACE';
    return 'DL-SAVE-FileSystem${errno ?? ''}';
  }
  return 'DL-SAVE-${e.runtimeType}';
}

// ef: প্রতি file write chain — parallel atomic write-এ
// পুরনো temp-এর rename নতুনের পরে বসে rollback হতো।
final Map<String, Future<void>> _packWriteChains =
    <String, Future<void>>{};

/// eh: একই file-এর সব mutation (write/append/rename/delete)
/// এক chain-এ — আগে শুধু atomic write serial ছিল, append বা
/// delete মাঝপথে ঢুকে অর্ধেক file/হারানো rename হতো।
Future<T> _serializedPackOp<T>(String name, Future<T> Function() op) {
  final Future<void> prev = _packWriteChains[name] ?? Future<void>.value();
  final Future<T> result = prev.then((_) => op());
  _packWriteChains[name] =
      result.then<void>((_) {}, onError: (Object _) {});
  return result;
}

/// Atomic write: আগে temp file-এ পুরোটা লিখে flush, তারপর
/// rename। ফেরত: (সফল কিনা, error code — সফল হলে ফাঁকা)।
Future<(bool, String)> writePackFileAtomic(String name, String contents) =>
    _serializedPackOp<(bool, String)>(
        name, () => _writePackFileAtomicInner(name, contents));

Future<(bool, String)> _writePackFileAtomicInner(
    String name, String contents) async {
  File? tmp;
  try {
    final Directory dir = await _packDir();
    final File dest = File('${dir.path}/$name');
    tmp = File(
        '${dir.path}/$name.tmp${DateTime.now().microsecondsSinceEpoch}');
    await tmp.writeAsString(contents, flush: true);
    try {
      await tmp.rename(dest.path);
    } on FileSystemException {
      // Windows-এ dest থাকলে rename হয় না: আগেরটা সরিয়ে আবার।
      if (await dest.exists()) await dest.delete();
      await tmp.rename(dest.path);
    }
    return (true, '');
  } catch (e) {
    try {
      if (tmp != null && await tmp.exists()) await tmp.delete();
    } catch (_) {}
    return (false, _codeFor(e));
  }
}

Future<String?> readPackFile(String name) async {
  try {
    final Directory dir = await _packDir();
    final File f = File('${dir.path}/$name');
    if (!await f.exists()) return null;
    return await f.readAsString();
  } catch (_) {
    return null;
  }
}

Future<bool> deletePackFile(String name) =>
    _serializedPackOp<bool>(name, () async {
      try {
        final Directory dir = await _packDir();
        final File f = File('${dir.path}/$name');
        if (await f.exists()) await f.delete();
        return true;
      } catch (_) {
        return false;
      }
    });

/// eh: file সত্যিই আছে কিনা — missing (false) আর unreadable
/// (null, IO error) আলাদা। Queue/pack load-এ এই পার্থক্য
/// না থাকলে unreadable file-কে missing ধরে overwrite হতো।
Future<bool?> packFileExists(String name) async {
  try {
    final Directory dir = await _packDir();
    return await File('${dir.path}/$name').exists();
  } catch (_) {
    return null;
  }
}

/// eh: kill-এর মাঝপথে থেকে যাওয়া পুরনো .tmp orphan
/// পরিষ্কার (১ ঘণ্টার বেশি পুরনোই — চলমান write-এর tmp
/// ছোঁয়া হয় না)। List/storage হিসাবের সময় চলে।
Future<void> _cleanupOrphanTmp(Directory dir) async {
  try {
    final DateTime cutoff =
        DateTime.now().subtract(const Duration(hours: 1));
    await for (final FileSystemEntity e in dir.list()) {
      if (e is! File) continue;
      final String name = e.uri.pathSegments.last;
      if (!name.contains('.tmp')) continue;
      try {
        if ((await e.stat()).modified.isBefore(cutoff)) {
          await e.delete();
        }
      } catch (_) {}
    }
  } catch (_) {}
}

Future<List<String>> listPackFileNames() async {
  try {
    final Directory dir = await _packDir();
    await _cleanupOrphanTmp(dir);
    final List<String> out = <String>[];
    await for (final FileSystemEntity e in dir.list()) {
      if (e is File) {
        final String name = e.uri.pathSegments.last;
        if (!name.contains('.tmp')) out.add(name);
      }
    }
    return out;
  } catch (_) {
    return <String>[];
  }
}

/// Streaming download: প্রতি page batch file-এর শেষে append —
/// সব প্রশ্ন memory-তে জমিয়ে একবারে বিশাল encode নয়।
Future<(bool, String)> appendPackFile(String name, String contents) =>
    _serializedPackOp<(bool, String)>(name, () async {
      try {
        final Directory dir = await _packDir();
        final File f = File('${dir.path}/$name');
        await f.writeAsString(contents, mode: FileMode.append, flush: true);
        return (true, '');
      } catch (e) {
        return (false, _codeFor(e));
      }
    });

Future<(bool, String)> renamePackFile(String from, String to) {
  // eh: source আর dest দুই chain-এই serial — dest-এ চলমান
  // write/append-এর মাঝে rename বসে rollback হবে না।
  Future<(bool, String)> inner() async {
    try {
      final Directory dir = await _packDir();
      final File src = File('${dir.path}/$from');
      final File dest = File('${dir.path}/$to');
      try {
        await src.rename(dest.path);
      } on FileSystemException {
        if (await dest.exists()) await dest.delete();
        await src.rename(dest.path);
      }
      return (true, '');
    } catch (e) {
      return (false, _codeFor(e));
    }
  }

  if (from == to) return _serializedPackOp<(bool, String)>(from, inner);
  return _serializedPackOp<(bool, String)>(
      from, () => _serializedPackOp<(bool, String)>(to, inner));
}

/// .part file-এ ইতিমধ্যে কত byte আছে (Range resume-এর ভিত্তি)।
Future<int> packFileLength(String name) async {
  try {
    final Directory dir = await _packDir();
    final File f = File('${dir.path}/$name');
    if (!await f.exists()) return 0;
    return await f.length();
  } catch (_) {
    return 0;
  }
}

/// Binary chunk .part file-এর শেষে append (subject pack
/// streaming download; পুরো file memory-তে নয়)।
Future<(bool, String)> appendPackBytes(String name, List<int> bytes) =>
    _serializedPackOp<(bool, String)>(name, () async {
      try {
        final Directory dir = await _packDir();
        final File f = File('${dir.path}/$name');
        await f.writeAsBytes(bytes, mode: FileMode.append, flush: true);
        return (true, '');
      } catch (e) {
        return (false, _codeFor(e));
      }
    });

Future<List<int>?> readPackBytes(String name) async {
  try {
    final Directory dir = await _packDir();
    final File f = File('${dir.path}/$name');
    if (!await f.exists()) return null;
    return await f.readAsBytes();
  } catch (_) {
    return null;
  }
}

/// Pack folder-এর সব file-এর নাম+আকার (storage হিসাব —
/// অনুমান নয়, আসল byte)।
Future<Map<String, int>> listPackFileSizes() async {
  final Map<String, int> out = <String, int>{};
  try {
    final Directory dir = await _packDir();
    await _cleanupOrphanTmp(dir);
    await for (final FileSystemEntity e in dir.list()) {
      if (e is File) {
        // eh: .part/.tmp-ও আসল storage — হিসাবে থাকবে,
        // নাহলে অর্ধেক download-এর জায়গা অদৃশ্য থাকত।
        final String name = e.uri.pathSegments.last;
        out[name] = await e.length();
      }
    }
  } catch (_) {}
  return out;
}
