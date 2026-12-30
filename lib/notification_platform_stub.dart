// es: non-web (Android) — browser Notification নেই; Android-এর
// permission/system notification MethodChannel দিয়ে হয়
// (notification_service.dart)। এখানে শুধু নিরাপদ stub।

String webNotificationPermission() => 'unsupported';

Future<String> requestWebNotificationPermission() async => 'unsupported';

bool showWebNotification(String title, String body) => false;

void playWebChime() {}

bool get webDocumentHidden => false;
