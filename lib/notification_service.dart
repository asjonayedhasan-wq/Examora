// es: Notification sound + permission (akter, 2026-12-30)।
// নতুন plugin নয় (APK size বাড়বে না):
// * Android: system notification sound — workflow-র native
//   channel (examelia/app) দিয়ে আসল system notification;
//   permission না থাকলে/পুরনো APK হলে app-এর ভেতরে
//   SystemSound alert। POST_NOTIFICATIONS manifest-এ আগেই ছিল।
// * Web: browser Notification permission + WebAudio নরম chime।
// * App পুরোপুরি বন্ধ থাকলে push আসবে না — তার জন্য FCM লাগবে,
//   সেটা এই round-এ নেই (সৎ সীমা)। App খোলা/background-এ
//   থাকলে badge + sound + system notification আসবে।
// Spam রোধ: প্রথমবার পুরনো unread-এ শব্দ নয়, একবারে একটাই
// শব্দ, ১৫ সেকেন্ডের মধ্যে আবার নয়, Settings-এ বন্ধ করা যায়।

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart';
import 'notification_platform_stub.dart'
    if (dart.library.js_interop) 'notification_platform_web.dart';
import 'store.dart';

class ExameliaNotifications extends ChangeNotifier {
  ExameliaNotifications._();
  static final ExameliaNotifications instance = ExameliaNotifications._();

  static const MethodChannel _channel = MethodChannel('examelia/app');
  static const String _kSound = 'examelia_notif_sound_v1';
  static const String _kSeen = 'examelia_notif_seen_v1';
  static const String _kInit = 'examelia_notif_init_v1';
  static const String _kAskUntil = 'examelia_notif_ask_until_v1';
  static const String _kDenied = 'examelia_notif_denied_v1';
  static const String _kAskedBuild = 'examelia_notif_asked_build_v1';
  bool _deniedOnce = false;

  bool soundEnabled = true;
  // gm: sound বদলালে push token-এর sound flag server-এ
  // হালনাগাদ (main থেকে বসানো হয়, circular import এড়াতে)।
  static void Function()? onSoundChanged;
  // granted / denied / default / unsupported / unknown
  String permission = 'unknown';
  bool _loaded = false;
  Future<void>? _loadJob;
  final Set<String> _seen = <String>{};
  bool _initialized = false;
  int _askDismissedUntilMs = 0;
  DateTime? _lastAlertAt;
  // ff: sound বন্ধ/throttle-এ আটকানো alert pending থাকে —
  // seen চিহ্ন আগেই বসে হারিয়ে যাবে না।
  List<Map<dynamic, dynamic>> _pendingFresh = <Map<dynamic, dynamic>>[];
  Timer? _pendingTimer;

  bool get askCardDismissed =>
      DateTime.now().millisecondsSinceEpoch < _askDismissedUntilMs;

  Future<void> load() {
    if (_loaded) return Future<void>.value();
    return _loadJob ??= _loadInner().whenComplete(() => _loadJob = null);
  }

