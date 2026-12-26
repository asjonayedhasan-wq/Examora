import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final String screens = File('lib/screens.dart').readAsStringSync();
  final String sample = File('lib/english_sample.dart').readAsStringSync();

  test('Seen/Unseen row box, এক মাপ, দ্বিগুণ উচ্চতা', () {
    // Entry + ভেতরের header দুই জায়গাতেই 112 উচ্চতার row।
    expect('height: 112'.allMatches(screens).length, greaterThanOrEqualTo(2));
    expect(screens.contains("box('Seen Passage', seen.length"), isTrue);
    expect(screens.contains("box('Unseen Passage', unseen.length"), isTrue);
  });

  test('Marks card gradient, চোখে পড়ে', () {
    expect(sample.contains('LinearGradient'), isTrue);
    expect(sample.contains('Marks Distribution + Sample Question'), isTrue);
  });

  test('নতুন প্রশ্ন এলে রঙিন download notice', () {
    expect(screens.contains('নতুন প্রশ্ন যোগ হয়েছে!'), isTrue);
    expect(screens.contains('_checkPassageUpdate'), isTrue);
    expect(screens.contains("dlState == 'update'"), isTrue);
  });
}
