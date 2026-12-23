import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Regression guard: Google login/session যেন ভবিষ্যৎ ZIP-এ আবার না ভাঙে।
// MyChat-এর পদ্ধতি: মোবাইলে native Google Sign-In + signInWithIdToken,
// browser OAuth/deep-link নয়; session storage key নির্দিষ্ট।
void main() {
  final String src = File('lib/auth_service.dart').readAsStringSync();

  test('mobile Google login is native like MyChat, not browser OAuth', () {
    expect(src, contains('GoogleSignIn('));
    expect(src, contains('serverClientId: kGoogleWebClientId'));
    expect(src, contains('signInWithIdToken('));
    expect(src, contains('kUseNativeGoogleSignInOnMobile = true'));
    // Browser OAuth শুধু web branch-এ থাকবে।
    expect('signInWithOAuth('.allMatches(src).length, 1);
    expect(src, contains('if (kIsWeb)'));
  });

  test('session persists across updates with fixed storage key', () {
    expect(src, contains("kPersistSessionKey = 'supabase.auth.token'"));
    expect(src, contains('localStorage: ExameliaSessionStorage()'));
    expect(src, contains('if (!explicitClear) return;'));
    // Boot-এ refreshSession timeout দিয়ে signedOut করা যাবে না;
    // stored session recover করতেই হবে।
    expect(src, contains('recoverSession(stored)'));
    expect(src, contains('_persistSessionNow'));
    expect(src, isNot(contains('.refreshSession()\n          .timeout')));
    expect(src, contains('AuthFlowType.implicit'));
  });

  test('startup spinner can never hang forever', () {
    expect(src, contains('Timer(const Duration(seconds: 6), forceShowLogin)'));
    expect(src, contains('void forceShowLogin()'));
  });

  test('google web client id is set', () {
    expect(src, contains(
        '264047323558-41gqjmd90gqks45d3ij8tu5o30ot0vs7.apps.googleusercontent.com'));
    // MyChat-এর Web client ID Examelia-তে কখনো নয় (code 10 হয়)।
    expect(src, isNot(contains('37709995230-')));
  });

  test('session expiry: backup + retry, login page only if truly gone', () {
    // Backup copy থাকে, শুধু user sign out করলেই মোছে।
    expect(src, contains("examelia_session_backup_v1"));
    expect(src, contains('_clearStoredSession'));
    // Token-refresh-এর নতুন session-ও backup-এ যায়।
    expect(src, contains('unawaited(_persistSessionNow(state.session))'));
    // Recover fail (weak internet) হলে login page নয়, retry হয়।
    expect(src, contains('_scheduleRecoverRetry'));
    expect(src, contains('SharedPreferencesAsync'));
    expect(src, contains('candidates.toSet()'));
    // পুরনো session নতুনটাকে overwrite করতে পারে না।
    expect(src, contains('_expiresOf(existing.first)'));
    // একই account আগে এই ফোনে ঢুকে থাকলে setup gate আবার নয়।
    expect(src, contains('_cachedUid == uid'));
    // App-এ ফিরে এলে session recover চেষ্টা হয়।
    final String main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('AuthController.instance.checkSession()'));
  });
}

void sessionStorageGuard() {
  final String src = File('lib/auth_service.dart').readAsStringSync();
  assert(src.contains('ExameliaSessionStorage'));
  assert(src.contains('if (!explicitClear) return;'));
  assert(src.contains('SharedPreferencesAsync'));
  final String screens = File('lib/screens.dart').readAsStringSync();
  assert(screens.contains('SliverList.builder'));
}
