import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

int restRemaining(DateTime end, DateTime now) {
  final millis = end.difference(now).inMilliseconds;
  return millis <= 0 ? 0 : (millis / 1000).ceil();
}

class RestTimer extends ChangeNotifier {
  RestTimer({this.onSchedule, this.onCancel, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final void Function(DateTime end)? onSchedule;
  final void Function()? onCancel;
  final DateTime Function() _clock;

  DateTime? _begin;
  DateTime? _end;
  int _rested = 0;

  DateTime? get end => _end;
  bool get running => _end != null;
  int get totalRested => _rested;

  int get remaining => _end == null ? 0 : restRemaining(_end!, _clock());

  void start(int seconds) {
    _begin = _clock();
    final end = _begin!.add(Duration(seconds: seconds));
    _end = end;
    onSchedule?.call(end);
    notifyListeners();
  }

  void _stop() {
    final now = _clock();
    final stop = now.isAfter(_end!) ? _end! : now;
    _rested += stop.difference(_begin!).inSeconds;
    _end = null;
    _begin = null;
  }

  void skip() {
    if (_end == null) return;
    _stop();
    onCancel?.call();
    notifyListeners();
  }

  void finishIfDue() {
    if (_end != null && remaining == 0) {
      _stop();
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
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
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
