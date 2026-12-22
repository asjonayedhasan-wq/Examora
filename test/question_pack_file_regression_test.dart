import 'dart:convert';

import 'package:examelia/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('question pack file (structural download)', () {
    test('pack path ASCII, class+subject stable', () {
      expect(questionPackPath(11, 'উচ্চতর গণিত ২য় পত্র'),
          'packs/11/ucchotor-gonit-2nd-potro.json');
      expect(questionPackPath(11, 'বাংলা ১ম পত্র'),
          'packs/11/bangla-1st-potro.json');
      // English Version tile একই pack-এ যাবে (বাংলা নামের pack)।
      expect(questionPackPath(11, 'Higher Mathematics 2nd Paper'),
          questionPackPath(11, 'উচ্চতর গণিত ২য় পত্র'));
      expect(questionPackManifestPath, 'packs/manifest.json');
    });

    test('manifest entry মিললে count/version পাওয়া যায়', () {
      final Map<String, dynamic> manifest = <String, dynamic>{
        'version': 123,
        'packs': <Map<String, dynamic>>[
          <String, dynamic>{
            'classNo': 11,
            'subject': 'উচ্চতর গণিত ২য় পত্র',
            'path': questionPackPath(11, 'উচ্চতর গণিত ২য় পত্র'),
            'count': 8979,
            'bytes': 5400000,
            'version': 123,
          },
        ],
      };
      final Map<String, dynamic>? e =
          questionPackManifestEntry(manifest, 11, 'উচ্চতর গণিত ২য় পত্র');
      expect(e?['count'], 8979);
      expect(questionPackManifestEntry(manifest, 11, 'রসায়ন ১ম পত্র'),
          isNull);
      expect(questionPackManifestEntry(null, 11, 'উচ্চতর গণিত ২য় পত্র'),
          isNull);
      expect(questionPackManifestEntry('ভাঙা', 11, 'x'), isNull);
    });

    test('pack JSON থেকে row আসে, ভাঙা pack খালি (fallback)', () {
      final String raw = jsonEncode(<String, dynamic>{
        'version': 1,
        'count': 2,
        'questions': <Map<String, dynamic>>[
          <String, dynamic>{'id': 'a', 'stem': 'প্রশ্ন ১'},
          <String, dynamic>{'id': '', 'stem': 'বাদ'},
          <String, dynamic>{'id': 'b', 'stem': ''},
        ],
      });
      final List<Map<String, dynamic>> rows = decodeQuestionPackRows(raw);
      expect(rows.length, 1);
      expect(rows.first['id'], 'a');
      expect(decodeQuestionPackRows('not json'), isEmpty);
      expect(decodeQuestionPackRows('{"questions": []}'), isEmpty);
    });

    test('মেয়াদ-শেষ session usable নয় (RLS 0-row loop-এর কারণ)', () {
      expect(packSessionUsable(hasSession: true, isExpired: false), isTrue);
      expect(packSessionUsable(hasSession: true, isExpired: true), isFalse);
      expect(packSessionUsable(hasSession: false, isExpired: false), isFalse);
    });
  });
}
