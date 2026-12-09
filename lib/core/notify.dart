import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Local notifications for messages that land while the app is open but the
/// chat is not. Native push with the app closed needs a Firebase project, which
/// is a later step; nothing here pretends to be that.
class Notify {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'yovia_messages',
    'رسايل يوفيا',
    description: 'إشعارات الرسايل الجديدة',
    importance: Importance.high,
  );

  static Future<bool> init() async {
    if (_ready) return true;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(settings);
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(_channel);
      _ready = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> askPermission() async {
    if (!_ready) return;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (_) {}
  }

  static Future<void> show(String title, String body, {String? payload}) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'yovia_messages',
            'رسايل يوفيا',
            channelDescription: 'إشعارات الرسايل الجديدة',
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(''),
          ),
        ),
        payload: payload,
      );
    } catch (_) {}
  }
}
