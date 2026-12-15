import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Animated sky behind the home header, like a weather app.
///
/// Each part of the day plays its own opening scene when the app is opened:
/// the sun rises in the morning, blazes overhead in the afternoon, sinks
/// behind the hills in the evening, and the moon and stars come out at night.
class SkyScene extends StatefulWidget {
  final DayPhase phase;
  const SkyScene({super.key, required this.phase});

  @override
  State<SkyScene> createState() => _SkySceneState();
}

class _SkySceneState extends State<SkyScene>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: _introDuration(widget.phase));
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: const Duration(seconds: 60));

  bool _reduceMotion = false;
  bool _started = false;

  // Debug builds only: long-press the sky to preview the other scenes.
  DayPhase? _preview;
  DayPhase get _phase => _preview ?? widget.phase;

  static Duration _introDuration(DayPhase phase) => switch (phase) {
        DayPhase.morning => const Duration(milliseconds: 4500),
        DayPhase.afternoon => const Duration(milliseconds: 2500),
        DayPhase.evening => const Duration(milliseconds: 5500),
        DayPhase.night => const Duration(milliseconds: 3500),
      };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _loop.stop();
      _intro.value = 1;
      return;
    }
    if (!_loop.isAnimating) _loop.repeat();
    if (!_started) {
      _started = true;
      _playIntro();
    }
  }

  @override
  void didUpdateWidget(SkyScene old) {
    super.didUpdateWidget(old);
    if (old.phase != widget.phase) {
      _preview = null;
      _playIntro();
    }
  }

  // Hot reload keeps this state, so start the scene again.
  @override
  void reassemble() {
    super.reassemble();
    if (!_loop.isAnimating && !_reduceMotion) _loop.repeat();
    _playIntro();
  }

  // Coming back to the app replays the scene.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _playIntro();
  }

  void _cyclePreview() {
    final all = DayPhase.values;
    setState(() => _preview = all[(all.indexOf(_phase) + 1) % all.length]);
    _playIntro();
  }

  void _playIntro() {
    _intro.duration = _introDuration(_phase);
    if (_reduceMotion) {
      _intro.value = 1;
    } else {
      _intro.forward(from: 0);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = RepaintBoundary(
      child: CustomPaint(
        painter: _SkyPainter(phase: _phase, intro: _intro, loop: _loop),
        size: Size.infinite,
      ),
    );
    if (!kDebugMode) return scene;
    return GestureDetector(onLongPress: _cyclePreview, child: scene);
  }
}

class _Star {
  final double x, y, size, phase, delay;
  final int speed;
  const _Star(this.x, this.y, this.size, this.phase, this.delay, this.speed);
}

class _SkyPainter extends CustomPainter {
  final DayPhase phase;
  final Animation<double> intro;
  final Animation<double> loop;

  _SkyPainter({required this.phase, required this.intro, required this.loop})
      : super(repaint: Listenable.merge([intro, loop]));

  static final _stars = () {
    final random = math.Random(7);
    return List.generate(
      40,
      (_) => _Star(
        random.nextDouble(),
        random.nextDouble() * 0.75,
        0.7 + random.nextDouble() * 1.5,
        random.nextDouble(),
        random.nextDouble() * 0.7,
        8 + random.nextInt(18),
      ),
    );
  }();

  static Curve _curve(DayPhase phase) => switch (phase) {
        DayPhase.morning => Curves.easeOutCubic,
        DayPhase.afternoon => Curves.easeOutBack,
        DayPhase.evening => Curves.easeInOutSine,
        DayPhase.night => Curves.easeOutCubic,
      };

  @override
  void paint(Canvas canvas, Size size) {
    final i = _curve(phase).transform(intro.value);
    final t = loop.value;

    switch (phase) {
      case DayPhase.morning:
        _morning(canvas, size, i, t);
      case DayPhase.afternoon:
        _afternoon(canvas, size, i, t);
      case DayPhase.evening:
        _evening(canvas, size, i, t);
      case DayPhase.night:
        _night(canvas, size, i, t);
    }
    _textScrim(canvas, size);
  }

