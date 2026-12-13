import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/auth_service.dart';
import '../services/reminder_service.dart';
import '../services/notification_service.dart';

import 'history_screen.dart';

// 🔹 এক জায়গায় গ্রেডিয়েন্ট ডিফাইন
// const LinearGradient _appGradient = LinearGradient(
//   colors: [Color(0xFF0D47A1), Color(0xFF42A5F5)],
//   begin: Alignment.topCenter,
//   end: Alignment.bottomCenter,
// );

// এক জায়গায় গ্রেডিয়েন্ট ডিফাইন
const LinearGradient _appGradient = LinearGradient(
  colors: [Color(0xFF0D47A1), Color(0xFF42A5F5)],
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
);

// গ্রেডিয়েন্ট টেক্সট
class GradientText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Gradient gradient;
  const GradientText(this.text, {super.key, this.style, required this.gradient});

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => gradient.createShader(Offset.zero & bounds.size),
      blendMode: BlendMode.srcIn,
      child: Text(text, style: style ?? const TextStyle(fontWeight: FontWeight.w600)),
    );
  }
}

// গ্রেডিয়েন্ট আইকন
class GradientIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final Gradient gradient;
  const GradientIcon(this.icon, {super.key, this.size = 24, required this.gradient});

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => gradient.createShader(Offset.zero & Size(size, size)),
      blendMode: BlendMode.srcIn,
      child: Icon(icon, size: size, color: Colors.white),
    );
  }
}

// গ্রেডিয়েন্ট বাটন (ডায়ালগের Save হিসেবে ব্যবহার করব)
class GradientButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;
  const GradientButton({super.key, required this.onPressed, required this.label});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: Ink(
        decoration: const BoxDecoration(
          gradient: _appGradient,
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }
}



