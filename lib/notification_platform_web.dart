// es: web — browser Notification permission + নরম দুই-সুরের
// chime (WebAudio দিয়ে তৈরি, কোনো audio file/plugin লাগে না)।
// Browser autoplay নিয়মে user gesture-এর আগে AudioContext
// suspended থাকতে পারে — তখন চুপচাপ ব্যর্থ, crash নয়।

import 'dart:js_interop';

@JS('Notification')
extension type _Notification._(JSObject _) implements JSObject {
  external factory _Notification(JSString title, JSObject options);
  external static JSString get permission;
  external static JSPromise<JSString> requestPermission();
}

@JS('document.hidden')
external JSBoolean? get _docHidden;

@JS('AudioContext')
extension type _AudioContext._(JSObject _) implements JSObject {
  external factory _AudioContext();
  external JSNumber get currentTime;
  external JSObject get destination;
  external JSPromise<JSAny?> resume();
  external _Oscillator createOscillator();
  external _Gain createGain();
}

extension type _Oscillator(JSObject _) implements JSObject {
  external set type(JSString value);
  external _AudioParam get frequency;
  external void connect(JSObject node);
  external void start(JSNumber when);
  external void stop(JSNumber when);
}

extension type _Gain(JSObject _) implements JSObject {
  external _AudioParam get gain;
  external void connect(JSObject node);
}

extension type _AudioParam(JSObject _) implements JSObject {
  external set value(JSNumber v);
  external void setValueAtTime(JSNumber v, JSNumber t);
  external void exponentialRampToValueAtTime(JSNumber v, JSNumber t);
}

_AudioContext? _ctx;

String webNotificationPermission() {
  try {
    return _Notification.permission.toDart;
  } catch (_) {
    return 'unsupported';
  }
}

Future<String> requestWebNotificationPermission() async {
  try {
    final JSString result = await _Notification.requestPermission().toDart;
    return result.toDart;
  } catch (_) {
    return webNotificationPermission();
  }
}

bool showWebNotification(String title, String body) {
  try {
    if (webNotificationPermission() != 'granted') return false;
    final JSObject options = <String, Object?>{
      'body': body,
      'tag': 'examelia-notification',
    }.jsify()! as JSObject;
    _Notification(title.toJS, options);
    return true;
  } catch (_) {
    return false;
  }
}

bool get webDocumentHidden {
  try {
    return _docHidden?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

/// নরম chime: A5 (880Hz) থেকে E6 (1318Hz), sine, হালকা volume,
/// ধীরে মিলিয়ে যায় — কানে লাগে না।
void playWebChime() {
  try {
    final _AudioContext ctx = _ctx ??= _AudioContext();
    ctx.resume();
    final double now = ctx.currentTime.toDartDouble;
    void note(double freq, double start, double dur) {
      final _Oscillator osc = ctx.createOscillator();
      final _Gain gain = ctx.createGain();
      osc.type = 'sine'.toJS;
      osc.frequency.value = freq.toJS;
      gain.gain.setValueAtTime(0.0001.toJS, start.toJS);
      gain.gain.exponentialRampToValueAtTime(0.09.toJS, (start + 0.02).toJS);
      gain.gain.exponentialRampToValueAtTime(0.0001.toJS, (start + dur).toJS);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(start.toJS);
      osc.stop((start + dur + 0.05).toJS);
    }

    note(880, now, 0.55);
    note(1318.5, now + 0.16, 0.8);
  } catch (_) {}
}
