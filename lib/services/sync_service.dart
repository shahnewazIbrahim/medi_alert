import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/local_doc.dart';
import 'notification_service.dart';
import 'reminder_service.dart';

/// Backs up the phone's data to the user's account and brings in data from
/// their other phones. Both sides are merged, so nothing is lost.
class SyncService with ChangeNotifier {
  static const _lastSyncKey = 'last_sync';
  static const _batchSize = 400;

  bool _syncing = false;
  DateTime? _lastSync;

  bool get syncing => _syncing;
  DateTime? get lastSync => _lastSync;

  Future<void> load() async {
    final ms = (await SharedPreferences.getInstance()).getInt(_lastSyncKey);
    if (ms != null) _lastSync = DateTime.fromMillisecondsSinceEpoch(ms);
    notifyListeners();
  }

  /// Returns null on success, or a message to show the user.
  Future<String?> sync() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'Please sign in to sync.';
    if (_syncing) return null;

    _syncing = true;
    notifyListeners();
    try {
      await _run(user.uid).timeout(const Duration(seconds: 30));
      _lastSync = DateTime.now();
      await (await SharedPreferences.getInstance())
          .setInt(_lastSyncKey, _lastSync!.millisecondsSinceEpoch);
      return null;
    } on TimeoutException {
      return 'Sync is taking too long. Check your internet and try again.';
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable' || e.code == 'network-request-failed') {
        return 'No internet connection. Your data is safe on this phone.';
      }
      if (e.code == 'permission-denied') {
        return 'The server refused the sync. Please sign in again.';
      }
      return e.message ?? 'Sync failed. Please try again.';
    } catch (e) {
      debugPrint('Sync failed: $e');
      return 'Sync failed. Please try again.';
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> _run(String uid) async {
    final store = ReminderService.instance;
    final userDoc = FirebaseFirestore.instance.collection('users').doc(uid);
    const fromServer = GetOptions(source: Source.server);

    final cloudReminders =
        await userDoc.collection('reminders').get(fromServer);
    final cloudLogs = await userDoc.collection('dose_logs').get(fromServer);

    final localReminders = await store.allReminders();
    final localLogs = await store.allLogs();

    final reminderMerge = _merge(
      localReminders,
      cloudReminders.docs.map(_fromCloud).toList(),
    );
    final logMerge = _merge(
      localLogs,
      cloudLogs.docs.map(_fromCloud).toList(),
    );

    await _push(userDoc.collection('reminders'), reminderMerge.toPush);
    await _push(userDoc.collection('dose_logs'), logMerge.toPush);

    await store.saveMerged(
      reminders: reminderMerge.merged,
      logs: logMerge.merged,
    );

    await _updateAlarms(localReminders, reminderMerge.merged);
  }

  /// Newest `updated_at` wins for each id. Records only one side has are kept.
  ({List<Map<String, dynamic>> merged, List<Map<String, dynamic>> toPush})
      _merge(
    List<Map<String, dynamic>> local,
    List<Map<String, dynamic>> cloud,
  ) {
    final localById = {for (final r in local) r['id'] as String: r};
    final cloudById = {for (final r in cloud) r['id'] as String: r};
    final merged = <Map<String, dynamic>>[];
    final toPush = <Map<String, dynamic>>[];

    for (final id in {...localById.keys, ...cloudById.keys}) {
      final l = localById[id];
      final c = cloudById[id];
      if (c == null) {
        merged.add(l!);
        toPush.add(l);
      } else if (l == null) {
        merged.add(c);
      } else if (_updated(l) > _updated(c)) {
        merged.add(l);
        toPush.add(l);
      } else {
        merged.add(c);
      }
    }
    return (merged: merged, toPush: toPush);
  }

  static int _updated(Map<String, dynamic> r) => (r['updated_at'] as int?) ?? 0;

  Map<String, dynamic> _fromCloud(QueryDocumentSnapshot doc) {
    final map = Map<String, dynamic>.from(doc.data() as Map);
    for (final key in LocalDoc.timeKeys) {
      final value = map[key];
      if (value is Timestamp) map[key] = value.millisecondsSinceEpoch;
    }
    map['id'] = doc.id;
    // Data saved before syncing existed has no updated_at.
    map['updated_at'] ??= (map['created_at'] ?? map['taken_at'] ?? 0);
    map['deleted'] ??= false;
    return map;
  }

  Map<String, dynamic> _toCloud(Map<String, dynamic> record) {
    final map = Map<String, dynamic>.from(record)..remove('id');
    for (final key in LocalDoc.timeKeys) {
      final ms = map[key];
      if (ms is int) map[key] = Timestamp.fromMillisecondsSinceEpoch(ms);
    }
    return map;
  }

  Future<void> _push(
    CollectionReference<Map<String, dynamic>> collection,
    List<Map<String, dynamic>> records,
  ) async {
    for (var i = 0; i < records.length; i += _batchSize) {
      final batch = FirebaseFirestore.instance.batch();
      for (final r in records.skip(i).take(_batchSize)) {
        batch.set(collection.doc(r['id'] as String), _toCloud(r));
      }
      await batch.commit();
    }
  }

  /// Sets alarms for reminders that arrived from another phone, and removes
  /// alarms of reminders deleted there.
  Future<void> _updateAlarms(
    List<Map<String, dynamic>> before,
    List<Map<String, dynamic>> after,
  ) async {
    final wasActive = {
      for (final r in before)
        if (r['deleted'] != true) r['id'] as String,
    };

    for (final r in after) {
      final nid = r['notification_id'];
      if (nid is! int) continue;
      final active = r['deleted'] != true;
      final known = wasActive.contains(r['id']);

      try {
        if (!active && known) {
          await NotificationService.cancel(nid);
        } else if (active && !known) {
          await _schedule(r, nid);
        }
      } catch (e) {
        debugPrint('Alarm update failed: $e');
      }
    }
  }

  Future<void> _schedule(Map<String, dynamic> r, int nid) async {
    final name = (r['name'] ?? '') as String;
    final dose = (r['dose'] ?? '') as String;

    if (r['repeat'] == 'daily') {
      final h = r['hour'];
      final m = r['minute'];
      if (h is! int || m is! int) return;
      await NotificationService.scheduleDaily(
          id: nid, medName: name, dose: dose, hour: h, minute: m);
      return;
    }

    final at = r['scheduled_at'];
    if (at is! int) return;
    final when = DateTime.fromMillisecondsSinceEpoch(at);
    if (!when.isAfter(DateTime.now())) return;
    await NotificationService.scheduleOneOff(
        id: nid, medName: name, dose: dose, scheduledLocalDateTime: when);
  }
}
