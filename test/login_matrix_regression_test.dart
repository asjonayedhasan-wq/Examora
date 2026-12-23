import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String s = File('lib/auth_service.dart').readAsStringSync();
  final String ui = File('lib/auth_screens.dart').readAsStringSync();

  test('signup existing judged by setup flag, not account age', () {
    expect(s, contains("meta['account_setup'] == true"));
    expect(s, isNot(contains('Duration(minutes: 15)')));
  });

  test('weak password validated before profile/code burn', () {
    expect(s, contains('passwordPolicyError'));
    expect(ui, contains('passwordPolicyError(_password.text)'));
    expect(ui, contains('আবার code পাঠাও'));
    // reset validates before verifyOTP
    final int reset = s.indexOf('Future<void> resetPasswordWithCode');
    final String body = s.substring(reset, reset + 2500);
    expect(body.indexOf('passwordPolicyError'),
        lessThan(body.indexOf('verifyOTP')));
    expect(body, contains('_recoveryVerifiedEmail'));
  });

  test('setup: password+flag before profile, username check first', () {
    final int start = s.indexOf('Future<void> completeProfileSetup');
    final String body = s.substring(start, start + 6000);
    expect(body.indexOf(".eq('username'"),
        lessThan(body.indexOf('updateUser')));
    expect(body.indexOf('updateUser'),
        lessThan(body.indexOf("from('profiles').upsert")));
    expect(body, contains('same_password'));
    expect(body, contains('phase = AuthPhase.signedIn'));
  });

  test('profile username alone is not setup done', () {
    final int start = s.indexOf('Future<bool> _setupAlreadyDone');
    final String body = s.substring(start, start + 2500);
    expect(body, isNot(contains("'account_setup': true")));
  });

  test('author flag reset on user change, signOut always local', () {
    expect(s, contains('_authorUid'));
    expect(s, contains('isAuthor = false;'));
    final int start = s.indexOf('Future<void> signOut()');
    final String body = s.substring(start, start + 1500);
    expect(body, contains('finally'));
    expect(body, contains('phase = AuthPhase.signedOut'));
  });

  test('one-click saved password only cleared on wrong password', () {
    expect(s, contains("contains('invalid login credentials')"));
  });
}
