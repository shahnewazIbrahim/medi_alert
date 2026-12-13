import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class AlarmSound {
  final String uri;
  final String title;
  final String channelId;

  const AlarmSound({
    required this.uri,
    required this.title,
    required this.channelId,
  });

  static AlarmSound? fromMap(Object? data) {
    if (data is! Map) return null;
    return AlarmSound(
      uri: data['uri'] as String,
      title: data['title'] as String,
      channelId: data['channelId'] as String,
    );
  }
}

class NotificationService {
  NotificationService._();
  static final FlutterLocalNotificationsPlugin _plugin =
  FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  static const _soundChannel = MethodChannel('medi_alert/alarm_sound');
  static const _channelName = 'Medicine Alarm';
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

    // Timezone init — প্লাগিন ছাড়াই সরাসরি Dhaka সেট
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));

    _initialized = true;
  }

  /// The saved alarm sound, or the phone's default alarm tone.
  static Future<AlarmSound?> currentSound() async {
    return AlarmSound.fromMap(await _soundChannel.invokeMethod('getSound'));
  }

  /// Opens the system sound picker. Returns null if the user cancels.
  static Future<AlarmSound?> pickSound() async {
    return AlarmSound.fromMap(await _soundChannel.invokeMethod('pickSound'));
  }

  static Future<NotificationDetails> _details() async {
    final sound = await currentSound();
    final channelId = sound?.channelId ?? 'medialert_alarm_default';
    final androidSound =
        sound == null ? null : UriAndroidNotificationSound(sound.uri);

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.createNotificationChannel(
      AndroidNotificationChannel(
        channelId,
        _channelName,
        description: 'Medicine reminders',
        importance: Importance.max,
        playSound: true,
        sound: androidSound,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
      ),
    );

    final android = AndroidNotificationDetails(
      channelId,
      _channelName,
      channelDescription: 'Medicine reminders',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      playSound: true,
      sound: androidSound,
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
      await _details(),
      androidScheduleMode: canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
      // 🔑 matchDateTimeComponents ব্যবহার করবো না → one-off
      payload: payload,
    );
  }

  /// Rings the alarm right away so the user can hear the chosen sound.
  static Future<void> showTestAlarm() async {
    await init();
    await _plugin.show(
      0,
      'Test alarm',
      'Tap or swipe to stop',
      await _details(),
    );
  }

  static Future<void> cancel(int id) => _plugin.cancel(id);
  static Future<void> cancelAll() => _plugin.cancelAll();
}
