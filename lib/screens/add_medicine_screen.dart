import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/notification_service.dart';
import '../services/reminder_service.dart';
import '../theme/app_theme.dart';

class MedicineType {
  final String id;
  final String label;
  final IconData icon;
  final String unit; // singular
  final String unitPlural;
  final int step;
  final int initialAmount;

  const MedicineType(
    this.id,
    this.label,
    this.icon,
    this.unit,
    this.unitPlural, {
    this.step = 1,
    this.initialAmount = 1,
  });

  String amountText(int amount) => '$amount ${amount == 1 ? unit : unitPlural}';

  static const all = [
    MedicineType('tablet', 'Tablet', Icons.medication, 'tablet', 'tablets'),
    MedicineType('capsule', 'Capsule', Icons.medication_liquid_outlined, 'capsule', 'capsules'),
    MedicineType('syrup', 'Syrup', Icons.local_drink_outlined, 'ml', 'ml', step: 5, initialAmount: 5),
    MedicineType('injection', 'Injection', Icons.vaccines_outlined, 'injection', 'injections'),
    MedicineType('drops', 'Drops', Icons.water_drop_outlined, 'drop', 'drops'),
  ];

  static IconData iconFor(String? id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first).icon;
}

const _mealOptions = [
  ('before', 'Before meal'),
  ('after', 'After meal'),
  ('with', 'With meal'),
  ('any', 'Any time'),
];

const _quickTimes = [
  ('Morning', Icons.wb_twilight, TimeOfDay(hour: 8, minute: 0)),
  ('Afternoon', Icons.wb_sunny_outlined, TimeOfDay(hour: 14, minute: 0)),
  ('Evening', Icons.wb_cloudy_outlined, TimeOfDay(hour: 18, minute: 0)),
  ('Night', Icons.nightlight_outlined, TimeOfDay(hour: 22, minute: 0)),
];

class AddMedicineScreen extends StatefulWidget {
  final ReminderService service;
  const AddMedicineScreen({super.key, required this.service});

  @override
  State<AddMedicineScreen> createState() => _AddMedicineScreenState();
}

class _AddMedicineScreenState extends State<AddMedicineScreen> {
  final _nameController = TextEditingController();
  final _notesController = TextEditingController();

  MedicineType _type = MedicineType.all.first;
  int _amount = 1;
  String _meal = 'after';
  bool _isDaily = true;
  DateTime? _date;
  final List<TimeOfDay> _times = [];
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  void _toggleTime(TimeOfDay time) {
    setState(() {
      final existing = _times.indexWhere((t) => _minutes(t) == _minutes(time));
      if (existing >= 0) {
        _times.removeAt(existing);
      } else {
        _times
          ..add(time)
          ..sort((a, b) => _minutes(a).compareTo(_minutes(b)));
      }
    });
  }

