/// Non-web stub: no service worker on Android/iOS.
void watchWebUpdate(int build, void Function() onUpdate) {}
void reloadPage() {}
Future<void> forceWebUpdate() async {}

/// Non-web: manual update check main.dart-এর mobile পথে হয়।
Future<int> checkWebUpdateNow(int build) async => -1;

/// Non-web: app download card দেখায় না, তাই দরকার নেই।
void openDownloadUrl(String url) {}

/// Non-web: PDF download browser দিয়ে হয় না।
bool downloadBytesWeb(List<int> bytes, String filename) => false;

/// Non-web: browser pinch zoom নেই।
void lockBrowserPinchZoom() {}
