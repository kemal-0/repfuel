import 'package:flutter/material.dart';

final coachMarkRequests = ValueNotifier<int>(0);

class CoachStep {
  const CoachStep(this.key, this.title, this.text);

  final GlobalKey key;
  final String title;
  final String text;
}

class CoachMarks {
  CoachMarks._();

  static OverlayEntry? _entry;

  static void show(BuildContext context, List<CoachStep> steps) {
    dismiss();
    final entry = OverlayEntry(
      builder: (_) => _CoachOverlay(steps: steps, onDone: dismiss),
    );
    _entry = entry;
    Overlay.of(context).insert(entry);
  }

  static void dismiss() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }
}

class _CoachOverlay extends StatefulWidget {
  const _CoachOverlay({required this.steps, required this.onDone});

  final List<CoachStep> steps;
  final VoidCallback onDone;

  @override
  State<_CoachOverlay> createState() => _CoachOverlayState();
}

class _CoachOverlayState extends State<_CoachOverlay> {
  int _index = 0;

  Rect? _target(CoachStep step) {
    final box = step.key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _next() {
    if (_index == widget.steps.length - 1) {
      widget.onDone();
    } else {
      setState(() => _index++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final step = widget.steps[_index];
    final last = _index == widget.steps.length - 1;
    final size = MediaQuery.sizeOf(context);
    final target = _target(step)?.inflate(4);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: CustomPaint(
              painter: _SpotlightPainter(
                target: target,
                scrim: theme.colorScheme.scrim.withValues(alpha: 0.75),
                ring: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: target == null ? 16 : size.height - target.top + 12,
          child: Material(
            color: theme.colorScheme.surface,
            elevation: 3,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(step.title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(step.text, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        '${_index + 1} of ${widget.steps.length}',
                        style: theme.textTheme.labelMedium,
                      ),
                      const Spacer(),
                      if (!last)
                        TextButton(
                          onPressed: widget.onDone,
                          child: const Text('Skip'),
                        ),
                      FilledButton(
                        onPressed: _next,
                        child: Text(last ? 'Done' : 'Next'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({
    required this.target,
    required this.scrim,
    required this.ring,
  });

  final Rect? target;
  final Color scrim;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final hole = target;
    if (hole == null) {
      canvas.drawPath(screen, Paint()..color = scrim);
      return;
    }
    final cutout = RRect.fromRectAndRadius(hole, const Radius.circular(16));
    canvas.drawPath(
      Path.combine(PathOperation.difference, screen, Path()..addRRect(cutout)),
      Paint()..color = scrim,
    );
    canvas.drawRRect(
      cutout,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) =>
      old.target != target || old.scrim != scrim || old.ring != ring;
}
