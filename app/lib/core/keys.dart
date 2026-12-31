import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The phone's own safe (Android Keystore, iOS Keychain). Sign-in keys and database keys live only here.
abstract class Safe {
  Future<String?> read(String k);
  Future<void> write(String k, String v);
  Future<void> remove(String k);

  /// Everything out: only when the person chose to start again.
  Future<void> empty();
}

/// The safe is there and does not open just now. Nothing in it is given up for that.
class SafeShut implements Exception {
  const SafeShut();
}

class PhoneSafe implements Safe {
  // resetOnError would empty the safe at the first fault, and with it the key to work that was not sent yet.
  static const _s = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false), iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device));
  @override
  Future<String?> read(String k) async {
    for (var i = 0; ; i++) {
      try {
        return await _s.read(key: k);
      } catch (_) {
        if (i == 2) throw const SafeShut();
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  }

  @override
  Future<void> write(String k, String v) => _s.write(key: k, value: v);
  @override
  Future<void> remove(String k) => _s.delete(key: k);
  @override
  Future<void> empty() => _s.deleteAll();
}

class MemorySafe implements Safe {
  final m = <String, String>{};
  bool shut = false;
  @override
  Future<String?> read(String k) async => shut ? throw const SafeShut() : m[k];
  @override
  Future<void> write(String k, String v) async => m[k] = v;
  @override
  Future<void> remove(String k) async => m.remove(k);
  @override
  Future<void> empty() async => m.clear();
}

String newKey() {
  final r = Random.secure();
  return base64Url.encode([for (var i = 0; i < 32; i++) r.nextInt(256)]);
}

class Tokens {
  const Tokens(this.access, this.refresh, this.until);
  final String access, refresh;
  final DateTime until;
  String get json => jsonEncode({'a': access, 'r': refresh, 'u': until.toIso8601String()});
  static Tokens? of(String? s) {
    if (s == null) return null;
    try {
      final m = jsonDecode(s) as Map;
      return Tokens(m['a'] as String, m['r'] as String, DateTime.parse(m['u'] as String));
    } catch (_) {
      return null;
    }
  }
}
