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
  external String get search;
  external String get hash;
  external void replace(JSString url);
  external void reload();
}

@JS('document')
external _Document get _document;

extension type _Document(JSObject _) implements JSObject {
  external void addEventListener(String type, JSFunction cb);
  external String get visibilityState;
}

void reloadPage() => _location.reload();

int _latestBuild = 0;
Timer? _pollTimer;
bool _visibilityListenerAdded = false;
void Function()? _pendingUpdateCallback;
// eo: visibility listener প্রথম watch-এর পুরনো build/check
// ধরে রাখত — দ্বিতীয় watch-এর পরেও পুরনো build দিয়ে
// ভুয়া update prompt আসত। সবসময় সর্বশেষ check-টাই।
Future<void> Function()? _latestCheck;
bool _checkInFlight = false;

/// নতুন web version আছে কিনা: update.json (প্রতি build-এ workflow
/// লেখে, build = run_number) no-store fetch করে নিজের build-এর
/// সঙ্গে মেলানো হয়। শুধু service worker waiting দেখলে হয় না —
/// workflow skipWaiting করে বলে waiting কখনো থাকে না, তাই আগের
/// Update বাটন আসতই না (akter, 2026-12-23)।
void watchWebUpdate(int build, void Function() onUpdate) {
  if (build <= 0) return;
  bool shown = false;
  _pendingUpdateCallback = onUpdate;
  void show() {
    if (shown) return;
    shown = true;
    (_pendingUpdateCallback ?? onUpdate)();
  }

  Future<void> check({bool swUpdate = true}) async {
    // eo: একসঙ্গে একটাই check (poll+visibility মিলে
    // pending fetch জমত), fetch/SW-তে timeout-ও।
    if (shown || _checkInFlight) return;
    _checkInFlight = true;
    try {
      try {
        final int t = DateTime.now().millisecondsSinceEpoch;
        final _Response r = await _fetch(
          '/update.json?t=$t'.toJS,
          <String, String>{'cache': 'no-store'}.jsify()! as JSObject,
        ).toDart.timeout(const Duration(seconds: 10));
        final String raw =
            (await r.text().toDart.timeout(const Duration(seconds: 10))).toDart;
        final dynamic j = jsonDecode(raw);
        if (j is Map) {
          final int latest = _parseBuild(j['build']);
          if (latest > build) {
            _latestBuild = latest;
            show();
            return;
          }
        }
      } catch (_) {}
      try {
        final _SWRegistration? reg = await _swContainer?.ready.toDart
            .timeout(const Duration(seconds: 5), onTimeout: () => null);
        if (reg == null) return;
        if (reg.waiting != null) show();
        // ff M14: প্রতি ২ মিনিটের poll-এ SW update check
        // নয় (অকারণ network) — শুধু visibility/manual-এ।
        if (swUpdate) {
          await reg.update().toDart.timeout(const Duration(seconds: 10));
          if (reg.waiting != null) show();
        }
      } catch (_) {}
    } finally {
      _checkInFlight = false;
    }
  }

  _latestCheck = check;

  unawaited(check());
  _pollTimer?.cancel();
  _pollTimer =
      Timer.periodic(const Duration(minutes: 2),
          (_) => unawaited(check(swUpdate: false)));
  if (!_visibilityListenerAdded) {
    _visibilityListenerAdded = true;
    try {
      _document.addEventListener(
          'visibilitychange',
          (() {
            // eo: hidden হওয়ার মুহূর্তে fetch নয়, শুধু
            // visible হলে; সর্বশেষ watch-এর check-ই চলবে।
            if (_document.visibilityState == 'visible') {
              final Future<void> Function()? c = _latestCheck;
              if (c != null) unawaited(c());
            }
          }).toJS);
    } catch (_) {}
  }
}

/// eo: build সংখ্যা int/double/string যেভাবেই আসুক
/// ('123.0'-তে int.tryParse fail করে update হারাত)।
int _parseBuild(Object? v) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}'.trim()) ??
      double.tryParse('${v ?? ''}'.trim())?.toInt() ??
      0;
}