// 🔹 গ্রেডিয়েন্ট FAB (bottom-right), ripple সহ
class GradientFab extends StatelessWidget {
  final VoidCallback onPressed;
  const GradientFab({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 6,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: _appGradient,
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: const SizedBox(
            width: 56,
            height: 56,
            child: Center(
              child: Icon(Icons.add, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  ReminderService? _reminderService; // nullable guard
  StreamSubscription<QuerySnapshot>? _logSub;
  final Set<int> _takenNids = {};
  final Set<String> _takenNames = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.read<AuthService>();
    final uid = auth.userId;

    _reminderService = (uid != null) ? ReminderService(userId: uid) : null;

    _logSub?.cancel();
    final now = DateTime.now();
    _logSub = _reminderService
        ?.getDoseLogsSince(DateTime(now.year, now.month, now.day))
        .listen((snap) {
      final nids = <int>{};
      final names = <String>{};
      for (final doc in snap.docs) {
        final data = doc.data() as Map<String, dynamic>;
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
    // didChangeDependencies পরে নিজেই rebuild হয়—setState প্রয়োজন নেই
  }

  @override
  void dispose() {
    _logSub?.cancel();
    super.dispose();
  }

  bool _isTakenToday(String name, int? notificationId) {
    if (notificationId != null) return _takenNids.contains(notificationId);
    return _takenNames.contains(name);
  }

  Future<void> _openAddReminderDialogV2() async {
    if (_reminderService == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in first')),
      );
      return;
    }

    final nameController = TextEditingController();
    final doseController = TextEditingController();

    DateTime? selectedDate;
    TimeOfDay? selectedTime;
    bool isDaily = true;

    // await showDialog(
    //   context: context,
    //   builder: (_) => StatefulBuilder(
    //     builder: (context, setState) => AlertDialog(
    //       title: const Text("Add Medicine Reminder"),
    //       content: SingleChildScrollView(
    //         child: Column(
    //           mainAxisSize: MainAxisSize.min,
    //           children: [
    //             TextField(
    //               controller: nameController,
    //               decoration: const InputDecoration(
    //                 labelText: "Medicine Name",
    //                 border: OutlineInputBorder(),
    //                 prefixIcon: Icon(Icons.medication),
    //               ),
    //             ),
    //             const SizedBox(height: 12),
    //             TextField(
    //               controller: doseController,
    //               keyboardType: TextInputType.text,
    //               decoration: const InputDecoration(
    //                 labelText: "Dose / Notes",
    //                 border: OutlineInputBorder(),
    //                 prefixIcon: Icon(Icons.description),
    //               ),
    //             ),
    //             const SizedBox(height: 12),
    //
    //             // Date picker
    //             InkWell(
    //               onTap: () async {
    //                 final now = DateTime.now();
    //                 final picked = await showDatePicker(
    //                   context: context,
    //                   initialDate: now,
    //                   firstDate: now,
    //                   lastDate: DateTime(now.year + 5),
    //                 );
    //                 if (picked != null) {
    //                   setState(() => selectedDate = picked);
    //                 }
    //               },
    //               child: InputDecorator(
    //                 decoration: const InputDecoration(
    //                   labelText: "Select Date",
    //                   border: OutlineInputBorder(),
    //                   prefixIcon: Icon(Icons.calendar_today),
    //                 ),
    //                 child: Align(
    //                   alignment: Alignment.centerLeft,
    //                   child: Text(
    //                     selectedDate == null
    //                         ? "Tap to pick a date"
    //                         : "${selectedDate!.year}-${selectedDate!.month.toString().padLeft(2, '0')}-${selectedDate!.day.toString().padLeft(2, '0')}",
    //                   ),
    //                 ),
    //               ),
    //             ),
    //             const SizedBox(height: 12),
    //
    //             // Time picker
    //             InkWell(
    //               onTap: () async {
    //                 final picked = await showTimePicker(
    //                   context: context,
    //                   initialTime: TimeOfDay.now(),
    //                 );
    //                 if (picked != null) {
    //                   setState(() => selectedTime = picked);
    //                 }
    //               },
    //               child: InputDecorator(
    //                 decoration: const InputDecoration(
    //                   labelText: "Select Time",
    //                   border: OutlineInputBorder(),
    //                   prefixIcon: Icon(Icons.access_time),
    //                 ),
    //                 child: Align(
    //                   alignment: Alignment.centerLeft,
    //                   child: Text(
    //                     selectedTime == null
    //                         ? "Tap to pick a time"
    //                         : selectedTime!.format(context),
    //                   ),
    //                 ),
    //               ),
    //             ),
    //           ],
    //         ),
    //       ),
    //       actions: [
    //         TextButton(
    //           onPressed: () => Navigator.of(context).pop(),
    //           child: const Text("Cancel"),
    //         ),
    //         FilledButton.icon(
    //           icon: const Icon(Icons.save),
    //           label: const Text("Save"),
    //           onPressed: () async {
    //             final name = nameController.text.trim();
    //             final dose = doseController.text.trim();
    //
    //             if (name.isEmpty || dose.isEmpty || selectedDate == null || selectedTime == null) {
    //               ScaffoldMessenger.of(context).showSnackBar(
    //                 const SnackBar(content: Text('Please fill all fields (name, dose, date & time)')),
    //               );
    //               return;
    //             }
    //
    //             // Combine date + time → local DateTime
    //             final scheduled = DateTime(
    //               selectedDate!.year,
    //               selectedDate!.month,
    //               selectedDate!.day,
    //               selectedTime!.hour,
    //               selectedTime!.minute,
    //             );
    //
    //             if (!scheduled.isAfter(DateTime.now())) {
    //               ScaffoldMessenger.of(context).showSnackBar(
    //                 const SnackBar(content: Text('Pick a future date & time')),
    //               );
    //               return;
    //             }
    //
    //             try {
    //               // Firestore display time (string)
    //               await _reminderService!.addReminder(
    //                 name,
    //                 dose,
    //                 selectedTime!.format(context),
    //               );
    //
    //               // Local notification (one-off, exact)
    //               final id = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    //               await NotificationService.scheduleOneOff(
    //                 id: id,
    //                 title: 'Medicine Reminder',
    //                 body: '$name - $dose',
    //                 scheduledLocalDateTime: scheduled,
    //               );
    //
    //               if (mounted) Navigator.of(context).pop();
    //               ScaffoldMessenger.of(context).showSnackBar(
    //                 const SnackBar(content: Text('Reminder scheduled')),
    //               );
    //             } catch (e) {
    //               ScaffoldMessenger.of(context).showSnackBar(
    //                 SnackBar(content: Text('Failed to schedule: $e')),
    //               );
    //             }
    //           },
    //         ),
    //       ],
    //     ),
    //   ),
    // );
    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: GradientText(
            "Add Medicine Reminder",
            gradient: _appGradient,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: "Medicine Name",
                    border: const OutlineInputBorder(),
                    prefixIcon: const GradientIcon(Icons.medication, gradient: _appGradient),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: doseController,
                  keyboardType: TextInputType.text,
                  decoration: InputDecoration(
                    labelText: "Dose / Notes",
                    border: const OutlineInputBorder(),
                    prefixIcon: const GradientIcon(Icons.description, gradient: _appGradient),
                  ),
                ),
                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.repeat),
                        label: Text('Every day'),
                      ),
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.looks_one),
                        label: Text('Once'),
                      ),
                    ],
                    selected: {isDaily},
                    onSelectionChanged: (v) => setState(() => isDaily = v.first),
                  ),
                ),
                const SizedBox(height: 12),

