import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// A burst of confetti that falls once over whatever it is stacked on.
class Confetti extends StatefulWidget {
  const Confetti({super.key});

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _Piece {
  _Piece(Random r)
    : x = r.nextDouble(),
      vx = (r.nextDouble() - 0.5) * 0.5,
      vy = -(0.5 + r.nextDouble() * 0.9),
      spin = (r.nextDouble() - 0.5) * 14,
      size = 6 + r.nextDouble() * 7,
      delay = r.nextDouble() * 0.25,
      color = _colors[r.nextInt(_colors.length)];

  static const _colors = [
    Color(0xFFFFC107),
    Color(0xFFEF5350),
    Color(0xFF42A5F5),
    Color(0xFF66BB6A),
    Color(0xFFAB47BC),
    Color(0xFFFFFFFF),
  ];

  final double x, vx, vy, spin, size, delay;
  final Color color;
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..forward();
  final List<_Piece> _pieces = () {
    final r = Random();
    return List.generate(140, (_) => _Piece(r));
  }();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _ConfettiPainter(_pieces, _controller), size: Size.infinite),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.progress) : super(repaint: progress);

  final List<_Piece> pieces;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in pieces) {
      // Seconds since this piece launched from the bottom edge.
      final t = (progress.value - p.delay) * 3.2;
      if (t <= 0) continue;
      final x = (p.x + p.vx * t) * size.width;
      final y = size.height * (1 + p.vy * t + 0.42 * t * t);
      if (y > size.height + 20) continue;
      paint.color = p.color.withValues(alpha: (1.4 - progress.value * 1.4).clamp(0, 1));
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.spin * t)
        ..drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5), paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.pieces != pieces;
}

/// A whole number that rolls from [from] to [value].
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, this.from, this.style, this.signed = false});

  final int value;
  final int? from;
  final TextStyle? style;

  /// Show a leading plus sign on positive numbers.
  final bool signed;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: (from ?? value).toDouble(), end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final n = v.round();
        return Text('${signed && n > 0 ? '+' : ''}$n', style: style);
      },
    );
  }
}

/// Three dots that bounce in turn while someone is thinking.
class ThinkingDots extends StatefulWidget {
  const ThinkingDots({super.key, this.color});

  final Color? color;

  @override
  State<ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<ThinkingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Transform.translate(
              offset: Offset(0, -4 * max(0, sin((_controller.value - i * 0.18) * 2 * pi))),
              child: Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
        ],
      ),
    );
  }
}

/// Gently grows and shrinks its child to draw the eye.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child});

  final Widget child;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(
        begin: 1.0,
        end: 1.05,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}

/// Pops its child in with a little overshoot.
class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: child,
    );
  }
}

/// The app's backdrop: a soft wash of the theme colours.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(c.primary.withValues(alpha: 0.16), c.surface),
            c.surface,
            Color.alphaBlend(c.tertiary.withValues(alpha: 0.12), c.surface),
          ],
        ),
      ),
      child: child,
    );
  }
}

/// A rounded panel filled with the app's signature gradient.
class GlowCard extends StatelessWidget {
  const GlowCard({super.key, required this.child, this.colors, this.padding});

  final Widget child;
  final List<Color>? colors;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = this.colors ?? const [Color(0xFF2E6B3A), Color(0xFF1B4B5A)];
    return Container(
      padding: padding ?? const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.45),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _Spark {
  _Spark(Random r)
    : angle = r.nextDouble() * 2 * pi,
      speed = 2 + r.nextDouble() * 5,
      length = 0.15 + r.nextDouble() * 0.45,
      width = 1.5 + r.nextDouble() * 3,
      color = _colors[r.nextInt(_colors.length)];

  static const _colors = [
    Color(0xFFFFE082),
    Color(0xFFFFC107),
    Color(0xFFFF7043),
    Color(0xFFFF3D00),
    Color(0xFFFFFFFF),
  ];

  /// Direction of flight, and distance covered in board squares.
  final double angle, speed;

  /// Streak length in squares, and stroke width in pixels.
  final double length, width;
  final Color color;
}

/// Paints the blast for a captured queen: a flash over the whole board, a
/// fireball, three shockwave rings and a spray of sparks.
class QueenBlastPainter extends CustomPainter {
  QueenBlastPainter({required this.progress, required this.center, required this.squareSize})
    : super(repaint: progress);

