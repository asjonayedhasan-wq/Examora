import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

Question q(String id,int c,String sub,String ch,String stem)=>Question(id:id,classNo:c,division:'',subject:sub,chapter:ch,type:'short',stem:stem,options:const [],answer:'A',source:'extra');

void main(){
 test('bx marker',()=>expect(kBuildMarker,'build 2026.12.28-bx'));
 test('Auto simulation 10 papers totals order no dup',(){
  final cases=<(int,String,double)>[
   for(final c in [6,7,8]) (c,'English 1st Paper',100),
   for(final c in [6,7,8]) (c,'English 2nd Paper',50),
   (9,'English 1st Paper',100),(9,'English 2nd Paper',100),
   (11,'English 1st Paper',100),(11,'English 2nd Paper',100)];
  for(final (c,sub,total) in cases){
   final slots=englishPatternSlots(c,sub);
   // প্রতি slot-এ ৩ গুণ candidate, উল্টো order-এ pool
   final pool=<Question>[
    for(final s in slots.reversed)
     for(int i=0;i<s.count*3;i++)
      q('${s.q}-$i',c,sub,'${s.q} · ${s.label}',
        s.label.contains('Poem')||s.label.contains('Stories')
          ? 'Question about "Title $i" number $i?'
          : (c==9 && (s.q=='Q5'||s.q=='Q6'||s.q=='Q7')
              ? 'Unique ${s.q} item $i (a) ___ (b) ___ (c) ___ (d) ___ (e) ___'
              : 'Unique ${s.q} item $i (a) ___ (b) ___ (c) ___ (d) ___ (e) ___ (f) ___ (g) ___ (h) ___ (i) ___ (j) ___')),
   ];
   final r=standardAutoPick(pool:pool,classNo:c,subject:sub);
   expect(r.missing,isEmpty,reason:'$c $sub missing ${r.missing}');
   expect(r.picked.map((e)=>e.id).toSet().length,r.picked.length);
   expect(r.picked.map((e)=>e.stem).toSet().length,r.picked.length);
   expect(paperTotalMarks(r.picked),total,reason:'$c $sub total');
   // board order: slot index non-decreasing
   int last=-1;
   for(final e in r.picked){
    final s=englishPatternSlotFor(classNo:c,subject:sub,chapter:e.chapter,stem:e.stem)!;
    final idx=slots.indexWhere((x)=>x.key==s.key);
    expect(idx,greaterThanOrEqualTo(last),reason:'$c $sub order ${e.chapter}');
    last=idx;
   }
   // existing পূর্ণ থাকলে +Auto কিছু যোগ করে না
   final r2=standardAutoPick(pool:pool,classNo:c,subject:sub,existing:r.picked);
   expect(r2.picked,isEmpty,reason:'$c $sub refill');
  }
 });
 test('incomplete header marks actual',(){
  final qs=[q('a',9,'English 1st Paper','Q10 · Completing Story','Write a story')];
  expect(paperHeaderDefaults(qs)['marks'],contains('১৫'));
 });
}
