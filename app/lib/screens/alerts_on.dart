import 'package:flutter_local_notifications/flutter_local_notifications.dart';

final notes = FlutterLocalNotificationsPlugin();

/// Asks the phone for leave to show alerts. The answer is the person's; the app works without.
Future<bool> alertsOn() async {
  try {
    final a = notes.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (a != null) return await a.requestNotificationsPermission() ?? false;
    final i = notes.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await i?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  } catch (_) {
    return false;
  }
}
