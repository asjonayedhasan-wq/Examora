import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CQ answer pack path is answers/<class>/<slug>.json', () {
    expect(cqAnswerPackPath(9, 'গণিত'), 'answers/9/gonit.json');
  });

  test('parse CQ answer pack keeps id to full answer', () {
    final Map<String, String> m = parseCqAnswerPack(<String, dynamic>{
      'type': 'cq_answers',
      'classNo': 9,
      'subject': 'গণিত',
      'answers': <String, String>{
        'ssc-math-board-ch2-0001': 'ক. পূর্ণ সমাধান',
        'blank': '  ',
      },
    });
    expect(m.length, 1);
    expect(m['ssc-math-board-ch2-0001'], 'ক. পূর্ণ সমাধান');
  });

  test('broken pack parses empty, never crashes', () {
    expect(parseCqAnswerPack(null), isEmpty);
    expect(parseCqAnswerPack('x'), isEmpty);
    expect(parseCqAnswerPack(<String, dynamic>{'answers': 3}), isEmpty);
  });

  test('combined multi-subject CQ pack uploads per subject', () {
    final String s = File('lib/auth_service.dart').readAsStringSync();
    expect(s, contains("cqPacksFromDecoded(decoded)"));
    // Array form: [pack, pack, ...]

    // Per-pack progress + per-subject result lines, merge per subject.
    expect(s, contains('onProgress?.call(pi + 1, parsed.length, path)'));
    expect(s, contains('টা বিষয়ের pack'));
    // Single pack result unchanged.
    expect(s, contains('CQ উত্তর \$totalAnswersটি → file storage '));
  });

  test('cq_answers_multi decoded yields every subject pack', () {
    final List<dynamic> packs = cqPacksFromDecoded(<String, dynamic>{
      'type': 'cq_answers_multi',
      'classNo': 6,
      'version': 1,
      'packs': <dynamic>[
        <String, dynamic>{
          'type': 'cq_answers', 'classNo': 6, 'subject': 'গণিত',
          'answers': <String, String>{'a': 'উত্তর'},
        },
        <String, dynamic>{
          'type': 'cq_answers', 'classNo': 6, 'subject': 'বিজ্ঞান',
          'answers': <String, String>{'b': 'উত্তর'},
        },
      ],
    });
    expect(packs.length, 2);
    // Formula packs must not be mistaken for CQ answers.
    expect(cqPacksFromDecoded(<String, dynamic>{
      'type': 'formulas', 'packs': <dynamic>[],
    }), isEmpty);
  });

  test('short answers fill from pack too, MCQ untouched, class 2 allowed', () {
    final String s = File('lib/auth_service.dart').readAsStringSync();
    expect(s, contains("q.type == 'cq' || q.type == 'short'"));
    expect(s, isNot(contains("q.type == 'mcq' && q.answer")));
    // Class 1-5 packs must upload too (Class 2 বাংলা short pack).
    expect(s, contains('classOptions.contains(normalizeClassNo(c))'));
    expect(cqAnswerPackPath(2, 'বাংলা'), startsWith('answers/2/'));
  });
}
