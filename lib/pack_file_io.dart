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

// ei: pack name শুধু একটা file নাম — path traversal
// ('../', '/', '\\') দিয়ে pack folder-এর বাইরে
// পড়া/লেখা/মোছা যাবে না।
bool _validPackName(String name) =>
    name.isNotEmpty &&
    name != '.' &&
    name != '..' &&
    !name.contains('/') &&
    !name.contains('\\') &&
    !name.contains('\u0000') &&
    !name.split('.').contains('') &&
    // eo: '.tmp'/'.bak' দিয়ে শেষ হওয়া আসল pack list থেকে
    // বাদ যেত আর orphan cleanup-এ মুছেও যেত — এমন নাম নয়।
    !name.contains('.tmp') &&
    !name.contains('.bak') &&
    // eo: অতিরিক্ত লম্বা নামে ENAMETOOLONG generic error —
    // আগেই BadName হিসেবে ধরা।
    name.length <= 200;

int _packNameCounter = 0;
String _uniqueSuffix() =>
    '${DateTime.now().microsecondsSinceEpoch}_${_packNameCounter++}';

// ed: প্রতি pack file operation-এ platform channel +
// exists check চলত (chapter download-এ শত শত বার)।
// Directory একবারই বের করে cache; ব্যর্থ হলে cache
// ছেড়ে পরের call-এ আবার চেষ্টা।
Future<Directory>? _packDirJob;

