import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'models.dart';

/// Alerts that reach a closed app, through Google's Firebase. Off until the app is built with the four values of a Firebase project
/// (GOING-LIVE.md). Without them everything else works, and alerts are in the list when the app is opened.
class Ring {
  static const _key = String.fromEnvironment('FIREBASE_KEY'), _app = String.fromEnvironment('FIREBASE_APP'), _sender = String.fromEnvironment('FIREBASE_SENDER'), _project = String.fromEnvironment('FIREBASE_PROJECT');
  static bool get on => _key.isNotEmpty && _app.isNotEmpty && _sender.isNotEmpty && _project.isNotEmpty;

  /// [address] gets this phone's address for alerts, now and each time it changes. [opened] gets the link of an alert that was tapped.
  /// [news] is called when one arrives while the app is open.
  static Future<void> start({required void Function(String) address, required void Function(String) opened, required void Function() news}) async {
    if (!on) return;
    try {
      await Firebase.initializeApp(options: const FirebaseOptions(apiKey: _key, appId: _app, messagingSenderId: _sender, projectId: _project));
      final m = FirebaseMessaging.instance;
      FirebaseMessaging.onMessageOpenedApp.listen((x) => opened(str(x.data['link'])));
      FirebaseMessaging.onMessage.listen((_) => news());
      // The server sends to a token. The package's newer calls (register, onRegistered) hand out another kind of address, need a switch in
      // the Android and iPhone settings and turn tokens off, so app and server have to move to them together (server: phone/push.py).
      // ignore: deprecated_member_use
      m.onTokenRefresh.listen(address);
      final first = await m.getInitialMessage();
      if (first != null) opened(str(first.data['link']));
      // ignore: deprecated_member_use
      final t = await m.getToken();
      if (t != null) address(t);
    } catch (_) {
      // no Google services on this phone, or no signal: asked again the next time the app starts
    }
  }
}
