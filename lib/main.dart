import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import 'services/notification_service.dart';
import 'services/auth_service.dart';
import 'services/sync_service.dart';
import 'screens/onboarding_screen.dart';
import 'screens/home_screen.dart';
import 'theme/app_theme.dart';

Future<void> _requestNotificationPermission() async {
  // Android 13+ runtime permission
  if (await Permission.notification.isDenied ||
      await Permission.notification.isRestricted) {
    await Permission.notification.request();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Init notifications (timezone + channel + runtime perm where applicable)
  await NotificationService.init();
  await _requestNotificationPermission();
  try {
    await NotificationService.moveToAppAlarms();
    await NotificationService.importTakenDoses();
  } catch (e) {
    debugPrint('Alarm setup failed: $e');
  }

  final onboardingDone = await isOnboardingDone();
  final sync = SyncService();
  await sync.load();

  runApp(MediAlertApp(onboardingDone: onboardingDone, sync: sync));
}

class MediAlertApp extends StatefulWidget {
  final bool onboardingDone;
  final SyncService sync;
  const MediAlertApp(
      {super.key, required this.onboardingDone, required this.sync});

  @override
  State<MediAlertApp> createState() => _MediAlertAppState();
}

class _MediAlertAppState extends State<MediAlertApp>
    with WidgetsBindingObserver {
  late bool _showGuide = !widget.onboardingDone;
  DayPhase _phase = DayPhase.at(DateTime.now());
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _updatePhase());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _updatePhase();
  }

  void _updatePhase() {
    final phase = DayPhase.at(DateTime.now());
    if (phase != _phase && mounted) setState(() => _phase = phase);
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthService>(create: (_) => AuthService()),
        ChangeNotifierProvider<SyncService>.value(value: widget.sync),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'MediAlert',
        theme: AppTheme.build(_phase),
        themeAnimationDuration: const Duration(milliseconds: 800),
        home: _showGuide
            ? OnboardingScreen(onDone: () => setState(() => _showGuide = false))
            : const HomeScreen(),
      ),
    );
  }
}
