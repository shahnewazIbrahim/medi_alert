/// A stored reminder or dose log. Times are kept as milliseconds on disk and
/// handed to the screens as [DateTime].
class LocalDoc {
  final String id;
  final Map<String, dynamic> _record;

  const LocalDoc(this.id, this._record);

  static const timeKeys = ['created_at', 'taken_at', 'scheduled_at'];

  Map<String, dynamic> data() {
    final map = Map<String, dynamic>.from(_record);
    for (final key in timeKeys) {
      final ms = map[key];
      if (ms is int) map[key] = DateTime.fromMillisecondsSinceEpoch(ms);
    }
    return map;
  }
}
