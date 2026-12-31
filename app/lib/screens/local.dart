import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import 'alerts_on.dart';

bool _ready = false;

/// Alerts this phone makes by itself: reminders, and news it fetched in the background.
Future<bool> readyAlerts([void Function(String link)? onTap]) async {
  if (_ready && onTap == null) return true;
  try {
    zones.initializeTimeZones();
    await notes.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_note'), iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false)),
      onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload ?? ''),
    );
    // An alert from the server names one of these two, so they must exist before the first one arrives.
    final a = notes.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    for (final d in const [_work, _critical]) {
      await a?.createNotificationChannel(AndroidNotificationChannel(d.channelId, d.channelName, description: d.channelDescription, importance: d.importance));
    }
    return _ready = true;
  } catch (e) {
    debugPrint('Alerts cannot be shown on this phone: $e');
    return false;
  }
}

/// The link of the alert that started the app, or ''.
Future<String> openedBy() async {
  try {
    final d = await notes.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp ?? false ? d!.notificationResponse?.payload ?? '' : '';
  } catch (_) {
    return '';
  }
}

const _work = AndroidNotificationDetails('work', 'Your work', channelDescription: 'New jobs, answers and reminders', importance: Importance.high, priority: Priority.high);
const _critical = AndroidNotificationDetails('critical', 'Critical jobs', channelDescription: 'Rings also when other alerts are quiet', importance: Importance.max, priority: Priority.max, category: AndroidNotificationCategory.alarm);

NotificationDetails details(bool critical) => NotificationDetails(android: critical ? _critical : _work, iOS: DarwinNotificationDetails(interruptionLevel: critical ? InterruptionLevel.timeSensitive : InterruptionLevel.active));

/// A reminder at one moment. False when this phone shows no alerts.
Future<bool> remindAt(DateTime at, String title, String body, String link) async {
  if (!await alertsOn() || !await readyAlerts()) return false;
  try {
    await notes.zonedSchedule(id: link.hashCode & 0x7fffffff, title: title, body: body, scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC), notificationDetails: details(false), androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, payload: link);
    return true;
  } catch (e) {
    debugPrint('A reminder was not set: $e');
    return false;
  }
}

const _unsent = 41;

/// The app was put away while work still waits for a signal. It sends only while it is open, so the phone says so after a while.
Future<void> remindToSend(int n) async {
  if (!await readyAlerts()) return;
  try {
    await notes.zonedSchedule(id: _unsent, title: n == 1 ? 'One thing is not sent yet' : '$n things are not sent yet', body: 'Open Hoistra when you have a signal. Your work is safe on this phone.', scheduledDate: tz.TZDateTime.now(tz.UTC).add(const Duration(minutes: 45)), notificationDetails: details(false), androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, payload: '');
  } catch (e) {
    debugPrint('A reminder was not set: $e');
  }
}

Future<void> allSent() async {
  try {
    await notes.cancel(id: _unsent);
  } catch (_) {}
}

/// False when this phone shows no alerts.
Future<bool> showNow(int id, String title, String body, String link, {bool critical = false}) async {
  if (!await alertsOn() || !await readyAlerts()) return false;
  try {
    await notes.show(id: id, title: title, body: body, notificationDetails: details(critical), payload: link);
    return true;
  } catch (e) {
    debugPrint('An alert was not shown: $e');
    return false;
  }
}
