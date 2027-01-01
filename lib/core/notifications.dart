import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../features/celebration/milestone_copy.dart';
import '../models/habit.dart';
import 'danger_hours.dart';
import 'milestones.dart';

/// What Resolve can send. Android has one permission for both, so each also has
/// a switch of its own.
enum Alert {
  milestones('resolve.alerts.milestones'),
  dangerHours('resolve.alerts.hours');

  const Alert(this._key);

  /// Saves the user's answer. Nothing is saved until there is one.
  final String _key;
}

/// Local notifications: a milestone the moment the streak crosses it, and a
/// heads-up shortly before the danger hours, even with the app closed.
///
/// No backend: every notification is scheduled on the phone at an absolute
/// instant, in UTC.
///
/// Scheduling never asks for permission. Android simply shows nothing until the
/// user allows it.
class NotificationService {
  NotificationService._();
  static NotificationService _instance = NotificationService._();
  static NotificationService get instance => _instance;

  /// Tests each need their own.
  @visibleForTesting
  static void reset() => _instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  /// The sync that runs now. The next one waits for it, so an older state can
  /// never overwrite a newer one.
  Future<void> _syncing = Future.value();

  /// Set by 1.0.5 once it had offered milestone alerts.
  static const String _offeredKey = 'resolve.alerts.offered';

  /// Heads-ups are scheduled this far ahead, and again whenever the app is
  /// opened. Left alone for longer than that, they stop.
  static const int _daysAhead = 14;

  /// Android may deliver up to an hour late to save battery.
  static const Duration _headStart = Duration(minutes: 30);

  /// Above every milestone, whose ids are their days.
  static const int _firstHoursId = 1000;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
    ),
  );

  Future<bool> _allowed() async =>
      await _android?.areNotificationsEnabled() ?? false;

  /// Milestones need no answer of their own: whoever allowed notifications in
  /// 1.0 allowed them for milestones.
  static bool _wanted(SharedPreferences prefs, Alert alert) =>
      prefs.getBool(alert._key) ?? alert == Alert.milestones;

  /// Whether [alert] really reaches the user.
  Future<bool> isOn(Alert alert) async =>
      _wanted(await SharedPreferences.getInstance(), alert) && await _allowed();

  /// Whether the user was never asked about [alert].
  Future<bool> shouldOffer(Alert alert) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(alert._key) != null) return false;
    return alert != Alert.milestones ||
        !(prefs.getBool(_offeredKey) ?? false) && !await _allowed();
  }

  /// Switch [alert] on, showing Android's own permission question if needed.
  /// Returns false when Android says no. Call [sync] afterwards.
  Future<bool> turnOn(Alert alert) async {
    final prefs = await SharedPreferences.getInstance();
    await _init();
    final had = await _allowed();
    final allowed =
        had || (await _android?.requestNotificationsPermission() ?? false);
    await prefs.setBool(alert._key, allowed);
    // The permission opens the door for both. Let in only the one asked for.
    for (final other in Alert.values) {
      if (!had && allowed && prefs.getBool(other._key) == null) {
        await prefs.setBool(other._key, false);
      }
    }
    return allowed;
  }

  /// Also the answer "no" to an offer. Call [sync] afterwards.
  Future<void> turnOff(Alert alert) async =>
      (await SharedPreferences.getInstance()).setBool(alert._key, false);

  /// Match what is scheduled to the habit: cancel all, then schedule every
  /// milestone still ahead and the next heads-ups.
  Future<void> sync(Habit habit, DangerHours? hours) => _syncing = _syncing
      // One that failed must not take the next one with it.
      .catchError((_) {})
      .then((_) => _sync(habit, hours));

  Future<void> _sync(Habit habit, DangerHours? hours) async {
    await _init();
    final prefs = await SharedPreferences.getInstance();
    await _plugin.cancelAll();
    if (_wanted(prefs, Alert.milestones)) await _scheduleMilestones(habit);
    if (hours != null && _wanted(prefs, Alert.dangerHours)) {
      await _scheduleHeadsUps(hours);
    }
  }

  Future<void> _scheduleMilestones(Habit habit) async {
    final startedAt = habit.startedAt.toUtc();
    final now = DateTime.now().toUtc();
    for (final m in kMilestones) {
      if (habit.celebratedMilestones.contains(m)) continue;
      final fireAt = startedAt.add(Duration(days: m));
      if (!fireAt.isAfter(now)) continue; // already passed

      final copy = kMilestoneCopy[m];
      await _schedule(
        m, // the day threshold, so repeats replace each other
        fireAt,
        title: copy?.title ?? '$m Days',
        body: copy?.message ?? "You've reached $m days.",
        details: const AndroidNotificationDetails(
          'resolve.milestones',
          'Milestones',
          channelDescription: 'Streak milestone celebrations',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
    }
  }

  /// Anyone may see the phone light up, so the text names neither the habit nor
  /// a craving.
  Future<void> _scheduleHeadsUps(DangerHours hours) async {
    final now = DateTime.now();
    for (var i = 0; i < _daysAhead; i++) {
      final fireAt = hours.startsOn(now, days: i).subtract(_headStart);
      if (!fireAt.isAfter(now)) continue;
      await _schedule(
        _firstHoursId + i,
        fireAt,
        title: 'A heads-up for $hours',
        body: 'Often a hard stretch. Have something else ready.',
        details: AndroidNotificationDetails(
          'resolve.hours',
          'Danger hours',
          channelDescription: 'A quiet heads-up before your danger hours',
          playSound: false,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.private,
          // Gone by itself once the hours are over.
          timeoutAfter:
              (_headStart + Duration(minutes: hours.minutes)).inMilliseconds,
        ),
      );
    }
  }

  Future<void> _schedule(
    int id,
    DateTime at, {
    required String title,
    required String body,
    required AndroidNotificationDetails details,
  }) => _plugin.zonedSchedule(
    id: id,
    title: title,
    body: body,
    scheduledDate: tz.TZDateTime.from(at, tz.UTC),
    notificationDetails: NotificationDetails(android: details),
    // Neither needs the exact-alarm permission.
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
  );
}
