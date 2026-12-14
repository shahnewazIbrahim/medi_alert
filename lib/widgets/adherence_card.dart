import 'package:flutter/material.dart';

import '../models/adherence_stats.dart';
import '../models/local_doc.dart';
import '../services/reminder_service.dart';
import '../theme/app_theme.dart';

/// Weekly adherence percentage and day streak for daily reminders.
class AdherenceCard extends StatefulWidget {
  const AdherenceCard({super.key});

  @override
  State<AdherenceCard> createState() => _AdherenceCardState();
}

class _AdherenceCardState extends State<AdherenceCard> {
  static const _windowDays = 30;
  late final Stream<List<LocalDoc>> _reminders;
  late final Stream<List<LocalDoc>> _logs;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: _windowDays));
    _reminders = ReminderService.instance.getReminders();
    _logs = ReminderService.instance.getDoseLogsSince(from);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<LocalDoc>>(
      stream: _reminders,
      builder: (context, reminderSnap) {
        return StreamBuilder<List<LocalDoc>>(
          stream: _logs,
          builder: (context, logSnap) {
            if (!reminderSnap.hasData || !logSnap.hasData) {
              return const SizedBox.shrink();
            }
            final stats = AdherenceStats.compute(
              reminders: reminderSnap.data!,
              logs: logSnap.data!,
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
        ? Theme.of(context).colorScheme.outline
        : percent >= 80
            ? AppColors.taken
            : percent >= 50
                ? AppColors.due
                : AppColors.missed;
    final streakText =
        stats.streak >= _windowDays ? '$_windowDays+' : '${stats.streak}';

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
                  Text('This week',
                      style: Theme.of(context).textTheme.labelLarge),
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
