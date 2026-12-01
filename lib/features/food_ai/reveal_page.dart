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
                    child: _PhotoWithBoxes(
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

class _PhotoWithBoxes extends StatelessWidget {
  const _PhotoWithBoxes({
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
  Widget build(BuildContext context) {
    return FutureBuilder<ImageInfo>(
      future: info,
      builder: (context, snapshot) {
        final info = snapshot.data;
        if (info == null) return const SizedBox.shrink();
        final ratio = info.image.width / info.image.height;
        return AspectRatio(
          aspectRatio: ratio,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              return Stack(
                children: [
                  Positioned.fill(child: Image.file(file, fit: BoxFit.fill)),
                  for (final item in items)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 300),
                      left: item.box!.left * w,
                      top: item.box!.top * h,
                      width: item.box!.width * w,
                      height: item.box!.height * h,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: item == active ? color : Colors.white38,
                            width: item == active ? 3 : 1.5,
                          ),
                          color: item == active
                              ? color.withValues(alpha: 0.12)
                              : Colors.transparent,
                        ),
                        child: item == active
                            ? Align(
                                alignment: Alignment.topLeft,
                                child: Container(
                                  margin: const EdgeInsets.all(4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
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
