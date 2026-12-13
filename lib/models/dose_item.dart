enum DoseStatus { taken, due, missed, upcoming, oneTime }

/// A reminder as shown on screens, with today's status worked out.
class DoseItem {
  final String docId;
  final Map<String, dynamic> data;
  final String name;
  final String dose;
  final String time;
  final bool isDaily;
  final int? notificationId;
  final (int, int)? hourMinute;
  final DoseStatus status;
  final DateTime? dueToday;

  DoseItem({
    required this.docId,
    required this.data,
    required this.name,
    required this.dose,
    required this.time,
    required this.isDaily,
    required this.notificationId,
    required this.hourMinute,
    required this.status,
    required this.dueToday,
  });

  int get minutesOfDay =>
      hourMinute == null ? 24 * 60 : hourMinute!.$1 * 60 + hourMinute!.$2;
}
