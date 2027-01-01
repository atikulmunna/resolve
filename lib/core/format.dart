import 'dart:ui';

import 'streak.dart';

/// Shared duration/time formatting used across screens.
abstract final class Fmt {
  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Keeps a number and its unit on one line.
  static const String _nb = '\u00A0';

  /// "Xd Yh" - compact streak length.
  static String dh(int ms) {
    final d = ms ~/ Duration.millisecondsPerDay;
    final h = (ms ~/ Duration.millisecondsPerHour) % 24;
    return '${d}d ${h}h';
  }

  /// A streak in words: "45 days", "5 h 12 min".
  static String length(Streak s) {
    if (s.days > 0) return '${s.days} ${s.days == 1 ? 'day' : 'days'}';
    if (s.hours > 0) return hours(s.elapsed - Duration(days: s.days));
    return s.minutes > 0 ? '${s.minutes}${_nb}min' : 'a few seconds';
  }

  /// "17 h 47 min", for less than a day.
  static String hours(Duration d) =>
      '${d.inHours}${_nb}h ${d.inMinutes % 60}${_nb}min';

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
    return '$hour:$minute$_nb${t.hour < 12 ? 'AM' : 'PM'}';
  }

  /// "18", or "6 PM" when the phone is set to a 12-hour clock.
  static String hour(int hour, {bool? use24}) {
    if (use24 ?? PlatformDispatcher.instance.alwaysUse24HourFormat) {
      return '$hour';
    }
    return '${hour % 12 == 0 ? 12 : hour % 12}$_nb${hour < 12 ? 'AM' : 'PM'}';
  }

  /// "10 December, 23:40".
  static String moment(DateTime t, {DateTime? now}) =>
      '${date(t, now: now)}, ${time(t)}';
}
