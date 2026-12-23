import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

@JS('navigator.serviceWorker')
external _SWContainer? get _swContainer;

extension type _SWContainer(JSObject _) implements JSObject {
  external JSPromise<_SWRegistration?> get ready;
  external JSPromise<JSArray<_SWRegistration>> getRegistrations();
}

extension type _SWRegistration(JSObject _) implements JSObject {
  external _SWWorker? get waiting;
  external JSPromise<JSAny?> update();
  external JSPromise<JSBoolean> unregister();
}

extension type _SWWorker(JSObject _) implements JSObject {
  external String get state;
}

@JS('window.fetch')
external JSPromise<_Response> _fetch(JSString url, JSObject init);

extension type _Response(JSObject _) implements JSObject {
  external JSPromise<JSString> text();
}

@JS('window.caches')
external _Caches? get _caches;

extension type _Caches(JSObject _) implements JSObject {
  external JSPromise<JSArray<JSString>> keys();
  external JSPromise<JSBoolean> delete(JSString key);
}

@JS('window.location')
external _Location get _location;

extension type _Location(JSObject _) implements JSObject {
  external String get origin;
  external String get pathname;
  external void replace(JSString url);
  external void reload();
}

@JS('document')
external _Document get _document;

extension type _Document(JSObject _) implements JSObject {
  external void addEventListener(String type, JSFunction cb);
}

void reloadPage() => _location.reload();

int _latestBuild = 0;
Timer? _pollTimer;

/// নতুন web version আছে কিনা: update.json (প্রতি build-এ workflow
/// লেখে, build = run_number) no-store fetch করে নিজের build-এর
/// সঙ্গে মেলানো হয়। শুধু service worker waiting দেখলে হয় না —
/// workflow skipWaiting করে বলে waiting কখনো থাকে না, তাই আগের
/// Update বাটন আসতই না (akter, 2026-12-23)।
void watchWebUpdate(int build, void Function() onUpdate) {
  if (build <= 0) return;
  bool shown = false;
  void show() {
    if (shown) return;
    shown = true;
    onUpdate();
  }

  Future<void> check() async {
    if (shown) return;
    try {
      final int t = DateTime.now().millisecondsSinceEpoch;
      final _Response r = await _fetch(
        '/update.json?t=$t'.toJS,
        <String, String>{'cache': 'no-store'}.jsify()! as JSObject,
      ).toDart;
      final String raw = (await r.text().toDart).toDart;
      final dynamic j = jsonDecode(raw);
      if (j is Map) {
        final int latest = int.tryParse('${j['build']}') ?? 0;
        if (latest > build) {
          _latestBuild = latest;
          show();
          return;
        }
      }
    } catch (_) {}
    try {
      final _SWRegistration? reg = await _swContainer?.ready.toDart;
      if (reg == null) return;
      if (reg.waiting != null) show();
      await reg.update().toDart;
      if (reg.waiting != null) show();
    } catch (_) {}
  }

  unawaited(check());
  _pollTimer?.cancel();
  _pollTimer =
      Timer.periodic(const Duration(minutes: 2), (_) => unawaited(check()));
  try {
    _document.addEventListener(
        'visibilitychange', (() => unawaited(check())).toJS);
  } catch (_) {}
}

/// Update চাপলে জোর করে নতুন version: service worker unregister +
/// সব cache মুছে version query দিয়ে reload। সাধারণ reload-এ
/// পুরনো cache থেকে যাওয়ার সমস্যা এতে থাকে না।
Future<void> forceWebUpdate() async {
  try {
    final JSArray<_SWRegistration> regs =
        await _swContainer!.getRegistrations().toDart;
    for (final _SWRegistration r in regs.toDart) {
      try {
        await r.unregister().toDart;
      } catch (_) {}
    }
  } catch (_) {}
  try {
    final JSArray<JSString> keys = await _caches!.keys().toDart;
    for (final JSString k in keys.toDart) {
      try {
        await _caches!.delete(k).toDart;
      } catch (_) {}
    }
  } catch (_) {}
  final int t = DateTime.now().millisecondsSinceEpoch;
  _location.replace(
      '${_location.origin}${_location.pathname}?v=$_latestBuild&t=$t'.toJS);
}
