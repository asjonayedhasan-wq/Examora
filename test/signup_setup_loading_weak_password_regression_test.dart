import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('weak password shows real Bengali reason, never generic', () {
    final String s = File('lib/auth_service.dart').readAsStringSync();
    expect(s, contains('weak_password'));
    expect(s, contains('known to be weak'));
    expect(s, contains('leaked'));
    expect(s, contains('Password-টা সহজ হয়ে গেছে — শক্ত password দাও'));
    expect(s, contains('বড় হাতের + ছোট হাতের অক্ষর, সংখ্যা আর চিহ্ন'));
    // Weak mapping must come before the generic fallback.
    final String fn = s.substring(s.indexOf('String friendlyAuthError'));
    expect(fn.indexOf('weak_password'),
        lessThan(fn.indexOf('কিছু একটা সমস্যা হয়েছে — আবার চেষ্টা করো')));
  });

  test('setup submit has timeouts and timeout shows slow-internet reason',
      () {
    final String s = File('lib/auth_service.dart').readAsStringSync();
    final int start = s.indexOf('Future<void> completeProfileSetup');
    final String body = s.substring(start, start + 7000);
    expect(body, contains('.timeout(const Duration(seconds: 20))'));
    expect(body, contains('.timeout(const Duration(seconds: 25))'));
    expect(body, contains('on TimeoutException'));
    expect(body, contains('doneOnServer'));
    expect(s, contains('ইন্টারনেট ধীর — একটু পরে আবার চেষ্টা করো'));
  });

  test('setup success goes Home immediately, not via session queue', () {
    final String s = File('lib/auth_service.dart').readAsStringSync();
    final int start = s.indexOf('Future<void> completeProfileSetup');
    final String body = s.substring(start, start + 7000);
    expect(body, contains('phase = AuthPhase.signedIn;'));
    expect(body, contains('notifyListeners();'));
    expect(body, isNot(contains('await _onSession(_db.auth.currentSession);')));
    expect(body, contains('_setupPendingUid = null;'));
    expect(body, contains('signupHold = false;'));
  });

  test('setup screens show clear loading and disable submit while busy', () {
    final String s = File('lib/auth_screens.dart').readAsStringSync();
    expect(s, contains('অ্যাকাউন্ট তৈরি হচ্ছে…'));
    expect(s, contains('CircularProgressIndicator'));
    expect(s, contains('enabled: !_busy'));
    expect(s, contains('_busy ? null : () => AuthController.instance.signOut()'));
    expect(s, contains("tr('অপেক্ষা করো…', 'Please wait…')"));
  });
}
