import 'dart:math' as math;

import '../models/relapse.dart';

/// "71 of 75 days clean": the whole record, not only the current streak.
///
/// Days are counted in 24-hour steps from the very first start, so without a
/// relapse [total] equals the streak. A day with a relapse in it is not clean,
/// however many there were. Logging one never lowers [clean]: the day it lands
/// on had not been counted yet.
class CleanDays {
  const CleanDays(this.clean, this.total);

  factory CleanDays.of(
    DateTime startedAt,
    List<Relapse> relapses, {
    DateTime? now,
  }) {
    final first = firstStart(startedAt, relapses);
    int dayOf(DateTime t) => math.max(0, t.difference(first).inDays);
    final lost = {for (final r in relapses) dayOf(r.at)};
    // Today only counts once it is over, or once it is lost.
    final total = lost.fold(
      dayOf(now ?? DateTime.now()),
      (days, day) => math.max(days, day + 1),
    );
    return CleanDays(total - lost.length, total);
  }

  final int clean;
  final int total;

  @override
  String toString() => '$clean of $total';
}

/// When the first try began. [startedAt] is the current one's start.
DateTime firstStart(DateTime startedAt, List<Relapse> relapses) => relapses
    .map((r) => r.start)
    .fold(startedAt, (first, start) => start.isBefore(first) ? start : first);
