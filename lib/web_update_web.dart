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
  external String get scope;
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
  external String get search;
  external String get hash;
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
bool _visibilityListenerAdded = false;
void Function()? _pendingUpdateCallback;
// ef: সর্বশেষ watch-এর check/build/callback — visibility
// listener প্রথম closure ধরে পুরনোটা ডাকত।
Future<void> Function()? _latestWatchCheck;
int _watchBuild = 0;
bool _updateShown = false;

/// নতুন web version আছে কিনা: update.json (প্রতি build-এ workflow
/// লেখে, build = run_number) no-store fetch করে নিজের build-এর
/// সঙ্গে মেলানো হয়। শুধু service worker waiting দেখলে হয় না —
/// workflow skipWaiting করে বলে waiting কখনো থাকে না, তাই আগের
/// Update বাটন আসতই না (akter, 2026-12-23)।
void watchWebUpdate(int build, void Function() onUpdate) {
  if (build <= 0) return;
  if (_pendingUpdateCallback != onUpdate) _updateShown = false;
  _pendingUpdateCallback = onUpdate;
  _watchBuild = build;
  void show() {
    if (_updateShown) return;
    _updateShown = true;
    _pendingUpdateCallback?.call();
  }

  Future<void> check() async {
    if (_updateShown) return;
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
        if (latest > _watchBuild) {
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

  _latestWatchCheck = check;
  unawaited(check());
  _pollTimer?.cancel();
  _pollTimer = Timer.periodic(
      const Duration(minutes: 2), (_) => unawaited(_latestWatchCheck?.call()));
  if (!_visibilityListenerAdded) {
    _visibilityListenerAdded = true;
    try {
      _document.addEventListener('visibilitychange',
          (() => unawaited(_latestWatchCheck?.call())).toJS);
    } catch (_) {}
  }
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
    if (j is Map) {
      final int latest = int.tryParse('${j['build']}') ?? -1;
      // ef: manual check-এও _latestBuild বসবে — নইলে force
      // update v=0 দিয়ে reload হতো।
      if (latest > 0) _latestBuild = latest;
      return latest;
    }
  } catch (_) {}
  return -1;
}

/// Update চাপলে জোর করে নতুন version: service worker unregister +
/// সব cache মুছে version query দিয়ে reload। সাধারণ reload-এ
/// পুরনো cache থেকে যাওয়ার সমস্যা এতে থাকে না।
Future<void> forceWebUpdate() async {
  // ef: origin-এর সব SW/cache নয় — শুধু এই app-এর scope-এর
  // registration আর Flutter/Examelia cache; অন্য app-এর ক্ষতি নয়।
  final String origin = _location.origin;
  final String path = _location.pathname;
  final String dir = path.endsWith('/')
      ? path
      : path.substring(0, path.lastIndexOf('/') + 1);
  try {
    final JSArray<_SWRegistration> regs =
        await _swContainer!.getRegistrations().toDart;
    for (final _SWRegistration r in regs.toDart) {
      final String scope = r.scope;
      if (scope != '$origin/' && scope != '$origin$dir') continue;
      try {
        await r.unregister().toDart;
      } catch (_) {}
    }
  } catch (_) {}
  try {
    final JSArray<JSString> keys = await _caches!.keys().toDart;
    for (final JSString k in keys.toDart) {
      final String name = k.toDart.toLowerCase();
      if (!name.contains('flutter') && !name.contains('examelia')) {
        continue;
      }
      try {
        await _caches!.delete(k).toDart;
      } catch (_) {}
    }
  } catch (_) {}
  final int t = DateTime.now().millisecondsSinceEpoch;
  // ef: route (hash/query) সংরক্ষণ — শুধু v/t বদলায়।
  final List<String> kept = <String>[
    for (final String part in _location.search.replaceFirst('?', '').split('&'))
      if (part.isNotEmpty &&
          !part.startsWith('v=') &&
          !part.startsWith('t='))
        part,
  ];
  final String query = <String>[...kept, 'v=$_latestBuild', 't=$t'].join('&');
  _location.replace('$origin$path?$query${_location.hash}'.toJS);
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

extension type _MetaElement(JSObject _) implements JSObject {
  external void setAttribute(String name, String value);
  external void remove();
}

extension type _MetaList(JSObject _) implements JSObject {
  external int get length;
  external _MetaElement item(int index);
}

extension type _HeadElement(JSObject _) implements JSObject {
  external void appendChild(_MetaElement el);
}

extension type _ZoomDocument(JSObject _) implements JSObject {
  external _MetaElement? querySelector(String selector);
  external _MetaList querySelectorAll(String selector);
  external _MetaElement createElement(String tag);
  external _HeadElement get head;
  @JS('addEventListener')
  external void addEventListenerWithOptions(
      String type, JSFunction cb, JSObject options);
}

@JS('document')
external _ZoomDocument get _zoomDocument;

extension type _TouchList(JSObject _) implements JSObject {
  external int get length;
}

extension type _TouchEvent(JSObject _) implements JSObject {
  external _TouchList get touches;
  external void preventDefault();
}

bool _pinchLockListenersAdded = false;

/// Browser-এর নিজের pinch zoom বন্ধ (akter, ২০২৬-১২-২৬):
/// browser zoom হলে পুরো page টেনে যেকোনো দিকে সরানো
/// যেত (pan drift)। Zoom বন্ধ নয় — app-এর নিজের
/// centre-anchored pinch zoom চলবে,
/// content মাঝখানেই থাকে, ratio একই। Desktop Ctrl+/-
/// browser zoom আগের মতোই, centre zoom সেটাকে
/// মাঝখানে রাখে।
void lockBrowserPinchZoom() {
  try {
    const String content =
        'width=device-width, initial-scale=1.0, maximum-scale=1.0, '
        'user-scalable=no, viewport-fit=cover';
    // Duplicate viewport meta থাকলে browser প্রথমটাই
    // ধরে — বাড়তিগুলো সরিয়ে একটাই lock রাখা হয়।
    final _MetaList all =
        _zoomDocument.querySelectorAll('meta[name="viewport"]');
    _MetaElement? meta;
    for (int i = 0; i < all.length; i++) {
      final _MetaElement el = all.item(i);
      if (meta == null) {
        meta = el;
      } else {
        el.remove();
      }
    }
    if (meta == null) {
      meta = _zoomDocument.createElement('meta')
        ..setAttribute('name', 'viewport');
      _zoomDocument.head.appendChild(meta);
    }
    meta.setAttribute('content', content);
    if (_pinchLockListenersAdded) return;
    _pinchLockListenersAdded = true;
    final JSObject nonPassive =
        <String, bool>{'passive': false}.jsify()! as JSObject;
    // Android Chrome: দুই আঙুলের touchmove-এ browser pinch
    // zoom শুরু হয় — সেটা থামালে Flutter pointer event দিয়ে
    // app-এর pinch zoom ঠিকই চলবে।
    _zoomDocument.addEventListenerWithOptions(
      'touchmove',
      ((JSObject e) {
        final _TouchEvent event = _TouchEvent(e);
        if (event.touches.length > 1) event.preventDefault();
      }).toJS,
      nonPassive,
    );
    // iOS Safari pinch: gesturestart থামানো।
    _zoomDocument.addEventListenerWithOptions(
      'gesturestart',
      ((JSObject e) => _TouchEvent(e).preventDefault()).toJS,
      nonPassive,
    );
  } catch (_) {}
}
