import 'dart:math' as math;
import 'dart:ui';

import '../../../models/craving.dart';
import '../../../models/habit.dart';
import '../../../models/relapse.dart';

/// One try: it began at [start], ran for [length], and ended in a relapse
/// unless it is the current one. Times are local, because rings show dates.
class Attempt {
  const Attempt(this.start, this.length);

  final DateTime start;
  final Duration length;

  DateTime get end => start.add(length);

  /// Rebuild every try from the saved log, oldest first. The last one is the
  /// streak that is running now.
  static List<Attempt> history(
    Habit habit,
    List<Relapse> relapses, {
    required DateTime now,
  }) {
    final log = [...relapses]..sort((a, b) => a.at.compareTo(b.at));
    final running = now.difference(habit.startedAt);
    return [
      for (final r in log)
        Attempt(
          r.at.subtract(Duration(milliseconds: r.reachedMs)).toLocal(),
          Duration(milliseconds: r.reachedMs),
        ),
      Attempt(
        habit.startedAt.toLocal(),
        running.isNegative ? Duration.zero : running,
      ),
    ];
  }
}

/// A drawn ring: one clean day, or several once the trunk has filled up.
class DayRing {
  DayRing(this.attempt, this.day, this.span, this.date, this.tone);

  final int attempt;

  /// The last day this ring covers, counted from the start of its try.
  final int day;
  final int span;
  final DateTime date;

  /// Small natural variation, 0..1.
  final double tone;

  /// Cravings beaten in these days.
  int beaten = 0;
  late final double r;
}

/// A relapse. It sits at its time of day: midnight at the top, clockwise.
class Scar {
  Scar(this.attempt, this.at, this.reachedDays) : angle = Tree.angleOf(at);

  final int attempt;
  final DateTime at;
  final int reachedDays;
  final double angle;
  late final double r;
  late final double gap;
  late final double width;
  late final double depth;
}

/// A craving that was beaten: a light on that day's ring, at its time of day.
class Light {
  const Light(this.craving, this.r, this.angle, {required this.current});

  final Craving craving;
  final double r;
  final double angle;

  /// Whether it belongs to the streak that is running now.
  final bool current;
}

/// What a finger on the tree is pointing at.
typedef TreePick = ({DayRing? ring, Scar? scar});

/// The trunk: turns a history into radii and outlines.
///
/// Built once per change, never per frame. The outline comes from [seed], so
/// each person's tree has its own shape and keeps it.
class Tree {
  Tree({
    required this.attempts,
    required this.seed,
    required this.maxRadius,
    this.cravings = const [],
    Tree? like,
  }) {
    _grow(like);
  }

  final List<Attempt> attempts;
  final int seed;
  final double maxRadius;

  /// Beaten cravings, newest first.
  final List<Craving> cravings;

  final List<DayRing> rings = [];
  final List<Scar> scars = [];

  /// In the order of [cravings].
  final List<Light> lights = [];

  /// How much wood there is. Pass a tree as `like` to draw another at the same
  /// scale, so their rings line up.
  late final double _weight;

  /// The bark, and the radius the off-centre core is measured against.
  late final double edge;
  late final double _full;
  double _fit = 1;

  int get cleanDays => attempts.fold(0, (sum, a) => sum + a.length.inDays);

  static const double _dayGap = 1;
  static const double _mergedGap = 1.2;

