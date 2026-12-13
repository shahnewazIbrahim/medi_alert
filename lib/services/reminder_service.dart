import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class ReminderService with ChangeNotifier {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final String userId;

  ReminderService({required this.userId});

  Stream<QuerySnapshot> getReminders() {
    return _db
        .collection('users')
        .doc(userId)
        .collection('reminders')
        .orderBy('time')
        .snapshots();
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
  }) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('reminders')
        .add({
      'name': name,
      'dose': dose,
      'time': time, // e.g. "9:05 AM"
      'repeat': repeat, // 'once' | 'daily'
      'notification_id': notificationId,
      'hour': hour,
      'minute': minute,
      'type': type, // tablet | capsule | syrup | injection | drops
      'meal': meal, // before | after | with | any
      'created_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteReminder(String docId) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('reminders')
        .doc(docId)
        .delete();
  }

  /// Records that a dose was taken, using the phone's current time so it shows
  /// up in history immediately, even while offline.
  Future<void> logDose({
    required String name,
    required String dose,
    required int notificationId,
  }) {
    return _db.collection('users').doc(userId).collection('dose_logs').add({
      'name': name,
      'dose': dose,
      'notification_id': notificationId,
      'taken_at': Timestamp.now(),
    });
  }

  Stream<QuerySnapshot> getDoseLogsSince(DateTime from) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('dose_logs')
        .where('taken_at', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
        .orderBy('taken_at', descending: true)
        .snapshots();
  }

  // 🔹 History source: same 'reminders' collection, filtered by created_at
  Stream<QuerySnapshot> getRemindersSince(DateTime from) {
    return _db
        .collection('users')
        .doc(userId)
        .collection('reminders')
        .where('created_at', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
        .orderBy('created_at', descending: true)
        .snapshots();
  }
}
