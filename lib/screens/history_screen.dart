import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/reminder_service.dart';

enum HistoryRange { today, week, month }

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  HistoryRange _range = HistoryRange.today;

  DateTime _rangeStart(HistoryRange r) {
    final now = DateTime.now();
    switch (r) {
      case HistoryRange.today:
        return DateTime(now.year, now.month, now.day);
      case HistoryRange.week:
        return now.subtract(const Duration(days: 7));
      case HistoryRange.month:
        return now.subtract(const Duration(days: 30));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final service = ReminderService(userId: auth.userId!);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Medicine History', style: TextStyle(color: Colors.white)),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0D47A1), Color(0xFF42A5F5)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
        elevation: 0,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFFFFFFF), Color(0xFFF0F0F0)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AdherenceCard(service: service),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Today'),
                    selected: _range == HistoryRange.today,
                    onSelected: (_) => setState(() => _range = HistoryRange.today),
                  ),
                  ChoiceChip(
                    label: const Text('Last 7 days'),
                    selected: _range == HistoryRange.week,
                    onSelected: (_) => setState(() => _range = HistoryRange.week),
                  ),
                  ChoiceChip(
                    label: const Text('Last 30 days'),
                    selected: _range == HistoryRange.month,
                    onSelected: (_) => setState(() => _range = HistoryRange.month),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: service.getDoseLogsSince(_rangeStart(_range)),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return const Center(child: Text('Failed to load history'));
                  }
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snap.data!.docs;
                  if (docs.isEmpty) {
                    return const Center(child: Text('No doses taken in this period'));
                  }

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${docs.length} dose${docs.length == 1 ? '' : 's'} taken',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.only(top: 4, bottom: 16),
                          itemCount: docs.length,
                          itemBuilder: (context, i) {
                            final data = docs[i].data() as Map<String, dynamic>;
                            final taken = (data['taken_at'] as Timestamp).toDate();

                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                              child: ListTile(
                                leading: const Icon(Icons.check_circle, color: Colors.green),
                                title: Text(
                                  (data['name'] ?? 'Unknown') as String,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text('${data['dose'] ?? ''} • ${_formatDate(taken)}'),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _two(int n) => n.toString().padLeft(2, '0');
  String _formatDate(DateTime d) =>
      '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:${_two(d.minute)}';
}

/// Weekly adherence percentage and day streak for daily reminders.
class AdherenceCard extends StatefulWidget {
  final ReminderService service;
  const AdherenceCard({super.key, required this.service});

  @override
  State<AdherenceCard> createState() => _AdherenceCardState();
}

class _AdherenceCardState extends State<AdherenceCard> {
  static const _windowDays = 30;
  late final Stream<QuerySnapshot> _reminders;
  late final Stream<QuerySnapshot> _logs;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: _windowDays));
    _reminders = widget.service.getReminders();
    _logs = widget.service.getDoseLogsSince(from);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: _reminders,
      builder: (context, reminderSnap) {
        return StreamBuilder<QuerySnapshot>(
          stream: _logs,
          builder: (context, logSnap) {
            if (!reminderSnap.hasData || !logSnap.hasData) {
              return const SizedBox.shrink();
            }
            final stats = AdherenceStats.compute(
              reminders: reminderSnap.data!.docs,
              logs: logSnap.data!.docs,
              now: DateTime.now(),
              windowDays: _windowDays,
            );
            if (!stats.hasDailyReminders) return const SizedBox.shrink();
            return _buildCard(context, stats);
          },
        );
      },
    );
  }

  Widget _buildCard(BuildContext context, AdherenceStats stats) {
    final percent = stats.weekPercent;
    final color = percent == null
        ? Colors.grey
        : percent >= 80
            ? Colors.green
            : percent >= 50
                ? Colors.orange
                : Colors.red;
    final streakText = stats.streak >= _windowDays
        ? '$_windowDays+'
        : '${stats.streak}';

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('This week', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  Text(
                    percent == null ? '--' : '$percent%',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  Text(
                    '${stats.weekTaken} of ${stats.weekExpected} doses',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Container(width: 1, height: 56, color: Colors.black12),
            Expanded(
              child: Column(
                children: [
                  Text('Streak', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  Text(
                    '$streakText 🔥',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  Text(
                    stats.streak == 1 ? 'day' : 'days',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AdherenceStats {
  final bool hasDailyReminders;
  final int weekExpected;
  final int weekTaken;
  final int streak;

  const AdherenceStats({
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

    for (var offset = 0; offset < windowDays; offset++) {
      final day = today.subtract(Duration(days: offset));
      var expected = 0;
      var done = 0;

      for (final r in daily) {
        final createdDay = DateTime(r.created.year, r.created.month, r.created.day);
        if (day.isBefore(createdDay)) continue;

        final due = DateTime(day.year, day.month, day.day, r.hour, r.minute);
        if (day == createdDay && !due.isAfter(r.created)) continue;
        if (due.isAfter(now)) continue;

        expected++;
        if (taken.contains(_key(r.nid, day))) done++;
      }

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
      hasDailyReminders: daily.isNotEmpty,
      weekExpected: weekExpected,
      weekTaken: weekTaken,
      streak: streak,
    );
  }

  static String _key(int nid, DateTime d) => '$nid|${d.year}-${d.month}-${d.day}';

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
