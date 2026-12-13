import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();
  static final FlutterLocalNotificationsPlugin _plugin =
  FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  // Channel sound can't change after creation, so the alarm uses a new channel id.
  static const _channelId = 'medialert_alarm_channel';
  static const _channelName = 'Medicine Alarm';
  static const _alarmSound =
      UriAndroidNotificationSound('content://settings/system/alarm_alert');
  static const _alarmDuration = Duration(minutes: 3);
  static const _flagInsistent = 4; // Android FLAG_INSISTENT: loop sound until dismissed

  static Future<void> init() async {
    if (_initialized) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(initSettings);

    // Android 13+ runtime notification permission (best effort)
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();
    await androidImpl?.requestExactAlarmsPermission();

    await androidImpl?.deleteNotificationChannel('medialert_channel');
    await androidImpl?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Medicine reminders',
        importance: Importance.max,
        playSound: true,
        sound: _alarmSound,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
      ),
    );

    // Timezone init — প্লাগিন ছাড়াই সরাসরি Dhaka সেট
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));

    _initialized = true;
  }

  static NotificationDetails _details() {
    final android = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Medicine reminders',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      playSound: true,
      sound: _alarmSound,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      enableVibration: true,
      fullScreenIntent: true,
      additionalFlags: Int32List.fromList(<int>[_flagInsistent]),
      timeoutAfter: _alarmDuration.inMilliseconds,
      autoCancel: true,
    );
    return NotificationDetails(android: android);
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

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await androidImpl?.canScheduleExactNotifications() ?? true;

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tzTime,
      _details(),
      androidScheduleMode: canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
      // 🔑 matchDateTimeComponents ব্যবহার করবো না → one-off
      payload: payload,
    );
  }

  static Future<void> cancel(int id) => _plugin.cancel(id);
  static Future<void> cancelAll() => _plugin.cancelAll();
}
