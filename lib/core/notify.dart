import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Local notifications: new messages while the app is open, and reminders he
/// pins to a message.
class Notify {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'yovia_messages',
    'رسايل يوفيا',
    description: 'إشعارات الرسايل الجديدة',
    importance: Importance.high,
  );

  static const AndroidNotificationChannel _reminders = AndroidNotificationChannel(
    'yovia_reminders',
    'تذكيرات الرسايل',
    description: 'تذكير برسالة في وقت تختاره',
    importance: Importance.high,
  );

  static Future<bool> init() async {
    if (_ready) return true;
    try {
      tzdata.initializeTimeZones();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(settings);
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(_channel);
      await android?.createNotificationChannel(_reminders);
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

  /// Fires at [when] even if the app is closed. Returns false when the system
  /// refused to schedule it, so the UI can say so instead of promising it.
  static Future<bool> scheduleAt(DateTime when, {required String title, required String body}) async {
    if (!_ready) return false;
    final at = when.isAfter(DateTime.now().add(const Duration(seconds: 20)))
        ? when
        : DateTime.now().add(const Duration(seconds: 30));
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      bool exact = false;
      try {
        exact = await android?.canScheduleExactNotifications() ?? false;
      } catch (_) {}
      await _plugin.zonedSchedule(
        when.millisecondsSinceEpoch.remainder(1 << 31),
        title,
        body,
        // Same instant, expressed in UTC: the wall clock on the phone does not
        // change when the reminder fires.
        tz.TZDateTime.from(at, tz.UTC),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'yovia_reminders',
            'تذكيرات الرسايل',
            channelDescription: 'تذكير برسالة في وقت تختاره',
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(''),
          ),
        ),
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'reminder',
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
