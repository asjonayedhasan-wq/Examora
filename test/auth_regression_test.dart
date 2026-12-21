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
    expect(src, contains("persistSessionKey: 'supabase.auth.token'"));
    expect(src, contains('AuthFlowType.implicit'));
  });

  test('google web client id is set', () {
    expect(src, contains('.apps.googleusercontent.com'));
  });
}
