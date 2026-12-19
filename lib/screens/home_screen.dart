import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/adherence_stats.dart';
import '../models/dose_item.dart';
import '../models/local_doc.dart';
import '../models/medicine_type.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/reminder_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/adherence_card.dart';
import '../widgets/elastic.dart';
import '../widgets/sky_scene.dart';
import 'add_medicine_screen.dart';
import 'history_screen.dart';
import 'login_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  // After this long past its time, an untaken dose counts as missed.
  static const _dueWindow = Duration(minutes: 60);

  final _reminderService = ReminderService.instance;
  StreamSubscription<List<LocalDoc>>? _logSub;
  Timer? _clock;
  final Set<int> _takenNids = {};
  final Set<String> _takenNames = {};
  final Set<String> _dismissedIds = {};
  final ScrollController _scroll = ScrollController();
  late final Stream<List<LocalDoc>> _reminders = _reminderService.getReminders();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listenToLogs();
    // Statuses like "due" and "missed" depend on the clock.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  // Doses marked from the notification buttons are saved in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationService.importTakenDoses()
          .catchError((e) => debugPrint('Import failed: $e'))
          .whenComplete(_reminderService.refresh);
    }
  }

  void _listenToLogs() {
    final now = DateTime.now();
    _logSub = _reminderService
        .getDoseLogsSince(DateTime(now.year, now.month, now.day))
        .listen((docs) {
      final nids = <int>{};
      final names = <String>{};
      for (final doc in docs) {
        final data = doc.data();
        final nid = data['notification_id'];
        // Logs of reminders saved before ids existed are matched by name.
        if (nid is int && nid != 0) {
          nids.add(nid);
        } else {
          names.add((data['name'] ?? '') as String);
        }
      }
      if (!mounted) return;
      setState(() {
        _takenNids
          ..clear()
          ..addAll(nids);
        _takenNames
          ..clear()
          ..addAll(names);
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _logSub?.cancel();
    _scroll.dispose();
    _clock?.cancel();
    super.dispose();
  }

  bool _isTakenToday(String name, int? notificationId) {
    if (notificationId != null) return _takenNids.contains(notificationId);
    return _takenNames.contains(name);
  }

  DoseItem _toItem(LocalDoc doc, DateTime now) {
    final data = doc.data();
    final name = (data['name'] ?? '') as String;
    final nid = data['notification_id'] as int?;
    final isDaily = data['repeat'] == 'daily';
    final hm = AdherenceStats.readTime(data);

    DateTime? due;
    DoseStatus status;
    if (!isDaily || hm == null) {
      status = DoseStatus.oneTime;
    } else {
      due = DateTime(now.year, now.month, now.day, hm.$1, hm.$2);
      if (_isTakenToday(name, nid)) {
        status = DoseStatus.taken;
      } else if (due.isAfter(now)) {
        status = DoseStatus.upcoming;
      } else if (now.difference(due) <= _dueWindow) {
        status = DoseStatus.due;
      } else {
        status = DoseStatus.missed;
      }
    }

    return DoseItem(
      docId: doc.id,
      data: data,
      name: name,
      dose: (data['dose'] ?? '') as String,
      time: (data['time'] ?? '') as String,
      isDaily: isDaily,
      notificationId: nid,
      hourMinute: hm,
      status: status,
      dueToday: due,
    );
  }

  // ---------------------------------------------------------------- actions

  Future<void> _openAddReminderDialog() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AddMedicineScreen()),
    );
  }

  void _markTaken(DoseItem item) {
    if (item.status == DoseStatus.upcoming) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                'Not time yet. You can mark ${item.name} after ${item.time}')),
      );
      return;
    }
    if (_isTakenToday(item.name, item.notificationId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${item.name} is already marked as taken today')),
      );
      return;
    }
    _reminderService
        .logDose(
          name: item.name,
          dose: item.dose,
          notificationId: item.notificationId ?? 0,
        )
        .catchError((e) => debugPrint('Dose log failed: $e'));
    if (item.notificationId != null) {
      NotificationService.stopRinging(item.notificationId!)
          .catchError((e) => debugPrint('Stop ringing failed: $e'));
    }
    _showTakenPop();
  }

  void _showTakenPop() {
    HapticFeedback.mediumImpact();
    final entry = OverlayEntry(builder: (_) => const _TakenPop());
    Overlay.of(context).insert(entry);
    Future.delayed(const Duration(milliseconds: 1200), entry.remove);
  }

  Future<bool> _confirmDelete(DoseItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete medicine?'),
        content: Text(
            '${item.name} (${item.time}) will be removed from your schedule.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.missed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _delete(DoseItem item) async {
    setState(() => _dismissedIds.add(item.docId));
    if (item.notificationId != null) {
      await NotificationService.cancel(item.notificationId!);
    }
    _reminderService
        .deleteReminder(item.docId)
        .catchError((e) => debugPrint('Delete failed: $e'));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${item.name} deleted')),
      );
    }
  }

  Future<void> _refresh() async {
    if (mounted) setState(() {});
    await Future.delayed(const Duration(milliseconds: 700));
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final sync = context.watch<SyncService>();

    return Scaffold(
      body: StreamBuilder<List<LocalDoc>>(
        stream: _reminders,
        builder: (context, snapshot) {
          final now = DateTime.now();
          final items = (snapshot.data ?? [])
              .where((d) => !_dismissedIds.contains(d.id))
              .map((d) => _toItem(d, now))
              .toList()
            ..sort((a, b) => a.minutesOfDay.compareTo(b.minutesOfDay));

          final daily = items.where((i) => i.status != DoseStatus.oneTime);
          final takenCount =
              daily.where((i) => i.status == DoseStatus.taken).length;

          return ElasticRefresh(
            controller: _scroll,
            stretchColor: context.phase.deep,
            onRefresh: _refresh,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: _Header(
                    email: auth.currentUser?.email ?? '',
                    syncing: sync.syncing,
                    onSync: () => syncWithAccount(context),
                    now: now,
                    taken: takenCount,
                    total: daily.length,
                    onHistory: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const HistoryScreen()),
                    ),
                    onSettings: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                ),
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyState(onAdd: _openAddReminderDialog),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    sliver: SliverList.list(children: _buildBody(items, now)),
                  ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddReminderDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add medicine'),
      ),
    );
  }

  List<Widget> _buildBody(List<DoseItem> items, DateTime now) {
    final widgets = <Widget>[];

    final next = items
        .where((i) =>
            i.status == DoseStatus.due || i.status == DoseStatus.upcoming)
        .firstOrNull;
    final hasDaily = items.any((i) => i.status != DoseStatus.oneTime);

    Widget? highlight;
    if (next != null) {
      highlight = _NextDoseCard(
        key: ValueKey('next-${next.docId}'),
        item: next,
        now: now,
        onTake: () => _markTaken(next),
      );
    } else if (hasDaily &&
        items.every((i) =>
            i.status == DoseStatus.taken || i.status == DoseStatus.oneTime)) {
      highlight = const _AllDoneCard(key: ValueKey('all-done'));
    }

    widgets.add(
      AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: 0.92, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: highlight == null
              ? const SizedBox(key: ValueKey('none'), width: double.infinity)
              : Padding(
                  key: highlight.key,
                  padding: const EdgeInsets.only(bottom: 16),
                  child: highlight,
                ),
        ),
      ),
    );

    widgets.add(const AdherenceCard());

    const sections = [
      ('Morning', Icons.wb_twilight, 5, 12),
      ('Afternoon', Icons.wb_sunny_outlined, 12, 17),
      ('Evening', Icons.wb_cloudy_outlined, 17, 21),
      ('Night', Icons.nightlight_outlined, 21, 29),
    ];

    for (final (title, icon, from, to) in sections) {
      final inSection = items.where((i) {
        if (i.hourMinute == null) return false;
        // Night wraps past midnight: 21:00 to 04:59.
        final h =
            i.hourMinute!.$1 < 5 ? i.hourMinute!.$1 + 24 : i.hourMinute!.$1;
        return h >= from && h < to;
      }).toList();
      if (inSection.isEmpty) continue;
      widgets.add(_SectionTitle(title: title, icon: icon));
      widgets.addAll(inSection.map(_buildItem));
    }

    final untimed = items.where((i) => i.hourMinute == null).toList();
    if (untimed.isNotEmpty) {
      widgets.add(const _SectionTitle(title: 'Other', icon: Icons.schedule));
      widgets.addAll(untimed.map(_buildItem));
    }

    widgets.add(Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        'Swipe a medicine left to delete it',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.outline,
            ),
      ),
    ));

    return widgets;
  }

  Widget _buildItem(DoseItem item) {
    return ElasticSwipeToDelete(
      key: ValueKey(item.docId),
      gap: 10,
      confirm: () => _confirmDelete(item),
      onDeleted: () => _delete(item),
      child: _DoseCard(item: item, onTake: () => _markTaken(item)),
    );
  }
}

