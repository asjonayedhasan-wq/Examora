/// Web: file system নেই — chapter pack SharedPreferences-এর
/// অধ্যায়প্রতি আলাদা key-তে থাকে (store.dart)। এই stub শুধু
/// conditional import-এর web দিক; mobile-এ pack_file_io.dart।
bool get packFilesSupported => false;

/// ফেরত: (সফল কিনা, error code)। Web-এ কখনো ডাকা হয় না।
Future<(bool, String)> writePackFileAtomic(
        String name, String contents) async =>
    (false, 'DL-SAVE-Unsupported');

Future<String?> readPackFile(String name) async => null;

Future<bool> deletePackFile(String name) async => false;

/// Web-এ pack file নেই: missing-ই (false), unreadable নয়।
Future<bool?> packFileExists(String name) async => false;

Future<List<String>> listPackFileNames() async => <String>[];

Future<(bool, String)> appendPackFile(String name, String contents) async =>
    (false, 'DL-SAVE-Unsupported');

Future<(bool, String)> renamePackFile(String from, String to) async =>
    (false, 'DL-SAVE-Unsupported');

Future<int> packFileLength(String name) async => 0;

Future<(bool, String)> appendPackBytes(String name, List<int> bytes) async =>
    (false, 'DL-SAVE-Unsupported');

Future<List<int>?> readPackBytes(String name) async => null;

Future<Map<String, int>> listPackFileSizes() async => <String, int>{};
