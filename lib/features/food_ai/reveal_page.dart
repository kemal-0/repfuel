import 'dart:async';
import 'dart:io';

import 'package:custom_tracker/app/brand.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:flutter/material.dart';

class RevealPage extends StatefulWidget {
  const RevealPage({super.key, required this.photos, required this.items});

  final List<File> photos;
  final List<MealDraftItem> items;

  static const perItem = Duration(milliseconds: 1600);

  @override
  State<RevealPage> createState() => _RevealPageState();
}

class _RevealPageState extends State<RevealPage> {
  late final List<MealDraftItem> _boxed = [
    for (final item in widget.items)
      if (item.box != null && item.box!.photo < widget.photos.length) item,
  ];
  late final _infos = [for (final file in widget.photos) _resolve(file)];
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(RevealPage.perItem, (_) => _next());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _next() {
    if (_index + 1 >= _boxed.length) {
      _timer?.cancel();
      if (mounted) Navigator.of(context).pop();
      return;
    }
    setState(() => _index++);
  }

  @override
  Widget build(BuildContext context) {
    if (_boxed.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final brand = Brand.of(context);
    final current = _boxed[_index];
    final photo = current.box!.photo;
    final onPhoto = [
      for (final item in _boxed)
        if (item.box!.photo == photo) item,
    ];

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _next,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                child: Row(
                  children: [
                    for (var i = 0; i < _boxed.length; i++)
                      Expanded(
                        child: Container(
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: i <= _index
                                ? brand.gradient.last
                                : Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Skip',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _PhotoWithPins(
                      key: ValueKey(photo),
                      file: widget.photos[photo],
                      info: _infos[photo],
                      items: onPhoto,
                      active: current,
                      color: brand.gradient.last,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, animation) => SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.4),
                      end: Offset.zero,
                    ).animate(animation),
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Column(
                    key: ValueKey(_index),
                    children: [
                      Text(
                        '${current.category?.emoji ?? '🍽️'}  ${current.name}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '~${current.base.round()} ${current.basis.label}  ·  '
                        '${current.calories.round()} kcal',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoWithPins extends StatefulWidget {
  const _PhotoWithPins({
    super.key,
    required this.file,
    required this.info,
    required this.items,
    required this.active,
    required this.color,
  });

  final File file;
  final Future<ImageInfo> info;
  final List<MealDraftItem> items;
  final MealDraftItem active;
  final Color color;

  @override
  State<_PhotoWithPins> createState() => _PhotoWithPinsState();
}

class _PhotoWithPinsState extends State<_PhotoWithPins>
    with SingleTickerProviderStateMixin {
  static const _move = Duration(milliseconds: 450);

  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ImageInfo>(
      future: widget.info,
      builder: (context, snapshot) {
        final info = snapshot.data;
        if (info == null) return const SizedBox.shrink();
        final ratio = info.image.width / info.image.height;
        return AspectRatio(
          aspectRatio: ratio,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              Offset center(MealDraftItem item) => Offset(
                (item.box!.left + item.box!.width / 2) * size.width,
                (item.box!.top + item.box!.height / 2) * size.height,
              );
              final box = widget.active.box!;
              final target = center(widget.active);
              final spot = Rect.fromCenter(
                center: target,
                width: box.width * size.width,
                height: box.height * size.height,
              );
              return ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Image.file(widget.file, fit: BoxFit.fill),
                    ),
                    Positioned.fill(
                      child: TweenAnimationBuilder<Rect?>(
                        tween: RectTween(end: spot),
                        duration: _move,
                        curve: Curves.easeOutCubic,
                        builder: (context, rect, _) => CustomPaint(
                          painter: _SpotlightPainter(rect ?? spot),
                        ),
                      ),
                    ),
                    for (final item in widget.items)
                      if (item != widget.active)
                        Positioned(
                          left: center(item).dx - 7,
                          top: center(item).dy - 7,
                          child: const _Dot(),
                        ),
                    TweenAnimationBuilder<Offset>(
                      tween: Tween(end: target),
                      duration: _move,
                      curve: Curves.easeOutCubic,
                      builder: (context, point, _) => Positioned(
                        left: point.dx - _Pin.width / 2,
                        top: point.dy - _Pin.height - 4,
                        width: _Pin.width,
                        height: _Pin.height + 44,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              left: _Pin.width / 2 - 40,
                              top: _Pin.height + 4 - 40,
                              width: 80,
                              height: 80,
                              child: AnimatedBuilder(
                                animation: _pulse,
                                builder: (context, _) => CustomPaint(
                                  painter: _PulsePainter(
                                    _pulse.value,
                                    widget.color,
                                  ),
                                ),
                              ),
                            ),
                            _Pin(
                              key: ValueKey(widget.active),
                              emoji: widget.active.category?.emoji ?? '🍽️',
                              color: widget.color,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter(this.spot);

  final Rect spot;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (spot.longestSide / 2).clamp(40.0, size.longestSide) * 1.1;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          colors: [Colors.transparent, Colors.transparent, Color(0xA6000000)],
          stops: [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: spot.center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.spot != spot;
}

class _PulsePainter extends CustomPainter {
  const _PulsePainter(this.t, this.color);

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(
      c,
      6 + 30 * t,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = color.withValues(alpha: (1 - t) * 0.9),
    );
    canvas.drawCircle(c, 6, Paint()..color = Colors.white);
    canvas.drawCircle(c, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.t != t || old.color != color;
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => Container(
    width: 14,
    height: 14,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: 0.85),
      border: Border.all(color: Colors.black26),
      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
    ),
  );
}

class _Pin extends StatelessWidget {
  const _Pin({super.key, required this.emoji, required this.color});

  static const width = 52.0;
  static const height = 64.0;

  final String emoji;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (context, t, child) => Transform.scale(
        scale: t,
        alignment: Alignment.bottomCenter,
        child: child,
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _PinPainter(color),
          child: Align(
            alignment: const Alignment(0, -0.4),
            child: Text(emoji, style: const TextStyle(fontSize: 22)),
          ),
        ),
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  const _PinPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final h = size.height;
    final path = Path()
      ..moveTo(r, h)
      ..cubicTo(r - r * 0.35, h - r * 0.55, 0, r * 1.45, 0, r)
      ..arcToPoint(Offset(size.width, r), radius: Radius.circular(r))
      ..cubicTo(size.width, r * 1.45, r + r * 0.35, h - r * 0.55, r, h)
      ..close();
    canvas.drawShadow(path, Colors.black, 6, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white,
    );
    canvas.drawCircle(Offset(r, r), r - 7, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_PinPainter old) => old.color != color;
}

Future<ImageInfo> _resolve(File file) {
  final completer = Completer<ImageInfo>();
  final stream = FileImage(file).resolve(ImageConfiguration.empty);
  late ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      completer.complete(info);
      stream.removeListener(listener);
    },
    onError: (error, _) {
      completer.completeError(error);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  return completer.future;
}