  // ------------------------------------------------------------- the scenes

  /// Dawn turns into a golden morning while the sun climbs over the hills.
  void _morning(Canvas canvas, Size size, double i, double t) {
    final w = size.width, h = size.height;

    _sky(
      canvas,
      size,
      _lerpColors(
        const [Color(0xFF2E2F66), Color(0xFF8C5A8E), Color(0xFFF29468)],
        const [Color(0xFFEE6A35), Color(0xFFF6A043), Color(0xFFFFD584)],
        i,
      ),
    );
    _starField(canvas, size, t, (1 - i * 1.6).clamp(0.0, 1.0));

    final sun = Offset.lerp(
      Offset(w * 0.70, h * 0.86 + 34),
      Offset(w * 0.66, h * 0.40),
      i,
    )!;
    _godRays(canvas, size, sun, const Color(0xFFFFE2A8), 0.16 * i, t);
    _sun(
      canvas,
      sun,
      26,
      core: Color.lerp(const Color(0xFFFF7A3A), const Color(0xFFFFE08A), i)!,
      glow: const Color(0xFFFFC46B),
      glowSize: 3.0 + 0.6 * i,
      rayAmount: i,
      t: t,
    );
    _horizonGlow(canvas, size, sun.dx, const Color(0xFFFFD08A), 0.35 * i);

    _clouds(canvas, size, t, const Color(0xFFFFE9D2), 0.35, slideIn: i);
    _hills(canvas, size, const Color(0xFFD06C47), const Color(0xFFA64A3B));
    _birds(canvas, size, t,
        color: const Color(0xFF5A2A2A), alpha: 0.75 * i, toRight: true);
  }

  /// Clear blue sky with the sun high overhead.
  void _afternoon(Canvas canvas, Size size, double i, double t) {
    final w = size.width, h = size.height;

    _sky(canvas, size,
        const [Color(0xFF0A6CB5), Color(0xFF2898DE), Color(0xFF86D0F4)]);

    final sun = Offset(w * 0.60, h * 0.20);
    final grow = i.clamp(0.0, 1.2);
    _godRays(canvas, size, sun, Colors.white, 0.10 * grow, t, down: true);
    _sun(
      canvas,
      sun,
      24 * (0.6 + 0.4 * grow),
      core: const Color(0xFFFFF4B8),
      glow: const Color(0xFFFFF7D6),
      glowSize: 3.6 * grow,
      rayAmount: grow,
      rayLength: 22,
      rayCount: 16,
      t: t,
    );
    _lensFlare(canvas, size, sun, 0.14 * i.clamp(0.0, 1.0));

    _clouds(canvas, size, t, Colors.white, 0.45, slideIn: i.clamp(0.0, 1.0));
    _hills(canvas, size, const Color(0xFF2E8F98), const Color(0xFF1D6B74));
  }

  /// The sun slowly sinks behind the hills and the sky turns purple.
  void _evening(Canvas canvas, Size size, double i, double t) {
    final w = size.width, h = size.height;

    _sky(
      canvas,
      size,
      _lerpColors(
        const [Color(0xFF5E4A9C), Color(0xFFE0705A), Color(0xFFF7A54B)],
        const [Color(0xFF34295F), Color(0xFFAE4672), Color(0xFFF2844A)],
        i,
      ),
    );
    _starField(canvas, size, t, 0.7 * i, maxY: 0.45);

    final horizon = h * 0.80;
    final sun = Offset.lerp(
      Offset(w * 0.64, h * 0.38),
      Offset(w * 0.64, horizon + 6),
      i,
    )!;
    _horizonGlow(canvas, size, sun.dx, const Color(0xFFFF7A45), 0.25 + 0.4 * i);
    _sun(
      canvas,
      sun,
      26 + 6 * i,
      core: Color.lerp(const Color(0xFFFFB24F), const Color(0xFFFF6A3D), i)!,
      glow: const Color(0xFFFF8A4C),
      glowSize: 3.4,
      t: t,
    );

    _clouds(canvas, size, t, const Color(0xFFFFB3A0), 0.25);
    _hills(canvas, size, const Color(0xFF6B3566), const Color(0xFF3E1E49));
    _birds(canvas, size, t,
        color: const Color(0xFF2A1430), alpha: 0.8, toRight: false);
  }

