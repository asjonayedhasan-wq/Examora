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
}
