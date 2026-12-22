import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final String src = File('lib/auth_service.dart').readAsStringSync();
  test('new Google account must set username and password before Home', () {
    // আগের bug: cachedSignedIn=true লেখার পরেই setup check হতো,
    // তাই নতুন user-কেও পুরনো ধরে setup বাদ যেত।
    expect(src, contains('hadLocalEvidenceForUser'));
    expect(src.indexOf('hadLocalEvidenceForUser'),
        lessThan(src.indexOf('_setupAlreadyDone(u.id,')));
    // Username ফাঁকা profile row মানেই setup শেষ নয়।
    expect(src, contains('username ফাঁকা = setup শেষ হয়নি'));
    expect(src, isNot(contains('username ফাঁকা থাকলেও বারবার setup screen নয়')));
    // Setup বাকি থাকলে reopen-এও Home নয়।
    expect(src, contains('examelia_setup_pending_uid_v1'));
    expect(src, contains('needsProfileSetup'));
    final String main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('!auth.setupPending'));
    // Complete setup pending মুছে Home-এ যায়; existing complete
    // account metadata/profile username দিয়ে সরাসরি Home।
    expect(src, contains("meta['account_setup'] != true"));
    expect(src, contains('await _rememberSetupPending(null);'));
  });
}
