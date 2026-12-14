import 'package:flutter/material.dart';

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
    MedicineType('capsule', 'Capsule', Icons.medication_liquid_outlined,
        'capsule', 'capsules'),
    MedicineType('syrup', 'Syrup', Icons.local_drink_outlined, 'ml', 'ml',
        step: 5, initialAmount: 5),
    MedicineType('injection', 'Injection', Icons.vaccines_outlined, 'injection',
        'injections'),
    MedicineType('drops', 'Drops', Icons.water_drop_outlined, 'drop', 'drops'),
  ];

  static IconData iconFor(String? id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first).icon;
}
