import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resolve/core/clean_days.dart';
import 'package:resolve/core/danger_hours.dart';
import 'package:resolve/core/milestones.dart';
import 'package:resolve/core/notifications.dart';
import 'package:resolve/core/streak.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/home/home_screen.dart';
import 'package:resolve/features/home/readout.dart';
import 'package:resolve/models/craving.dart';
import 'package:resolve/models/habit.dart';
import 'package:resolve/models/snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

final _now = DateTime(2027, 3, 20, 12);

/// [daysAgo] days before [_now], at a time of day.
DateTime _at(int daysAgo, int hour, [int minute = 0]) =>
    DateTime(_now.year, _now.month, _now.day - daysAgo, hour, minute);

DangerHours? _find(List<DateTime> moments) =>
    DangerHours.find([for (final m in moments) m.toUtc()], now: _now);

Future<void> _advance(WidgetTester tester, [int ms = 1000]) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Cravings at this minute of the day, on each of the last [days] days.
Snapshot _history(DateTime time, {int days = 6}) => Snapshot(
  Habit(
    id: 'h',
    name: 'No secrets',
    startedAt: DateTime.now().toUtc().subtract(const Duration(days: 20)),
    treeSeed: 1,
    celebratedMilestones: Milestone.within(20),
  ),
  cravings: [
    for (var d = 1; d <= days; d++)
      Craving(
        id: 'c$d',
        habitId: 'h',
        at: DateTime(
          time.year,
          time.month,
          time.day - d,
          time.hour,
          time.minute,
        ).toUtc(),
        lastedMs: 1000,
      ),
  ],
);

Future<HabitStore> _store(
  Snapshot data, {
  Map<String, Object> prefs = const {'resolve.alerts.milestones': false},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final storage = await StreakStorage.open();
  await storage.save(data);
  return HabitStore.load(storage);
}

Future<void> _open(WidgetTester tester, HabitStore store) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.8125;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
  await _advance(tester, 1500);
}

Future<void> _settings(WidgetTester tester, String item) async {
  await tester.tap(find.byIcon(Icons.more_horiz));
  await _advance(tester);
  await tester.tap(find.text('Settings'));
  await _advance(tester);
  await tester.tap(find.text(item));
  await _advance(tester);
}

