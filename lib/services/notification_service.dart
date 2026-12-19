import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  // Alarms are armed and rung by the app's own Android code (see
  // AlarmRingService.kt), which plays the chosen tone on the alarm volume.
  // Notification channels can't do that reliably: many phones replace a
  // channel's custom sound with their own notification sound.

  /// Rings once at [scheduledLocalDateTime].
  static Future<void> scheduleOneOff({
    required int id,
    required String medName,
    required String dose,
    required DateTime scheduledLocalDateTime,
  }) async {
    if (!scheduledLocalDateTime.isAfter(DateTime.now())) {
      throw ArgumentError('Scheduled time must be in the future.');
    }
    await _soundChannel.invokeMethod('schedule', {
      'id': id,
      'nid': id,
      'name': medName,
      'dose': dose,
      'daily': false,
      'at': scheduledLocalDateTime.millisecondsSinceEpoch,
    });
  }

  /// Rings every day at [hour]:[minute].
  static Future<void> scheduleDaily({
    required int id,
    required String medName,
    required String dose,
    required int hour,
    required int minute,
  }) async {
    await _soundChannel.invokeMethod('schedule', {
      'id': id,
      'nid': id,
      'name': medName,
      'dose': dose,
      'daily': true,
      'hour': hour,
      'minute': minute,
    });
    // An older copy of this reminder may still be waiting in the plugin.
    await _plugin.cancel(id);
  }

  /// Rings the alarm right away so the user can hear the chosen sound.
  static Future<void> showTestAlarm() => _soundChannel.invokeMethod('testRing');

  /// Stops the alarm of a dose that was marked as taken inside the app.
  static Future<void> stopRinging(int notificationId) =>
      _soundChannel.invokeMethod('stopRinging', {'nid': notificationId});

  /// Saves the doses marked "Taken" on the alarm while the app was closed.
  static Future<void> importTakenDoses() async {
    final list = await _soundChannel.invokeListMethod<Map>('takePendingDoses');
    for (final dose in list ?? const <Map>[]) {
      await ReminderService.instance.logDose(
        name: dose['name'] as String,
        dose: dose['dose'] as String,
        notificationId: dose['nid'] as int,
        takenAt: DateTime.fromMillisecondsSinceEpoch(dose['taken_at'] as int),
      );
    }
  }

  /// Moves reminders scheduled by older versions of the app to the new alarms,
  /// so they ring with the chosen tone too. Runs once.
  static Future<void> moveToAppAlarms() async {
    const doneKey = 'app_alarms_v1';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(doneKey) ?? false) return;

    final now = DateTime.now();
    for (final r in await ReminderService.instance.allReminders()) {
      final nid = r['notification_id'];
      if (r['deleted'] == true || nid is! int) continue;
      final name = (r['name'] ?? '') as String;
      final dose = (r['dose'] ?? '') as String;
      final hour = r['hour'];
      final minute = r['minute'];
      final at = r['scheduled_at'];

      try {
        if (r['repeat'] == 'daily' && hour is int && minute is int) {
          await scheduleDaily(
              id: nid, medName: name, dose: dose, hour: hour, minute: minute);
        } else if (at is int &&
            DateTime.fromMillisecondsSinceEpoch(at).isAfter(now)) {
          await _plugin.cancel(nid);
          await scheduleOneOff(
            id: nid,
            medName: name,
            dose: dose,
            scheduledLocalDateTime: DateTime.fromMillisecondsSinceEpoch(at),
          );
        }
        // One-time reminders saved without a date keep their old alarm.
      } catch (e) {
        debugPrint('Could not move alarm $nid: $e');
      }
    }
    await prefs.setBool(doneKey, true);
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
    await ReminderService.instance.logDose(
      name: data['name'] as String,
      dose: data['dose'] as String,
      notificationId: data['nid'] as int,
    );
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

  static Future<void> cancel(int id) async {
    await _soundChannel.invokeMethod('cancel', {'id': id});
    await _plugin.cancel(id);
  }
  static Future<void> cancelAll() => _plugin.cancelAll();
}
