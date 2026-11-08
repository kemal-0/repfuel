import 'dart:async';

import 'package:flutter/material.dart';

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

  DateTime? _end;

  DateTime? get end => _end;
  bool get running => _end != null;

  int get remaining => _end == null ? 0 : restRemaining(_end!, _clock());

  void start(int seconds) {
    _end = _clock().add(Duration(seconds: seconds));
    onSchedule?.call(_end!);
    notifyListeners();
  }

  void adjust(int seconds) {
    final current = _end;
    if (current == null) return;
    final next = current.add(Duration(seconds: seconds));
    if (!next.isAfter(_clock())) {
      skip();
      return;
    }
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

class RestTimerBar extends StatefulWidget {
  const RestTimerBar({super.key, required this.timer});

  final RestTimer timer;

  @override
  State<RestTimerBar> createState() => _RestTimerBarState();
}

class _RestTimerBarState extends State<RestTimerBar>
    with WidgetsBindingObserver {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.timer.addListener(_onChange);
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.timer.removeListener(_onChange);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  void _onChange() {
    _sync();
    if (mounted) setState(() {});
  }

  void _sync() {
    if (widget.timer.running) {
      _ticker ??= Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => _tick(),
      );
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _tick() {
    if (!mounted) return;
    widget.timer.finishIfDue();
    setState(() {});
  }

  static String _clock(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (!widget.timer.running) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      elevation: 3,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              TextButton(
                onPressed: () => widget.timer.adjust(-15),
                child: const Text('-15 s'),
              ),
              Expanded(
                child: Text(
                  'Rest ${_clock(widget.timer.remaining)}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              TextButton(
                onPressed: () => widget.timer.adjust(15),
                child: const Text('+15 s'),
              ),
              TextButton(
                onPressed: widget.timer.skip,
                child: const Text('Skip'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
