import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  static const _snoozeOptions = [5, 10, 15, 30];
  static const _ringOptions = [1, 3, 5];

  AlarmSound? _sound;
  int _snooze = NotificationService.defaultSnoozeMinutes;
  int _ring = NotificationService.defaultRingMinutes;
  PermissionStatus? _notificationStatus;
  PermissionStatus? _exactAlarmStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Permissions are changed in the system settings, so look again on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadPermissions();
  }

  Future<void> _load() async {
    final sound = await NotificationService.currentSound();
    final snooze = await NotificationService.getSnoozeMinutes();
    final ring = await NotificationService.getRingMinutes();
    if (!mounted) return;
    setState(() {
      _sound = sound;
      _snooze = snooze;
      _ring = ring;
    });
    await _loadPermissions();
  }

  Future<void> _loadPermissions() async {
    final notification = await Permission.notification.status;
    final exact = await Permission.scheduleExactAlarm.status;
    if (!mounted) return;
    setState(() {
      _notificationStatus = notification;
      _exactAlarmStatus = exact;
    });
  }

  Future<void> _changeSound() async {
    final picked = await NotificationService.pickSound();
    if (picked != null && mounted) setState(() => _sound = picked);
  }

  Future<void> _signOut() async {
    final auth = context.read<AuthService>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
            'Your medicines stay on this phone. Sign in again to sync them.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    await auth.signOut();
  }

  String _lastSyncText(DateTime? at) {
    if (at == null) return 'Not synced yet';
    return 'Last synced ${DateFormat('d MMM, h:mm a').format(at)}';
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthService>().currentUser;
    final sync = context.watch<SyncService>();
    final signedIn = user != null;
    final email = user?.email ?? '';
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: AppColors.headerGradient),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Section(
            title: 'Account & backup',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: signedIn
                      ? Text(
                          email.isEmpty ? '?' : email[0].toUpperCase(),
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      : Icon(Icons.phone_android,
                          color: scheme.onPrimaryContainer),
                ),
                title: Text(signedIn ? email : 'Not signed in'),
                subtitle: Text(signedIn
                    ? _lastSyncText(sync.lastSync)
                    : 'Medicines are saved on this phone only'),
              ),
              const SizedBox(height: 4),
              FilledButton.icon(
                onPressed:
                    sync.syncing ? null : () => syncWithAccount(context),
                icon: const Icon(Icons.cloud_sync_outlined),
                label: Text(signedIn ? 'Sync now' : 'Sign in to back up'),
              ),
              if (signedIn) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _signOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                ),
              ],
            ],
          ),
          _Section(
            title: 'Help',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.help_outline),
                title: const Text('How to use MediAlert'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => OnboardingScreen(
                      onDone: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          _Section(
            title: 'Alarm',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.music_note_outlined),
                title: Text(_sound?.title ?? 'No sound found'),
                subtitle: const Text('Alarm sound'),
                trailing: TextButton(
                  onPressed: _changeSound,
                  child: const Text('Change'),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: NotificationService.showTestAlarm,
                  icon: const Icon(Icons.alarm),
                  label: const Text('Test alarm now'),
                ),
              ),
              const SizedBox(height: 20),
              _ChipSetting(
                title: 'Snooze for',
                options: _snoozeOptions,
                selected: _snooze,
                label: (m) => '$m min',
                onSelected: (m) async {
                  setState(() => _snooze = m);
                  await NotificationService.setSnoozeMinutes(m);
                },
              ),
              const SizedBox(height: 16),
              _ChipSetting(
                title: 'Alarm rings for up to',
                options: _ringOptions,
                selected: _ring,
                label: (m) => '$m min',
                onSelected: (m) async {
                  setState(() => _ring = m);
                  await NotificationService.setRingMinutes(m);
                },
              ),
              const SizedBox(height: 12),
              Text(
                'Snooze and ring time apply to medicines you add from now on.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
          _Section(
            title: 'Make sure alarms ring',
            children: [
              _PermissionTile(
                title: 'Notifications',
                status: _notificationStatus,
                onFix: () async {
                  final status = await Permission.notification.request();
                  if (status.isPermanentlyDenied) await openAppSettings();
                  _loadPermissions();
                },
              ),
              _PermissionTile(
                title: 'Alarms & reminders',
                status: _exactAlarmStatus,
                onFix: () async {
                  await Permission.scheduleExactAlarm.request();
                  _loadPermissions();
                },
              ),
              const Divider(height: 28),
              Text(
                'Some phones (Xiaomi, Redmi, Oppo, Vivo, Samsung) stop apps in the '
                'background and can silence alarms. In your phone settings for this app:',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 10),
              const _Step(number: 1, text: 'Turn on Autostart'),
              const _Step(
                  number: 2, text: 'Set Battery saver to "No restrictions"'),
              const _Step(
                  number: 3,
                  text: 'Allow notifications to show on the lock screen'),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: openAppSettings,
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Open app settings'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'MediAlert',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.outline,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _ChipSetting extends StatelessWidget {
  final String title;
  final List<int> options;
  final int selected;
  final String Function(int) label;
  final ValueChanged<int> onSelected;

  const _ChipSetting({
    required this.title,
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final o in options)
              ChoiceChip(
                label: Text(label(o)),
                selected: o == selected,
                onSelected: (_) => onSelected(o),
              ),
          ],
        ),
      ],
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final String title;
  final PermissionStatus? status;
  final VoidCallback onFix;

  const _PermissionTile({
    required this.title,
    required this.status,
    required this.onFix,
  });

  @override
  Widget build(BuildContext context) {
    final granted = status?.isGranted ?? false;
    final known = status != null;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        !known
            ? Icons.hourglass_empty
            : granted
                ? Icons.check_circle
                : Icons.error_outline,
        color: !known
            ? Theme.of(context).colorScheme.outline
            : granted
                ? AppColors.taken
                : AppColors.due,
      ),
      title: Text(title),
      subtitle: Text(!known
          ? 'Checking...'
          : granted
              ? 'Allowed'
              : 'Not allowed'),
      trailing: granted || !known
          ? null
          : FilledButton.tonal(onPressed: onFix, child: const Text('Allow')),
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String text;
  const _Step({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: scheme.primaryContainer,
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
