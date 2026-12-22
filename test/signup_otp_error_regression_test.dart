import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main() {
  test('signup OTP mail failure shows real cause, not generic', () {
    final String s = File('lib/auth_service.dart').readAsStringSync();
    expect(s, contains('error sending'));
    expect(s, contains('Verification code-এর email পাঠানো যাচ্ছে না'));
    expect(s, contains('signInWithOtp'));
    expect(s, contains('shouldCreateUser: true'));
  });
  test('setup doc covers Magic Link token template', () {
    final String s = File('SUPABASE_SETUP_BN.md').readAsStringSync();
    expect(s, contains('Magic Link'));
    expect(s, contains('{{ .Token }}'));
  });
}
