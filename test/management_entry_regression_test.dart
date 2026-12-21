import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String authScreens =
      File('lib/auth_screens.dart').readAsStringSync();
  final String main = File('lib/main.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String auth = File('lib/auth_service.dart').readAsStringSync();

  test('Home drawer has author-only পরিচালনা tile wired to openAuthor', () {
    expect(authScreens, contains('if (auth.isAuthor)'));
    expect(authScreens, contains("tr('পরিচালনা', 'Management')"));
    expect(authScreens, contains('openAuthor();'));
  });

  test('Home appbar shows management button (author-only inside)', () {
    expect(main, contains('managementButton(context),'));
    // Button itself renders nothing for ordinary users.
    expect(screens, contains('AuthController.instance.isAuthor'));
    expect(screens, contains('const AuthorDashboardScreen()'));
  });

  test('isAuthor still comes from server rpc, never hardcoded', () {
    expect(auth, contains(".rpc<dynamic>('is_author')"));
    expect(auth, contains('isAuthor = author == true;'));
  });
}
