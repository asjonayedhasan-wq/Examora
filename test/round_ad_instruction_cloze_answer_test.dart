import 'package:flutter_test/flutter_test.dart';
import 'package:examelia/math_text.dart';

void main() {
  test('instruction split cloze box', () {
    final s = splitQuestionInstruction(
        'Read the following text and fill in the blanks with suitable words from the box. There are more words than necessary. Make any grammatical change if necessary. Box: scarce, educate, value, go, bring, study. Text: Rokeya is a girl (a) — happy.');
    expect(s, isNotNull);
    expect(s!.instruction, contains('Read the following text'));
    expect(s.instruction, contains('Make any grammatical'));
    expect(s.body, startsWith('Box:'));
  });
  test('instruction split rearrange and passage', () {
    final r = splitQuestionInstruction(
        'Rearrange the following sentences in a coherent order. (a) He went home. (b) He slept.');
    expect(r!.body, startsWith('(a)'));
    final p = splitQuestionInstruction(
        'Read the following passage and answer the questions. The sun rises in the east and gives us light every day.');
    expect(p!.body, startsWith('The sun'));
  });
  test('non instruction untouched', () {
    expect(splitQuestionInstruction('What is the capital of Bangladesh?'),
        isNull);
  });
  test('cloze pipe box table parse', () {
    final c = parseClozeBox(
        'Fill in the blanks. [and | range | sore | severe | outbreak | an] Text (a) — here.');
    expect(c!.words.length, 6);
    expect(c.after, contains('(a)'));
  });
  test('cloze Box colon parse', () {
    final c = parseClozeBox(
        'Fill in the blanks. Box: scarce, educate, value, go, bring, study. Text: Rokeya (a) — is happy.');
    expect(c!.words.first, 'scarce');
    expect(c.after, startsWith('Rokeya'));
  });
  test('canonical instruction', () {
    expect(canonicalChapterInstruction('Part B: Cloze Test with Clues'),
        contains('from the box'));
    expect(canonicalChapterInstruction('গণিত'), '');
  });
}
