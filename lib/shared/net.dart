import 'dart:async';
import 'dart:io';

class OfflineException implements Exception {
  @override
  String toString() => 'No internet connection.';
}

Future<void> ensureOnline(String host) async {
  try {
    final addresses = await InternetAddress.lookup(
      host,
    ).timeout(const Duration(seconds: 4));
    if (addresses.isEmpty) throw OfflineException();
  } on SocketException {
    throw OfflineException();
  } on TimeoutException {
    throw OfflineException();
  }
}
