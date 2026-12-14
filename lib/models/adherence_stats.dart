import 'package:cloud_firestore/cloud_firestore.dart';

class DayStat {
  final int expected;
  final int taken;
  const DayStat(this.expected, this.taken);
}

class AdherenceStats {
  final Map<DateTime, DayStat> days;
  final bool hasDailyReminders;
  final int weekExpected;
  final int weekTaken;
  final int streak;

  const AdherenceStats({
    required this.days,
    required this.hasDailyReminders,
    required this.weekExpected,
    required this.weekTaken,
    required this.streak,
  });

  int? get weekPercent =>
      weekExpected == 0 ? null : (weekTaken * 100 / weekExpected).round();

  /// Counts one expected dose per day for every daily reminder that has a due
  /// time already passed, and matches it with a logged dose of the same
  /// reminder on that day. One-time reminders are not included.
  static AdherenceStats compute({
    required List<QueryDocumentSnapshot> reminders,
    required List<QueryDocumentSnapshot> logs,
    required DateTime now,
    required int windowDays,
  }) {
    final daily = <({int nid, int hour, int minute, DateTime created})>[];
    for (final doc in reminders) {
      final data = doc.data() as Map<String, dynamic>;
      final nid = data['notification_id'];
      if (data['repeat'] != 'daily' || nid is! int) continue;

      final hm = readTime(data);
      if (hm == null) continue;

      final ts = data['created_at'];
      final created = ts is Timestamp ? ts.toDate() : now;
      daily.add((nid: nid, hour: hm.$1, minute: hm.$2, created: created));
    }

    final taken = <String>{};
    for (final doc in logs) {
      final data = doc.data() as Map<String, dynamic>;
      final ts = data['taken_at'];
      final nid = data['notification_id'];
      if (ts is! Timestamp || nid is! int) continue;
      taken.add(_key(nid, ts.toDate()));
    }

    final today = DateTime(now.year, now.month, now.day);
    var weekExpected = 0;
    var weekTaken = 0;
    var streak = 0;
    var streakOpen = true;
    final days = <DateTime, DayStat>{};

    for (var offset = 0; offset < windowDays; offset++) {
      final day = today.subtract(Duration(days: offset));
      var expected = 0;
      var done = 0;

      for (final r in daily) {
        final createdDay =
            DateTime(r.created.year, r.created.month, r.created.day);
        if (day.isBefore(createdDay)) continue;

        final due = DateTime(day.year, day.month, day.day, r.hour, r.minute);
        if (day == createdDay && !due.isAfter(r.created)) continue;
        if (due.isAfter(now)) continue;

        expected++;
        if (taken.contains(_key(r.nid, day))) done++;
      }

      days[day] = DayStat(expected, done);

      if (offset < 7) {
        weekExpected += expected;
        weekTaken += done;
      }

      if (streakOpen) {
        if (expected == 0 || done < expected) {
          // Nothing due yet, or still catching up today: don't break the streak.
          if (offset != 0) streakOpen = false;
        } else {
          streak++;
        }
      }
    }

    return AdherenceStats(
      days: days,
      hasDailyReminders: daily.isNotEmpty,
      weekExpected: weekExpected,
      weekTaken: weekTaken,
      streak: streak,
    );
  }

  static String _key(int nid, DateTime d) =>
      '$nid|${d.year}-${d.month}-${d.day}';

  /// Hour and minute of a reminder, or null if they can't be read.
  static (int, int)? readTime(Map<String, dynamic> data) {
    final h = data['hour'];
    final m = data['minute'];
    if (h is int && m is int) return (h, m);
    return _parseTime(data['time']);
  }

  // Fallback for reminders saved before hour/minute were stored:
  // "9:05 AM", "12 pm" or "14:30".
  static (int, int)? _parseTime(Object? input) {
    if (input is! String) return null;
    final match = RegExp(r'^\s*(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?\s*$',
            caseSensitive: false)
        .firstMatch(input);
    if (match == null) return null;

    var hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2) ?? '0');
    final period = match.group(3)?.toUpperCase();
    if (minute > 59) return null;

    if (period == null) {
      if (hour > 23) return null;
    } else {
      if (hour < 1 || hour > 12) return null;
      if (period == 'AM' && hour == 12) hour = 0;
      if (period == 'PM' && hour != 12) hour += 12;
    }
    return (hour, minute);
  }
}
