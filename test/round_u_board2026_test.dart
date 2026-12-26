import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/english_sample.dart';
void main(){test('2026 marks totals and plain numbers',(){
 for(final c in [9,11]) for(final p in ['1st','2nd']){
  final r=englishSampleMarks(c,p);
  expect(r.fold<int>(0,(a,e)=>a+e.marks),100);
  expect(r.every((e)=>RegExp(r'^\d+$').hasMatch(e.q)),true);
 }});}