// ------------------------------------------------------------------ widgets

class _Header extends StatelessWidget {
  final String email;
  final bool syncing;
  final VoidCallback onSync;
  final DateTime now;
  final int taken;
  final int total;
  final VoidCallback onHistory;
  final VoidCallback onSettings;

  const _Header({
    required this.email,
    required this.syncing,
    required this.onSync,
    required this.now,
    required this.taken,
    required this.total,
    required this.onHistory,
    required this.onSettings,
  });

  String get _name {
    final part = email.split('@').first;
    if (part.isEmpty) return '';
    return part[0].toUpperCase() + part.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final progress = total == 0 ? 0.0 : taken / total;
    final phase = DayPhase.at(now);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: phase.headerGradient,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: SkyScene(phase: phase)),
          SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'MediAlert',
                      style: text.titleMedium?.copyWith(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  syncing
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          ),
                        )
                      : IconButton(
                          tooltip: 'Sync',
                          color: Colors.white,
                          icon: const Icon(Icons.cloud_sync_outlined),
                          onPressed: onSync,
                        ),
                  IconButton(
                    tooltip: 'History',
                    color: Colors.white,
                    icon: const Icon(Icons.history),
                    onPressed: onHistory,
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    color: Colors.white,
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: onSettings,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name.isEmpty
                                ? '${phase.greeting} ${phase.emoji}'
                                : '${phase.greeting}, $_name ${phase.emoji}',
                            style: text.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            DateFormat('EEEE, d MMMM').format(now),
                            style:
                                text.bodyLarge?.copyWith(color: Colors.white70),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            total == 0
                                ? 'No daily medicines yet'
                                : '$taken of $total taken today',
                            style:
                                text.titleMedium?.copyWith(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(end: progress),
                            duration: const Duration(milliseconds: 700),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, _) => Stack(
                              fit: StackFit.expand,
                              children: [
                                CircularProgressIndicator(
                                  value: value,
                                  strokeWidth: 7,
                                  strokeCap: StrokeCap.round,
                                  color: Colors.white,
                                  backgroundColor: Colors.white24,
                                ),
                                Center(
                                  child: Text(
                                    '${(value * 100).round()}%',
                                    style: text.titleMedium?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
        ],
      ),
    );
  }
}

