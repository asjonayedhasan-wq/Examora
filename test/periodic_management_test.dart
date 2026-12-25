import 'dart:convert';

import 'package:examelia/auth_service.dart';
import 'package:examelia/periodic_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// akter, ২০২৬-১২-২৫: পরিচালনা edit সব content-এ, periodic
// table-এও। প্রতি মৌলের পাশে pencil নয় — উপরে একটাই
// management icon (শুধু author), default বন্ধ; চালু করলেই
// edit। Edit server override pack দিয়ে সবার কাছে যায়,
// cache থেকে offline-ও থাকে।
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cell round figure: Cl/Cu convention, edited mass থেকে', () {
    expect(periodicCellMassLabel('Cl', 35.45), '35.5');
    expect(periodicCellMassLabel('Cu', 63.546), '63.5');
    expect(periodicCellMassLabel('Fe', 55.845), '56');
    // Edit হলে edited mass-ই ভিত্তি।
    expect(periodicCellMassLabel('Fe', 56.5, edited: true), '56.5');
    expect(periodicCellMassLabel('Fe', 57.2, edited: true), '57.2');
    expect(periodicCellMassLabel('Cl', 36, edited: true), '36');
  });

  test('override cache restart-এ থাকে (offline fallback)', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'examelia_periodic_overrides_v1': jsonEncode(<String, dynamic>{
        'type': 'periodic_overrides',
        'elements': <String, dynamic>{
          '26': <String, dynamic>{'mass': 56.5},
        },
      }),
    });
    final Map<int, Map<String, dynamic>> loaded =
        await AuthController.instance.loadPeriodicOverrides();
    expect(loaded[26]?['mass'], 56.5);
  });

  testWidgets(
      'management icon: সাধারণ user দেখে না, author উপরে পায়, '
      'default বন্ধ, চালু করলে edit dialog', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AuthController.instance.isAuthor = false;
    await tester.pumpWidget(
        const MaterialApp(home: PeriodicTableScreen()));
    await tester.pump();
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byIcon(Icons.edit), findsNothing);

    AuthController.instance.isAuthor = true;
    AuthController.instance.notifyListeners();
    await tester.pump();
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.byIcon(Icons.edit), findsNothing);

    // Edit চালু করো।
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pump();
    expect(find.byIcon(Icons.edit), findsOneWidget);

    // মৌল তালিকায় Fe খুঁজে tap — edit dialog খুলবে।
    await tester.tap(find.textContaining('মৌল দেখা'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Fe');
    await tester.pump();
    await tester.tap(find.textContaining('Iron · লোহা'));
    await tester.pumpAndSettle();
    expect(find.textContaining('edit করো'), findsOneWidget);
    expect(find.textContaining('ভর সংখ্যা (decimal)'), findsOneWidget);
    await tester.tap(find.textContaining('বাদ দাও'));
    await tester.pumpAndSettle();
    AuthController.instance.isAuthor = false;
  });
}
