import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:resolve/core/clean_days.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/features/home/rings/tree.dart';
import 'package:resolve/models/mood.dart';
import 'package:resolve/models/snapshot.dart';

const _day = Duration(days: 1);

DateTime _ago(double days) => DateTime.now().toUtc().subtract(_day * days);

/// A store with one habit that began [days] ago.
HabitStore _started(double days) =>
    HabitStore.sample()..createHabit(name: 'n', startedAt: _ago(days));

void _relapse(HabitStore store, [double? daysAgo]) => store.logRelapse(
  mood: Mood.okay,
  at: daysAgo == null ? null : _ago(daysAgo),
);

List<int> _reached(HabitStore store) => [
  for (final r in store.relapses) Duration(milliseconds: r.reachedMs).inDays,
];

int _bestDays(HabitStore store) =>
    Duration(milliseconds: store.habit.bestStreakMs).inDays;

/// Every try has to start exactly where the one before it ended.
void _expectUnbroken(HabitStore store) {
  var next = store.habit.startedAt;
  for (final r in store.relapses) {
    expect(next.difference(r.at).inMilliseconds.abs(), lessThan(2));
    expect(r.reachedMs, greaterThanOrEqualTo(0));
    next = r.start;
  }
}

void main() {
  group('a start in the past', () {
    test('counts from that moment', () {
      final store = _started(45.5);
      expect(store.cleanDays().toString(), '45 of 45');
      expect(DateTime.now().difference(store.habit.startedAt).inDays, 45);
    });

    test('does not celebrate milestones that are long gone', () {
      expect(_started(65).habit.celebratedMilestones, {
        1, 3, 7, 14, 30, 60, //
      });
      expect(_started(.5).habit.celebratedMilestones, isEmpty);
    });

    test('is never later than now', () {
      final store = _started(-2);
      expect(store.habit.startedAt.isAfter(DateTime.now()), isFalse);
    });

    test('can be corrected both ways, and milestones follow', () {
      final store = _started(20);
      final seed = store.habit.treeSeed;
      store.editHabit(name: 'n', firstStartedAt: _ago(40.5));
      expect(store.cleanDays().total, 40);
      expect(store.habit.celebratedMilestones, {1, 3, 7, 14, 30});
      store.editHabit(name: 'n', firstStartedAt: _ago(10.5));
      expect(store.habit.celebratedMilestones, {1, 3, 7});
      expect(store.habit.treeSeed, seed);
    });

    test('moves the first try when there are relapses, not the streak', () {
      final store = _started(30);
      _relapse(store, 10);
      final streak = store.habit.startedAt;
      store.editHabit(name: 'n', firstStartedAt: _ago(50.5));
      expect(store.habit.startedAt, streak);
      expect(_reached(store), [40]);
      expect(_bestDays(store), 40);
      _expectUnbroken(store);
      // Not past the first relapse, whatever is asked for.
      store.editHabit(name: 'n', firstStartedAt: _ago(5));
      expect(_reached(store), [0]);
      _expectUnbroken(store);
    });

    test('is left alone when only the words change', () {
      final store = HabitStore.sample();
      final before = store.habit;
      store.editHabit(name: 'renamed', why: '  ');
      expect(store.habit.name, 'renamed');
      expect(store.habit.why, isNull);
      expect(store.habit.startedAt, before.startedAt);
      expect(store.habit.bestStreakMs, before.bestStreakMs);
    });
  });

  group('a relapse in the past', () {
    test('in the current streak, the streak counts from then', () {
      final store = _started(100);
      _relapse(store, 35.5);
      expect(DateTime.now().difference(store.habit.startedAt).inDays, 35);
      expect(_reached(store), [64]);
      expect(_bestDays(store), 64);
      expect(store.habit.celebratedMilestones, {
        1, 3, 7, 14, 30, //
      }, reason: 'no late party');
      _expectUnbroken(store);
    });

    test('in an earlier try, that try splits and the streak stays', () {
      final store = _started(60.4);
      _relapse(store, 20);
      final streak = store.habit.startedAt;
      expect(_bestDays(store), 40);
      _relapse(store, 35.2);
      expect(store.habit.startedAt, streak);
      expect(_reached(store), [15, 25]);
      expect(_bestDays(store), 25, reason: 'the 40 days were not one streak');
      _expectUnbroken(store);
    });

    test('is never before the start or after now', () {
      final store = _started(5);
      _relapse(store, 9);
      _relapse(store, -3);
      _expectUnbroken(store);
      expect(store.relapses.last.reachedMs, 0);
      expect(store.habit.startedAt.isAfter(DateTime.now()), isFalse);
    });

    test('keeps a best streak whose own entry was lost', () {
      final store = _started(30);
      final habit = store.habit;
      store.restore(
        Snapshot(habit.copyWith(bestStreakMs: (_day * 200).inMilliseconds)),
      );
      _relapse(store, 10);
      expect(_bestDays(store), 200);
    });
  });

  test('any order of logging gives one unbroken history', () {
    final random = Random(4);
    for (var run = 0; run < 400; run++) {
      final span = 1 + random.nextDouble() * 400;
      final moments = [
        for (var i = 0; i < random.nextInt(14); i++) random.nextDouble() * span,
      ];
      final a = _started(span), b = _started(span);
      for (final at in moments) {
        _relapse(a, at);
        _expectUnbroken(a);
      }
      for (final at in [...moments]..sort((x, y) => y.compareTo(x))) {
        _relapse(b, at);
      }
      expect(_reached(a), _reached(b));
      expect(a.cleanDays().toString(), b.cleanDays().toString());
      expect(_bestDays(a), _bestDays(b));

      final days = a.cleanDays();
      expect(days.clean, inInclusiveRange(0, days.total));
      expect(days.total - days.clean, lessThanOrEqualTo(moments.length));
      final rings = [
        for (final t in Attempt.history(
          a.habit,
          a.relapses,
          now: DateTime.now(),
        ))
          t.length.inDays,
      ].fold(0, (x, y) => x + y);
      expect(days.clean, lessThanOrEqualTo(rings));
    }
  });

  group('days clean', () {
    test('equals the streak until there is a relapse', () {
      for (final days in [0.0, .9, 1.0, 12.4, 400.0]) {
        final record = CleanDays.of(_ago(days), const []);
        expect(record.clean, days.floor());
        expect(record.total, days.floor());
      }
    });

    test('a relapse now costs today, not a day already earned', () {
      final store = _started(12.4);
      _relapse(store);
      expect(store.cleanDays().toString(), '12 of 13');
      _relapse(store);
      expect(store.cleanDays().toString(), '12 of 13', reason: 'same day');
      final tomorrow = DateTime.now().add(_day * .7);
      expect(store.cleanDays(now: tomorrow).toString(), '12 of 13');
      expect(
        store.cleanDays(now: tomorrow.add(_day)).toString(),
        '13 of 14',
      );
    });

    test('a slip every few days shows, even when rings hide it', () {
      final store = _started(61);
      for (var at = 57.5; at > 2; at -= 3.05) {
        _relapse(store, at);
      }
      final record = store.cleanDays();
      expect(record.total, 61);
      expect(record.total - record.clean, store.relapseCount);
    });
  });

  test('damaged order in a backup is put right', () {
    final store = HabitStore.sample();
    final log = store.relapses;
    store.restore(
      Snapshot(store.habit, relapses: [log[1], log[2], log[0]]),
    );
    expect([for (final r in store.relapses) r.id], ['r1', 'r2', 'r3']);
    _expectUnbroken(store);
  });
}
