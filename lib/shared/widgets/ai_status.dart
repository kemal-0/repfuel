import 'dart:async';

import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:flutter/material.dart';

class AiStatus extends StatefulWidget {
  const AiStatus({super.key});

  @override
  State<AiStatus> createState() => _AiStatusState();
}

class _AiStatusState extends State<AiStatus> {
  final _clock = Stopwatch()..start();
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    AiClient.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seconds = _clock.elapsed.inSeconds;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 12),
        ValueListenableBuilder(
          valueListenable: AiClient.status,
          builder: (_, status, _) => Text(
            '${status ?? 'Working'}  ·  $seconds s',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        if (seconds >= 15)
          Text(
            'This can take up to ${AiClient.timeout.inSeconds} seconds',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 4),
        const TextButton(onPressed: AiClient.cancel, child: Text('Cancel')),
      ],
    );
  }
}
