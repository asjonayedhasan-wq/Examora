import 'dart:io';

import 'package:examelia/screens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final String auth = File('lib/auth_service.dart').readAsStringSync();
  final String screens = File('lib/screens.dart').readAsStringSync();

  test('grammar topic matches chapter by keyword, longest wins', () {
    final List<dynamic> topics = <dynamic>[
      <String, dynamic>{
        'title': 'Changing Sentences',
        'keywords': <String>['changing sentence'],
        'rules': <dynamic>[],
      },
      <String, dynamic>{
        'title': 'Narration',
        'chapter': 'Question No 7: Changing Narrative Style',
        'keywords': <String>['narrative', 'narration'],
        'rules': <dynamic>[],
      },
    ];
    expect(
        matchGrammarTopic(
            topics, 'Question No 7: Changing Narrative Style')?['title'],
        'Narration');
    expect(matchGrammarTopic(topics, 'Changing Sentences')?['title'],
        'Changing Sentences');
    expect(matchGrammarTopic(topics, 'Writing Paragraph'), isNull);
    expect(matchGrammarTopic(topics, ''), isNull);
  });

  test('grammar pack path, download and author upload wired', () {
    expect(auth, contains("grammarRulesPackPath"));
    expect(auth, contains("'grammar/\${normalizeClassNo(classNo)}/'"));
    expect(auth, contains('downloadGrammarRulesPack'));
    expect(auth, contains('_authorUploadGrammarRulesJson'));
    expect(auth, contains("'grammar_rules'"));
  });

  test('rules card hide/show above questions, English chapters only', () {
    expect(screens, contains('class GrammarRulesCard'));
    expect(screens, contains("tr('লুকাও', 'Hide')"));
    expect(screens, contains("tr('নিয়ম দেখো', 'Show rules')"));
    expect(screens, contains("contains('english')"));
  });

  test('chapter download also caches grammar rules for offline', () {
    final int dl = screens.indexOf('Future<void> _downloadChapter()');
    final String body = screens.substring(dl, dl + 2200);
    expect(body, contains('downloadGrammarRulesPack'));
    expect(body, contains('grammarRulesCacheKey'));
  });
}