  Future<void> _addCustomTime() async {
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (picked == null) return;
    if (_times.any((t) => _minutes(t) == _minutes(picked))) return;
    _toggleTime(picked);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _date = picked);
  }

  String get _doseText {
    final meal = _mealOptions.firstWhere((m) => m.$1 == _meal).$2;
    final notes = _notesController.text.trim();
    return [
      _type.amountText(_amount),
      if (_meal != 'any') meal,
      if (notes.isNotEmpty) notes,
    ].join(' • ');
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return _showError('Please enter the medicine name');
    if (_times.isEmpty) return _showError('Please pick at least one time');
    if (!_isDaily && _date == null) return _showError('Please pick a date');

    final now = DateTime.now();
    final scheduledTimes = <TimeOfDay, DateTime>{};
    if (!_isDaily) {
      for (final t in _times) {
        final at = DateTime(_date!.year, _date!.month, _date!.day, t.hour, t.minute);
        if (!at.isAfter(now)) {
          return _showError('${t.format(context)} on that date has already passed');
        }
        scheduledTimes[t] = at;
      }
    }

    setState(() => _saving = true);
    final dose = _doseText;
    final baseId = now.millisecondsSinceEpoch ~/ 1000;

    try {
      for (var i = 0; i < _times.length; i++) {
        final t = _times[i];
        final id = baseId + i;

        // Local notification first: it works without internet.
        if (_isDaily) {
          await NotificationService.scheduleDaily(
            id: id,
            uid: widget.service.userId,
            medName: name,
            dose: dose,
            hour: t.hour,
            minute: t.minute,
          );
        } else {
          await NotificationService.scheduleOneOff(
            id: id,
            uid: widget.service.userId,
            medName: name,
            dose: dose,
            scheduledLocalDateTime: scheduledTimes[t]!,
          );
        }

        if (!mounted) return;
        // Not awaited: offline, the future only completes once the server confirms.
        widget.service
            .addReminder(
              name,
              dose,
              t.format(context),
              repeat: _isDaily ? 'daily' : 'once',
              notificationId: id,
              hour: t.hour,
              minute: t.minute,
              type: _type.id,
              meal: _meal,
            )
            .catchError((e) => debugPrint('Firestore sync failed: $e'));
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_times.length == 1
              ? '$name added'
              : '$name added for ${_times.length} times a day'),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showError('Failed to schedule: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add medicine'),
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: AppColors.headerGradient),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          _Section(
            title: 'Medicine',
            child: Column(
              children: [
                TextField(
                  controller: _nameController,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Medicine name',
                    hintText: 'e.g. Napa 500mg',
                    prefixIcon: Icon(_type.icon),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: MedicineType.all.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, i) {
                      final type = MedicineType.all[i];
                      return _TypeTile(
                        type: type,
                        selected: type.id == _type.id,
                        onTap: () => setState(() {
                          _type = type;
                          _amount = type.initialAmount;
                        }),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          _Section(
            title: 'Dose',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton.filledTonal(
                      onPressed: _amount > _type.step
                          ? () => setState(() => _amount -= _type.step)
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Expanded(
                      child: Text(
                        _type.amountText(_amount),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    IconButton.filledTonal(
                      onPressed: () => setState(() => _amount += _type.step),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (id, label) in _mealOptions)
                      ChoiceChip(
                        label: Text(label),
                        selected: _meal == id,
                        onSelected: (_) => setState(() => _meal = id),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _notesController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    hintText: 'e.g. with plenty of water',
                    prefixIcon: Icon(Icons.notes),
                  ),
                ),
              ],
            ),
          ),
          _Section(
            title: 'Schedule',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.repeat),
                      label: Text('Every day'),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.looks_one_outlined),
                      label: Text('One day'),
                    ),
                  ],
                  selected: {_isDaily},
                  onSelectionChanged: (v) => setState(() => _isDaily = v.first),
                ),
                if (!_isDaily) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(_date == null
                        ? 'Pick a date'
                        : DateFormat('EEEE, d MMMM yyyy').format(_date!)),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Times (tap to select one or more)',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.6,
                  children: [
                    for (final (label, icon, time) in _quickTimes)
                      _QuickTimeTile(
                        label: label,
                        icon: icon,
                        time: time.format(context),
                        selected: _times.any((t) => _minutes(t) == _minutes(time)),
                        onTap: () => _toggleTime(time),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final t in _times.where(
                        (t) => !_quickTimes.any((q) => _minutes(q.$3) == _minutes(t))))
                      InputChip(
                        avatar: const Icon(Icons.access_time, size: 18),
                        label: Text(t.format(context)),
                        onDeleted: () => _toggleTime(t),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: const Text('Custom time'),
                      onPressed: _addCustomTime,
                    ),
                  ],
                ),
              ],
            ),
          ),
          _SummaryCard(
            name: _nameController.text.trim(),
            dose: _doseText,
            icon: _type.icon,
            times: _times.map((t) => t.format(context)).toList(),
            isDaily: _isDaily,
            date: _date,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : const Icon(Icons.check),
            label: Text(_saving ? 'Saving...' : 'Save medicine'),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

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
              const SizedBox(height: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeTile extends StatelessWidget {
  final MedicineType type;
  final bool selected;
  final VoidCallback onTap;
  const _TypeTile({required this.type, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 82,
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? scheme.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(type.icon,
                size: 30, color: selected ? scheme.primary : scheme.onSurfaceVariant),
            const SizedBox(height: 6),
            Text(
              type.label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickTimeTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final String time;
  final bool selected;
  final VoidCallback onTap;

  const _QuickTimeTile({
    required this.label,
    required this.icon,
    required this.time,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, color: selected ? scheme.onPrimary : scheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
                  Text(time, style: TextStyle(color: fg, fontSize: 12)),
                ],
              ),
            ),
            if (selected) Icon(Icons.check_circle, size: 20, color: scheme.onPrimary),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String name;
  final String dose;
  final IconData icon;
  final List<String> times;
  final bool isDaily;
  final DateTime? date;

  const _SummaryCard({
    required this.name,
    required this.dose,
    required this.icon,
    required this.times,
    required this.isDaily,
    required this.date,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final when = times.isEmpty
        ? 'No time selected yet'
        : isDaily
            ? 'Every day at ${times.join(', ')}'
            : date == null
                ? 'At ${times.join(', ')}'
                : '${DateFormat('d MMM').format(date!)} at ${times.join(', ')}';

    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, size: 36, color: scheme.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'Your medicine' : name,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(dose, style: TextStyle(color: scheme.onPrimaryContainer)),
                  const SizedBox(height: 2),
                  Text(
                    when,
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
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