// eo: directory বারবার মুছে গেলে অসীম recursion নয় —
// depth শুধু recursive call-এ বাড়ে, parallel call-এ নয়।
Future<Directory> _packDir([int depth = 0]) async {
  if (depth > 3) {
    throw StateError('DL-PACK-DIR');
  }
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
    final Directory fresh = await _packDir(depth + 1);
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
final Map<String, Future<void>> _packWriteChains = <String, Future<void>>{};

/// eh: একই file-এর সব mutation (write/append/rename/delete)
/// এক chain-এ — আগে শুধু atomic write serial ছিল, append বা
/// delete মাঝপথে ঢুকে অর্ধেক file/হারানো rename হতো।
Future<T> _serializedPackOp<T>(String name, Future<T> Function() op) {
  final Future<void> prev = _packWriteChains[name] ?? Future<void>.value();
  final Future<T> result = prev.then((_) => op());
  final Future<void> tail = result.then<void>((_) {}, onError: (Object _) {});
  _packWriteChains[name] = tail;
  // ei: chain map cleanup — শেষ হলে entry সরাও, নাহলে
  // প্রতি pack নামে map চিরকাল বাড়ত।
  tail.whenComplete(() {
    if (identical(_packWriteChains[name], tail)) {
      _packWriteChains.remove(name);
    }
  });
  return result;
}

/// ei: dest-এর ওপর rename, ব্যর্থ হলে আগের file ফেরত।
/// আগে dest delete করে rename হতো — মাঝপথে kill/fail
/// হলে পুরনো ভালো pack-ও হারাত। এখন dest আগে .bak-এ
/// সরে, নতুন বসলে .bak মোছে; rename ব্যর্থ হলে .bak
/// আগের জায়গায় ফিরে আসে।
Future<void> _renameOver(File src, File dest) async {
  try {
    await src.rename(dest.path);
    return;
  } on FileSystemException {
    if (!await dest.exists()) rethrow;
  }
  final File bak = File('${dest.path}.bak${_uniqueSuffix()}');
  await dest.rename(bak.path);
  try {
    await src.rename(dest.path);
  } catch (_) {
    try {
      if (!await dest.exists() && await bak.exists()) {
        await bak.rename(dest.path);
      }
    } catch (_) {}
    rethrow;
  }
  try {
    if (await bak.exists()) await bak.delete();
  } catch (_) {}
}

/// Atomic write: আগে temp file-এ পুরোটা লিখে flush, তারপর
/// rename। ফেরত: (সফল কিনা, error code — সফল হলে ফাঁকা)।
Future<(bool, String)> writePackFileAtomic(String name, String contents) {
  if (!_validPackName(name)) {
    return Future<(bool, String)>.value((false, 'DL-SAVE-BadName'));
  }
  return _serializedPackOp<(bool, String)>(
      name, () => _writePackFileAtomicInner(name, contents));
}

Future<(bool, String)> _writePackFileAtomicInner(
    String name, String contents) async {
  File? tmp;
  try {
    final Directory dir = await _packDir();
    final File dest = File('${dir.path}/$name');
    tmp = File('${dir.path}/$name.tmp${_uniqueSuffix()}');
    await tmp.writeAsString(contents, flush: true);
    await _renameOver(tmp, dest);
    return (true, '');
  } catch (e) {
    try {
      if (tmp != null && await tmp.exists()) await tmp.delete();
    } catch (_) {}
    return (false, _codeFor(e));
  }
}

Future<String?> readPackFile(String name) {
  if (!_validPackName(name)) return Future<String?>.value(null);
  // ei: read-ও একই chain-এ — চলমান write/delete/rename-এর
  // মাঝখানে অর্ধেক/বাসি file পড়া হবে না।
  return _serializedPackOp<String?>(name, () async {
    try {
      final Directory dir = await _packDir();
      final File f = File('${dir.path}/$name');
      if (!await f.exists()) return null;
      return await f.readAsString();
    } catch (_) {
      return null;
    }
  });
}

Future<bool> deletePackFile(String name) {
  if (!_validPackName(name)) return Future<bool>.value(false);
  return _serializedPackOp<bool>(name, () async {
    try {
      final Directory dir = await _packDir();
      final File f = File('${dir.path}/$name');
      if (await f.exists()) await f.delete();
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// eh: file সত্যিই আছে কিনা — missing (false) আর unreadable
/// (null, IO error) আলাদা। Queue/pack load-এ এই পার্থক্য
/// না থাকলে unreadable file-কে missing ধরে overwrite হতো।
Future<bool?> packFileExists(String name) {
  if (!_validPackName(name)) return Future<bool?>.value(null);
  return _serializedPackOp<bool?>(name, () async {
    try {
      final Directory dir = await _packDir();
      return await File('${dir.path}/$name').exists();
    } catch (_) {
      return null;
    }
  });
}

/// eh: kill-এর মাঝপথে থেকে যাওয়া পুরনো .tmp orphan
/// পরিষ্কার (১ ঘণ্টার বেশি পুরনোই — চলমান write-এর tmp
/// ছোঁয়া হয় না)। List/storage হিসাবের সময় চলে।
Future<void> _cleanupOrphanTmp(Directory dir) async {
  try {
    final DateTime cutoff = DateTime.now().subtract(const Duration(hours: 1));
    await for (final FileSystemEntity e in dir.list()) {
      if (e is! File) continue;
      final String name = e.uri.pathSegments.last;
      if (!name.contains('.tmp') && !name.contains('.bak')) continue;
      try {
        if ((await e.stat()).modified.isBefore(cutoff)) {
          // eo: .bak-ই একমাত্র copy হলে (rename-এর মাঝে
          // kill, আসল file নেই) মোছা নয় — আসল জায়গায়
          // ফিরিয়ে দাও, নাহলে pack চিরতরে হারাত।
          final int bakAt = name.indexOf('.bak');
          if (bakAt > 0) {
            final File dest = File('${dir.path}/${name.substring(0, bakAt)}');
            if (!await dest.exists()) {
              await e.rename(dest.path);
              continue;
            }
          }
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
        if (!name.contains('.tmp') && !name.contains('.bak')) out.add(name);
      }
    }
    return out;
  } catch (_) {
    return <String>[];
  }
}

/// Streaming download: প্রতি page batch file-এর শেষে append —
/// সব প্রশ্ন memory-তে জমিয়ে একবারে বিশাল encode নয়।
Future<(bool, String)> appendPackFile(String name, String contents) {
  if (!_validPackName(name)) {
    return Future<(bool, String)>.value((false, 'DL-SAVE-BadName'));
  }
  return _serializedPackOp<(bool, String)>(name, () async {
    try {
      final Directory dir = await _packDir();
      final File f = File('${dir.path}/$name');
      await f.writeAsString(contents, mode: FileMode.append, flush: true);
      return (true, '');
    } catch (e) {
      return (false, _codeFor(e));
    }
  });
}

Future<(bool, String)> renamePackFile(String from, String to) {
  if (!_validPackName(from) || !_validPackName(to)) {
    return Future<(bool, String)>.value((false, 'DL-SAVE-BadName'));
  }
  Future<(bool, String)> inner() async {
    try {
      final Directory dir = await _packDir();
      final File src = File('${dir.path}/$from');
      final File dest = File('${dir.path}/$to');
      if (from != to) await _renameOver(src, dest);
      return (true, '');
    } catch (e) {
      return (false, _codeFor(e));
    }
  }

  if (from == to) return _serializedPackOp<(bool, String)>(from, inner);
  // ei: sorted lock order — উল্টো দিকের rename (a->b আর
  // b->a) একসঙ্গে এলে deadlock হবে না, দুটোই একই ক্রমে
  // chain ধরবে।
  final String first = from.compareTo(to) < 0 ? from : to;
  final String second = first == from ? to : from;
  return _serializedPackOp<(bool, String)>(
      first, () => _serializedPackOp<(bool, String)>(second, inner));
}

/// .part file-এ ইতিমধ্যে কত byte আছে (Range resume-এর ভিত্তি)।
Future<int> packFileLength(String name) {
  if (!_validPackName(name)) return Future<int>.value(0);
  return _serializedPackOp<int>(name, () async {
    try {
      final Directory dir = await _packDir();
      final File f = File('${dir.path}/$name');
      if (!await f.exists()) return 0;
      return await f.length();
    } catch (_) {
      return 0;
    }
  });
}

/// Binary chunk .part file-এর শেষে append (subject pack
/// streaming download; পুরো file memory-তে নয়)।
Future<(bool, String)> appendPackBytes(String name, List<int> bytes) {
  if (!_validPackName(name)) {
    return Future<(bool, String)>.value((false, 'DL-SAVE-BadName'));
  }
  return _serializedPackOp<(bool, String)>(name, () async {
    try {
      final Directory dir = await _packDir();
      final File f = File('${dir.path}/$name');
      await f.writeAsBytes(bytes, mode: FileMode.append, flush: true);
      return (true, '');
    } catch (e) {
      return (false, _codeFor(e));
    }
  });
}

Future<List<int>?> readPackBytes(String name) {
  if (!_validPackName(name)) return Future<List<int>?>.value(null);
  return _serializedPackOp<List<int>?>(name, () async {
    try {
      final Directory dir = await _packDir();
      final File f = File('${dir.path}/$name');
      if (!await f.exists()) return null;
      return await f.readAsBytes();
    } catch (_) {
      return null;
    }
  });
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
        // eo: একটা file-এর length ব্যর্থ হলে বাকি সব
        // হিসাব বাদ নয় — ওইটাই শুধু বাদ।
        try {
          out[name] = await e.length();
        } catch (_) {}
      }
    }
  } catch (_) {}
  return out;
}
