// fh: sensitive screen-এ screenshot/screen-record বন্ধ (akter,
// 2026-12-30)। Ordinary user-এর জন্য প্রশ্ন বানানোর পরের
// preview/PDF screen আর Live Exam প্রশ্ন screen-এ Android
// FLAG_SECURE চালু হয়; author সব জায়গায় screenshot নিতে
// পারবে, তাই author হলে কখনোই চালু হয় না।
//
// Web-এ browser screenshot আটকানোর কোনো নির্ভরযোগ্য উপায়
// নেই — সেখানে এটা no-op (সৎ সীমা, report-এ লেখা আছে)।
// অন্য ফোন দিয়ে ছবি তোলাও কোনো app আটকাতে পারে না।

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;

import 'auth_service.dart';

class SecureScreenGuard {
  SecureScreenGuard._();

  static const MethodChannel _channel = MethodChannel('examelia/app');

  // একই সময়ে একাধিক sensitive screen stack-এ থাকতে পারে
  // (যেমন preview-র ওপর আরেকটা) — শেষটা বন্ধ হলেই খুলবে।
  static int _count = 0;
  static bool _applied = false;
  static bool _listening = false;
  static bool _guestLock = false;

  /// fi guest: সব জায়গায় screenshot বন্ধ।
  static void setGuestLock(bool on) {
    if (kIsWeb || _guestLock == on) return;
    _guestLock = on;
    _ensureListener();
    _sync();
  }

  /// Sensitive screen খুললে initState থেকে ডাকো।
  static void acquire() {
    if (kIsWeb) return;
    _count++;
    _ensureListener();
    _sync();
  }

  /// Sensitive screen বন্ধ হলে dispose থেকে ডাকো।
  static void release() {
    if (kIsWeb) return;
    if (_count > 0) _count--;
    _sync();
  }

  // Role পরে জানা গেলে (author login/session restore) সঙ্গে
  // সঙ্গে মিলিয়ে নেওয়া হয় — author আটকে থাকবে না, আবার
  // author থেকে ordinary হলে বন্ধ হয়ে যাবে।
  static void _ensureListener() {
    if (_listening) return;
    _listening = true;
    AuthController.instance.addListener(_sync);
  }

  static void _sync() {
    final AuthController auth = AuthController.instance;
    // fr: author সব জায়গায় পারবে; guest সব জায়গায় বন্ধ;
    // logged-in user শুধু restricted screen-এ বন্ধ।
    final bool want = !auth.isAuthor &&
        (_guestLock || (_count > 0 && !auth.screenshotAllowed));
    if (want == _applied) return;
    // fj audit: _applied শুধু native call সফল হলেই বসবে।
    // আগে ব্যর্থ হলেও applied ধরা হতো, আর retry হতো না —
    // screenshot বন্ধ/খোলা অবস্থা মিথ্যা থেকে যেত।
    _channel
        .invokeMethod<void>('setSecureScreen', <String, bool>{'secure': want})
        .then((_) {
      _applied = want;
      // মাঝখানে want বদলে গেলে আবার মিলিয়ে নাও।
      _sync();
    }).catchError((Object _) {
      // fr: native call fail হলে চুপচাপ ছেড়ে নয় — ২ সেকেন্ড
      // পরে আবার চেষ্টা, যতক্ষণ want আর applied মিলছে না।
      Future<void>.delayed(const Duration(seconds: 2), _sync);
    });
  }
}