                // Date picker (only for one-time reminders)
                if (!isDaily) ...[
                InkWell(
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: now,
                      firstDate: now,
                      lastDate: DateTime(now.year + 5),
                    );
                    if (picked != null) {
                      setState(() => selectedDate = picked);
                    }
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: "Select Date",
                      border: const OutlineInputBorder(),
                      prefixIcon: const GradientIcon(Icons.calendar_today, gradient: _appGradient),
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        selectedDate == null
                            ? "Tap to pick a date"
                            : "${selectedDate!.year}-${selectedDate!.month.toString().padLeft(2, '0')}-${selectedDate!.day.toString().padLeft(2, '0')}",
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ],

                // Time picker
                InkWell(
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.now(),
                    );
                    if (picked != null) {
                      setState(() => selectedTime = picked);
                    }
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: "Select Time",
                      border: const OutlineInputBorder(),
                      prefixIcon: const GradientIcon(Icons.access_time, gradient: _appGradient),
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        selectedTime == null
                            ? "Tap to pick a time"
                            : selectedTime!.format(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text("Cancel"),
            ),

            // 🔹 গ্রেডিয়েন্ট Save বাটন
            GradientButton(
              label: "Save",
              onPressed: () async {
                final name = nameController.text.trim();
                final dose = doseController.text.trim();

                if (name.isEmpty ||
                    dose.isEmpty ||
                    selectedTime == null ||
                    (!isDaily && selectedDate == null)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Please fill all fields (name, dose, date & time)')),
                  );
                  return;
                }

                DateTime? scheduled;
                if (!isDaily) {
                  scheduled = DateTime(
                    selectedDate!.year,
                    selectedDate!.month,
                    selectedDate!.day,
                    selectedTime!.hour,
                    selectedTime!.minute,
                  );
                  if (!scheduled.isAfter(DateTime.now())) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Pick a future date & time')),
                    );
                    return;
                  }
                }

                try {
                  // Local notification first: it works without internet.
                  final id = DateTime.now().millisecondsSinceEpoch ~/ 1000;
                  if (isDaily) {
                    await NotificationService.scheduleDaily(
                      id: id,
                      uid: _reminderService!.userId,
                      medName: name,
                      dose: dose,
                      hour: selectedTime!.hour,
                      minute: selectedTime!.minute,
                    );
                  } else {
                    await NotificationService.scheduleOneOff(
                      id: id,
                      uid: _reminderService!.userId,
                      medName: name,
                      dose: dose,
                      scheduledLocalDateTime: scheduled!,
                    );
                  }

                  // Firestore saves locally right away and syncs when online.
                  // Not awaited: the future only completes once the server confirms.
                  _reminderService!
                      .addReminder(
                        name,
                        dose,
                        selectedTime!.format(context),
                        repeat: isDaily ? 'daily' : 'once',
                        notificationId: id,
                        hour: selectedTime!.hour,
                        minute: selectedTime!.minute,
                      )
                      .catchError((e) => debugPrint('Firestore sync failed: $e'));

                  if (mounted) Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Reminder scheduled')),
                  );
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to schedule: $e')),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );

  }

  void _markTaken(
    String name,
    String dose,
    int? notificationId,
    Map<String, dynamic> reminder,
  ) {
    final hm = AdherenceStats.readTime(reminder);
    if (reminder['repeat'] == 'daily' && hm != null) {
      final now = DateTime.now();
      final due = DateTime(now.year, now.month, now.day, hm.$1, hm.$2);
      if (due.isAfter(now)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Not time yet. You can mark $name after ${reminder['time'] ?? 'its time'}')),
        );
        return;
      }
    }
    if (_isTakenToday(name, notificationId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$name is already marked as taken today')),
      );
      return;
    }
    _reminderService!
        .logDose(name: name, dose: dose, notificationId: notificationId ?? 0)
        .catchError((e) => debugPrint('Dose log failed: $e'));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$name marked as taken')),
    );
  }

  Future<void> _confirmDelete(String docId, int? notificationId) async {
    if (_reminderService == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Reminder'),
        content: const Text('Are you sure you want to delete this reminder?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      if (notificationId != null) {
        await NotificationService.cancel(notificationId);
      }
      _reminderService!
          .deleteReminder(docId)
          .catchError((e) => debugPrint('Firestore delete failed: $e'));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reminder deleted')),
        );
      }
    }
  }

  Future<void> _showAlarmSoundSheet() async {
    AlarmSound? sound = await NotificationService.currentSound();
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Alarm sound',
                    style: Theme.of(sheetContext).textTheme.titleLarge),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.music_note),
                  title: Text(sound?.title ?? 'No sound found'),
                  subtitle: const Text('Used for new reminders'),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  icon: const Icon(Icons.library_music),
                  label: const Text('Change sound'),
                  onPressed: () async {
                    final picked = await NotificationService.pickSound();
                    if (picked != null) setSheetState(() => sound = picked);
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.alarm),
                  label: const Text('Test alarm now'),
                  onPressed: NotificationService.showTestAlarm,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final user = auth.currentUser;

    return Scaffold(
      // 🔹 Gradient AppBar + white text/icons
      appBar: AppBar(
        title: const Text('MediAlert'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: Theme.of(context)
            .textTheme
            .titleLarge
            ?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: _appGradient),
        ),
        actions: [
          IconButton(
            tooltip: 'Alarm sound',
            icon: const Icon(Icons.music_note),
            onPressed: _showAlarmSoundSheet,
          ),
          IconButton(
            tooltip: 'History',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HistoryScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await auth.signOut();
            },
          ),
        ],
      ),

      body: user == null
          ? const Center(child: Text('Please sign in'))
          : (_reminderService == null)
          ? const Center(child: CircularProgressIndicator())
          : StreamBuilder<QuerySnapshot>(
        stream: _reminderService!.getReminders(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text('No reminders yet. Tap + to add.'));
          }

          final docs = snapshot.data!.docs;

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            itemCount: docs.length + 1,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (index == 0) {
                return AdherenceCard(service: _reminderService!);
              }
              final doc = docs[index - 1];
              final data = doc.data() as Map<String, dynamic>? ?? {};

              final name = (data['name'] ?? '') as String;
              final dose = (data['dose'] ?? '') as String;
              final time = (data['time'] ?? '') as String;
              final isDaily = data['repeat'] == 'daily';
              final notificationId = data['notification_id'] as int?;
              final takenToday = _isTakenToday(name, notificationId);

              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: ListTile(
                  leading: const GradientIcon(
                    Icons.medication,
                    size: 28,
                    gradient: _appGradient,
                  ),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$dose  •  $time${isDaily ? '  •  Every day' : ''}'),
                      if (takenToday)
                        const Text(
                          'Taken today ✓',
                          style: TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: takenToday ? 'Taken today' : 'Mark as taken',
                        icon: takenToday
                            ? const Icon(Icons.check_circle, color: Colors.green)
                            : const GradientIcon(
                                Icons.check_circle_outline,
                                size: 24,
                                gradient: _appGradient,
                              ),
                        onPressed: () => _markTaken(name, dose, notificationId, data),
                      ),
                      IconButton(
                        icon: const GradientIcon(
                          Icons.delete_outline,
                          size: 24,
                          gradient: _appGradient,
                        ),
                        onPressed: () => _confirmDelete(doc.id, notificationId),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),

      // 🔹 Gradient FAB (bottom-right, default location)
      floatingActionButton: (_reminderService == null)
          ? null
          : GradientFab(onPressed: _openAddReminderDialogV2),
    );
  }
}
