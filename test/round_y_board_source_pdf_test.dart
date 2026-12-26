import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';
void main() {
  test('board/source off hides tag; answer key respects both toggles', () {
    final q = Question(id:'1',classNo:10,division:'',subject:'গণিত',chapter:'',source:'board',type:'mcq',stem:'x',options:const ['a','b','c','d'],board:'Dhaka',year:'2025');
    final on = PaperFormat()..boardTag = true;
    final off = PaperFormat()..boardTag = false;
    expect(paperSourceTag(q, on), isNotEmpty);
    expect(paperSourceTag(q, off), '');
    Store.instance.answerKeyBoardName = true;
    expect(paperAnswerKeyFormat(off).boardTag, isFalse);
    Store.instance.answerKeyBoardName = false;
    expect(paperAnswerKeyFormat(on).boardTag, isFalse);
    Store.instance.answerKeyBoardName = true;
    expect(paperAnswerKeyFormat(on).boardTag, isTrue);
  });
  test('preview format passes directly to PDF, label renamed', () {
    final s = File('lib/screens.dart').readAsStringSync();
    final p = File('lib/paper_pdf.dart').readAsStringSync();
    expect(s, contains('বোর্ড/সোর্স দেখাও'));
    expect(s, contains('formatOverride: _fmt.copy()'));
    expect(p, contains('formatOverride ??'));
    expect(p, contains('PaperFormat.load()'));
  });
}
