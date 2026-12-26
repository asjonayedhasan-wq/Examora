import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('HSC-te Unseen Passage box nei, Seen thake', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    // Entry card + pack screen: duita jaygatei HSC guard.
    expect('if (!isHsc)'.allMatches(s).length, greaterThanOrEqualTo(2));
    expect(s.contains('classNo) == 11'), isTrue);
    // HSC-te initialUnseen eleo Seen khulbe.
    expect(s.contains('widget.initialUnseen &&'), isTrue);
    // SSC/Class 6-8-er Unseen box roye geche.
    expect(s.contains("'Unseen Passage · Q4–Q5'"), isTrue);
    expect(s.contains("box('Unseen Passage', unseen.length"), isTrue);
  });
}
