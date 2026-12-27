import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/data.dart';
import 'package:examelia/paper_pdf.dart';
import 'package:examelia/store.dart';

Question q(String id, String chapter, String stem, {String type='short'}) => Question(id:id, classNo:9, division:'', subject:'English 1st Paper', chapter:chapter, type:type, stem:stem, options:const [], answer:'x', board:'', year:'', source:'board');
void main(){
 test('gap trailing label stripped, whole marks once',(){
  final stem=normalizeEnglishStem('Fill gaps.\n\nText (a) — end.\n\nGap (a) —', subject:'English 1st Paper', chapter:'Q3 · Gap Filling');
  expect(stem, isNot(contains('Gap (a)')));
  final qs=[q('g1','Q3 · Gap Filling',stem),q('g2','Q3 · Gap Filling',stem)];
  expect(paperTotalMarks(qs),5);
 });
 test('selection serial no Q labels in heading',(){
  final pages=paperFlowPaginate([q('d','Q11 · Dialogue','Write a dialogue.'),q('m','Q6 · Matching','Match.')], PaperFormat());
  final texts=pages.expand((p)=>p).expand((c)=>c).map((b)=>b.text).join('\n');
  expect(texts, contains('1.'));
  expect(texts, isNot(contains('Q11')));
 });
 test('writing swap retag',(){
  expect(englishWritingChapterForStem('Q10 · Completing Story','Write a paragraph on Trees.'),'Paragraph');
  expect(englishWritingChapterForStem('Q7 · Paragraph','Complete the story with a suitable ending.'),'Completing Story');
 });
}
