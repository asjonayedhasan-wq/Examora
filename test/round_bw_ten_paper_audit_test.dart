import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/screens.dart';
import 'package:examelia/store.dart';
import 'package:examelia/theme.dart';

Question q(String id,int c,String sub,String ch,String stem,{String type='short',String passageId=''})=>Question(id:id,classNo:c,division:'',subject:sub,chapter:ch,type:type,stem:stem,options:const [],answer:'A',source:'extra',passageId:passageId);

void main(){
 test('bw marker + 10 standard pattern totals',(){
  expect(kBuildMarker,'build 2026.12.28-bw');
  for(final c in [6,7,8]){
   expect(englishPatternSlots(c,'English 1st Paper').fold<double>(0,(a,s)=>a+s.marks),100,reason:'c$c 1st');
   final s2=englishPatternSlots(c,'English 2nd Paper');
   expect(s2.fold<double>(0,(a,s)=>a+s.marks),50,reason:'c$c 2nd');
   expect(s2.where((s)=>s.section.contains('Grammar')).fold<double>(0,(a,s)=>a+s.marks),30);
   expect(s2.where((s)=>s.section.contains('Writing')).fold<double>(0,(a,s)=>a+s.marks),20);
   expect(isStandardEnglishAuto(c,'English 2nd Paper'),isTrue);
  }
  for(final c in [9,11]) for(final sub in ['English 1st Paper','English 2nd Paper'])
   expect(englishPatternSlots(c,sub).fold<double>(0,(a,s)=>a+s.marks),100,reason:'$c $sub');
 });
 test('class6 slot chapters map Q1 Q3 Q4 Q10',(){
  for(final ch in ['Q1 · MCQ','Q3 · Gap Filling','Q4 · Vocabulary','Q10 · Poems','Poems','Matching','Rearranging'])
   expect(englishPatternSlotFor(classNo:6,subject:'English 1st Paper',chapter:ch,stem:'x?'),isNotNull,reason:ch);
  for(final ch in ['Fill in the Blanks with Clues','Substitution Table','Right Form of Verbs','Narration','Changing Sentences','Capitalization & Punctuation','Letter','Composition'])
   expect(englishPatternSlotFor(classNo:6,subject:'English 2nd Paper',chapter:ch,stem:'x'),isNotNull,reason:ch);
  expect(chapterMatches('Q1 · Fill in the Blanks with Clues [5]','Fill in the Blanks with Clues'),isTrue);
 });
 test('HSC theme/cloze, SSC poem block dropped',(){
  expect(englishPatternSlotFor(classNo:11,subject:'English 1st Paper',chapter:'Appreciating Poem',stem:'Write the theme of the poem.')?.q,'Q11');
  expect(englishPatternSlotFor(classNo:11,subject:'English 1st Paper',chapter:'Part B: Cloze Test with Clues',stem:'x')?.marks,5);
  expect(englishPatternSlotFor(classNo:11,subject:'English 1st Paper',chapter:'Part B: Cloze Test without Clues',stem:'x')?.marks,10);
  final paper=[q('blk',9,'English 1st Paper','Poems','poem text',type:'passage'),
   for(int i=0;i<8;i++) q('p$i',9,'English 1st Paper','Poems','q$i?',passageId:'blk')];
  expect(paperDedupePassages(paper).any((e)=>e.type=='passage'),isFalse);
  expect(paperTotalMarks(paper),10);
 });
 test('home count fresh 0 does not flip',(){
  expect(homeCountToShow(fresh:0,cached:100,localFallback:5),100);
 });
}
