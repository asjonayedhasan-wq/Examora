import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

/// Web Update বাটনের যাচাই। আগের পদ্ধতি শুধু service worker-এর
/// updatefound-এর অপেক্ষা করত — নতুন Flutter web-এ service
/// worker থাকে না, তাই বাটন কখনো আসত না। এখন version.json
/// (প্রতি build-এ Flutter নিজে বানায়) cache ছাড়া টেনে
/// build_number মিলিয়ে দেখা হয়; workflow প্রতি build-এ
/// --build-number ও EXAMELIA_BUILD-এ run number বসায়।
@JS('fetch')
external JSPromise<_Response> _fetch(String url, JSObject options);

extension type _Response(JSObject _) implements JSObject {
  external JSPromise<JSString> text();
}

@JS('window.location.href')
external set _href(String value);

@JS('window.location.pathname')
external String get _pathname;

void reloadPage() {
  // cache ভেঙে নতুন version: ঠিকানায় সময় যোগ করে reload।
  _href = '$_pathname?v=${DateTime.now().millisecondsSinceEpoch}';
}

Future<int?> _remoteBuild() async {
  try {
    final _Response res = await _fetch(
      'version.json?t=${DateTime.now().millisecondsSinceEpoch}',
      <String, String>{'cache': 'no-store'}.jsify()! as JSObject,
    ).toDart;
    final String body = (await res.text().toDart).toDart;
    final Object? decoded = jsonDecode(body);
    if (decoded is Map) {
      return int.tryParse('${decoded['build_number']}');
    }
  } catch (_) {}
  return null;
}

void watchWebUpdate(int currentBuild, void Function() onUpdate) {
  Future<void> check() async {
    final int? remote = await _remoteBuild();
    if (remote != null && remote > currentBuild) onUpdate();
  }

  unawaited(check());
  // খোলা পেজেও নতুন deploy এলে ১ মিনিটের মধ্যে বাটন আসবে।
  Timer.periodic(const Duration(minutes: 1), (_) => unawaited(check()));
}
