import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pagination এক লাইনে (akter preview ২০২৬-১২-২২)', () {
    test('প্রথম পেজ: 1 2 3 4 5 6 7 … 49', () {
      expect(paginationWindow(1, 49), <int?>[1, 2, 3, 4, 5, 6, 7, null, 49]);
    });

    test('মাঝের পেজ 10: 1 … 8 9 10 11 12 … 49', () {
      expect(paginationWindow(10, 49),
          <int?>[1, null, 8, 9, 10, 11, 12, null, 49]);
    });

    test('শেষ পেজ: 1 … 43 44 45 46 47 48 49', () {
      expect(paginationWindow(49, 49),
          <int?>[1, null, 43, 44, 45, 46, 47, 48, 49]);
    });

    test('কম পেজে ellipsis নেই, সব নম্বর', () {
      expect(paginationWindow(1, 5), <int?>[1, 2, 3, 4, 5]);
      expect(paginationWindow(3, 9), <int?>[1, 2, 3, 4, 5, 6, 7, 8, 9]);
      expect(paginationWindow(1, 1), <int?>[1]);
    });

    test('সব অবস্থায় বর্তমান পেজ থাকে, item slots-এর বেশি নয়', () {
      for (final int slots in <int>[5, 7, 9, 11, 17]) {
        for (int page = 1; page <= 49; page++) {
          final List<int?> w = paginationWindow(page, 49, slots: slots);
          expect(w.length, lessThanOrEqualTo(slots),
              reason: 'slots=$slots page=$page');
          expect(w.contains(page), isTrue, reason: 'slots=$slots page=$page');
          expect(w.first, 1);
          expect(w.last, 49);
        }
      }
    });

    test('width অনুযায়ী slots: সরু ফোনে কম, চওড়ায় বেশি', () {
      expect(paginationSlotsForWidth(320), 7);
      expect(paginationSlotsForWidth(360), 8);
      expect(paginationSlotsForWidth(400), 9);
      expect(paginationSlotsForWidth(480), 11);
      expect(paginationSlotsForWidth(1200), 17);
      expect(paginationSlotsForWidth(200), 5);
    });

    test('bar এক লাইনে: Wrap নেই, Row + slots হিসাব আছে', () {
      final String screens = File('lib/screens.dart').readAsStringSync();
      final int i = screens.indexOf('Widget _paginationBar()');
      expect(i, greaterThanOrEqualTo(0));
      final String bar = screens.substring(i, i + 4200);
      expect(bar.contains('Wrap('), isFalse);
      expect(bar.contains('paginationSlotsForWidth'), isTrue);
      expect(bar.contains('slots: slots'), isTrue);
      // আগের/পরের শুধু তীর, প্রথম/শেষ পেজে disabled (null target)।
      expect(
          bar.contains("pageBtn('<', _page > 1 ? _page - 1 : null)"), isTrue);
      expect(
          bar.contains("pageBtn('>', _page < totalPages ? _page + 1 : null)"),
          isTrue);
      // বর্তমান পেজ highlighted।
      expect(bar.contains('active: n == _page'), isTrue);
      // Page/Go input নেই (akter, ২০২৬-১২-২৪: ছোট pagination,
      // নম্বরেই পেজ বদলায়)।
      expect(bar.contains("const Text('Go')"), isFalse);
    });
  });
}