  void _grow(Tree? like) {
    final total = cleanDays;
    // A ring needs about 1.6px to have clear dark wood on both sides.
    final room = maxRadius / 1.6;
    final scarCount = attempts.length - 1;
    final scarGap = scarCount == 0 ? 0.0 : math.min(2.8, room * .4 / scarCount);
    final (:single, :weekly, :monthly) = _spans(
      room - scarCount * scarGap,
      total,
    );

    final ringAt = <double>[], scarAt = <double>[];
    var w = 0.0;
    var seen = 0;
    for (var a = 0; a < attempts.length; a++) {
      final attempt = attempts[a];
      final days = attempt.length.inDays;
      for (var d = 0; d < days;) {
        final age = total - (seen + d);
        final span = age <= single
            ? 1
            : age <= single + weekly
            ? 7
            : age <= single + weekly + monthly
            ? 28
            : 365;
        final covered = math.min(span, days - d);
        d += covered;
        final tone = unit(seed, seen + d);
        w += (covered == 1 ? _dayGap : _mergedGap) * (.78 + .44 * tone);
        rings.add(
          DayRing(a, d, covered, attempt.start.add(Duration(days: d)), tone),
        );
        ringAt.add(w);
      }
      seen += days;
      if (a < attempts.length - 1) {
        scars.add(Scar(a, attempt.end, days));
        scarAt.add(w);
        w += scarGap;
      }
    }

    // Today, still growing.
    final today =
        (attempts.last.length.inMinutes % Duration.minutesPerDay) /
        Duration.minutesPerDay;
    _weight = w + .35 + today;

    final all = like?._weight ?? _weight;
    _full = maxRadius * (.2 + .8 * (1 - math.exp(-all / 24)));
    final core = math.min(7.0, _full * .16);
    double radius(double weight) =>
        core + (_full - core) * math.pow(weight / all, .94);

    edge = radius(_weight);
    for (var i = 0; i < rings.length; i++) {
      rings[i].r = radius(ringAt[i]);
    }
    for (var i = 0; i < scars.length; i++) {
      final s = scars[i];
      s.r = radius(scarAt[i]);
      s.gap = radius(scarAt[i] + scarGap) - s.r;
      s.width = (21 / math.max(s.r, 14)).clamp(.12, .85);
      s.depth = math.min(5.5, 1.5 + s.r * .05);
    }

    cravings.forEach(_place);

    // Waves and scars push the bark outward. Whatever the history, keep the
    // whole tree on screen.
    if (like != null) {
      _fit = like._fit;
    } else {
      var reach = 0.0;
      for (var i = 0; i < _steps; i++) {
        reach = math.max(reach, point(edge, i * 2 * math.pi / _steps).distance);
      }
      _fit = math.min(1, (maxRadius + 10) / reach);
    }
  }

  void _place(Craving craving) {
    final a = attempts.lastIndexWhere((t) => !t.start.isAfter(craving.at));
    if (a < 0) return; // from before the start, after that was moved
    final day = craving.at.difference(attempts[a].start).inDays;
    final ring = ringOf(a, day + 1);
    ring?.beaten++;
    final current = a == attempts.length - 1;
    // A day that isn't over has no ring yet, and one that ended in a relapse
    // never got one.
    final r = ring?.r ?? (current ? edge : scars[a].r);
    lights.add(
      Light(craving, r, angleOf(craving.at.toLocal()), current: current),
    );
  }

  /// Midnight at the top, clockwise through the day.
  static double angleOf(DateTime t) =>
      -math.pi / 2 + 2 * math.pi * (t.hour + t.minute / 60) / 24;

  /// How many of the newest days keep a ring of their own, how many before them
  /// share weekly rings, and how many before those share four-week rings.
  /// Anything older shares yearly rings.
  static ({double single, double weekly, double monthly}) _spans(
    double room,
    int days,
  ) {
    const all = double.infinity;
    const perWeekDay = _mergedGap / 7;
    const perMonthDay = _mergedGap / 28;
    const perYearDay = _mergedGap / 365;
    const fewest = 14.0;
    final single = (room - days * perWeekDay) / (_dayGap - perWeekDay);
    if (single >= fewest) return (single: single, weekly: all, monthly: all);
    final left = room - fewest, rest = days - fewest;
    final weekly = (left - rest * perMonthDay) / (perWeekDay - perMonthDay);
    if (weekly >= 0) return (single: fewest, weekly: weekly, monthly: all);
    final monthly = (left - rest * perYearDay) / (perMonthDay - perYearDay);
    return (single: fewest, weekly: 0, monthly: math.max(0, monthly));
  }

  /// The ring that holds [day] of a try, if it has closed.
  DayRing? ringOf(int attempt, int day) => rings
      .where(
        (r) => r.attempt == attempt && day <= r.day && day > r.day - r.span,
      )
      .firstOrNull;

  /// Where the wood of a try begins.
  double startOf(int attempt) => attempt == 0 ? 0 : scars[attempt - 1].r;

  // The outline: a circle with a few slow waves, fixed by the seed.
  late final List<double> _phase = _phasesOf(seed);