  /// The moon rises and the stars come out one by one.
  void _night(Canvas canvas, Size size, double i, double t) {
    final w = size.width, h = size.height;

    _sky(
      canvas,
      size,
      _lerpColors(
        const [Color(0xFF2A2F6B), Color(0xFF4A3F7A), Color(0xFF5E4C82)],
        const [Color(0xFF090E2B), Color(0xFF151F4A), Color(0xFF283270)],
        i,
      ),
    );
    _starField(canvas, size, t, 1, reveal: i);
    _shootingStar(canvas, size, t);

    final moon = Offset.lerp(
      Offset(w * 0.72, h + 30),
      Offset(w * 0.72, h * 0.32),
      i,
    )!;
    _moon(canvas, moon + Offset(0, math.sin(t * math.pi * 2 * 4) * 2));

    _hills(canvas, size, const Color(0xFF1B2452), const Color(0xFF0F153A));
    _fireflies(canvas, size, t, i);
  }

  // ------------------------------------------------------------ the pieces

  void _sky(Canvas canvas, Size size, List<Color> colors) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
  }

  static List<Color> _lerpColors(List<Color> a, List<Color> b, double t) => [
        for (var k = 0; k < a.length; k++) Color.lerp(a[k], b[k], t)!,
      ];

  void _sun(
    Canvas canvas,
    Offset center,
    double r, {
    required Color core,
    required Color glow,
    required double t,
    double glowSize = 3.2,
    double rayAmount = 0,
    double rayLength = 14,
    int rayCount = 12,
  }) {
    final pulse = 0.5 + 0.5 * math.sin(t * math.pi * 2 * 8);

    if (glowSize > 0) {
      final glowR = r * (glowSize + 0.3 * pulse);
      canvas.drawCircle(
        center,
        glowR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              glow.withValues(alpha: 0.65),
              glow.withValues(alpha: 0.18),
              glow.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(Rect.fromCircle(center: center, radius: glowR)),
      );
    }

    if (rayAmount > 0) {
      final rays = Paint()
        ..color = glow.withValues(alpha: 0.45 * rayAmount.clamp(0.0, 1.0))
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      for (var k = 0; k < rayCount; k++) {
        final angle = t * math.pi * 2 + k * math.pi * 2 / rayCount;
        final dir = Offset(math.cos(angle), math.sin(angle));
        final inner = r + 8;
        final outer =
            r + 8 + (rayLength + (k.isEven ? 6 : 0) + 3 * pulse) * rayAmount;
        canvas.drawLine(center + dir * inner, center + dir * outer, rays);
      }
    }

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.3),
          colors: [Color.lerp(core, Colors.white, 0.6)!, core],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
  }

  /// Soft beams of light fanning out from the sun.
  void _godRays(Canvas canvas, Size size, Offset from, Color color,
      double alpha, double t,
      {bool down = false}) {
    if (alpha <= 0) return;
    final length = size.width * 1.1;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: from, radius: length));

    const beams = 7;
    final sway = math.sin(t * math.pi * 2) * 0.06;
    final base = down ? math.pi / 2 : math.pi * 0.85;
    for (var k = 0; k < beams; k++) {
      final angle = base + sway + (k - beams / 2) * 0.28;
      const spread = 0.05;
      final a = from +
          Offset(math.cos(angle - spread), math.sin(angle - spread)) * length;
      final b = from +
          Offset(math.cos(angle + spread), math.sin(angle + spread)) * length;
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..lineTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..close(),
        paint,
      );
    }
  }

  void _horizonGlow(
      Canvas canvas, Size size, double x, Color color, double alpha) {
    if (alpha <= 0) return;
    final center = Offset(x, size.height * 0.82);
    final rect = Rect.fromCenter(
        center: center, width: size.width * 1.4, height: size.height * 0.6);
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
        ).createShader(rect),
    );
  }

  void _lensFlare(Canvas canvas, Size size, Offset sun, double alpha) {
    if (alpha <= 0) return;
    final target = Offset(size.width * 0.15, size.height * 0.95);
    const spots = [(0.35, 10.0), (0.55, 18.0), (0.75, 7.0), (0.9, 26.0)];
    for (final (at, r) in spots) {
      canvas.drawCircle(
        Offset.lerp(sun, target, at)!,
        r,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }
  }

  void _hills(Canvas canvas, Size size, Color back, Color front) {
    final w = size.width, h = size.height;

    Path hill(double base, double a1, double f1, double p1, double a2,
        double f2, double p2) {
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w; x += 4) {
        final u = x / w * math.pi * 2;
        path.lineTo(
            x,
            h * base +
                math.sin(u * f1 + p1) * h * a1 +
                math.sin(u * f2 + p2) * h * a2);
      }
      return path
        ..lineTo(w, h)
        ..close();
    }

    canvas.drawPath(
        hill(0.80, 0.035, 1.1, 0.6, 0.015, 2.7, 0), Paint()..color = back);
    canvas.drawPath(
        hill(0.90, 0.03, 0.8, 2.2, 0.012, 3.3, 1), Paint()..color = front);
  }

  void _clouds(Canvas canvas, Size size, double t, Color color, double alpha,
      {double slideIn = 1}) {
    const clouds = [
      (0.0, 0.24, 1.0, 1.0),
      (0.45, 0.52, 0.7, 1.6),
      (0.75, 0.66, 0.85, 1.3),
    ];
    for (final (offset, y, scale, speed) in clouds) {
      final width = 90 * scale;
      final travel = size.width + width * 2;
      final x = ((offset + t * speed) % 1) * travel - width;
      // Clouds glide in from the left while the scene opens.
      final enter = (1 - slideIn) * -size.width * 0.5;
      _cloud(canvas, Offset(x + enter, size.height * y), scale,
          color.withValues(alpha: alpha * slideIn.clamp(0.0, 1.0)));
    }
  }

  void _cloud(Canvas canvas, Offset o, double s, Color color) {
    final paint = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(o.dx, o.dy, 78 * s, 20 * s),
        Radius.circular(10 * s),
      ),
      paint,
    );
    canvas.drawCircle(o + Offset(22 * s, 4 * s), 14 * s, paint);
    canvas.drawCircle(o + Offset(44 * s, -1 * s), 19 * s, paint);
    canvas.drawCircle(o + Offset(62 * s, 6 * s), 11 * s, paint);
  }

  void _birds(Canvas canvas, Size size, double t,
      {required Color color, required double alpha, required bool toRight}) {
    if (alpha <= 0) return;
    final paint = Paint()
      ..color = color.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    const flock = [(0.0, 0.30, 1.0), (0.05, 0.22, 0.8), (0.09, 0.36, 0.7)];
    final pass = (t * 3) % 1; // one crossing every 20 seconds
    for (final (lag, y, s) in flock) {
      final p = pass - lag;
      if (p < 0) continue;
      final travel = size.width + 60;
      final x = toRight ? p * travel - 30 : size.width + 30 - p * travel;
      final cy = size.height * y + math.sin(p * math.pi * 4) * 4;
      final flap = math.sin(t * math.pi * 2 * 90 + lag * 20);
      final wing = -4 * s * flap;

      canvas.drawPath(
        Path()
          ..moveTo(x - 9 * s, cy + wing)
          ..quadraticBezierTo(x - 4 * s, cy - 4 * s, x, cy)
          ..quadraticBezierTo(x + 4 * s, cy - 4 * s, x + 9 * s, cy + wing),
        paint,
      );
    }
  }

  void _starField(Canvas canvas, Size size, double t, double alpha,
      {double maxY = 1, double reveal = 1}) {
    if (alpha <= 0) return;
    for (final star in _stars) {
      if (star.y > maxY) continue;
      // During the night intro the stars appear one after another.
      final shown = ((reveal * 1.4 - star.delay) / 0.3).clamp(0.0, 1.0);
      if (shown <= 0) continue;

      final twinkle =
          0.5 + 0.5 * math.sin((t * star.speed + star.phase) * math.pi * 2);
      final a = (0.25 + 0.75 * twinkle) * alpha * shown;
      final center = Offset(star.x * size.width, star.y * size.height);
      final r = star.size * (0.7 + 0.5 * twinkle);

      canvas.drawCircle(center, r * 2.6,
          Paint()..color = Colors.white.withValues(alpha: 0.12 * a));
      canvas.drawCircle(
          center, r, Paint()..color = Colors.white.withValues(alpha: a));

      // The brightest stars get a little sparkle cross.
      if (star.size > 1.9 && twinkle > 0.7) {
        final cross = Paint()
          ..color = Colors.white.withValues(alpha: a * 0.6)
          ..strokeWidth = 0.8;
        final len = r * 3.5 * twinkle;
        canvas.drawLine(
            center - Offset(len, 0), center + Offset(len, 0), cross);
        canvas.drawLine(
            center - Offset(0, len), center + Offset(0, len), cross);
      }
    }
  }

  void _shootingStar(Canvas canvas, Size size, double t) {
    final cycle = (t * 4) % 1; // every 15 seconds
    const active = 0.1;
    if (cycle > active) return;
    final q = cycle / active;

    final start = Offset(size.width * 0.12, size.height * 0.10);
    final end = Offset(size.width * 0.55, size.height * 0.40);
    final head = Offset.lerp(start, end, q)!;
    final dir = (end - start) / (end - start).distance;
    final tail = head - dir * 70;
    final alpha = math.sin(q * math.pi);

    canvas.drawLine(
      tail,
      head,
      Paint()
        ..shader = LinearGradient(colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: alpha),
        ]).createShader(Rect.fromPoints(tail, head))
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
        head, 2, Paint()..color = Colors.white.withValues(alpha: alpha));
  }

  void _moon(Canvas canvas, Offset c) {
    const radius = 22.0;
    const color = Color(0xFFFFF4C9);

    canvas.drawCircle(
      c,
      radius * 3,
      Paint()
        ..shader = RadialGradient(colors: [
          color.withValues(alpha: 0.30),
          color.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: c, radius: radius * 3)),
    );

    final crescent = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: c, radius: radius)),
      Path()
        ..addOval(Rect.fromCircle(
            center: c + const Offset(10, -6), radius: radius * 0.86)),
    );
    canvas.drawPath(
      crescent,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.5, 0.2),
          colors: [Colors.white, color],
        ).createShader(Rect.fromCircle(center: c, radius: radius)),
    );
  }

  /// A few glowing dots floating over the hills at night.
  void _fireflies(Canvas canvas, Size size, double t, double alpha) {
    const flies = [
      (0.12, 0.84, 0.0),
      (0.30, 0.90, 0.3),
      (0.48, 0.86, 0.6),
      (0.86, 0.92, 0.8)
    ];
    for (final (x, y, p) in flies) {
      final u = (t * 6 + p) * math.pi * 2;
      final center = Offset(
        size.width * x + math.sin(u) * 10,
        size.height * y + math.cos(u * 1.3) * 5,
      );
      final glow = (0.5 + 0.5 * math.sin(u * 2)) * alpha;
      canvas.drawCircle(
          center,
          6,
          Paint()
            ..color = const Color(0xFFFFF07A).withValues(alpha: 0.18 * glow));
      canvas.drawCircle(center, 1.6,
          Paint()..color = const Color(0xFFFFF07A).withValues(alpha: glow));
    }
  }

  /// Darkens the left side a little so the white header text stays readable.
  void _textScrim(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.black.withValues(alpha: 0.18),
            Colors.black.withValues(alpha: 0),
          ],
          stops: const [0, 0.65],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.phase != phase;
}