/// Manual "Check for update" (akter, 2026-12-25): update.json
/// no-store fetch করে latest build ফেরত দেয়; ব্যর্থ হলে -1।
Future<int> checkWebUpdateNow(int build) async {
  try {
    final int t = DateTime.now().millisecondsSinceEpoch;
    // eo: manual check ঝুলে থাকবে না — timeout-এ -1।
    final _Response r = await _fetch(
      '/update.json?t=$t'.toJS,
      <String, String>{'cache': 'no-store'}.jsify()! as JSObject,
    ).toDart.timeout(const Duration(seconds: 10));
    final String raw =
        (await r.text().toDart.timeout(const Duration(seconds: 10))).toDart;
    final dynamic j = jsonDecode(raw);
    if (j is Map) {
      final int latest = _parseBuild(j['build']);
      return latest > 0 ? latest : -1;
    }
  } catch (_) {}
  return -1;
}

/// Update চাপলে জোর করে নতুন version: service worker unregister +
/// সব cache মুছে version query দিয়ে reload। সাধারণ reload-এ
/// পুরনো cache থেকে যাওয়ার সমস্যা এতে থাকে না।
Future<void> forceWebUpdate() async {
  // ff M14: প্রতিটি ধাপে timeout, শেষে যেভাবেই হোক reload
  // (আগে একটা ধাপ আটকালে Update বাটন চুপচাপ ঝুলত)।
  try {
    final JSArray<_SWRegistration> regs = await _swContainer!
        .getRegistrations()
        .toDart
        .timeout(const Duration(seconds: 5));
    for (final _SWRegistration r in regs.toDart) {
      try {
        await r.unregister().toDart.timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
  } catch (_) {}
  try {
    final JSArray<JSString> keys =
        await _caches!.keys().toDart.timeout(const Duration(seconds: 5));
    for (final JSString k in keys.toDart) {
      try {
        await _caches!.delete(k).toDart.timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
  } catch (_) {}
  final int t = DateTime.now().millisecondsSinceEpoch;
  // ff M14: আগের query (deep-link parameter) হারাবে না —
  // v/t শুধু যোগ/বদল হয়, বাকি query থাকে। Hash-ও থাকে।
  String query = _location.search;
  query = query.startsWith('?') ? query.substring(1) : query;
  final List<String> keep = <String>[
    for (final String part in query.split('&'))
      if (part.isNotEmpty &&
          !part.startsWith('v=') &&
          !part.startsWith('t='))
        part,
  ];
  keep.add('v=$_latestBuild');
  keep.add('t=$t');
  _location.replace(
      '${_location.origin}${_location.pathname}?${keep.join('&')}${_location.hash}'
          .toJS);
}

@JS('window.open')
external void _windowOpen(JSString url, JSString target, JSString features);

/// APK download নতুন tab-এ — cross-origin ফাইলে browser
/// নিজেই download শুরু করে, এই page হারায় না।
void openDownloadUrl(String url) {
  // eo: javascript:/data: জাতীয় scheme নতুন tab-এ খোলা
  // নয়, আর noopener — খোলা page মূল page ছুঁতে পারবে না।
  final Uri? uri = Uri.tryParse(url.trim());
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
  _windowOpen(url.trim().toJS, '_blank'.toJS, 'noopener,noreferrer'.toJS);
}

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
  // eo: ফাঁকা byte-এ 'সফল' download নয়; filename-এ path
  // separator/control থাকলে browser ভুল নামে সেভ করত।
  if (bytes.isEmpty) return false;
  final String safeName = filename
      .replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001F\u007F]'), '_')
      .trim();
  try {
    final _Blob blob = _Blob(
      <JSUint8Array>[Uint8List.fromList(bytes).toJS].toJS,
      <String, String>{'type': 'application/pdf'}.jsify()! as JSObject,
    );
    final JSString url = _createObjectUrl(blob);
    final _Anchor a = _doc2.createElement('a'.toJS)
      ..href = url
      ..download = (safeName.isEmpty ? 'examelia.pdf' : safeName).toJS;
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
