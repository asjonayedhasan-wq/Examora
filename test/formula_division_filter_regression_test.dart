import 'dart:io';

import 'package:examelia/auth_service.dart';
import 'package:examelia/data.dart';
import 'package:examelia/screens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('division: সাধারণ-stored বিভাগীয় বিষয় শুধু নিজের বিভাগে', () {
    // মানবিকের অর্থনীতি database-এ সাধারণ নামে থাকলেও
    // বিজ্ঞান/ব্যবসায়ে দেখাবে না, মানবিকে দেখাবে।
    expect(subjectVisibleInDivision(11, 'অর্থনীতি ১ম পত্র', 'সাধারণ', 'বিজ্ঞান'),
        isFalse);
    expect(
        subjectVisibleInDivision(
            11, 'অর্থনীতি ১ম পত্র', 'সাধারণ', 'ব্যবসায় শিক্ষা'),
        isFalse);
    expect(subjectVisibleInDivision(11, 'অর্থনীতি ১ম পত্র', 'সাধারণ', 'মানবিক'),
        isTrue);
    // বিজ্ঞানের পদার্থ মানবিকে নয়।
    expect(
        subjectVisibleInDivision(
            11, 'পদার্থবিজ্ঞান ১ম পত্র', 'সাধারণ', 'মানবিক'),
        isFalse);
    expect(
        subjectVisibleInDivision(11, 'পদার্থবিজ্ঞান ১ম পত্র', 'বিজ্ঞান', 'বিজ্ঞান'),
        isTrue);
    // ব্যবসায়ের হিসাববিজ্ঞান বিজ্ঞানে নয়।
    expect(
        subjectVisibleInDivision(
            11, 'হিসাববিজ্ঞান ১ম পত্র', 'সাধারণ', 'বিজ্ঞান'),
        isFalse);
  });

  test('division: common/ঐচ্ছিক সব বিভাগে', () {
    for (final String d in <String>['বিজ্ঞান', 'মানবিক', 'ব্যবসায় শিক্ষা']) {
      expect(subjectVisibleInDivision(11, 'বাংলা ১ম পত্র', 'সাধারণ', d),
          isTrue);
      expect(subjectVisibleInDivision(11, 'English 1st Paper', 'সাধারণ', d),
          isTrue);
      expect(
          subjectVisibleInDivision(11, 'তথ্য ও যোগাযোগ প্রযুক্তি', 'সাধারণ', d),
          isTrue);
      expect(subjectVisibleInDivision(11, 'কৃষি শিক্ষা ১ম পত্র', 'মানবিক', d),
          isTrue);
      expect(
          subjectVisibleInDivision(11, 'গার্হস্থ্য বিজ্ঞান ১ম পত্র', 'বিজ্ঞান', d),
          isTrue);
      expect(subjectVisibleInDivision(9, 'কৃষি শিক্ষা', 'মানবিক', d), isTrue);
      expect(subjectVisibleInDivision(9, 'গার্হস্থ্য বিজ্ঞান', 'সাধারণ', d),
          isTrue);
      expect(subjectVisibleInDivision(9, 'গণিত', 'সাধারণ', d), isTrue);
    }
    // HSC ইসলাম শিক্ষা মানবিকেরই, বিজ্ঞানে নয়।
    expect(subjectVisibleInDivision(11, 'ইসলাম শিক্ষা ১ম পত্র', 'মানবিক', 'বিজ্ঞান'),
        isFalse);
    // subjectsFor তালিকাতেও ঐচ্ছিক সব বিভাগে।
    for (final String d in <String>['বিজ্ঞান', 'মানবিক', 'ব্যবসায় শিক্ষা']) {
      expect(subjectsFor(9, d), contains('কৃষি শিক্ষা'));
      expect(subjectsFor(9, d), contains('গার্হস্থ্য বিজ্ঞান'));
      expect(subjectsFor(11, d), contains('কৃষি শিক্ষা ১ম পত্র'));
      expect(subjectsFor(11, d), contains('গার্হস্থ্য বিজ্ঞান ১ম পত্র'));
    }
    expect(subjectsFor(11, 'বিজ্ঞান'), isNot(contains('অর্থনীতি ১ম পত্র')));
    expect(subjectsFor(11, 'মানবিক'),
        isNot(contains('পদার্থবিজ্ঞান ১ম পত্র')));
  });

  test('সূত্র: pack path bucket-এর আসল file-এর সঙ্গে মেলে', () {
    expect(formulaPackPath(6, 'গণিত'), '6/gonit.json');
    expect(formulaPackPath(6, 'বিজ্ঞান'), '6/biggan.json');
    expect(formulaPackPath(9, 'উচ্চতর গণিত'), '9/ucchotor-gonit.json');
    expect(formulaPackPath(9, 'তথ্য ও যোগাযোগ প্রযুক্তি'),
        '9/tottho-o-jogajog-projukti.json');
    expect(formulaPackPath(11, 'উচ্চতর গণিত ১ম পত্র'),
        '11/ucchotor-gonit-1st-potro.json');
    expect(formulaPackPath(11, 'ফিন্যান্স, ব্যাংকিং ও বীমা ১ম পত্র'),
        '11/finance-banking-o-bima-1st-potro.json');
    // Admission সূত্র Intermediate pack-এ link (screens-এ
    // _packClassNo=11), subject তালিকা built-in।
    expect(kFormulaSubjects[6], contains('গণিত'));
    expect(
        visibleFormulaSubjects(
          classNo: 6,
          allSubjects: subjectsFor(6, ''),
          isUploadedOrCached: (_) => false,
          englishVersion: false,
        ),
        containsAll(<String>['গণিত', 'বিজ্ঞান']));
  });

  test('সূত্র: click cache-লেখার অপেক্ষায় আটকায় না', () {
    final String screens = File('lib/screens.dart').readAsStringSync();
    final String auth = File('lib/auth_service.dart').readAsStringSync();
    final String store = File('lib/store.dart').readAsStringSync();
    // busy click-এর সঙ্গে সঙ্গে, prefs timeout-সহ।
    expect(screens, contains('setState(() => _busy.add(key))'));
    expect(screens, contains('.timeout(const Duration(seconds: 2))'));
    // screen আগে, cache লেখা পেছনে (await নয়)।
    expect(screens, contains('unawaited(_savePackCache(prefs, key, json))'));
    expect(screens, isNot(contains('await _savePackCache(prefs, key, json)')));
    // সূত্র download সরাসরি GET, streaming দ্বিগুণ অপেক্ষা নয়।
    expect(auth, contains("throw Exception('formula pack"));
    // division leak-এর পুরনো শর্ত নেই।
    expect(store,
        isNot(contains("subjectVisibleInDivision(classNo, subject, d, 'সাধারণ')")));
  });
}
