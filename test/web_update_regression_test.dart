import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web update polls update.json and force-clears cache', () {
    final String web = File('lib/web_update_web.dart').readAsStringSync();
    expect(web, contains('/update.json?t='));
    expect(web, contains("'cache': 'no-store'"));
    expect(web, contains('latest > build'));
    expect(web, contains('getRegistrations'));
    expect(web, contains('unregister'));
    expect(web, contains('forceWebUpdate'));
    final String screens = File('lib/screens.dart').readAsStringSync();
    expect(screens, contains('onPressed: () => forceWebUpdate()'));
    expect(screens, contains("_WebUpdateButton"));
  });
}
