import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/screens.dart' show autoSourcesMatch, toggleAutoSource;
import 'package:flutter_test/flutter_test.dart';

// Regression guard (akter, ২০২৬-১২-২১ শেষ round):
// 1) Auto-তে একাধিক source একসঙ্গে select, 2) background থেকে
// ফিরলে যেখানে ছিল সেখানেই, 3) Logout-এ password save option +
// one-click login, 4) About-এ developer mail।
void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String authService = File('lib/auth_service.dart').readAsStringSync();
  final String authScreens = File('lib/auth_screens.dart').readAsStringSync();
  final String main = File('lib/main.dart').readAsStringSync();
  final String pubspec = File('pubspec.yaml').readAsStringSync();

  test('Auto multi-source: board + textbook together, all stays', () {
    expect(autoSourcesMatch(<String>{''}, 'extra'), isTrue);
    expect(autoSourcesMatch(<String>{}, 'board'), isTrue);
    expect(autoSourcesMatch(<String>{'board', 'textbook'}, 'board'), isTrue);
    expect(
        autoSourcesMatch(<String>{'board', 'textbook'}, 'akkharpatra'), isTrue);
    expect(autoSourcesMatch(<String>{'board', 'textbook'}, 'extra'), isFalse);
    expect(
        autoSourcesMatch(<String>{'school_college', 'extra'}, 'college'),
        isTrue);
    // Toggle: সব চাপলে বাকি বাদ, অন্য chip যোগ/বাদ, সব বাদে আবার সব।
    expect(toggleAutoSource(<String>{'board'}, ''), <String>{''});
    expect(toggleAutoSource(<String>{''}, 'board'), <String>{'board'});
    expect(toggleAutoSource(<String>{'board'}, 'textbook'),
        <String>{'board', 'textbook'});
    expect(toggleAutoSource(<String>{'board'}, 'board'), <String>{''});
    // Generate + pool count + swap + dialog সবই multi-source।
    expect('autoSourcesMatch('.allMatches(screens).length,
        greaterThanOrEqualTo(5));
    expect(screens, contains('_clearGenerated();'));
  });

  test('background return keeps place: shell mounted + nav restore', () {
    expect(main, contains('_shellMounted'));
    expect(main, contains('ValueKey<int>(auth.shellEpoch)'));
    expect(main, contains('examelia_shell_nav_v1'));
    expect(main, contains('_restoreNav'));
    expect(main, contains('AppLifecycleState.paused'));
    // Explicit exit/logout-এই কেবল Home থেকে শুরু।
    expect(main, contains('await prefs.remove(_navKey)'));
    expect(authService, contains("prefs.remove('examelia_shell_nav_v1')"));
    expect(authService, contains('shellEpoch++'));
  });

  test('logout asks save password; saved account one-click', () {
    expect(authScreens, contains('showLogout' 'Dialog'));
    expect(authScreens, contains('Save করে Logout'));
    expect(authScreens, contains('Save না করে Logout'));
    expect(authScreens, contains('await showLogoutDialog(context)'));
    // Drawer থেকে সরাসরি signOut নয়।
    expect(authScreens, isNot(contains('await auth.signOut();')));
    expect(authService, contains('signOutWithChoice'));
    expect(authService, contains('signInSavedAccount'));
    expect(authService, contains('FlutterSecureStorage'));
    expect(pubspec, contains('flutter_secure_storage'));
    // Password plain prefs-এ নয়: saved account json-এ password নেই।
    const SavedAccount a = SavedAccount(
        email: 'a@b.com', hasSavedPassword: true);
    expect(a.toJson().keys, isNot(contains('password')));
    expect(a.oneClick, isTrue);
    const SavedAccount g =
        SavedAccount(email: 'a@b.com', provider: 'google');
    expect(g.oneClick, isTrue);
    const SavedAccount n = SavedAccount(email: 'a@b.com');
    expect(n.oneClick, isFalse);
    expect(SavedAccount.fromJson(<String, dynamic>{'email': 'x'}),
        isNull);
    // Login screen-এ saved account card।
    expect(authScreens, contains('_savedAccountCard'));
    expect(authScreens, contains('Tap করলেই ঢুকবে'));
  });

  test('About with developer mail in Settings and drawer', () {
    expect(screens, contains("SectionTitle('About')"));
    expect(screens, contains('asjonayedhasan@gmail.com'));
    expect(authScreens, contains("title: const Text('About')"));
    expect(authScreens, contains('asjonayedhasan@gmail.com'));
  });
}
