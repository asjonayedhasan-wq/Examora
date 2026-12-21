import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Regression guard (akter, ২০২৬-১২-২১ রাত): already logged in
// থাকলে app খুললে "একটু অপেক্ষা করো" + "Login page-এ যাও"
// screen আর login interface ঝলক দিয়ে তারপর Home আসত।
// নিয়ম: local login প্রমাণ পড়া শেষ না হলে signedOut সিদ্ধান্ত
// নয়; প্রমাণ থাকলে প্রথম frame-এই Home; সত্যিই logout থাকলে
// সরাসরি login page।
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('watchdog never shows login before local evidence is read', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'examelia_cached_signed_in_v1': true,
      'examelia_cached_uid_v1': 'uid-1',
    });
    final AuthController auth = AuthController.instance;
    auth.phase = AuthPhase.loading;
    auth.cachedSignedIn = false;
    auth.localAuthChecked = false;
    // Watchdog/button fallback প্রমাণ না জানা অবস্থায় login নয়।
    auth.forceShowLogin();
    expect(auth.phase, isNot(AuthPhase.signedOut));
    // প্রমাণ পড়া শেষ হলে সরাসরি Home (signedIn), notifyসহ।
    await auth.loadCachedSignedInFast();
    expect(auth.localAuthChecked, isTrue);
    expect(auth.phase, AuthPhase.signedIn);
  });

  test('truly logged out goes straight to login page', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final AuthController auth = AuthController.instance;
    auth.phase = AuthPhase.loading;
    auth.cachedSignedIn = false;
    auth.localAuthChecked = false;
    await auth.loadCachedSignedInFast();
    expect(auth.localAuthChecked, isTrue);
    expect(auth.phase, AuthPhase.signedOut);
  });

  test('no login-page button on the waiting screen', () {
    final String screens = File('lib/auth_screens.dart').readAsStringSync();
    expect(screens, isNot(contains('Login page-এ যাও')));
    final String src = File('lib/auth_service.dart').readAsStringSync();
    // প্রমাণ না জানলে signedOut নয় — এই guard থাকতেই হবে।
    expect(src, contains('if (!localAuthChecked)'));
    expect(src, contains('bool get hasLocalLoginEvidence'));
    // দেরিতে প্রমাণ এলে UI-কে notify করতে হবে।
    expect(src, contains('void _applyLocalEvidence()'));
    final String main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('auth.hasLocalLoginEvidence'));
    expect(main, contains('loadCachedSignedInFast()'));
  });
}
