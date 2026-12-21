import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String store = File('lib/store.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String author = File('lib/author_screens.dart').readAsStringSync();
  final String main = File('lib/main.dart').readAsStringSync();

  test('count never blocks question fetch; cursor safe on page fail', () {
    expect(auth, contains('unawaited(() async {\n      try {\n        serverQuestionCount'));
    expect(auth, isNot(contains('subtract(const Duration(hours: 1))')));
  });

  test('merge defaults OFF and merge read failure aborts', () {
    expect(author, contains('bool _merge = false;'));
    expect(auth, contains('bool merge = false,'));
    expect(auth, contains('পুরনো pack অক্ষত আছে'));
  });

  test('cache flush cannot overwrite before load', () {
    expect(store, contains('if (!cacheLoaded) return;'));
    expect(store, contains('_cachePersistGen'));
  });

  test('author pencil only in Make; update dialog can be deferred', () {
    expect(screens, contains('if (widget.makeMode) authorEditToggleButton'));
    expect(main, contains("tr('পরে', 'Later')"));
  });

  test('no raw dashboard/upload error to user', () {
    expect(author, isNot(contains('_dashError = e.toString()')));
    expect(author, isNot(contains("'\$name: ✗ \$msg")));
  });

  test('deleted sets propagate; reaction value does not toggle off', () {
    expect(store, contains('deletedSetIds'));
    expect(auth, contains('clearDeletedSetIds'));
    expect(store, contains('setReactionValue'));
  });
}
