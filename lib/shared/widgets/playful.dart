import 'dart:math' as math;

import 'package:custom_tracker/app/brand.dart';
import 'package:flutter/material.dart';

Future<T> atLeast<T>(
  Future<T> future, [
  Duration minimum = const Duration(milliseconds: 450),
]) async {
  final results = await Future.wait<Object?>([
    future,
    Future<void>.delayed(minimum),
  ]);
  return results.first as T;
}

class GradientCard extends StatelessWidget {
  const GradientCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.colors,
    this.radius = 28,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final List<Color>? colors;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final brand = Brand.of(context);
    final colors = this.colors ?? brand.gradient;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: CustomPaint(
          painter: _Sheen(),
          child: Padding(
            padding: padding,
            child: DefaultTextStyle.merge(
              style: TextStyle(color: brand.onGradient),
              child: IconTheme.merge(
                data: IconThemeData(color: brand.onGradient),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Sheen extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.08);
    canvas.drawCircle(
      Offset(size.width * 0.92, size.height * 0.05),
      size.height * 0.75,
      paint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.05, size.height * 1.1),
      size.height * 0.45,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 132,
    this.stroke = 14,
    this.color,
    this.track,
    this.child,
  });

  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Color? track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.isFinite ? value : 0),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, animated, child) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(
            value: animated,
            stroke: stroke,
            color: color ?? Colors.white,
            track: track ?? Colors.white.withValues(alpha: 0.22),
          ),
          child: Center(child: child),
        ),
      ),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.stroke,
    required this.color,
    required this.track,
  });

  final double value;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(arc, 0, math.pi * 2, false, base);
    final sweep = value.clamp(0.0, 1.0) * math.pi * 2;
    if (sweep <= 0) return;
    canvas.drawArc(arc, -math.pi / 2, sweep, false, base..color = color);
    if (value > 1) {
      final over = (value - 1).clamp(0.0, 1.0) * math.pi * 2;
      canvas.drawArc(
        arc.deflate(stroke * 0.9),
        -math.pi / 2,
        over,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 0.35
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.7),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    this.style,
    this.suffix = '',
    this.duration = const Duration(milliseconds: 800),
  });

  final num value;
  final TextStyle? style;
  final String suffix;
  final Duration duration;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.toDouble()),
    duration: duration,
    curve: Curves.easeOutCubic,
    builder: (context, animated, _) =>
        Text('${animated.round()}$suffix', style: style),
  );
}

class MacroBar extends StatelessWidget {
  const MacroBar({
    super.key,
    required this.label,
    required this.grams,
    required this.color,
    this.target,
    this.onDark = false,
  });

  final String label;
  final double grams;
  final Color color;
  final int? target;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = onDark ? Colors.white : theme.colorScheme.onSurface;
    final hasTarget = target != null && target! > 0;
    final fraction = hasTarget ? grams / target! : (grams > 0 ? 1.0 : 0.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: text.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          hasTarget ? '${grams.round()} / $target g' : '${grams.round()} g',
          style: theme.textTheme.titleSmall?.copyWith(
            color: text,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 7,
              color: color,
              backgroundColor: onDark
                  ? Colors.white.withValues(alpha: 0.22)
                  : color.withValues(alpha: 0.16),
            ),
          ),
        ),
      ],
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key, this.color, this.icon});

  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = this.color ?? theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class EmojiBadge extends StatelessWidget {
  const EmojiBadge(this.emoji, {super.key, this.size = 40, this.color});

  final String emoji;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Text(emoji, style: TextStyle(fontSize: size * 0.52)),
    );
  }
}

void showCelebration(BuildContext context, {String? message}) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Confetti(
      colors: [
        ...Brand.of(context).gradient,
        Brand.of(context).carbs,
        Brand.of(context).fat,
      ],
      message: message,
      onDone: () => entry.remove(),
    ),
  );
  overlay.insert(entry);
}

class _Confetti extends StatefulWidget {
  const _Confetti({required this.colors, required this.onDone, this.message});

  final List<Color> colors;
  final VoidCallback onDone;
  final String? message;

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..forward().whenComplete(widget.onDone);

  late final _pieces = List.generate(70, (i) {
    final random = math.Random(i * 7919);
    return _Piece(
      angle: -math.pi / 2 + (random.nextDouble() - 0.5) * math.pi * 0.9,
      speed: 0.55 + random.nextDouble() * 0.7,
      spin: (random.nextDouble() - 0.5) * 12,
      color: widget.colors[i % widget.colors.length],
      size: 6 + random.nextDouble() * 6,
    );
  });

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _ConfettiPainter(_pieces, t)),
              ),
              if (widget.message != null)
                Align(
                  alignment: const Alignment(0, -0.2),
                  child: Opacity(
                    opacity:
                        (t < 0.15
                                ? t / 0.15
                                : t > 0.8
                                ? (1 - t) / 0.2
                                : 1.0)
                            .clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale:
                          0.8 +
                          0.2 *
                              Curves.elasticOut.transform(
                                (t * 3).clamp(0.0, 1.0),
                              ),
                      child: Material(
                        color: theme.colorScheme.surface,
                        elevation: 8,
                        borderRadius: BorderRadius.circular(24),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 14,
                          ),
                          child: Text(
                            widget.message!,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Piece {
  const _Piece({
    required this.angle,
    required this.speed,
    required this.spin,
    required this.color,
    required this.size,
  });

  final double angle;
  final double speed;
  final double spin;
  final Color color;
  final double size;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t);

  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height * 0.42);
    final reach = size.height * 0.55;
    for (final piece in pieces) {
      final distance = piece.speed * reach * Curves.easeOut.transform(t);
      final gravity = size.height * 0.5 * t * t;
      final position =
          origin +
          Offset(math.cos(piece.angle), math.sin(piece.angle)) * distance +
          Offset(0, gravity);
      final paint = Paint()
        ..color = piece.color.withValues(alpha: (1 - t).clamp(0.0, 1.0));
      canvas
        ..save()
        ..translate(position.dx, position.dy)
        ..rotate(piece.spin * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: piece.size,
            height: piece.size * 0.55,
          ),
          const Radius.circular(2),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
