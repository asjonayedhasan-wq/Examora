// fi: Guest mode (akter, 2026-12-30 রাত)। লগইন ছাড়া
// Home/bookshelf, Practice প্রতি অধ্যায়ে মোটের ২৫%
// (কমপক্ষে ১০, সর্বোচ্চ ২৫) উত্তরসহ,
// Board sample, সূত্র সাধারণ ৬০% অধ্যায় দেখা / group ৫০% /
// download প্রথম ৩০% (সব fixed — browser বদলালেও একই অংশ),
// প্রশ্ন বানানো preview, OMR download, Self
// Test প্রতি class-এ fixed এক subject। লগইন ছাড়া নয়:
// PDF/উত্তরমালা download, Live, set save, screenshot নয়।
import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'i18n.dart';

/// Guest হিসেবে ঢুকেছে কিনা (login screen থেকে বেছে নেওয়া)।
final ValueNotifier<bool> guestMode = ValueNotifier<bool>(false);

bool get isGuest =>
    guestMode.value && !AuthController.instance.signedIn;

/// Fixed ভাগ: মোট অধ্যায়ের প্রথম [pct]% (কমপক্ষে ১টা)।
int guestFixedCount(int total, double pct) {
  if (total <= 0) return 0;
  final int n = (total * pct).ceil();
  return n < 1 ? 1 : (n > total ? total : n);
}

/// fn (akter): guest Practice প্রতি অধ্যায়ে মোট প্রশ্নের
/// ২৫%, সর্বনিম্ন ১০, সর্বোচ্চ ২৫। অধ্যায়ে ১০-এর কম
/// থাকলে সবকটাই (যেমন ৪০টা থাকলে ১০টা, ২০০টা থাকলে ২৫টা)।
int guestChapterLimit(int total) {
  if (total <= 10) return total < 0 ? 0 : total;
  final int quarter = (total / 4).ceil();
  if (quarter < 10) return 10;
  return quarter > 25 ? 25 : quarter;
}

/// Group subject কিনা (সূত্র দেখা ৫০%, সাধারণ ৬০%)।
bool isGroupSubject(String subject) {
  const List<String> group = <String>[
    'পদার্থ', 'রসায়ন', 'জীববিজ্ঞান', 'উচ্চতর গণিত', 'হিসাববিজ্ঞান',
    'ফিন্যান্স', 'ব্যবসায়', 'ভূগোল', 'অর্থনীতি', 'পৌরনীতি',
    'সমাজকর্ম', 'ইতিহাস', 'মনোবিজ্ঞান', 'কৃষি', 'গার্হস্থ্য',
    'পরিসংখ্যান', 'যুক্তিবিদ্যা', 'ইসলামের ইতিহাস', 'Physics',
    'Chemistry', 'Biology', 'Higher Math', 'Accounting', 'Finance',
    'Geography', 'Economics', 'Civics', 'Statistics', 'Agriculture',
  ];
  return group.any((String g) => subject.contains(g));
}

/// Self Test-এ guest-এর fixed subject (প্রতি class-এ একটা,
/// কঠিন/মজার)। Subject নামে মিল খোঁজা হয়।
String guestSelfTestSubjectKey(int classNo) {
  if (classNo <= 8) return 'গণিত';
  if (classNo == 9) return 'গণিত';
  if (classNo == 11) return 'উচ্চতর গণিত';
  return 'জীববিজ্ঞান'; // Admission
}

bool guestSelfTestAllowed(int classNo, String subject) {
  final String key = guestSelfTestSubjectKey(classNo);
  // fl: SSC-তে free শুধু গণিত, উচ্চতর গণিত নয়।
  if (key == 'গণিত' && subject.contains('উচ্চতর')) return false;
  return subject.contains(key) ||
      (key == 'গণিত' && subject.toLowerCase().contains('math')) ||
      (key == 'উচ্চতর গণিত' &&
          subject.toLowerCase().contains('higher math')) ||
      (key == 'জীববিজ্ঞান' && subject.toLowerCase().contains('biology'));
}

/// লগইন চাওয়ার সুন্দর popup। "লগইন করো" চাপলে guest বন্ধ
/// হয়ে login screen ফিরে আসে (login flow অপরিবর্তিত)।
Future<void> showGuestLoginPrompt(BuildContext context,
    {String? reasonBn, String? reasonEn, bool showLater = true}) async {
  if (!context.mounted) return;
  final bool? go = await showDialog<bool>(
    context: context,
    barrierDismissible: showLater,
    builder: (BuildContext ctx) => AlertDialog(
      icon: const Icon(Icons.lock_outline, size: 34),
      title: Text(tr('লগইন করলেই পাবে', 'Log in to unlock')),
      content: Text(reasonBn == null
          ? tr(
              'এটা লগইন/signup করা user-দের জন্য। লগইন করলেই সব খুলে যাবে।',
              'This is for signed-in users. Log in to unlock everything.')
          : tr(reasonBn, reasonEn ?? reasonBn)),
      actions: <Widget>[
        if (showLater)
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('পরে', 'Later')),
          ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(tr('লগইন / signup', 'Log in / sign up')),
        ),
      ],
    ),
  );
  if (go == true) guestMode.value = false;
}
