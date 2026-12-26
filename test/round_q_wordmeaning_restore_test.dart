import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main(){
 test('word meaning 2 col + dropdown + suchi clean',(){
  final s=File('lib/screens.dart').readAsStringSync();
  final i=s.indexOf('Widget wordMeaningTables'); final seg=s.substring(i,i+2500);
  expect(seg.contains('sublist(half)'),isFalse);
  expect(seg.contains('return oneTable(words);'),isTrue);
  expect(s.contains('_showWords'),isTrue);
  final j=s.indexOf('class PassageLessonScreen'); final l=s.substring(j,j+3500);
  expect(l.contains('subtitle:'),isFalse);
 });
 test('home return + mini window manifest',(){
  expect(File('lib/main.dart').readAsStringSync().contains("restorationScopeId: 'examelia'"),isTrue);
  final w=File('.github/workflows/build.yml').readAsStringSync();
  expect(w.contains('singleTask'),isTrue);
  expect(w.contains('resizeableActivity'),isTrue);
  expect(w.contains('smallestScreenSize'),isTrue);
  expect(File('lib/theme.dart').readAsStringSync().contains('build 2026.12.26-t'),isTrue);
 });
}
