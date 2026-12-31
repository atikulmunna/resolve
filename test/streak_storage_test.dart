import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/models/habit.dart';
import 'package:resolve/models/mood.dart';
import 'package:resolve/models/relapse.dart';
import 'package:resolve/models/snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _state = 'resolve.state.v2';
const _previous = 'resolve.state.v2.previous';
const _damaged = 'resolve.state.damaged';
const _legacyHabit = 'resolve.habit.v1';
const _legacyRelapses = 'resolve.relapses.v1';

final _start = DateTime.utc(2026, 1, 2, 3, 4, 5, 678);

Habit _habit({String name = 'No Social Media', DateTime? startedAt}) => Habit(
      id: 'h1',
      name: name,
      why: 'My evenings',
      startedAt: startedAt ?? _start,
      treeSeed: 7,
      bestStreakMs: 123456,
      celebratedMilestones: const {30},
    );

Relapse _relapse(String id) => Relapse(
      id: id,
      habitId: 'h1',
      at: _start,
      reachedMs: 5000,
      mood: Mood.tempted,
      note: 'late night',
    );

String _document(Habit habit, List<Object?> relapses) =>
    jsonEncode({'habit': habit.toJson(), 'relapses': relapses});

Future<(StreakStorage, SharedPreferences)> _open(
  Map<String, Object> values,
) async {
  SharedPreferences.setMockInitialValues(values);
  return (await StreakStorage.open(), await SharedPreferences.getInstance());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('nothing saved is a first run', () async {
    final (storage, _) = await _open({});
    expect(storage.load().status, LoadStatus.empty);
  });

  test('a save survives a reopen', () async {
    final (storage, _) = await _open({});
    await storage.save(
      Snapshot(_habit(), relapses: [_relapse('r2'), _relapse('r1')]),
    );

    final loaded = (await StreakStorage.open()).load();
    expect(loaded.status, LoadStatus.ok);
    expect(loaded.data!.habit.toJson(), _habit().toJson());
    expect(loaded.data!.relapses.map((r) => r.id), ['r2', 'r1']);
  });

  test('1.0.0 data moves over, and the old values go only after that', () async {
    final (storage, prefs) = await _open({
      _legacyHabit: jsonEncode(_habit().toJson()),
      _legacyRelapses: [jsonEncode(_relapse('r1').toJson())],
    });

    final loaded = storage.load();
    expect(loaded.status, LoadStatus.ok);
    expect(loaded.data!.habit.toJson(), _habit().toJson());
    expect(loaded.data!.relapses.single.toJson(), _relapse('r1').toJson());
    expect(prefs.containsKey(_legacyHabit), isTrue);

    await storage.save(loaded.data!);
    expect(prefs.containsKey(_state), isTrue);
    expect(prefs.containsKey(_legacyHabit), isFalse);
    expect(prefs.containsKey(_legacyRelapses), isFalse);
    expect((await StreakStorage.open()).load().status, LoadStatus.ok);
  });

  test('one damaged relapse does not take the streak with it', () async {
    final document = _document(
      _habit(),
      [_relapse('r2').toJson(), {'id': 'broken'}, _relapse('r1').toJson()],
    );
    final (storage, prefs) = await _open({_state: document});

    final loaded = storage.load();
    expect(loaded.status, LoadStatus.recovered);
    expect(loaded.data!.habit.startedAt, _start);
    expect(loaded.data!.relapses.map((r) => r.id), ['r2', 'r1']);

    await storage.save(loaded.data!);
    expect(prefs.getString(_damaged), document);
  });

  test('one damaged relapse in 1.0.0 data is survivable too', () async {
    final (storage, _) = await _open({
      _legacyHabit: jsonEncode(_habit().toJson()),
      _legacyRelapses: ['{"id": "cut of', jsonEncode(_relapse('r1').toJson())],
    });
    final loaded = storage.load();
    expect(loaded.status, LoadStatus.recovered);
    expect(loaded.data!.relapses.single.id, 'r1');
  });

  test('a damaged file falls back to the last good copy', () async {
    final good = _document(_habit(name: 'Good copy'), []);
    final (storage, prefs) = await _open({_state: '{"habit": {', _previous: good});

    final loaded = storage.load();
    expect(loaded.status, LoadStatus.recovered);
    expect(loaded.data!.habit.name, 'Good copy');

    await storage.save(loaded.data!);
    expect(prefs.getString(_damaged), '{"habit": {');
    expect(prefs.getString(_previous), good, reason: 'fallback stays good');
    expect((await StreakStorage.open()).load().status, LoadStatus.ok);
  });

  test('unreadable data is reported, and kept when a new habit is saved',
      () async {
    final (storage, prefs) = await _open({_state: 'not json'});
    final store = await HabitStore.load(storage);
    expect(store.loadStatus, LoadStatus.unreadable);
    expect(store.isConfigured, isFalse);
    expect(prefs.getString(_state), 'not json', reason: 'loading never wipes');

    await storage.save(Snapshot(_habit()));
    expect(prefs.getString(_damaged), 'not json');
    expect(store.damagedDocument, 'not json');
  });

  test('each save keeps the one before it, in order', () async {
    final (storage, prefs) = await _open({});
    storage.save(Snapshot(_habit(name: 'one')));
    storage.save(Snapshot(_habit(name: 'two')));
    await storage.save(Snapshot(_habit(name: 'three')));

    String nameIn(String key) => (jsonDecode(prefs.getString(key)!)
        as Map<String, dynamic>)['habit']['name'] as String;
    expect(nameIn(_state), 'three');
    expect(nameIn(_previous), 'two');
  });

  group('best streak', () {
    final now = _start.add(const Duration(days: 29, hours: 5));

    test('counts the first streak while it is still running', () {
      final habit =
          Habit(id: 'h', name: 'n', startedAt: _start, treeSeed: 7);
      expect(
        habit.bestMs(now: now),
        const Duration(days: 29, hours: 5).inMilliseconds,
      );
    });

    test('keeps a longer earlier streak', () {
      final best = const Duration(days: 31).inMilliseconds;
      final habit =
          Habit(
            id: 'h',
            name: 'n',
            startedAt: _start,
            treeSeed: 7,
            bestStreakMs: best,
          );
      expect(habit.bestMs(now: now), best);
    });
  });

  test('an unreadable 1.0 relapse list is reported and kept, not dropped',
      () async {
    SharedPreferences.setMockInitialValues({
      _legacyHabit: jsonEncode(_habit().toJson()),
      _legacyRelapses: 'not a list',
    });
    final storage = await StreakStorage.open();
    final loaded = storage.load();
    expect(loaded.status, LoadStatus.recovered);
    expect(loaded.data!.habit.startedAt, _start);
    await storage.save(loaded.data!);
    expect(storage.damagedDocument, contains('not a list'));
  });
}