  Future<void> _loadInner() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      soundEnabled = prefs.getBool(_kSound) ?? true;
      _seen.addAll(prefs.getStringList(_kSeen) ?? const <String>[]);
      _initialized = prefs.getBool(_kInit) ?? false;
      _askDismissedUntilMs = prefs.getInt(_kAskUntil) ?? 0;
      _deniedOnce = prefs.getBool(_kDenied) ?? false;
    } catch (_) {}
    _loaded = true;
    await refreshPermission();
    notifyListeners();
  }

  Future<void> setSoundEnabled(bool value) async {
    soundEnabled = value;
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kSound, value);
    } catch (_) {}
    onSoundChanged?.call();
    if (value && _pendingFresh.isNotEmpty) {
      // ff: বন্ধ থাকা অবস্থায় আসা notification এখন alert।
      unawaited(_flushPending());
    } else if (value) {
      // চালু করলে সঙ্গে সঙ্গে শুনিয়ে দেওয়া — কেমন শব্দ বুঝবে,
      // web-এ AudioContext-ও এই tap-এ unlock হয়।
      unawaited(previewSound());
    }
  }

  Future<void> dismissAskCard() async {
    // "এখন না" বললে ৭ দিন আর জিজ্ঞেস নয়; Settings থেকে
    // যেকোনো সময় চালু করা যাবে।
    _askDismissedUntilMs =
        DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch;
    notifyListeners();
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kAskUntil, _askDismissedUntilMs);
    } catch (_) {}
  }

  Future<String> refreshPermission() async {
    if (kIsWeb) {
      permission = webNotificationPermission();
    } else {
      try {
        final String? r =
            await _channel.invokeMethod<String>('notificationPermission');
        permission = (r == null || r.isEmpty) ? 'unknown' : r;
        // Android "আগে deny করেছে" আলাদা করে বলে না —
        // নিজের মনে রাখা: একবার deny হলে card-এ Settings-এর
        // পথ দেখাবে, বারবার system popup নয়। Settings থেকে
        // চালু করলে native 'granted'-ই জিতবে।
        if (permission == 'default' && _deniedOnce) permission = 'denied';
      } catch (_) {
        // পুরনো APK (workflow update পৌঁছায়নি) — permission
        // অবস্থা জানা যায় না, app ভাঙবে না।
        permission = 'unknown';
      }
    }
    notifyListeners();
    return permission;
  }

  /// Permission চাওয়া — শুধু user নিজে বাটনে tap করলেই
  /// (আগে বাংলায় বুঝিয়ে card দেখানো হয়)। Deny হলেও
  /// app-এর ভেতরের notification/badge আগের মতোই চলবে।
  Future<String> requestPermission() async {
    await load();
    if (kIsWeb) {
      permission = await requestWebNotificationPermission();
    } else {
      try {
        final String? r = await _channel
            .invokeMethod<String>('requestNotificationPermission')
            .timeout(const Duration(seconds: 60));
        permission = (r == null || r.isEmpty) ? permission : r;
      } catch (_) {
        permission = 'unknown';
      }
    }
    if (permission == 'denied' && !_deniedOnce) {
      _deniedOnce = true;
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_kDenied, true);
      } catch (_) {}
    }
    notifyListeners();
    return permission;
  }

  /// fy (akter): install/update-এর পর Allow/Deny popup
  /// নিজে আসবে — প্রতি build-এ একবারই চাওয়া হয়, deny
  /// হলে একই build-এ আর বিরক্ত নয়; পরের update-এ আবার।
  Future<void> autoAskOncePerBuild(int build) async {
    if (kIsWeb || build <= 0) return;
    await load();
    if (permission == 'granted' || permission == 'unsupported') return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if ((prefs.getInt(_kAskedBuild) ?? 0) == build) return;
      await prefs.setInt(_kAskedBuild, build);
    } catch (_) {
      return;
    }
    await requestPermission();
  }

  /// Class-target করা author notification: Customize চালু
  /// থাকলে শুধু নিজের class-এরটা দেখাবে; Customize বন্ধ
  /// থাকলে সব দেখাবে (app-এ তখন সব class-ই দেখা যায়)।
  bool isVisible(Map<dynamic, dynamic> raw) {
    if ('${raw['kind'] ?? ''}'.startsWith('live_')) return true;
    final Object? rawTarget = raw['target_class'];
    final int target =
        rawTarget is num ? rawTarget.toInt() : int.tryParse('$rawTarget') ?? 0;
    if (target <= 0) return true;
    final Store store = Store.instance;
    if (!store.customizeEnabled || store.customizeClass <= 0) return true;
    final int mine = store.customizeClass;
    if (target == 9) return mine == 9 || mine == 10; // SSC
    if (target == 11) return mine == 11 || mine == 12; // HSC
    return mine == target;
  }

  (String, String) _headBody(Map<dynamic, dynamic> raw) {
    final String kind = '${raw['kind'] ?? ''}';
    final String name = '${raw['student_name'] ?? ''}'.trim();
    final String title = '${raw['title'] ?? ''}'.trim();
    final String body = '${raw['body'] ?? ''}'.trim();
    switch (kind) {
      case 'live_started':
        return (
          tr('$name পরীক্ষা শুরু করেছে', '$name started the exam'),
          title
        );
      case 'live_submitted':
        return (
          tr('$name পরীক্ষা শেষ করেছে', '$name finished the exam'),
          title
        );
      case 'author_message':
        return (
          title.isEmpty
              ? tr('Examelia থেকে বার্তা', 'Message from Examelia')
              : title,
          body
        );
      case 'author_login_attempt':
        return (
          tr('তোমার author account-এ login চেষ্টা হয়েছে',
              'Someone tried to log in to your author account'),
          tr('তুমি না হলে Notification থেকে device block করো।',
              'Block the device from Notifications if it was not you.')
        );
      case 'formula_download_request':
        return (
          tr('$name সূত্র download-এর অনুমতি চেয়েছে',
              '$name requested formula download permission'),
          title
        );
      case 'formula_download_approved':
        return (
          tr('সূত্র download-এর অনুমতি পেয়েছো', 'Formula download approved'),
          body
        );
      case 'formula_download_rejected':
        return (
          tr('সূত্র download-এর অনুমতি দেওয়া হয়নি',
              'Formula download not approved'),
          body
        );
      default:
        return (
          title.isEmpty ? tr('নতুন notification', 'New notification') : title,
          body
        );
    }
  }

  /// Notification তালিকা আনার পর ডাকতে হয়। নতুন unread
  /// থাকলে একবারই শব্দ/system notification; পুরনো বা
  /// আগেই দেখা notification-এ কখনো শব্দ নয়।
  Future<void> handleFetched(List<dynamic> items) async {
    await load();
    try {
      final List<Map<dynamic, dynamic>> rows =
          items.whereType<Map<dynamic, dynamic>>().where(isVisible).toList();
      final List<Map<dynamic, dynamic>> fresh = rows
          .where((Map<dynamic, dynamic> r) =>
              r['read_at'] == null && !_seen.contains('${r['id'] ?? ''}'))
          .toList();
      final bool firstTime = !_initialized;
      bool changed = false;
      if (firstTime) {
        // প্রথমবারের পুরনো unread-এ শব্দ নয় — সব seen।
        _initialized = true;
        for (final Map<dynamic, dynamic> r in rows) {
          final String id = '${r['id'] ?? ''}';
          if (id.isNotEmpty && _seen.add(id)) changed = true;
        }
        changed = true;
      } else {
        // ff: seen শুধু read হওয়া row-তে; fresh unread
        // alert না পাওয়া পর্যন্ত seen নয় (sound বন্ধ/
        // throttle-এ হারাবে না)।
        for (final Map<dynamic, dynamic> r in rows) {
          if (r['read_at'] == null) continue;
          final String id = '${r['id'] ?? ''}';
          if (id.isNotEmpty && _seen.add(id)) changed = true;
        }
      }
      // ff: cap কাটার সময় চলতি unread id কাটা নয় —
      // 150+ unread-এ বারবার শব্দ হবে না।
      if (_seen.length > 150) {
        final Set<String> unreadIds = <String>{
          for (final Map<dynamic, dynamic> r in rows)
            if (r['read_at'] == null) '${r['id'] ?? ''}',
        };
        int excess = _seen.length - 150;
        final List<String> removable = _seen
            .where((String id) => !unreadIds.contains(id))
            .take(excess)
            .toList();
        if (removable.isNotEmpty) {
          _seen.removeAll(removable);
          changed = true;
        }
      }
      if (changed) await _saveSeen();
      // pending-এর মধ্যে read হয়ে গেলে আর alert নয়।
      final Set<String> readIds = <String>{
        for (final Map<dynamic, dynamic> r in rows)
          if (r['read_at'] != null) '${r['id'] ?? ''}',
      };
      _pendingFresh = _pendingFresh
          .where((Map<dynamic, dynamic> r) =>
              !readIds.contains('${r['id'] ?? ''}'))
          .toList();
      if (firstTime || fresh.isEmpty) return;
      _pendingFresh = fresh;
      await _flushPending();
    } catch (_) {
      // ff: একটা ভাঙা row-তে পুরো alert পথ ভাঙবে না।
    }
  }

  Future<void> _saveSeen() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kSeen, _seen.toList());
      await prefs.setBool(_kInit, true);
    } catch (_) {}
  }

  Future<void> _flushPending() async {
    if (_pendingFresh.isEmpty) return;
    final DateTime now = DateTime.now();
    if (_lastAlertAt != null &&
        now.difference(_lastAlertAt!) < const Duration(seconds: 15)) {
      // ff: throttle-এ pending রেখে সময় হলেই alert।
      _pendingTimer?.cancel();
      _pendingTimer = Timer(
          const Duration(seconds: 15) - now.difference(_lastAlertAt!), () {
        unawaited(_flushPending());
      });
      return;
    }
    final List<Map<dynamic, dynamic>> fresh = _pendingFresh;
    _pendingFresh = <Map<dynamic, dynamic>>[];
    _lastAlertAt = now;
    for (final Map<dynamic, dynamic> r in fresh) {
      final String id = '${r['id'] ?? ''}';
      if (id.isNotEmpty) _seen.add(id);
    }
    await _saveSeen();
    final (String head, String body) = _headBody(fresh.first);
    await refreshPermission();
    // fy: notification bar-এ থাকবে; sound শুধু allow +
    // Settings-এ sound চালু থাকলে।
    await _alert(head, body, fresh.length,
        sound: soundEnabled && permission == 'granted');
  }

  Future<void> _alert(String head, String body, int count,
      {bool sound = true}) async {
    final String shownBody = count > 1
        ? tr('$body\nআরও ${count - 1}টি নতুন notification আছে।',
            '$body\n${count - 1} more new notifications.')
        : body;
    if (kIsWeb) {
      // Tab লুকানো থাকলে browser notification; সামনে থাকলে
      // শুধু নরম chime (দুটো একসঙ্গে শব্দ নয়)।
      if (webDocumentHidden &&
          showWebNotification('Examelia — $head', shownBody)) {
        return;
      }
      if (sound) playWebChime();
      return;
    }
    bool shown = false;
    try {
      shown = await _channel.invokeMethod<bool>('showNotification',
              <String, dynamic>{
                'title': head,
                'body': shownBody,
                'sound': sound,
              }) ??
          false;
    } catch (_) {
      shown = false;
    }
    // fy: allow না থাকলে sound/vibration নয় — notification
    // app-এর ভেতরে (badge/তালিকা) থাকবেই। Android 13+-এ
    // permission ছাড়া system bar-এ notification তোলা
    // Android-ই দেয় না (সৎ সীমা)।
    if (!shown && sound) {
      try {
        await HapticFeedback.lightImpact();
      } catch (_) {}
    }
  }

  /// gm: FCM push app সামনে থাকা অবস্থায় এলে native
  /// channel দিয়ে দেখানো; seen চিহ্ন বসে যাতে poll একই
  /// notification-এ আবার শব্দ না করে।
  Future<void> showPushAlert(String head, String body,
      {String notificationId = ''}) async {
    await load();
    if (notificationId.isNotEmpty && _seen.add(notificationId)) {
      await _saveSeen();
    }
    await refreshPermission();
    await _alert(head, body, 1,
        sound: soundEnabled && permission == 'granted');
  }

  /// Settings থেকে শব্দ শুনে দেখা।
  Future<void> previewSound() async {
    if (kIsWeb) {
      playWebChime();
      return;
    }
    try {
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
  }
}

