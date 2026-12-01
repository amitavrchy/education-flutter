import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Phone notifications for studying: a daily reminder at the student's study time and an
/// immediate "today's plan" reminder. Only runs on Android/iOS (no-op in tests and on desktop).
class StudyReminders {
  StudyReminders._();

  static final instance = StudyReminders._();

  static const _dailyId = 1001;
  static const _nowId = 1002;
  static const _channel = AndroidNotificationDetails(
    'study_reminders',
    'পড়ার রিমাইন্ডার',
    channelDescription: 'প্রতিদিনের পড়ার সময়ের রিমাইন্ডার',
    importance: Importance.high,
    priority: Priority.high,
  );
  static const _details = NotificationDetails(android: _channel, iOS: DarwinNotificationDetails());

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<bool> _init() async {
    if (_ready) return true;
    if (!_supported) return false;
    try {
      tzdata.initializeTimeZones();
      // The app serves Bangladesh; Dhaka has no daylight saving, so this is stable.
      tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
      );
      _ready = true;
    } on Object {
      _ready = false;
    }
    return _ready;
  }

  /// Asks the OS for permission to notify (Android 13+, iOS). Returns false when denied.
  Future<bool> requestPermission() async {
    if (!await _init()) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final granted = await android?.requestNotificationsPermission() ?? await ios?.requestPermissions(alert: true, sound: true, badge: true);
    return granted ?? true;
  }

  /// Schedules (or replaces) the daily reminder [minutesBefore] minutes ahead of [startMinute].
  Future<void> scheduleDaily({required int startMinute, required String title, required String body, int minutesBefore = 10}) async {
    if (!await _init()) return;
    final at = (startMinute - minutesBefore).clamp(0, 24 * 60 - 1);
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, at ~/ 60, at % 60);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    try {
      await _plugin.zonedSchedule(
        id: _dailyId,
        scheduledDate: next,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } on Object {
      // Reminders are best effort; the in-app planner still works.
    }
  }

  Future<void> cancelDaily() async {
    if (!await _init()) return;
    await _plugin.cancel(id: _dailyId);
  }

  /// Shows a notification right away (e.g. today's plan).
  Future<void> showNow(String title, String body) async {
    if (!await _init()) return;
    try {
      await _plugin.show(id: _nowId, title: title, body: body, notificationDetails: _details);
    } on Object {
      // Ignore: notifications may be blocked by the user.
    }
  }
}
