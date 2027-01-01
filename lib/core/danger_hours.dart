import 'format.dart';

/// The time of day when most of the hard moments come. Wall-clock minutes since
/// midnight; [end] is smaller than [start] when it runs past midnight.
///
/// Kept strict on purpose: better no answer than a wrong one.
class DangerHours {
  const DangerHours(this.start, this.end);

  final int start;
  final int end;

  static const int _day = Duration.minutesPerDay;

  /// Habits change, so only recent moments count.
  static const Duration _recent = Duration(days: 60);

  /// The widest stretch that still says something.
  static const int _widest = 3 * 60;

  /// On how many different days it has to have happened. One bad evening is not
  /// a pattern.
  static const int _minDays = 5;

  /// The stretch that holds at least half of the recent [moments], or null when
  /// there isn't one.
  static DangerHours? find(Iterable<DateTime> moments, {DateTime? now}) {
    final since = (now ?? DateTime.now()).subtract(_recent);
    final recent = [
      for (final m in moments)
        if (m.isAfter(since)) m.toLocal(),
    ];

    ({int days, int count, int start, int length})? best;
    for (final first in recent) {
      final start = _minuteOf(first);
      final days = <int>{};
      var count = 0, length = 0;
      for (final m in recent) {
        final after = (_minuteOf(m) - start) % _day;
        if (after > _widest) continue;
        count++;
        if (after > length) length = after;
        // Past midnight still belongs to the evening it began in.
        final evening = m.subtract(Duration(minutes: after));
        days.add(
          DateTime.utc(
            evening.year,
            evening.month,
            evening.day,
          ).difference(DateTime.utc(2000)).inDays,
        );
      }
      if (days.length < _minDays || count * 2 < recent.length) continue;
      if (best == null ||
          count > best.count ||
          count == best.count && length < best.length) {
        best = (days: days.length, count: count, start: start, length: length);
      }
    }
    if (best == null) return null;

    // Whole half hours, and at least one hour.
    final start = best.start ~/ 30 * 30;
    var end = (best.start + best.length) ~/ 30 * 30 + 30;
    if (end < start + 60) end = start + 60;
    return DangerHours(start, end % _day);
  }

  int get minutes => (end - start) % _day;

  /// Whether [time] falls inside.
  bool contains(DateTime time) =>
      (_minuteOf(time.toLocal()) - start) % _day < minutes;

  /// When it begins, as many days from [day] as [days] says.
  DateTime startsOn(DateTime day, {int days = 0}) =>
      DateTime(day.year, day.month, day.day + days, start ~/ 60, start % 60);

  String get from => _time(start);
  String get until => _time(end);

  /// "21:00 to 23:30".
  @override
  String toString() => '$from to $until';

  static String _time(int minute) =>
      Fmt.time(DateTime(2000, 1, 1, minute ~/ 60, minute % 60));

  static int _minuteOf(DateTime local) => local.hour * 60 + local.minute;

  @override
  bool operator ==(Object other) =>
      other is DangerHours && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}