  static List<double> _phasesOf(int seed) => [
    for (var i = 0; i < 4; i++) 2 * math.pi * unit(seed, -1 - i),
  ];

  static double _waves(List<double> phase, double r, double theta) =>
      1 +
      .030 * math.sin(2 * theta + phase[0] + r * .006) +
      .021 * math.sin(3 * theta + phase[1] - r * .010) +
      .010 * math.sin(5 * theta + phase[2] + r * .018);

  /// The outline this seed gives a ring of radius [r], at radius 1 and without
  /// any history.
  static Path wave(int seed, double r) {
    final phase = _phasesOf(seed);
    return Path()..addPolygon([
      for (var i = 0; i < 120; i++)
        Offset.fromDirection(
          i * math.pi / 60,
          _waves(phase, r, i * math.pi / 60),
        ),
    ], true);
  }

  static const int _steps = 220;

  /// Distance from a ring's own centre at [theta], for a ring of radius [r].
  double _contour(double r, double theta) {
    var out = r * _waves(_phase, r, theta);
    for (final s in scars) {
      if (r <= s.r + .01) continue;
      final d = _angleBetween(theta, s.angle) / s.width;
      out += s.depth * math.exp(-d * d) * math.exp(-(r - s.r) / 20);
    }
    return out;
  }

  /// A point on the ring of radius [r]. The core sits a little off-centre, like
  /// a real tree's.
  Offset point(double r, double theta, [double extra = 0]) {
    final shift = _full * .085 * (1 - (r / _full).clamp(0.0, 1.0));
    final d = _contour(r, theta) + extra;
    return Offset(
      (math.cos(_phase[3]) * shift + math.cos(theta) * d) * _fit,
      (math.sin(_phase[3]) * shift + math.sin(theta) * d) * _fit,
    );
  }

  Path outline(double r, {double extra = 0}) =>
      arc(r, 0, 2 * math.pi, extra: extra)..close();

  Path arc(double r, double from, double sweep, {double extra = 0}) {
    final n = math.max(2, (sweep / (2 * math.pi) * _steps).ceil());
    final path = Path();
    for (var i = 0; i <= n; i++) {
      final p = point(r, from + sweep * i / n, extra);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path;
  }

  /// The wound itself: a sliver the later rings part around.
  Path wound(Scar s, [double open = 1]) {
    const n = 26, reach = 1.75;
    final inner = <Offset>[], outer = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final d = (-1 + 2 * i / n) * reach;
      final theta = s.angle + d * s.width;
      final thick =
          (s.gap * .55 + s.depth * .8) * math.exp(-d * d * 1.25) * open;
      inner.add(point(s.r, theta, s.gap * .28));
      outer.add(point(s.r, theta, s.gap * .28 + thick));
    }
    return Path()..addPolygon([...inner, ...outer.reversed], true);
  }

  late final List<Path> ringPaths = [for (final d in rings) outline(d.r)];

  /// The ring or scar nearest to a touch at [offset] from the centre, or null
  /// when the finger is off the tree.
  TreePick? pick(Offset offset) {
    final theta = offset.direction;
    TreePick? best;
    var nearest = 26.0;
    void consider(double r, double extra, TreePick pick) {
      final gap = (point(r, theta, extra).distance - offset.distance).abs();
      if (gap < nearest) {
        nearest = gap;
        best = pick;
      }
    }

    for (final d in rings) {
      consider(d.r, 0, (ring: d, scar: null));
    }
    for (final s in scars) {
      consider(s.r, s.gap * .45, (ring: null, scar: s));
    }
    return best;
  }

  static double _angleBetween(double a, double b) {
    final d = (a - b) % (2 * math.pi);
    return d > math.pi ? d - 2 * math.pi : d;
  }

  /// A steady pseudo-random number in 0..1, the same on every phone.
  static double unit(int seed, int n) {
    const mask = 0x7fffffff;
    var h = ((seed & mask) * 374761393 + n * 668265263) & mask;
    h = ((h ^ (h >> 13)) * 1274126177) & mask;
    h = ((h ^ (h >> 16)) * 1103515245 + 12345) & mask;
    return ((h ^ (h >> 15)) & mask) / mask;
  }
}
