import 'dart:async';

import 'package:custom_tracker/shared/data/server_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

String describeLastSync(DateTime? time, {DateTime? now}) {
  if (time == null) return 'Not synced yet';
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inMinutes < 1) return 'Synced just now';
  if (diff.inHours < 1) return 'Synced ${diff.inMinutes} min ago';
  if (diff.inDays < 1) return 'Synced ${diff.inHours} h ago';
  return 'Synced ${diff.inDays} d ago';
}

class ServerPage extends StatefulWidget {
  const ServerPage({super.key, this.sync});

  final ServerSync? sync;

  @override
  State<ServerPage> createState() => _ServerPageState();
}

class _ServerPageState extends State<ServerPage> {
  late final ServerSync _sync = widget.sync ?? ServerSync.instance;

  Uri? _server;
  bool _auto = true;
  DateTime? _lastSync;
  String? _lastError;
  bool _busy = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _sync.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _sync.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final server = await _sync.server();
    final auto = await _sync.autoSync();
    final last = await _sync.lastSync();
    final error = await _sync.lastError();
    if (!mounted) return;
    setState(() {
      _server = server;
      _auto = auto;
      _lastSync = last;
      _lastError = error;
      _loading = false;
    });
  }

  void _show(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(
    Future<SyncResult> Function() action,
    String success,
  ) async {
    setState(() => _busy = true);
    final result = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    _show(result.ok ? success : result.describe());
  }

  Future<void> _pair(String? text) async {
    if (text == null) return;
    final pairing = ServerPairing.parse(text);
    if (pairing == null) {
      _show("That isn't a Repfuel pairing code.");
      return;
    }
    await _run(() => _sync.connect(pairing), 'Connected and synced');
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const _ScanPage()));
    await _pair(code);
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    if (data?.text?.trim().isNotEmpty != true) {
      _show('The clipboard is empty. Copy the pairing code first.');
      return;
    }
    await _pair(data!.text);
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disconnect from server?'),
        content: const Text(
          'Repfuel stops syncing. Data already on the server stays there '
          'until you replace or delete it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _sync.disconnect();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Server')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Sync a copy of your data to your own Repfuel server, so AI '
                  'apps like Claude or ChatGPT can answer questions about it. '
                  'Photos are not sent.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                if (_server == null)
                  ..._pairing(theme)
                else
                  ..._connected(theme),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
    );
  }

  List<Widget> _pairing(ThemeData theme) => [
    Text(
      'On the server\'s admin page, create an app token. Then scan its QR '
      'code, or copy the pairing code and paste it here.',
      style: theme.textTheme.bodySmall,
    ),
    const SizedBox(height: 16),
    FilledButton.icon(
      onPressed: _busy ? null : _scan,
      icon: const Icon(Icons.qr_code_scanner),
      label: const Text('Scan QR code'),
    ),
    const SizedBox(height: 8),
    OutlinedButton.icon(
      onPressed: _busy ? null : _paste,
      icon: const Icon(Icons.content_paste),
      label: const Text('Paste pairing code'),
    ),
  ];

  List<Widget> _connected(ThemeData theme) => [
    Card(
      child: ListTile(
        leading: Icon(
          _lastError == null
              ? Icons.cloud_done_outlined
              : Icons.cloud_off_outlined,
          color: _lastError == null ? null : theme.colorScheme.error,
        ),
        title: Text(_server!.host),
        subtitle: Text(_lastError ?? describeLastSync(_lastSync)),
      ),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Sync automatically'),
      subtitle: const Text('When you leave the app after logging something'),
      value: _auto,
      onChanged: (value) {
        setState(() => _auto = value);
        _sync.setAutoSync(value);
      },
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: _busy ? null : () => _run(_sync.syncNow, 'Synced'),
            icon: const Icon(Icons.sync),
            label: const Text('Sync now'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _disconnect,
            icon: const Icon(Icons.link_off),
            label: const Text('Disconnect'),
          ),
        ),
      ],
    ),
  ];
}

class _ScanPage extends StatefulWidget {
  const _ScanPage();

  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _detect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.startsWith(pairingPrefix)) {
        _done = true;
        Navigator.of(context).pop(value);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan pairing code')),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _detect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Camera access is off. Allow it in Android settings, '
                            'or go back and paste the pairing code instead.'
                      : "The camera couldn't start. Go back and paste the "
                            'pairing code instead.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Point the camera at the QR code on the admin page',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  shadows: [Shadow(blurRadius: 4)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