void main() {
  group('the pattern', () {
    test('needs five different days', () {
      final four = [for (var d = 1; d <= 4; d++) _at(d, 21, 10)];
      expect(_find(four), isNull);
      // One bad evening is still one day.
      expect(
        _find([...four, _at(4, 21, 40), _at(4, 22), _at(4, 22, 30)]),
        isNull,
      );
      expect(_find([...four, _at(5, 21, 10)]), const DangerHours(1260, 1320));
    });

    test('covers its moments in whole half hours', () {
      final hours = _find([
        _at(1, 21, 10),
        _at(2, 22),
        _at(3, 21, 45),
        _at(4, 23, 20),
        _at(5, 22, 30),
      ]);
      expect(hours, const DangerHours(21 * 60, 23 * 60 + 30));
      expect(hours!.contains(DateTime(2027, 1, 1, 21)), isTrue);
      expect(hours.contains(DateTime(2027, 1, 1, 23, 29)), isTrue);
      expect(hours.contains(DateTime(2027, 1, 1, 23, 30)), isFalse);
      expect(hours.contains(DateTime(2027, 1, 1, 20, 59)), isFalse);
    });

    test('has to hold half of everything', () {
      final evenings = [for (var d = 1; d <= 5; d++) _at(d, 21, 10)];
      final elsewhere = [
        for (final (i, hour) in [1, 5, 9, 13, 17].indexed) _at(i + 1, hour),
      ];
      expect(_find([...evenings, ...elsewhere]), isNotNull);
      expect(_find([...evenings, ...elsewhere, _at(6, 15)]), isNull);
    });

    test('runs past midnight', () {
      final hours = _find([
        _at(1, 23, 40),
        _at(2, 0, 30),
        _at(3, 0, 50),
        _at(5, 23, 50),
        _at(6, 1, 10),
      ])!;
      expect(hours, const DangerHours(23 * 60 + 30, 90));
      expect(hours.minutes, 120);
      expect(hours.contains(DateTime(2027, 1, 1, 0, 30)), isTrue);
      expect(hours.contains(DateTime(2027, 1, 1, 12)), isFalse);
      // 23:40 and 00:30 in the same night are one evening, not two days.
      expect(
        _find([
          _at(1, 23, 40), _at(0, 0, 30), //
          _at(3, 23, 40), _at(2, 0, 30),
          _at(5, 23, 40), _at(4, 0, 30),
        ]),
        isNull,
      );
    });

    test('forgets what is long ago', () {
      expect(_find([for (var d = 61; d < 70; d++) _at(d, 21)]), isNull);
      // New mornings win over old evenings.
      expect(
        _find([
          for (var d = 61; d < 80; d++) _at(d, 21),
          for (var d = 1; d <= 5; d++) _at(d, 8, 5),
        ]),
        const DangerHours(8 * 60, 9 * 60),
      );
    });

    test('is never found in moments spread over the day', () {
      for (var step = 5; step < 24; step += 2) {
        final moments = [
          for (var i = 0; i < 48; i++) _at(i + 1, i * step % 24, i * 7 % 60),
        ];
        expect(_find(moments), isNull, reason: 'every $step hours');
      }
    });
  });

  group('the heads-up', () {
    test(
      'comes half an hour before, for two weeks, and names nothing',
      () async {
        final fake = fakeNotifications(allowed: true);
        final time = DateTime.now().add(const Duration(hours: 3));
        final store = await _store(
          _history(time),
          prefs: {
            'resolve.alerts.hours': true,
            'resolve.alerts.milestones': false,
          },
        );
        await store.syncAlerts();
        final hours = store.dangerHours!;
        // Today's may have gone by already, depending on when this runs.
        expect(fake.scheduled.length, inInclusiveRange(13, 14));
        for (final n in fake.scheduled.values) {
          final start = n.at.toLocal().add(const Duration(minutes: 30));
          expect(start.hour * 60 + start.minute, hours.start);
          expect(n.at.isAfter(DateTime.now()), isTrue);
          expect('${n.title} ${n.body}', isNot(contains('No secrets')));
          expect(
            '${n.title} ${n.body}'.toLowerCase(),
            isNot(anyOf(contains('craving'), contains('relapse'))),
          );
          expect(n.details['playSound'], isFalse);
        }
        final days = {
          for (final n in fake.scheduled.values) n.at.toLocal().day,
        };
        expect(days, hasLength(fake.scheduled.length));
      },
    );

    test('is off until asked for, and goes with the habit', () async {
      final fake = fakeNotifications(allowed: true);
      final store = await _store(_history(DateTime.now()));
      await store.syncAlerts();
      expect(fake.scheduled, isEmpty);

      await NotificationService.instance.turnOn(Alert.dangerHours);
      await store.syncAlerts();
      expect(fake.scheduled, isNotEmpty);

      store.createHabit(name: 'another');
      await store.syncAlerts();
      expect(fake.scheduled, isEmpty);
    });

    test('never lets milestone alerts in through the back door', () async {
      final fake = fakeNotifications();
      final store = await _store(
        _history(DateTime.now()),
        prefs: {'resolve.alerts.offered': true}, // 1.0.5, answered "No thanks"
      );
      final alerts = NotificationService.instance;
      expect(await alerts.shouldOffer(Alert.milestones), isFalse);
      expect(await alerts.turnOn(Alert.dangerHours), isTrue);
      expect(await alerts.isOn(Alert.milestones), isFalse);
      await store.syncAlerts();
      expect(fake.scheduled.keys.where((id) => id < 1000), isEmpty);

      // Asking for them later works.
      await alerts.turnOn(Alert.milestones);
      await store.syncAlerts();
      expect(fake.scheduled.keys.where((id) => id < 1000), isNotEmpty);
      expect(fake.permissionAsked, 1);
    });

    test('leaves milestone alerts from 1.0 alone', () async {
      final fake = fakeNotifications(allowed: true);
      final store = await _store(_history(DateTime.now()), prefs: {});
      final alerts = NotificationService.instance;
      expect(await alerts.isOn(Alert.milestones), isTrue);
      await alerts.turnOn(Alert.dangerHours);
      expect(await alerts.isOn(Alert.milestones), isTrue);
      await alerts.turnOff(Alert.dangerHours);
      await store.syncAlerts();
      expect(fake.scheduled.keys, everyElement(lessThan(1000)));
      expect(fake.scheduled, isNotEmpty);
    });

    test('recovers after Android refused once', () async {
      final fake = fakeNotifications(allowed: true);
      final store = await _store(
        _history(DateTime.now()),
        prefs: {'resolve.alerts.hours': true},
      );
      fake.broken = true;
      await expectLater(store.syncAlerts(), throwsException);
      fake.broken = false;
      await store.syncAlerts();
      expect(fake.scheduled, isNotEmpty);
    });

    test('follows the newest state when changes come quickly', () async {
      final fake = fakeNotifications(allowed: true);
      final store = await _store(
        _history(DateTime.now()),
        prefs: {'resolve.alerts.hours': true},
      );
      final before = store.snapshot;
      store
        ..createHabit(name: 'another')
        ..restore(before)
        ..createHabit(name: 'last');
      await store.syncAlerts();
      expect(
        fake.scheduled.keys,
        unorderedEquals([for (final m in Milestone.firstYear) m.days]),
      );
    });
  });

  test('Home says so, except right after a relapse', () {
    String note(int days) => liveReading(
      Streak(Duration(days: days, hours: 2)),
      () => const CleanDays(75, 79),
      hardUntil: '23:30',
    ).note;
    expect(note(3), 'Often a hard stretch, until 23:30.');
    expect(note(0), 'Still 75 of 79 days clean.');
  });

  testWidgets('is offered once there is a pattern, and no means no', (
    tester,
  ) async {
    final fake = fakeNotifications();
    final store = await _store(_history(DateTime.now()));
    await _open(tester, store);
    expect(find.text('Want a heads-up?'), findsOneWidget);
    expect(find.textContaining('hard stretch'), findsNothing);
    await tester.tap(find.text('No thanks'));
    await _advance(tester);
    expect((fake.permissionAsked, fake.scheduled.length), (0, 0));

    await tester.pumpWidget(const SizedBox());
    await _open(tester, store);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('asks one question at a time', (tester) async {
    fakeNotifications();
    final store = await _store(_history(DateTime.now()), prefs: {});
    await _open(tester, store);
    expect(find.text('Hear about your milestones?'), findsOneWidget);
    await tester.tap(find.text('No thanks'));
    await _advance(tester);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, store);
    expect(find.text('Want a heads-up?'), findsOneWidget);
  });

  testWidgets('can be switched on and off in Settings', (tester) async {
    final fake = fakeNotifications();
    final store = await _store(
      _history(DateTime.now()),
      prefs: {
        'resolve.alerts.hours': false,
        'resolve.alerts.milestones': false,
      },
    );
    await _open(tester, store);
    expect(find.textContaining('hard stretch'), findsNothing);

    await _settings(tester, 'Danger hours');
    await tester.tap(find.text('Yes, remind me'));
    await _advance(tester);
    expect(fake.permissionAsked, 1);
    expect(fake.scheduled, isNotEmpty);
    final until = store.dangerHours!.until;
    expect(find.text('Often a hard stretch, until $until.'), findsOneWidget);

    await _settings(tester, 'Danger hours');
    expect(find.text('The heads-up is off.'), findsOneWidget);
    expect(fake.scheduled, isEmpty);
    expect(find.textContaining('hard stretch'), findsNothing);
  });

  testWidgets('says so when Android blocks it', (tester) async {
    final fake = fakeNotifications()..willAllow = false;
    await _open(tester, await _store(_history(DateTime.now())));
    await tester.tap(find.text('Yes, remind me'));
    await _advance(tester);
    expect(find.textContaining('in Android settings first'), findsOneWidget);
    expect(fake.scheduled, isEmpty);
    expect(find.textContaining('hard stretch'), findsNothing);
  });

  testWidgets('says when there is no pattern yet', (tester) async {
    fakeNotifications();
    await _open(tester, await _store(_history(DateTime.now(), days: 2)));
    await _settings(tester, 'Danger hours');
    expect(find.textContaining('No clear pattern yet'), findsOneWidget);
  });
}
