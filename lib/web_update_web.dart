import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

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

/// Manual "Check for update" (akter, 2026-12-25): update.json
/// no-store fetch করে latest build ফেরত দেয়; ব্যর্থ হলে -1।
Future<int> checkWebUpdateNow(int build) async {
  try {
    final int t = DateTime.now().millisecondsSinceEpoch;
    final _Response r = await _fetch(
      '/update.json?t=$t'.toJS,
      <String, String>{'cache': 'no-store'}.jsify()! as JSObject,
    ).toDart;
    final String raw = (await r.text().toDart).toDart;
    final dynamic j = jsonDecode(raw);
    if (j is Map) return int.tryParse('${j['build']}') ?? -1;
  } catch (_) {}
  return -1;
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

@JS('window.open')
external void _windowOpen(JSString url, JSString target);

/// APK download নতুন tab-এ — cross-origin ফাইলে browser
/// নিজেই download শুরু করে, এই page হারায় না।
void openDownloadUrl(String url) => _windowOpen(url.toJS, '_blank'.toJS);

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSUint8Array> parts, JSObject options);
}

@JS('URL.createObjectURL')
external JSString _createObjectUrl(_Blob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(JSString url);

extension type _Anchor(JSObject _) implements JSObject {
  external set href(JSString v);
  external set download(JSString v);
  external void click();
  external void remove();
}

extension type _Body(JSObject _) implements JSObject {
  external void appendChild(_Anchor a);
}

extension type _Doc2(JSObject _) implements JSObject {
  external _Anchor createElement(JSString tag);
  external _Body get body;
}

@JS('document')
external _Doc2 get _doc2;

/// Web PDF সরাসরি browser download (Blob + anchor click)।
/// Printing.sharePdf mobile browser-এ (বিশেষ করে async কাজের
/// পর user-gesture হারালে) চুপচাপ fail করত — OMR generate
/// হচ্ছিল না (akter, 2026-12-24)। Anchor download সব
/// browser-এই কাজ করে।
bool downloadBytesWeb(List<int> bytes, String filename) {
  try {
    final _Blob blob = _Blob(
      <JSUint8Array>[Uint8List.fromList(bytes).toJS].toJS,
      <String, String>{'type': 'application/pdf'}.jsify()! as JSObject,
    );
    final JSString url = _createObjectUrl(blob);
    final _Anchor a = _doc2.createElement('a'.toJS)
      ..href = url
      ..download = filename.toJS;
    _doc2.body.appendChild(a);
    a.click();
    a.remove();
    Timer(const Duration(seconds: 30), () => _revokeObjectUrl(url));
    return true;
  } catch (_) {
    return false;
  }
}
