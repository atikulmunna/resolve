import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../features/celebration/milestone_copy.dart';
import '../models/habit.dart';
import 'milestones.dart';

/// Local milestone notifications. Fires the moment the streak crosses a
/// milestone, even with the app closed.
///
/// No backend: every notification is scheduled on the phone at an absolute
/// instant (`startedAt + threshold days`). That instant doesn't depend on the
/// time zone, so everything is scheduled in UTC.
///
/// Scheduling never asks for permission. Android simply shows nothing until the
/// user allows it, which Home offers after the first ring closes.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static const String _channelId = 'resolve.milestones';
  static const String _channelName = 'Milestones';
  static const String _offeredKey = 'resolve.alerts.offered';

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
    ),
  );

  /// Whether Android currently lets Resolve show notifications.
  Future<bool> isAllowed() async =>
      await _android?.areNotificationsEnabled() ?? false;

  /// Whether to offer alerts: never offered before, and not already allowed.
  Future<bool> shouldOffer() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_offeredKey) ?? false) return false;
    return !await isAllowed();
  }

  Future<void> markOffered() async =>
      (await SharedPreferences.getInstance()).setBool(_offeredKey, true);

  /// Show Android's own permission question. Returns whether alerts are allowed.
  Future<bool> requestPermission() async {
    await _init();
    return await _android?.requestNotificationsPermission() ?? false;
  }

  /// Match the scheduled notifications to the habit: cancel all, then schedule
  /// every milestone still ahead. Called after anything that moves `startedAt`.
  Future<void> syncMilestones(Habit habit) async {
    await _init();
    await _plugin.cancelAll();

    final startedAt = habit.startedAt.toUtc();
    final now = DateTime.now().toUtc();

    for (final m in kMilestones) {
      if (habit.celebratedMilestones.contains(m)) continue;
      final fireAt = startedAt.add(Duration(days: m));
      if (!fireAt.isAfter(now)) continue; // already passed

      final copy = kMilestoneCopy[m];
      await _plugin.zonedSchedule(
        id: m, // the day threshold, so repeats replace each other
        title: copy?.title ?? '$m Days',
        body: copy?.message ?? "You've reached $m days.",
        scheduledDate: tz.TZDateTime.from(fireAt, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: 'Streak milestone celebrations',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        // A day-sized target needs no exact-alarm permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
