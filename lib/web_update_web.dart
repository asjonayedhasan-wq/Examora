import 'dart:js_interop';

@JS('navigator.serviceWorker')
external _SWContainer? get _swContainer;

extension type _SWContainer(JSObject _) implements JSObject {
  external JSPromise<_SWRegistration?> get ready;
}

extension type _SWRegistration(JSObject _) implements JSObject {
  external _SWWorker? get installing;
  external _SWWorker? get waiting;
  external void addEventListener(String type, JSFunction cb);
  external JSPromise<JSAny?> update();
}

extension type _SWWorker(JSObject _) implements JSObject {
  external String get state;
  external void addEventListener(String type, JSFunction cb);
}

@JS('window.location.reload')
external void _reload();

void reloadPage() => _reload();

void watchWebUpdate(void Function() onUpdate) {
  try {
    _swContainer?.ready.toDart.then((_SWRegistration? reg) {
      if (reg == null) return;
      if (reg.waiting != null) onUpdate();
      reg.addEventListener(
          'updatefound',
          (() {
            final _SWWorker? w = reg.installing;
            w?.addEventListener(
                'statechange',
                (() {
                  if (w.state == 'installed') onUpdate();
                }).toJS);
          }).toJS);
      reg.update();
    });
  } catch (_) {}
}
