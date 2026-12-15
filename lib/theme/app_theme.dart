import 'package:flutter/material.dart';

/// Colors with a fixed meaning across the app.
class AppColors {
  AppColors._();

  static const taken = Color(0xFF2E7D32);
  static const due = Color(0xFFEF6C00);
  static const missed = Color(0xFFC62828);
}

/// The part of the day the app is dressed for.
enum DayPhase {
  morning(
    seed: Color(0xFFE8710A),
    gradient: [Color(0xFFE8610A), Color(0xFFF7A93B)],
    deep: Color(0xFFB34A00),
    background: Color(0xFFFFF7EC),
    greeting: 'Good morning',
    emoji: '☀️',
    icon: Icons.wb_twilight,
  ),
  afternoon(
    seed: Color(0xFF0288D1),
    gradient: [Color(0xFF0277BD), Color(0xFF2FB4F0)],
    deep: Color(0xFF01579B),
    background: Color(0xFFF0F8FD),
    greeting: 'Good afternoon',
    emoji: '🌤️',
    icon: Icons.wb_sunny,
  ),
  evening(
    seed: Color(0xFF8E4585),
    gradient: [Color(0xFF5E3A8C), Color(0xFFE5674A)],
    deep: Color(0xFF6A2C70),
    background: Color(0xFF1C1424),
    greeting: 'Good evening',
    emoji: '🌇',
    icon: Icons.wb_twilight,
  ),
  night(
    seed: Color(0xFF5C6BC0),
    gradient: [Color(0xFF121734), Color(0xFF3C4192)],
    deep: Color(0xFF9FA8F5),
    background: Color(0xFF0D1122),
    greeting: 'Good night',
    emoji: '🌙',
    icon: Icons.nights_stay,
  );

  final Color seed;
  final List<Color> gradient;
  final Color deep;
  final Color background;
  final String greeting;
  final String emoji;
  final IconData icon;

  const DayPhase({
    required this.seed,
    required this.gradient,
    required this.deep,
    required this.background,
    required this.greeting,
    required this.emoji,
    required this.icon,
  });

  bool get isDark => this == evening || this == night;

  static DayPhase at(DateTime time) {
    final h = time.hour;
    if (h >= 5 && h < 12) return morning;
    if (h >= 12 && h < 17) return afternoon;
    if (h >= 17 && h < 20) return evening;
    return night;
  }

  LinearGradient get headerGradient => LinearGradient(
        colors: gradient,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
}

/// Gives screens the current phase through the theme.
class PhaseTheme extends ThemeExtension<PhaseTheme> {
  final DayPhase phase;
  const PhaseTheme(this.phase);

  static DayPhase of(BuildContext context) =>
      Theme.of(context).extension<PhaseTheme>()?.phase ?? DayPhase.afternoon;

  @override
  PhaseTheme copyWith({DayPhase? phase}) => PhaseTheme(phase ?? this.phase);

  @override
  PhaseTheme lerp(PhaseTheme? other, double t) => t < 0.5 ? this : other ?? this;
}

extension PhaseContext on BuildContext {
  DayPhase get phase => PhaseTheme.of(this);
  LinearGradient get headerGradient => phase.headerGradient;
}

class AppTheme {
  AppTheme._();

  /// Morning and afternoon are bright, evening and night are dark, whatever
  /// the phone's own setting is, so the app always matches the time of day.
  static ThemeData build(DayPhase phase) {
    final brightness = phase.isDark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: phase.seed,
      brightness: brightness,
    );
    final isDark = brightness == Brightness.dark;
    final radius = BorderRadius.circular(16);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [PhaseTheme(phase)],
      scaffoldBackgroundColor: phase.background,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: isDark ? scheme.surfaceContainerHigh : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? scheme.surfaceContainerHighest
            : scheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      snackBarTheme:
          const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}
