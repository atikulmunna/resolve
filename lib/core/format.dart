import 'dart:ui';

import 'streak.dart';

/// Shared duration/time formatting used across screens.
abstract final class Fmt {
  static String _two(int n) => n.toString().padLeft(2, '0');

  /// "Xd Yh" - compact streak length (stat chips, relapse history).
  static String dh(int ms) {
    final d = ms ~/ Duration.millisecondsPerDay;
    final h = (ms ~/ Duration.millisecondsPerHour) % 24;
    return '${d}d ${h}h';
  }

  /// "Xd HHh MMm" - the Journey hero streak (padded hours/minutes).
  static String dhm(Duration elapsed) {
    final d = elapsed.inDays;
    final h = elapsed.inHours % 24;
    final m = elapsed.inMinutes % 60;
    return '${d}d ${_two(h)}h ${_two(m)}m';
  }

  /// A streak in words: "45 days", "5 h 12 min".
  static String length(Streak s) {
    if (s.days > 0) return '${s.days} ${s.days == 1 ? 'day' : 'days'}';
    if (s.hours > 0) return '${s.hours} h ${s.minutes} min';
    return s.minutes > 0 ? '${s.minutes} min' : 'a few seconds';
  }

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];

  /// "10 December", with the year when it isn't this one.
  static String date(DateTime t, {DateTime? now}) {
    final date = '${t.day} ${_months[t.month - 1]}';
    return t.year == (now ?? DateTime.now()).year ? date : '$date ${t.year}';
  }

  /// "23:40", or "11:40 PM" when the phone is set to a 12-hour clock.
  static String time(DateTime t, {bool? use24}) {
    final minute = _two(t.minute);
    if (use24 ?? PlatformDispatcher.instance.alwaysUse24HourFormat) {
      return '${_two(t.hour)}:$minute';
    }
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$hour:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  /// "10 December, 23:40".
  static String moment(DateTime t, {DateTime? now}) =>
      '${date(t, now: now)}, ${time(t)}';

  /// Relative age: "today" or "Nd ago".
  static String ago(DateTime at, {DateTime? now}) {
    final d = (now ?? DateTime.now()).difference(at).inDays;
    return d <= 0 ? 'today' : '${d}d ago';
  }
}
