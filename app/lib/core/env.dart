import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

/// Which server this build talks to. The same code makes three apps: practice, test and live.
class Env {
  static const flavor = appFlavor ?? 'dev';
  static const live = flavor == 'live';
  static const dev = flavor == 'dev';

  /// The version the server checks at /hello.
  static const version = '0.1.0';

  static const _given = String.fromEnvironment('HOISTRA_SERVER');

  /// Test and live addresses are given when the app is built. The practice app starts with the
  /// address an Android emulator uses for the computer it runs on.
  static String get server => _given.isNotEmpty
      ? _given
      : dev
      ? 'http://10.0.2.2:8730'
      : '';

  /// Keys and work data may travel without encryption only in the practice app.
  static bool allowed(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return false;
    return u.scheme == 'https' || (u.scheme == 'http' && dev);
  }

  static bool get debug => kDebugMode;
}