/// Permission বোঝানোর card — Notification screen-এ, শুধু
/// permission না থাকলে আর "এখন না" না বললে। বাংলায় স্পষ্ট
/// করে বলা, deny হলেও কোনো জোরাজুরি নেই।
class NotificationPermissionCard extends StatefulWidget {
  const NotificationPermissionCard({super.key});

  @override
  State<NotificationPermissionCard> createState() =>
      _NotificationPermissionCardState();
}

class _NotificationPermissionCardState
    extends State<NotificationPermissionCard>
    with WidgetsBindingObserver {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ExameliaNotifications.instance.load();
    // ff: Settings থেকে চালু করে ফিরলেও card হালনাগাদ।
    ExameliaNotifications.instance.refreshPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ExameliaNotifications.instance.refreshPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ExameliaNotifications.instance,
      builder: (BuildContext context, Widget? child) {
        final ExameliaNotifications svc = ExameliaNotifications.instance;
        if (svc.permission == 'granted' ||
            svc.permission == 'unsupported' ||
            svc.askCardDismissed) {
          return const SizedBox.shrink();
        }
        final bool denied = svc.permission == 'denied';
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(children: <Widget>[
                  const Icon(Icons.notifications_active_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('Notification-এর শব্দ চালু করবে?',
                          'Turn on notification sound?'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(
                  denied
                      ? tr(
                          'আগে অনুমতি বন্ধ করা আছে। ফোনের Settings → Apps → Examelia → Notifications থেকে চালু করলে নতুন notification এলে সুন্দর শব্দে জানতে পারবে। না চালু করলেও app-এর ভেতরে সব notification দেখা যাবে।',
                          'Permission is off. Turn it on in phone Settings → Apps → Examelia → Notifications to hear a pleasant sound for new notifications. Notifications still appear inside the app either way.')
                      : tr(
                          'অনুমতি দিলে নতুন notification (যেমন পরিচালনার বার্তা বা ছাত্র পরীক্ষা শুরু/শেষ করলে) এলে ফোনে সুন্দর শব্দ হবে। বিজ্ঞাপনের notification কখনো পাঠানো হবে না। অনুমতি না দিলেও app-এর ভেতরে সব notification দেখা যাবে।',
                          'With permission, a pleasant sound will play when a new notification arrives (for example a message from the management, or a student starting/finishing an exam). We never send advertising notifications. Notifications still appear inside the app either way.'),
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 10),
                Row(children: <Widget>[
                  if (!denied)
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.notifications_active, size: 18),
                        label: Text(_busy
                            ? tr('অপেক্ষা করো…', 'Please wait…')
                            : tr('অনুমতি দাও', 'Allow')),
                        onPressed: _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                final String r = await svc.requestPermission();
                                if (!context.mounted) return;
                                setState(() => _busy = false);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(r == 'granted'
                                          ? tr(
                                              'হয়ে গেছে — এখন নতুন notification এলে শব্দ হবে ✓',
                                              'Done — new notifications will play a sound ✓')
                                          : r == 'unknown'
                                              ? tr(
                                                  'এই version-এ অনুমতি চাওয়া যাচ্ছে না — app update করে আবার চেষ্টা করো। App-এর ভেতরে notification দেখা যাবে।',
                                                  'Permission cannot be requested in this version — update the app and try again. Notifications still appear inside the app.')
                                              : tr(
                                                  'ঠিক আছে — app-এর ভেতরে notification দেখা যাবে। পরে Settings থেকে চালু করা যাবে।',
                                                  'Okay — notifications will appear inside the app. You can turn this on later in Settings.'))),
                                );
                              },
                      ),
                    ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : svc.dismissAskCard,
                    child: Text(tr('এখন না', 'Not now')),
                  ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// es: notification-এর পাশে relative time + exact date
/// (akter, 2026-12-30): মিনিট/ঘণ্টা/দিন/মাস/বছর আগে —
/// week নয় (৭–২৯ দিন = দিন হিসাবেই, ৩০+ দিন = মাস)।
/// বাংলা mode-এ বাংলা সংখ্যা, English mode-এ English।
String notificationTimeLabel(Object? createdAtRaw) {
  final DateTime? parsed = DateTime.tryParse('${createdAtRaw ?? ''}');
  if (parsed == null) return '';
  final DateTime t = parsed.toLocal();
  final Duration diff = DateTime.now().difference(t);
  final String relative;
  if (diff.isNegative || diff.inSeconds < 60) {
    relative = tr('এইমাত্র', 'just now');
  } else if (diff.inMinutes < 60) {
    final int m = diff.inMinutes;
    relative =
        tr('${numStr(m)} মিনিট আগে', '$m minute${m == 1 ? '' : 's'} ago');
  } else if (diff.inHours < 24) {
    final int h = diff.inHours;
    relative = tr('${numStr(h)} ঘণ্টা আগে', '$h hour${h == 1 ? '' : 's'} ago');
  } else if (diff.inDays < 30) {
    final int d = diff.inDays;
    relative = tr('${numStr(d)} দিন আগে', '$d day${d == 1 ? '' : 's'} ago');
  } else if (diff.inDays < 365) {
    final int mo = diff.inDays ~/ 30;
    relative =
        tr('${numStr(mo)} মাস আগে', '$mo month${mo == 1 ? '' : 's'} ago');
  } else {
    final int y = diff.inDays ~/ 365;
    relative = tr('${numStr(y)} বছর আগে', '$y year${y == 1 ? '' : 's'} ago');
  }
  final int hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final String minute =
      t.minute < 10 ? '${numStr(0)}${numStr(t.minute)}' : numStr(t.minute);
  final String part = t.hour < 5
      ? tr('রাত', 'AM')
      : t.hour < 12
          ? tr('সকাল', 'AM')
          : t.hour < 16
              ? tr('দুপুর', 'PM')
              : t.hour < 19
                  ? tr('বিকাল', 'PM')
                  : tr('রাত', 'PM');
  final String date =
      '${numStr(t.day)}/${numStr(t.month)}/${numStr(t.year)}, $part ${numStr(hour12)}:$minute';
  return '$relative · $date';
}
