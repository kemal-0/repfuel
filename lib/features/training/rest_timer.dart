import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

int restRemaining(DateTime end, DateTime now) {
  final millis = end.difference(now).inMilliseconds;
  return millis <= 0 ? 0 : (millis / 1000).ceil();
}

int restLimit(int base) {
  final limit = (base * 0.2 / 5).round() * 5;
  return limit < 5 ? 5 : limit;
}

int restStep(int limit) => limit >= 30 ? 15 : 5;

class RestTimer extends ChangeNotifier {
  RestTimer({this.onSchedule, this.onCancel, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final void Function(DateTime end)? onSchedule;
  final void Function()? onCancel;
  final DateTime Function() _clock;

  DateTime? _end;
  DateTime? _shortest;
  DateTime? _longest;
  int _step = 5;

  DateTime? get end => _end;
  bool get running => _end != null;
  int get step => _step;

  int get remaining => _end == null ? 0 : restRemaining(_end!, _clock());

  bool get canShorten =>
      _end != null &&
      _end!.isAfter(_shortest!) &&
      _shortest!.isAfter(_clock());

  bool get canExtend => _end != null && _end!.isBefore(_longest!);

  void start(int seconds) {
    final limit = restLimit(seconds);
    final end = _clock().add(Duration(seconds: seconds));
    _end = end;
    _shortest = end.subtract(Duration(seconds: limit));
    _longest = end.add(Duration(seconds: limit));
    _step = restStep(limit);
    onSchedule?.call(end);
    notifyListeners();
  }

  void adjust(int seconds) {
    if (_end == null || !(seconds < 0 ? canShorten : canExtend)) return;
    var next = _end!.add(Duration(seconds: seconds));
    if (next.isBefore(_shortest!)) next = _shortest!;
    if (next.isAfter(_longest!)) next = _longest!;
    _end = next;
    onSchedule?.call(next);
    notifyListeners();
  }

  void skip() {
    if (_end == null) return;
    _end = null;
    onCancel?.call();
    notifyListeners();
  }

  void finishIfDue() {
    if (_end != null && remaining == 0) {
      _end = null;
      notifyListeners();
    }
  }
}

class RestView extends StatefulWidget {
  const RestView({super.key, required this.timer, required this.next});

  final RestTimer timer;
  final String next;

  @override
  State<RestView> createState() => _RestViewState();
}

class _RestViewState extends State<RestView> with WidgetsBindingObserver {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.timer.addListener(_onChange);
    _ticker = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _tick(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.timer.removeListener(_onChange);
    _ticker.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  void _tick() {
    if (!mounted) return;
    final wasRunning = widget.timer.running;
    widget.timer.finishIfDue();
    if (wasRunning && !widget.timer.running) HapticFeedback.heavyImpact();
    if (mounted) setState(() {});
  }

  static String _clock(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timer = widget.timer;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Rest', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              _clock(timer.remaining),
              style: theme.textTheme.displayLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: timer.canShorten
                      ? () => timer.adjust(-timer.step)
                      : null,
                  child: Text('-${timer.step} s'),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: timer.canExtend
                      ? () => timer.adjust(timer.step)
                      : null,
                  child: Text('+${timer.step} s'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: timer.skip, child: const Text('Skip rest')),
            const SizedBox(height: 24),
            Text('Next', style: theme.textTheme.bodySmall),
            Text(
              widget.next,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}
