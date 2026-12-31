import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/home/rings/tree.dart';
import 'package:resolve/models/habit.dart';
import 'package:resolve/models/mood.dart';
import 'package:resolve/models/relapse.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

final _now = DateTime.utc(2027, 1, 1, 12);

/// A tree from tries of these many days, the last one still running.
Tree _tree(List<double> tries, {int seed = 7, double maxRadius = 160}) {
  var end = _now;
  final attempts = <Attempt>[];
  for (final days in tries.reversed) {
    final length = Duration(minutes: (days * Duration.minutesPerDay).round());
    final start = end.subtract(length);
    attempts.insert(0, Attempt(start, length));
    end = start;
  }
  return Tree(attempts: attempts, seed: seed, maxRadius: maxRadius);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('history rebuilds every try from the log, oldest first', () {
    final habit = Habit(
      id: 'h',
      name: 'n',
      startedAt: _now.subtract(const Duration(days: 5)),
      treeSeed: 7,
    );
    Relapse relapse(int daysAgo, int reached) => Relapse(
          id: '$daysAgo',
          habitId: 'h',
          at: _now.subtract(Duration(days: daysAgo)),
          reachedMs: Duration(days: reached).inMilliseconds,
          mood: Mood.okay,
        );
    final tries =
        Attempt.history(habit, [relapse(5, 12), relapse(17, 3)], now: _now);
    expect([for (final t in tries) t.length.inDays], [3, 12, 5]);
    expect(tries[0].end.isAtSameMomentAs(tries[1].start), isTrue);
    expect(tries.first.start.isUtc, isFalse, reason: 'rings show local dates');
  });

  test('every clean day is on the tree, and nothing is lost to a relapse', () {
    final before = _tree([6, 13, 29.4]);
    final after = _tree([6, 13, 29.4, 0]);
    int drawn(Tree t) => t.rings.fold(0, (sum, r) => sum + r.span);
    expect(before.cleanDays, 48);
    expect(drawn(before), 48);
    expect(drawn(after), 48);
    expect(after.scars.map((s) => s.reachedDays), [6, 13, 29]);
  });

  test('any history fits inside the screen with the rings in order', () {
    final histories = {
      'brand new': [0.0],
      'one day': [1.1],
      'a year': [6.0, 13.0, 10.0, 17.0, 365.0],
      'ten years': [3650.5],
      'fifty years': [18262.5],
      'thirty years, then ten': [10950.0, 3650.5],
      '200 short tries': [for (var i = 0; i < 200; i++) .2, 3.0],
      '60 tries of 5 days': [for (var i = 0; i < 60; i++) 5.0, 2.0],
    };
    histories.forEach((name, tries) {
      for (final radius in [40.0, 160.0]) {
        final t = _tree(tries, maxRadius: radius);
        expect(t.rings.fold(0, (s, r) => s + r.span), t.cleanDays, reason: name);
        var last = 0.0;
        for (final ring in t.rings) {
          expect(ring.r, greaterThan(last), reason: name);
          last = ring.r;
        }
        expect(last, lessThanOrEqualTo(t.edge), reason: name);
        for (var i = 0; i < 48; i++) {
          final d = t.point(t.edge, i * math.pi / 24).distance;
          expect(d.isFinite, isTrue, reason: name);
          expect(d, lessThan(radius + 10.5), reason: name);
        }
      }
    });
  });

  test('single days share weekly rings only when space runs out', () {
    expect(_tree([75.0]).rings.every((r) => r.span == 1), isTrue);
    final year = _tree([365.0]);
    expect(year.rings.first.span, greaterThan(1));
    expect(year.rings.last.span, 1);
    expect(year.rings.length, lessThan(110));
  });

  test('rings stay apart however long ago it started', () {
    for (final years in [1, 4, 10, 25, 50]) {
      final rings = _tree([365.25 * years]).rings;
      final newest = rings.sublist(rings.length - 10);
      final width = (newest.last.r - newest.first.r) / 9;
      expect(width, greaterThan(1.1), reason: '$years years');
      expect(rings.length, lessThan(130), reason: '$years years');
    }
  });

  test('scars sit at their time of day, midnight at the top', () {
    double angle(int hour) => Scar(0, DateTime(2027, 1, 1, hour), 3).angle;
    expect(angle(0), closeTo(-math.pi / 2, 1e-9));
    expect(angle(6), closeTo(0, 1e-9));
    expect(angle(12), closeTo(math.pi / 2, 1e-9));
  });

  test('a touch finds the ring under it, and nothing outside the tree', () {
    final t = _tree([6, 20.5]);
    for (final ring in t.rings) {
      expect(t.pick(t.point(ring.r, 2))?.ring, same(ring));
    }
    final scar = t.scars.single;
    expect(t.pick(t.point(scar.r, 2, scar.gap * .45))?.scar, same(scar));
    expect(t.pick(const Offset(400, 0)), isNull);
  });

  test('each seed has its own outline, and the same one every time', () {
    List<Offset> outline(int seed) => [
          for (var i = 0; i < 12; i++)
            _tree([30.0], seed: seed).point(100, i * math.pi / 6),
        ];
    expect(outline(1), outline(1));
    expect(outline(1), isNot(outline(2)));
  });

  test('the tree keeps its shape through edits, relapses and restarts',
      () async {
    fakeNotifications();
    // 1.0 data, saved before trees existed.
    SharedPreferences.setMockInitialValues({
      'resolve.habit.v1':
          '{"id":"h","name":"n","startedAt":"2026-11-01T08:00:00.000Z"}',
      'resolve.relapses.v1': <String>[],
    });
    Future<HabitStore> open() async =>
        HabitStore.load(await StreakStorage.open());
    final seed = (await open()).habit.treeSeed;
    final store = await open();
    expect(store.habit.treeSeed, seed);
    store.editHabit(name: 'renamed');
    store.logRelapse(mood: Mood.okay);
    await pumpEventQueue();
    final reopened = await open();
    expect(reopened.habit.name, 'renamed');
    expect(reopened.relapseCount, 1);
    expect(reopened.habit.treeSeed, seed);
  });
}
