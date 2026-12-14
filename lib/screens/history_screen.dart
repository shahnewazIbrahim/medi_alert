import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/adherence_stats.dart';
import '../services/auth_service.dart';
import '../services/reminder_service.dart';
import '../theme/app_theme.dart';

const _windowDays = 90;

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final ReminderService _service;
  late final Stream<QuerySnapshot> _reminders;
  late final Stream<QuerySnapshot> _logs;

  late DateTime _today;
  late DateTime _month; // first day of the month shown in the calendar
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    _month = DateTime(now.year, now.month);
    _selected = _today;

    _service = ReminderService(userId: context.read<AuthService>().userId!);
    _reminders = _service.getReminders();
    _logs = _service
        .getDoseLogsSince(_today.subtract(const Duration(days: _windowDays)));
  }

  DateTime get _oldestMonth {
    final oldest = _today.subtract(const Duration(days: _windowDays));
    return DateTime(oldest.year, oldest.month);
  }

  void _changeMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: AppColors.headerGradient),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _reminders,
        builder: (context, reminderSnap) {
          return StreamBuilder<QuerySnapshot>(
            stream: _logs,
            builder: (context, logSnap) {
              if (reminderSnap.hasError || logSnap.hasError) {
                return const Center(child: Text('Failed to load history'));
              }
              if (!reminderSnap.hasData || !logSnap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final stats = AdherenceStats.compute(
                reminders: reminderSnap.data!.docs,
                logs: logSnap.data!.docs,
                now: DateTime.now(),
                windowDays: _windowDays,
              );
              final byDay = _groupByDay(logSnap.data!.docs);

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (stats.hasDailyReminders) ...[
                    _SummaryRow(stats: stats),
                    const SizedBox(height: 16),
                    _WeekChart(stats: stats, today: _today),
                    const SizedBox(height: 16),
                  ],
                  _CalendarCard(
                    month: _month,
                    today: _today,
                    selected: _selected,
                    stats: stats,
                    hasLogs: (d) => byDay.containsKey(_dayKey(d)),
                    canGoBack: _month.isAfter(_oldestMonth),
                    canGoForward:
                        _month.isBefore(DateTime(_today.year, _today.month)),
                    onPrev: () => _changeMonth(-1),
                    onNext: () => _changeMonth(1),
                    onSelect: (d) => setState(() => _selected = d),
                  ),
                  const SizedBox(height: 16),
                  _DayDetails(
                    day: _selected,
                    stat: stats.days[_selected],
                    logs: byDay[_dayKey(_selected)] ?? const [],
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  Map<String, List<Map<String, dynamic>>> _groupByDay(
      List<QueryDocumentSnapshot> docs) {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      final ts = data['taken_at'];
      if (ts is! Timestamp) continue;
      map.putIfAbsent(_dayKey(ts.toDate()), () => []).add(data);
    }
    return map;
  }
}

class _SummaryRow extends StatelessWidget {
  final AdherenceStats stats;
  const _SummaryRow({required this.stats});

  @override
  Widget build(BuildContext context) {
    final percent = stats.weekPercent;
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            label: 'This week',
            value: percent == null ? '--' : '$percent%',
            sub: '${stats.weekTaken} of ${stats.weekExpected} doses',
            color: percent == null
                ? Theme.of(context).colorScheme.outline
                : percent >= 80
                    ? AppColors.taken
                    : percent >= 50
                        ? AppColors.due
                        : AppColors.missed,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            label: 'Streak',
            value:
                '${stats.streak >= _windowDays ? '$_windowDays+' : stats.streak} 🔥',
            sub: stats.streak == 1 ? 'day in a row' : 'days in a row',
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color color;
  const _StatTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.labelLarge),
            const SizedBox(height: 4),
            Text(
              value,
              style: text.headlineMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(sub, style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}

Color _statusColor(DayStat? stat, BuildContext context) {
  if (stat == null || stat.expected == 0) {
    return Theme.of(context).colorScheme.outlineVariant;
  }
  if (stat.taken >= stat.expected) return AppColors.taken;
  if (stat.taken > 0) return AppColors.due;
  return AppColors.missed;
}

class _WeekChart extends StatelessWidget {
  final AdherenceStats stats;
  final DateTime today;
  const _WeekChart({required this.stats, required this.today});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final days = [
      for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i))
    ];
    final maxExpected = days
        .map((d) => stats.days[d]?.expected ?? 0)
        .fold<int>(1, (a, b) => b > a ? b : a);
    const barArea = 110.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Last 7 days',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in days)
                  Expanded(
                    child: Builder(builder: (context) {
                      final stat = stats.days[d];
                      final expected = stat?.expected ?? 0;
                      final taken = stat?.taken ?? 0;
                      final trackHeight = barArea * (expected / maxExpected);
                      final fillHeight = expected == 0
                          ? 0.0
                          : trackHeight * (taken / expected).clamp(0.0, 1.0);
                      final isToday = d == today;

                      return Column(
                        children: [
                          Text(
                            expected == 0 ? '' : '$taken/$expected',
                            style: text.labelSmall,
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            height: barArea,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Stack(
                                alignment: Alignment.bottomCenter,
                                children: [
                                  Container(
                                    width: 22,
                                    height: expected == 0 ? 4 : trackHeight,
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  Container(
                                    width: 22,
                                    height: fillHeight,
                                    decoration: BoxDecoration(
                                      color: _statusColor(stat, context),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isToday ? 'Today' : DateFormat('E').format(d),
                            style: text.labelSmall?.copyWith(
                              fontWeight:
                                  isToday ? FontWeight.w700 : FontWeight.w400,
                              color: isToday ? scheme.primary : null,
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarCard extends StatelessWidget {
  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final AdherenceStats stats;
  final bool Function(DateTime) hasLogs;
  final bool canGoBack;
  final bool canGoForward;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<DateTime> onSelect;

  const _CalendarCard({
    required this.month,
    required this.today,
    required this.selected,
    required this.stats,
    required this.hasLogs,
    required this.canGoBack,
    required this.canGoForward,
    required this.onPrev,
    required this.onNext,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = month.weekday - 1; // week starts on Monday
    final cellCount = leadingBlanks + daysInMonth;
    final rows = (cellCount / 7).ceil();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: canGoBack ? onPrev : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy').format(month),
                    textAlign: TextAlign.center,
                    style:
                        text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: canGoForward ? onNext : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(
                    child: Center(
                      child: Text(d,
                          style: text.labelMedium
                              ?.copyWith(color: scheme.outline)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (var r = 0; r < rows; r++)
              Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(
                        child: _cell(context, r * 7 + c - leadingBlanks + 1,
                            daysInMonth)),
                ],
              ),
            const SizedBox(height: 12),
            const Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                _LegendDot(color: AppColors.taken, label: 'All taken'),
                _LegendDot(color: AppColors.due, label: 'Some taken'),
                _LegendDot(color: AppColors.missed, label: 'Missed'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, int dayNumber, int daysInMonth) {
    if (dayNumber < 1 || dayNumber > daysInMonth)
      return const SizedBox(height: 44);

    final scheme = Theme.of(context).colorScheme;
    final date = DateTime(month.year, month.month, dayNumber);
    final isFuture = date.isAfter(today);
    final isSelected = date == selected;
    final isToday = date == today;
    final stat = stats.days[date];

    Color? fill;
    if (!isFuture) {
      if (stat != null && stat.expected > 0) {
        fill = _statusColor(stat, context);
      } else if (hasLogs(date)) {
        fill = AppColors.taken;
      }
    }

    return GestureDetector(
      onTap: isFuture ? null : () => onSelect(date),
      child: SizedBox(
        height: 44,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill?.withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: isSelected
                  ? Border.all(color: scheme.primary, width: 2)
                  : isToday
                      ? Border.all(color: scheme.outline)
                      : null,
            ),
            child: Text(
              '$dayNumber',
              style: TextStyle(
                fontWeight:
                    fill != null || isToday ? FontWeight.w700 : FontWeight.w400,
                color:
                    isFuture ? scheme.outlineVariant : fill ?? scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _DayDetails extends StatelessWidget {
  final DateTime day;
  final DayStat? stat;
  final List<Map<String, dynamic>> logs;

  const _DayDetails(
      {required this.day, required this.stat, required this.logs});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final sorted = [...logs]..sort((a, b) =>
        (a['taken_at'] as Timestamp).compareTo(b['taken_at'] as Timestamp));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat('EEEE, d MMMM').format(day),
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (stat != null && stat!.expected > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${stat!.taken} of ${stat!.expected} daily doses taken',
                  style: text.bodyMedium
                      ?.copyWith(color: _statusColor(stat, context)),
                ),
              ),
            const SizedBox(height: 12),
            if (sorted.isEmpty)
              Text(
                'No doses recorded this day',
                style:
                    text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              )
            else
              for (final log in sorted)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading:
                      const Icon(Icons.check_circle, color: AppColors.taken),
                  title: Text(
                    (log['name'] ?? 'Unknown') as String,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text((log['dose'] ?? '') as String),
                  trailing: Text(
                    DateFormat('h:mm a')
                        .format((log['taken_at'] as Timestamp).toDate()),
                    style: text.labelLarge,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
