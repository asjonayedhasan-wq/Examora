import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';

// akter, 2026-12-25: web build fail — dart2js 64-bit integer
// literal (0xcbf29ce484222325) নিতে পারে না। Hash এখন দুই
// 32-bit অর্ধেকে হিসাব হয়, কিন্তু ফলাফল আগের 64-bit
// FNV-1a-র হুবহু একই — পুরনো pack file/key orphan নয়।
void main() {
  test('pack hash আগের 64-bit FNV-1a মানের সঙ্গে হুবহু মেলে', () {
    expect(Store.packHashForTest(''), 'cbf29ce484222325');
    expect(Store.packHashForTest('a'), 'af63dc4c8601ec8c');
    expect(Store.packHashForTest('11|Higher Math|1'),
        '20fb7203773e533b');
    expect(Store.packHashForTest('9|গণিত|১'), '9fbd2f8eed8d1b80');
    expect(Store.packHashForTest('examelia'), 'b677f69c1be4e335');
  });
}
