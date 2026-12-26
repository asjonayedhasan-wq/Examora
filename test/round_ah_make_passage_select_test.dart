import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();

  test('Make mode-এ passage select option সব জায়গায়', () {
    // Shelf box-এ স্পষ্ট লেখা: passage বেছে প্রশ্ন select।
    expect(screens.contains('Passage বেছে তার প্রশ্ন select করো'), isTrue);
    // তালিকা (lesson + unseen) ও passage-এর ভেতরে checkbox।
    expect(screens.contains('passageSelectCheckbox'), isTrue);
    expect(screens.contains('togglePassageAllQuestions'), isTrue);
    expect(screens.contains('এই passage-এর সব প্রশ্ন select করো'), isTrue);
    // একটা একটা করেও বাছা যাবে — subtitle-এ বলা আছে।
    expect(screens.contains('Passage select করলে প্রশ্নপত্রে যাবে'), isTrue);
  });

  test('Selection bar passage screenগুলোতেও, targetSetIdসহ', () {
    expect('targetSetId: widget.targetSetId'.allMatches(screens).length,
        greaterThanOrEqualTo(3));
    expect(screens.contains('targetSetId: targetSetId'), isTrue);
  });

  test('Passage select helper: id ও count ঠিক', () {
    expect(screens.contains('passageSelectedCount'), isTrue);
    expect(screens.contains('passageQuestionIdFor'), isTrue);
    // নতুন নিয়ম (aj): stem-এ শুধু প্রশ্ন, passage আলাদা select।
    expect(screens.contains('togglePassageInclusion'), isTrue);
    expect(screens.contains(r"stem: text.isEmpty ? stem : '$text\n\n$stem'"),
        isFalse);
  });
}
