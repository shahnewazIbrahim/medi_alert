import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/local_doc.dart';

/// Keeps reminders and dose logs on the phone, so the app works without an
/// account or internet. [SyncService] copies them to the cloud on request.
///
/// Deleted reminders stay in the list with `deleted: true` so that a delete
/// can travel to the other phones when syncing.
class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const remindersKey = 'reminders';
  static const logsKey = 'dose_logs';

  final _changes = StreamController<void>.broadcast();
  SharedPreferences? _prefs;

  Future<SharedPreferences> get _store async =>
      _prefs ??= await SharedPreferences.getInstance();

  static int _now() => DateTime.now().millisecondsSinceEpoch;

  static String newId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return List.generate(20, (_) => chars[random.nextInt(chars.length)])
        .join();
  }

  Future<List<Map<String, dynamic>>> _read(String key) async {
    final raw = (await _store).getString(key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> _write(String key, List<Map<String, dynamic>> list) async {
    await (await _store).setString(key, jsonEncode(list));
  }

  /// Another isolate (the notification buttons) may have written meanwhile.
  Future<void> _reload() async => (await _store).reload();

  Stream<List<LocalDoc>> _watch(Future<List<LocalDoc>> Function() read) {
    late StreamController<List<LocalDoc>> controller;
    StreamSubscription<void>? sub;

    Future<void> emit() async {
      try {
        final value = await read();
        if (!controller.isClosed) controller.add(value);
      } catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      }
    }

    controller = StreamController<List<LocalDoc>>(
      onListen: () {
        sub = _changes.stream.listen((_) => emit());
        emit();
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  /// Picks up changes made in the background and refreshes the screens.
  Future<void> refresh() async {
    await _reload();
    _changes.add(null);
  }

  Stream<List<LocalDoc>> getReminders() => _watch(() async {
        final list = (await _read(remindersKey))
            .where((r) => r['deleted'] != true)
            .toList()
          ..sort((a, b) => _minutes(a).compareTo(_minutes(b)));
        return list.map((r) => LocalDoc(r['id'] as String, r)).toList();
      });

  static int _minutes(Map<String, dynamic> r) {
    final h = r['hour'];
    final m = r['minute'];
    return (h is int && m is int) ? h * 60 + m : 24 * 60;
  }

  Future<void> addReminder(
    String name,
    String dose,
    String time, {
    String repeat = 'once',
    int? notificationId,
    int? hour,
    int? minute,
    String? type,
    String? meal,
    DateTime? scheduledAt,
  }) async {
    await _reload();
    final list = await _read(remindersKey);
    final now = _now();
    list.add({
      'id': newId(),
      'name': name,
      'dose': dose,
      'time': time, // e.g. "9:05 AM"
      'repeat': repeat, // 'once' | 'daily'
      'notification_id': notificationId,
      'hour': hour,
      'minute': minute,
      'type': type, // tablet | capsule | syrup | injection | drops
      'meal': meal, // before | after | with | any
      'scheduled_at': scheduledAt?.millisecondsSinceEpoch,
      'created_at': now,
      'updated_at': now,
      'deleted': false,
    });
    await _write(remindersKey, list);
    _changes.add(null);
  }

  Future<void> deleteReminder(String id) async {
    await _reload();
    final list = await _read(remindersKey);
    for (final r in list) {
      if (r['id'] == id) {
        r['deleted'] = true;
        r['updated_at'] = _now();
      }
    }
    await _write(remindersKey, list);
    _changes.add(null);
  }

  Future<void> logDose({
    required String name,
    required String dose,
    required int notificationId,
    DateTime? takenAt,
  }) async {
    await _reload();
    final list = await _read(logsKey);
    final now = _now();
    list.add({
      'id': newId(),
      'name': name,
      'dose': dose,
      'notification_id': notificationId,
      'taken_at': takenAt?.millisecondsSinceEpoch ?? now,
      'updated_at': now,
      'deleted': false,
    });
    await _write(logsKey, list);
    _changes.add(null);
  }

  Stream<List<LocalDoc>> getDoseLogsSince(DateTime from) => _watch(() async {
        final fromMs = from.millisecondsSinceEpoch;
        final list = (await _read(logsKey))
            .where((r) =>
                r['deleted'] != true &&
                r['taken_at'] is int &&
                (r['taken_at'] as int) >= fromMs)
            .toList()
          ..sort((a, b) => (b['taken_at'] as int).compareTo(a['taken_at'] as int));
        return list.map((r) => LocalDoc(r['id'] as String, r)).toList();
      });

  // ------------------------------------------------------------ for syncing

  Future<List<Map<String, dynamic>>> allReminders() async {
    await _reload();
    return _read(remindersKey);
  }

  Future<List<Map<String, dynamic>>> allLogs() async {
    await _reload();
    return _read(logsKey);
  }

  /// Saves the merged result of a sync. Anything created on this phone while
  /// the sync was running is kept.
  Future<void> saveMerged({
    required List<Map<String, dynamic>> reminders,
    required List<Map<String, dynamic>> logs,
  }) async {
    await _reload();
    await _write(remindersKey, _keepNewer(await _read(remindersKey), reminders));
    await _write(logsKey, _keepNewer(await _read(logsKey), logs));
    _changes.add(null);
  }

  static List<Map<String, dynamic>> _keepNewer(
    List<Map<String, dynamic>> current,
    List<Map<String, dynamic>> merged,
  ) {
    final byId = {for (final r in merged) r['id'] as String: r};
    for (final r in current) {
      final other = byId[r['id']];
      if (other == null || _updated(r) > _updated(other)) {
        byId[r['id'] as String] = r;
      }
    }
    return byId.values.toList();
  }

  static int _updated(Map<String, dynamic> r) => (r['updated_at'] as int?) ?? 0;
}
