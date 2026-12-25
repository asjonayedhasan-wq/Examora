import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('home sections + periodic tabs + download answers', () {
    final screens = File('lib/screens.dart').readAsStringSync();
    final periodic = File('lib/periodic_table.dart').readAsStringSync();
    final auth = File('lib/auth_service.dart').readAsStringSync();
    expect(screens, contains('homeJuniorSection'));
    expect(screens, contains('Class 1–8'));
    expect(screens, contains('SSC · HSC · Admission'));
    expect(periodic, contains('মৌল দেখা'));
    expect(periodic, contains('scaleEnabled: true'));
    expect(periodic, isNot(contains('onTap: () => _detail(e),\n        child: Container')));
    expect(auth, contains('fillCqAnswersFromPack(all)'));
  });
}
