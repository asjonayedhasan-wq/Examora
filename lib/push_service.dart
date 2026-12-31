// gm: FCM push (akter, 2026-12-31) — app বন্ধ/lock থাকলেও
// notification আসবে। আগে শুধু app খোলা থাকলে ৯০ সেকেন্ড
// poll-এ notification আসত; app বন্ধ হলে poll-ও বন্ধ, তাই
// শেষের (live_submitted) notification আসতই না — এটাই ছিল
// কারণ। এখন server (Supabase trigger → Edge Function
// send-push) FCM দিয়ে সরাসরি ফোনে পাঠায়।
//
// google-services.json repo-তে না থাকলে Firebase init fail
// করবে — তখন push বন্ধ থাকবে, কিন্তু app ভাঙবে না (আগের
// in-app notification আগের মতোই চলবে)। সৎ সীমা: web-এ
// push নেই (browser বন্ধ থাকলে আসবে না)।

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'notification_service.dart';

/// App বন্ধ/background-এ push এলে system নিজেই notification
/// দেখায় (payload-এ notification অংশ থাকে)। এই handler শুধু
/// Firebase জাগানোর জন্য — এখানে UI নয়।
@pragma('vm:entry-point')
Future<void> exameliaPushBackground(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

class ExameliaPush {
  ExameliaPush._();
  static final ExameliaPush instance = ExameliaPush._();

  bool _ready = false;
  bool _starting = false;
  String? _token;

  /// Push-এ tap হলে main এখান দিয়ে screen খুলবে।
  void Function(Map<String, dynamic> data)? onTap;

  Future<void> start() async {
    if (kIsWeb || _ready || _starting) return;
    _starting = true;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(exameliaPushBackground);
      final FirebaseMessaging fm = FirebaseMessaging.instance;
      // Permission আগের পথেই চাওয়া হয় (fy popup); এখানে
      // শুধু token নেওয়া — permission না থাকলে token থাকলেও
      // Android notification দেখাবে না, in-app-এ থাকবে।
      _token = await fm.getToken();
      fm.onTokenRefresh.listen((String t) {
        _token = t;
        unawaited(registerToken());
      });
      FirebaseMessaging.onMessage.listen(_foreground);
      FirebaseMessaging.onMessageOpenedApp.listen(
          (RemoteMessage m) => onTap?.call(m.data));
      final RemoteMessage? initial = await fm.getInitialMessage();
      if (initial != null) {
        // App বন্ধ অবস্থায় tap করে খুলেছে — login তৈরি
        // হলেই main screen খুলবে (pending রেখে দেওয়া হয়)।
        final Map<String, dynamic> data = initial.data;
        scheduleMicrotask(() => onTap?.call(data));
      }
      _ready = true;
      await registerToken();
    } catch (_) {
      // google-services.json নেই/ভুল — push বন্ধ, app চলবে।
      _ready = false;
    } finally {
      _starting = false;
    }
  }

  void _foreground(RemoteMessage m) {
    // App সামনে থাকলে system notification দেখায় না — আগের
    // native channel দিয়ে নিজে দেখানো হয়, শব্দ Settings
    // অনুযায়ী। Poll-এর handleFetched একই notification আবার
    // শব্দ করবে না (seen চিহ্ন service-এ বসানো হয়)।
    final String title = m.notification?.title ?? '';
    final String body = m.notification?.body ?? '';
    if (title.isEmpty && body.isEmpty) return;
    final String id = '${m.data['notification_id'] ?? ''}';
    unawaited(ExameliaNotifications.instance
        .showPushAlert(title, body, notificationId: id));
  }

  /// Login-এর পর (এবং sound বদলালে) token server-এ রাখা।
  /// Token-এর মালিক server-এ auth.uid() — অন্য account login
  /// করলে একই token নতুন মালিকের হয়ে যায়, আগের user-এর
  /// push এই ফোনে আর আসবে না (privacy)।
  Future<void> registerToken() async {
    if (kIsWeb || !_ready) return;
    try {
      _token ??= await FirebaseMessaging.instance.getToken();
      final String? token = _token;
      if (token == null || token.isEmpty) return;
      if (Supabase.instance.client.auth.currentUser == null) return;
      await ExameliaNotifications.instance.load();
      await Supabase.instance.client.rpc<dynamic>(
        'examelia_push_token_upsert',
        params: <String, dynamic>{
          'p_token': token,
          'p_sound': ExameliaNotifications.instance.soundEnabled,
        },
      );
    } catch (_) {
      // gm.sql চালানো না থাকলে push token বসবে না, app ভাঙবে না।
    }
  }
}