class _NextDoseCard extends StatelessWidget {
  final DoseItem item;
  final DateTime now;
  final VoidCallback onTake;

  const _NextDoseCard(
      {super.key, required this.item, required this.now, required this.onTake});

  String get _whenText {
    final due = item.dueToday!;
    if (!due.isAfter(now)) return 'Due now';
    final diff = due.difference(now);
    final h = diff.inHours;
    final m = diff.inMinutes % 60;
    if (h == 0) return 'In ${diff.inMinutes} min';
    return m == 0 ? 'In $h h' : 'In $h h $m min';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isDue = item.status == DoseStatus.due;

    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'UP NEXT',
                    style: text.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.name,
                    style: text.titleLarge?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.dose}  •  ${item.time}',
                    style: text.bodyMedium
                        ?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        isDue ? Icons.notifications_active : Icons.schedule,
                        size: 18,
                        color:
                            isDue ? AppColors.due : scheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _whenText,
                        style: text.labelLarge?.copyWith(
                          color:
                              isDue ? AppColors.due : scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (isDue)
              FilledButton.icon(
                onPressed: onTake,
                icon: const Icon(Icons.check),
                label: const Text('Take'),
              )
            else
              Icon(Icons.medication, size: 48, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

class _AllDoneCard extends StatelessWidget {
  const _AllDoneCard({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      color: AppColors.taken.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const Text('🎉', style: TextStyle(fontSize: 32)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'All done for today',
                    style: text.titleMedium?.copyWith(
                      color: AppColors.taken,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Text('Great job taking every dose.'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final IconData icon;
  const _SectionTitle({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _DoseCard extends StatelessWidget {
  final DoseItem item;
  final VoidCallback onTake;
  const _DoseCard({required this.item, required this.onTake});

  (String, Color, IconData)? _statusChip(ColorScheme scheme) {
    switch (item.status) {
      case DoseStatus.taken:
        return ('Taken', AppColors.taken, Icons.check_circle);
      case DoseStatus.due:
        return ('Due now', AppColors.due, Icons.notifications_active);
      case DoseStatus.missed:
        return ('Missed', AppColors.missed, Icons.error_outline);
      case DoseStatus.upcoming:
        return ('Upcoming', scheme.outline, Icons.schedule);
      case DoseStatus.oneTime:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final chip = _statusChip(scheme);
    final accent = chip?.$2 ?? scheme.primary;
    final canTake = item.status == DoseStatus.due ||
        item.status == DoseStatus.missed ||
        item.status == DoseStatus.oneTime;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              width: 5,
              color: accent,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                          MedicineType.iconFor(item.data['type'] as String?),
                          color: accent),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: text.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.dose,
                            style: text.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _Meta(icon: Icons.access_time, label: item.time),
                              _Meta(
                                icon: item.isDaily
                                    ? Icons.repeat
                                    : Icons.looks_one_outlined,
                                label: item.isDaily ? 'Every day' : 'Once',
                              ),
                              if (chip != null)
                                _Meta(
                                    icon: chip.$3,
                                    label: chip.$1,
                                    color: chip.$2,
                                    bold: true),
                            ],
                          ),
                        ],
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 500),
                      switchInCurve: Curves.elasticOut,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (child, animation) =>
                          ScaleTransition(scale: animation, child: child),
                      child: item.status == DoseStatus.taken
                          ? const Padding(
                              key: ValueKey('taken'),
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: Icon(Icons.check_circle,
                                  color: AppColors.taken, size: 30),
                            )
                          : canTake
                              ? IconButton.filledTonal(
                                  key: const ValueKey('take'),
                                  tooltip: 'Mark as taken',
                                  onPressed: onTake,
                                  icon: const Icon(Icons.check),
                                )
                              : IconButton(
                                  key: const ValueKey('wait'),
                                  tooltip: 'Not time yet',
                                  onPressed: onTake,
                                  icon: Icon(Icons.check,
                                      color: scheme.outlineVariant),
                                ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final bool bold;
  const _Meta(
      {required this.icon, required this.label, this.color, this.bold = false});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: c),
        const SizedBox(width: 3),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: c,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.medication_outlined,
                size: 56, color: scheme.primary),
          ),
          const SizedBox(height: 20),
          Text(
            'No medicines yet',
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Add your first medicine and we will remind you on time, every day.',
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('Add medicine'),
          ),
        ],
      ),
    );
  }
}

/// A green check that pops up in the middle of the screen and fades away.
class _TakenPop extends StatelessWidget {
  const _TakenPop();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1100),
          builder: (context, t, _) {
            final pop = Curves.elasticOut.transform((t / 0.45).clamp(0.0, 1.0));
            final fade = t < 0.7 ? 1.0 : 1 - (t - 0.7) / 0.3;
            final ripple = Curves.easeOut.transform((t / 0.8).clamp(0.0, 1.0));

            return Opacity(
              opacity: fade.clamp(0.0, 1.0),
              child: SizedBox(
                width: 220,
                height: 220,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 96 + 110 * ripple,
                      height: 96 + 110 * ripple,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.taken
                              .withValues(alpha: 0.5 * (1 - ripple)),
                          width: 4,
                        ),
                      ),
                    ),
                    Transform.scale(
                      scale: pop,
                      child: Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: AppColors.taken,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.taken.withValues(alpha: 0.4),
                              blurRadius: 24,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(Icons.check_rounded,
                            color: Colors.white, size: 60),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