  final Animation<double> progress;

  /// Middle of the capture square, in board coordinates.
  final Offset center;
  final double squareSize;

  static final List<_Spark> _sparks = () {
    final r = Random(11);
    return List.generate(90, (_) => _Spark(r));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) return;
    final sq = squareSize;

    if (t < 0.18) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = Colors.white.withValues(alpha: 0.75 * (1 - t / 0.18)),
      );
    }

    if (t < 0.55) {
      final grow = Curves.easeOutCubic.transform(t / 0.55);
      final radius = sq * (0.5 + 2.6 * grow);
      final fade = 1 - t / 0.55;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: fade),
              const Color(0xFFFFD54F).withValues(alpha: 0.9 * fade),
              const Color(0xFFFF5722).withValues(alpha: 0.6 * fade),
              const Color(0x00FF5722),
            ],
            stops: const [0, 0.3, 0.65, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    for (var i = 0; i < 3; i++) {
      final rt = (t - i * 0.12) / 0.7;
      if (rt <= 0 || rt >= 1) continue;
      canvas.drawCircle(
        center,
        sq * 5 * Curves.easeOutCubic.transform(rt),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = sq * 0.22 * (1 - rt) + 1
          ..color = Color.lerp(
            const Color(0xFFFFF59D),
            const Color(0xFFFF6D00),
            rt,
          )!.withValues(alpha: 1 - rt),
      );
    }

    final fly = Curves.easeOutQuart.transform(t);
    final spark = Paint()..strokeCap = StrokeCap.round;
    for (final s in _sparks) {
      final dir = Offset(cos(s.angle), sin(s.angle));
      // Sparks shoot out, then sag under gravity.
      final head = center + dir * (s.speed * sq * fly) + Offset(0, 1.8 * sq * t * t);
      spark
        ..color = s.color.withValues(alpha: (1 - t * t).clamp(0, 1))
        ..strokeWidth = s.width * (1 - t * 0.6);
      canvas.drawLine(head - dir * (s.length * sq * (1 - t)), head, spark);
    }
  }

  @override
  bool shouldRepaint(QueenBlastPainter old) => old.center != center || old.squareSize != squareSize;
}

/// How far the board is knocked sideways [t] of the way through a queen blast.
Offset blastShake(double t) {
  if (t <= 0 || t >= 0.5) return Offset.zero;
  final strength = 10 * pow(1 - t / 0.5, 2);
  return Offset(sin(t * 95) * strength, cos(t * 71) * strength * 0.7);
}

/// The words that slam in over the board when a queen falls.
class BlastCaption extends StatelessWidget {
  const BlastCaption({super.key, required this.progress});

  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final t = progress.value;
        if (t <= 0.08 || t >= 1) return const SizedBox.shrink();
        final scale = 0.4 + 0.6 * Curves.elasticOut.transform(((t - 0.08) / 0.5).clamp(0, 1));
        final opacity = t < 0.75 ? 1.0 : (1 - (t - 0.75) / 0.25).clamp(0.0, 1.0);
        return Opacity(
          opacity: opacity,
          child: Transform.scale(
            scale: scale,
            child: const Text(
              'QUEEN DOWN!',
              style: TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                letterSpacing: 1.5,
                color: Color(0xFFFFE082),
                shadows: [
                  Shadow(color: Color(0xFFBF360C), blurRadius: 0, offset: Offset(3, 3)),
                  Shadow(color: Color(0xCC000000), blurRadius: 18),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
