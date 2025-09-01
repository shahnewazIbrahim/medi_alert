import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();
  static final FlutterLocalNotificationsPlugin _plugin =
  FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(initSettings);

    // Android 13+ runtime notification permission (best effort)
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();

    // High-importance channel
    await androidImpl?.createNotificationChannel(
      const AndroidNotificationChannel(
        'medialert_channel',
        'MediAlert Notifications',
        description: 'Medicine reminders',
        importance: Importance.high,
      ),
    );

    // Timezone init — প্লাগিন ছাড়াই সরাসরি Dhaka সেট
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));

    _initialized = true;
  }

  static NotificationDetails _details() {
    const android = AndroidNotificationDetails(
      'medialert_channel',
      'MediAlert Notifications',
      channelDescription: 'Medicine reminders',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      playSound: true,
      enableVibration: true,
    );
    return const NotificationDetails(android: android);
  }

  /// One-off exact schedule (তারিখ+সময় মিলেই একবার যাবে)
  static Future<void> scheduleOneOff({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledLocalDateTime,
    String? payload,
  }) async {
    await init();

    if (!scheduledLocalDateTime.isAfter(DateTime.now())) {
      throw ArgumentError('Scheduled time must be in the future.');
    }

    final tzTime = tz.TZDateTime.from(scheduledLocalDateTime, tz.local);

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tzTime,
      _details(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
      // 🔑 matchDateTimeComponents ব্যবহার করবো না → one-off
      payload: payload,
    );
  }

  static Future<void> cancel(int id) => _plugin.cancel(id);
  static Future<void> cancelAll() => _plugin.cancelAll();
}
