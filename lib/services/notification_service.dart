import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_service.dart';

/// Runs when a notification button is tapped, even if the app is closed.
@pragma('vm:entry-point')
void notificationActionHandler(NotificationResponse response) {
  DartPluginRegistrant.ensureInitialized();
  NotificationService.handleResponse(response);
}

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
  static const defaultRingMinutes = 3;
  static const defaultSnoozeMinutes = 10;
  static const _flagInsistent =
      4; // Android FLAG_INSISTENT: loop sound until dismissed
  static const _actionTaken = 'taken';
  static const _actionSnooze = 'snooze';

  static Future<void> _initCore() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: notificationActionHandler,
      onDidReceiveBackgroundNotificationResponse: notificationActionHandler,
    );

    // Timezone is set directly to Dhaka, no extra plugin needed
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
  }

  static Future<void> init() async {
    if (_initialized) return;

    await _initCore();

    // Android 13+ runtime notification permission (best effort)
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();
    await androidImpl?.requestExactAlarmsPermission();

    await androidImpl?.deleteNotificationChannel('medialert_channel');

    _initialized = true;
  }

  /// The saved alarm sound, or the phone's default alarm tone.
  static Future<AlarmSound?> currentSound() async {
    return AlarmSound.fromMap(await _soundChannel.invokeMethod('getSound'));
  }

  static Future<int> getSnoozeMinutes() async =>
      await _soundChannel.invokeMethod<int>('getInt',
          {'key': 'snooze_minutes', 'default': defaultSnoozeMinutes}) ??
      defaultSnoozeMinutes;

  static Future<void> setSnoozeMinutes(int minutes) => _soundChannel
      .invokeMethod('setInt', {'key': 'snooze_minutes', 'value': minutes});

  static Future<int> getRingMinutes() async =>
      await _soundChannel.invokeMethod<int>(
          'getInt', {'key': 'ring_minutes', 'default': defaultRingMinutes}) ??
      defaultRingMinutes;

  static Future<void> setRingMinutes(int minutes) => _soundChannel
      .invokeMethod('setInt', {'key': 'ring_minutes', 'value': minutes});

  /// Opens the system sound picker. Returns null if the user cancels.
  static Future<AlarmSound?> pickSound() async {
    return AlarmSound.fromMap(await _soundChannel.invokeMethod('pickSound'));
  }

  static String _buildPayload({
    required String uid,
    required String medName,
    required String dose,
    required int notificationId,
    required String channelId,
    required String? soundUri,
    required int snoozeMinutes,
    required int ringMinutes,
  }) {
    return jsonEncode({
      'uid': uid,
      'name': medName,
      'dose': dose,
      'nid': notificationId,
      'channel': channelId,
      'sound': soundUri,
      'snooze': snoozeMinutes,
      'ring': ringMinutes,
    });
  }

  /// Builds the notification (with its Taken / Snooze buttons) and the payload
  /// the buttons need, using the currently selected alarm sound.
  static Future<({NotificationDetails details, String payload})> _prepare({
    required String uid,
    required String medName,
    required String dose,
    required int notificationId,
  }) async {
    final sound = await currentSound();
    final channelId = sound?.channelId ?? 'medialert_alarm_default';
    final snooze = await getSnoozeMinutes();
    final ring = await getRingMinutes();
    final details = await _details(
      channelId,
      sound?.uri,
      snoozeMinutes: snooze,
      ringMinutes: ring,
    );
    final payload = _buildPayload(
      uid: uid,
      medName: medName,
      dose: dose,
      notificationId: notificationId,
      channelId: channelId,
      soundUri: sound?.uri,
      snoozeMinutes: snooze,
      ringMinutes: ring,
    );
    return (details: details, payload: payload);
  }

  static Future<NotificationDetails> _details(
    String channelId,
    String? soundUri, {
    required int snoozeMinutes,
    required int ringMinutes,
  }) async {
    final androidSound =
        soundUri == null ? null : UriAndroidNotificationSound(soundUri);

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
      timeoutAfter: Duration(minutes: ringMinutes).inMilliseconds,
      autoCancel: true,
      actions: [
        const AndroidNotificationAction(
          _actionTaken,
          'Taken',
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          _actionSnooze,
          'Snooze $snoozeMinutes min',
          cancelNotification: true,
        ),
      ],
    );
    return NotificationDetails(android: android);
  }

  /// One-off exact schedule (তারিখ+সময় মিলেই একবার যাবে)
  static Future<void> scheduleOneOff({
    required int id,
    required String uid,
    required String medName,
    required String dose,
    required DateTime scheduledLocalDateTime,
  }) async {
    await init();

    if (!scheduledLocalDateTime.isAfter(DateTime.now())) {
      throw ArgumentError('Scheduled time must be in the future.');
    }

    final tzTime = tz.TZDateTime.from(scheduledLocalDateTime, tz.local);

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await androidImpl?.canScheduleExactNotifications() ?? true;

    final prepared = await _prepare(
        uid: uid, medName: medName, dose: dose, notificationId: id);

    await _plugin.zonedSchedule(
      id,
      'Medicine Reminder',
      '$medName - $dose',
      tzTime,
      prepared.details,
      androidScheduleMode: canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      // 🔑 matchDateTimeComponents ব্যবহার করবো না → one-off
      payload: prepared.payload,
    );
  }

  /// Repeats every day at [hour]:[minute], starting from the next occurrence.
  static Future<void> scheduleDaily({
    required int id,
    required String uid,
    required String medName,
    required String dose,
    required int hour,
    required int minute,
  }) async {
    await init();

    final now = tz.TZDateTime.now(tz.local);
    var first =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!first.isAfter(now)) {
      first = first.add(const Duration(days: 1));
    }

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await androidImpl?.canScheduleExactNotifications() ?? true;

    final prepared = await _prepare(
        uid: uid, medName: medName, dose: dose, notificationId: id);

    await _plugin.zonedSchedule(
      id,
      'Medicine Reminder',
      '$medName - $dose',
      first,
      prepared.details,
      androidScheduleMode: canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: prepared.payload,
    );
  }

  /// Rings the alarm right away so the user can hear the chosen sound.
  static Future<void> showTestAlarm() async {
    await init();
    final sound = await currentSound();
    await _plugin.show(
      0,
      'Test alarm',
      'Tap or swipe to stop',
      await _details(
        sound?.channelId ?? 'medialert_alarm_default',
        sound?.uri,
        snoozeMinutes: await getSnoozeMinutes(),
        ringMinutes: await getRingMinutes(),
      ),
    );
  }

  /// Handles the Taken / Snooze buttons. Works from a background isolate, so it
  /// only relies on what is stored in the notification payload.
  static Future<void> handleResponse(NotificationResponse response) async {
    final action = response.actionId;
    final raw = response.payload;
    if (raw == null || (action != _actionTaken && action != _actionSnooze)) {
      return;
    }

    final data = jsonDecode(raw) as Map<String, dynamic>;

    if (action == _actionTaken) {
      await _recordTaken(data);
    } else {
      await _snooze(data);
    }
  }

  static Future<void> _recordTaken(Map<String, dynamic> data) async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();

    final write = ReminderService(userId: data['uid'] as String).logDose(
      name: data['name'] as String,
      dose: data['dose'] as String,
      notificationId: data['nid'] as int,
    );
    // Offline, the future only completes after the server confirms. The write is
    // already saved locally by then, so a short wait is enough.
    try {
      await write.timeout(const Duration(seconds: 3));
    } on TimeoutException {
      // Saved locally, will sync later.
    }
  }

  static Future<void> _snooze(Map<String, dynamic> data) async {
    await _initCore();

    final snooze = data['snooze'] as int? ?? defaultSnoozeMinutes;
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await androidImpl?.canScheduleExactNotifications() ?? true;

    await _plugin.zonedSchedule(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'Medicine Reminder',
      '${data['name']} - ${data['dose']}',
      tz.TZDateTime.now(tz.local).add(Duration(minutes: snooze)),
      await _details(
        data['channel'] as String,
        data['sound'] as String?,
        snoozeMinutes: snooze,
        ringMinutes: data['ring'] as int? ?? defaultRingMinutes,
      ),
      androidScheduleMode: canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: jsonEncode(data),
    );
  }

  static Future<void> cancel(int id) => _plugin.cancel(id);
  static Future<void> cancelAll() => _plugin.cancelAll();
}
