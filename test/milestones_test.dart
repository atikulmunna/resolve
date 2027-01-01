import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resolve/core/milestones.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/home/home_screen.dart';
import 'package:resolve/features/journey/journey_screen.dart';
import 'package:resolve/features/journey/milestone_grid.dart';
import 'package:resolve/features/milestone/milestone_screen.dart';
import 'package:resolve/features/share/share_picture.dart';
import 'package:resolve/features/share/share_screen.dart';
import 'package:resolve/models/craving.dart';
import 'package:resolve/models/habit.dart';
import 'package:resolve/models/mood.dart';
import 'package:resolve/models/relapse.dart';
import 'package:resolve/models/snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

Future<void> _advance(WidgetTester tester, [int ms = 1000]) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// [tries] are finished streaks in days, oldest first; then [days] until now.
Snapshot _data(
  double days, {
  List<double> tries = const [],
  Set<int>? celebrated,
  int cravings = 0,
  String name = 'No secrets',
  String? why = 'My reason',
  String? note = 'A private note',
}) {
  Duration of(double days) =>
      Duration(minutes: (days * Duration.minutesPerDay).round());
  final start = DateTime.now().toUtc().subtract(of(days));
  final relapses = <Relapse>[];
  var at = start;
  for (final (i, length) in tries.reversed.indexed) {
    relapses.add(
      Relapse(
        id: 'r$i',
        habitId: 'h',
        at: at,
        reachedMs: of(length).inMilliseconds,
        mood: Mood.values[i % Mood.values.length],
        note: note,
      ),
    );
    at = at.subtract(of(length));
  }
  return Snapshot(
    Habit(
      id: 'h',
      name: name,
      why: why,
      startedAt: start,
      treeSeed: 29,
      bestStreakMs: of(tries.fold(0, math.max)).inMilliseconds,
      celebratedMilestones: celebrated ?? Milestone.within(days.floor()),
    ),
    relapses: relapses,
    cravings: [
      for (var i = 0; i < cravings; i++)
        Craving(
          id: 'c$i',
          habitId: 'h',
          at: start.add(Duration(hours: 5 * i + 1)),
          lastedMs: 60000 * (i + 1),
          strength: i % 5 + 1,
          trigger: Trigger.values[i % 3],
        ),
    ],
  );
}

Future<HabitStore> _store(Snapshot data) async {
  SharedPreferences.setMockInitialValues({
    'resolve.alerts.milestones': false,
    'resolve.alerts.hours': false,
  });
  final storage = await StreakStorage.open();
  await storage.save(data);
  return HabitStore.load(storage);
}

Future<void> _show(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(1080, 2340),
  double dpr = 2.8125,
  double textScale = 1,
  bool still = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = dpr;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: still);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(MaterialApp(home: screen));
  await _advance(tester, 1500);
}

Future<Uint8List> _png(SharePicture picture) async {
  final image = await picture.toImage();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  expect((image.width, image.height), (1080, 1350));
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  group('milestones', () {
    test('go on every year after the first', () {
      expect(
        [for (final m in Milestone.track(364)) m.days],
        [1, 3, 7, 14, 30, 60, 90, 180, 365],
      );
      expect(Milestone.next(0).days, 1);
      expect(Milestone.next(41).days, 60);
      expect(Milestone.next(365).days, 730);
      expect(Milestone.next(4000).days, 4015);
      expect(Milestone.last(0), isNull);
      expect(Milestone.last(41)!.days, 30);
      expect(Milestone.last(800)!.name, '2 years');
      expect(Milestone.within(14), {1, 3, 7, 14});
      expect(Milestone.within(1100).length, 11);
    });

    test('are announced ahead, without giving anything away', () async {
      final fake = fakeNotifications(allowed: true);
      for (final (days, ahead) in [
        (.5, [1, 3, 7, 14, 30, 60, 90, 180, 365]),
        (41.0, [60, 90, 180, 365]),
        (400.0, [730]),
      ]) {
        final store = await _store(_data(days));
        SharedPreferences.setMockInitialValues({});
        await store.syncAlerts();
        expect(fake.scheduled.keys, unorderedEquals(ahead));
        for (final MapEntry(key: m, value: n) in fake.scheduled.entries) {
          // The plugin counts in whole seconds.
          final after = n.at.difference(store.habit.startedAt);
          expect((after.inMilliseconds / 1000).ceil(), m * 86400);
          expect(
            '${n.title} ${n.body}'.toLowerCase(),
            isNot(
              anyOf([
                contains('secrets'),
                contains('craving'),
                contains('relapse'),
                contains('habit'),
              ]),
            ),
          );
        }
      }
    });
  });

  group('the moment', () {
    setUp(fakeNotifications);

    testWidgets('comes once, and only for the newest', (tester) async {
      // 20 days in, and nothing was ever shown: two weeks, not one day.
      final store = await _store(_data(20, celebrated: {}));
      await _show(tester, HomeScreen(store: store));
      await _advance(tester, 4000);
      expect(find.byType(MilestoneScreen), findsOneWidget);
      expect(find.textContaining('Two weeks.'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      await tester.tap(find.text('Keep going'));
      await _advance(tester, 2000);
      expect(find.byType(MilestoneScreen), findsNothing);
      expect(store.habit.celebratedMilestones, {1, 3, 7, 14});
    });

    testWidgets('does not come back after an update from 1.0', (tester) async {
      final store = await _store(_data(41, celebrated: {30}));
      await _show(tester, HomeScreen(store: store));
      await _advance(tester, 2000);
      expect(find.byType(MilestoneScreen), findsNothing);
    });

    testWidgets('waits until an open menu is closed', (tester) async {
      final store = await _store(_data(6.9));
      await _show(tester, HomeScreen(store: store));
      await tester.tap(find.byIcon(Icons.more_horiz));
      await _advance(tester);
      store.restore(_data(7.01, celebrated: {1, 3}));
      await _advance(tester);
      expect(find.byType(MilestoneScreen), findsNothing);
      await tester.tapAt(const Offset(40, 40));
      await _advance(tester, 2000);
      expect(find.textContaining('One week.'), findsOneWidget);
    });

    testWidgets('counts up with its dates, or is simply there', (tester) async {
      final store = await _store(_data(30.01));
      final month = Milestone.last(30)!;
      for (final still in [false, true]) {
        await _show(
          tester,
          MilestoneScreen(store: store, milestone: month, reached: true),
          still: still,
        );
        expect(find.text('30'), still ? findsOneWidget : findsNothing);
        await _advance(tester, 2500);
        expect(find.text('30'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('Journey', () {
    setUp(fakeNotifications);

    testWidgets('shows the record and every try', (tester) async {
      final store = await _store(_data(9.5, tries: [18, 40], cravings: 5));
      await _show(tester, JourneyScreen(store: store));
      expect(find.text('65'), findsOneWidget);
      expect(find.text('of 67'), findsOneWidget);
      expect(
        find.text(
          'Longest streak: 40 days. 5 cravings beaten, half of them within '
          '3 minutes.',
        ),
        findsOneWidget,
      );
      expect(find.text('Two weeks in 5 days.'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('18 days'), 300);
      expect(find.text('9 days'), findsOneWidget);
      expect(find.text('40 days'), findsOneWidget);
      expect(find.textContaining('A private note'), findsNWidgets(2));
    });

    testWidgets('looks back at a milestone from an earlier try', (
      tester,
    ) async {
      final store = await _store(_data(9.5, tries: [18, 40]));
      await _show(tester, JourneyScreen(store: store));
      // Two months were never reached.
      await tester.tap(find.text('60'));
      await _advance(tester);
      expect(find.byType(MilestoneScreen), findsNothing);
      await tester.tap(find.text('30'));
      await _advance(tester, 4000);
      expect(find.textContaining('One month.'), findsOneWidget);
      expect(find.text('Keep going'), findsNothing);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await _advance(tester);
      expect(find.byType(JourneyScreen), findsOneWidget);
    });

    testWidgets('a best streak whose try was lost still counts, but has no '
        'ring to look at', (tester) async {
      final data = _data(9.5, tries: [18]);
      final lost = Snapshot(
        data.habit.copyWith(
          bestStreakMs: const Duration(days: 100).inMilliseconds,
        ),
        relapses: data.relapses,
      );
      await _show(tester, JourneyScreen(store: await _store(lost)));
      expect(
        find.bySemanticsLabel('Two months, reached in an earlier try'),
        findsOneWidget,
      );
      await tester.tap(find.text('60'));
      await _advance(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(MilestoneScreen), findsNothing);
      await tester.tap(find.text('14'));
      await _advance(tester);
      expect(find.byType(MilestoneScreen), findsOneWidget);
    });

    testWidgets('on the very first day', (tester) async {
      final store = await _store(_data(.2));
      await _show(tester, JourneyScreen(store: store));
      expect(find.textContaining('One day in 19\u00A0h'), findsOneWidget);
      expect(find.text('When it gets hard'), findsNothing);
      expect(find.byIcon(Icons.share_outlined), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('holds any history', (tester) async {
      final store = await _store(
        _data(
          2000,
          tries: [for (var i = 0; i < 400; i++) i % 9 + .3],
          cravings: 900,
        ),
      );
      await _show(tester, JourneyScreen(store: store));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -9000));
      await _advance(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('the picture', () {
    testWidgets('is the same whatever the habit is called', (tester) async {
      await tester.runAsync(() async {
        // One moment for both, so that only the words differ.
        final base = _data(12.5, tries: [18, 6], cravings: 6).toJson();
        Future<HabitStore> named(String name, String? why, String? note) =>
            _store(
              Snapshot.fromJson({
                ...base,
                'habit': {...base['habit'] as Map<String, dynamic>}
                  ..['name'] = name
                  ..['why'] = why,
                'relapses': [
                  for (final r in base['relapses'] as List)
                    {...r as Map<String, dynamic>, 'note': note},
                ],
              }),
            );
        final a = await named('No secrets', 'My reason', 'Argued at home');
        final b = await named('Something else entirely', null, null);
        for (final of in [SharePicture.streak, SharePicture.whole]) {
          expect(await _png(of(a)!), await _png(of(b)!));
        }
      });
    });

    testWidgets('of a streak says nothing about relapses or cravings', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final data = _data(12.5, tries: [18, 6], cravings: 6);
        final spotless = Snapshot(data.habit);
        final a = SharePicture.streak(await _store(data))!;
        final b = SharePicture.streak(await _store(spotless))!;
        expect(await _png(a), await _png(b));
        expect((a.big, a.unit, a.under), ('12', 'days', 'in a row'));
        expect(SharePicture.whole(await _store(spotless)), isNull);

        // The whole tree really is another picture.
        final whole = SharePicture.whole(await _store(data))!;
        expect((whole.big, whole.under), ('34', 'of 36'));
        expect(await _png(whole), isNot(await _png(a)));
      });
    });

    testWidgets('is sent as one file and no words', (tester) async {
      final dir = Directory.systemTemp.createTempSync('resolve_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final shared = <Map<Object?, Object?>>[];
      var bytes = Uint8List(0);
      final messenger = tester.binding.defaultBinaryMessenger;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const share = MethodChannel('dev.fluttercommunity.plus/share');
      messenger
        ..setMockMethodCallHandler(paths, (_) async => dir.path)
        ..setMockMethodCallHandler(share, (call) async {
          shared.add(call.arguments as Map);
          bytes = File(
            ((call.arguments as Map)['paths']! as List).single as String,
          ).readAsBytesSync();
          return '';
        });
      addTearDown(() {
        messenger
          ..setMockMethodCallHandler(paths, null)
          ..setMockMethodCallHandler(share, null);
      });

      final store = await _store(_data(12.5, tries: [18, 6], cravings: 6));
      await _show(tester, ShareScreen(store: store));
      expect(
        find.text(
          "Without relapses or cravings. Your habit's name isn't on it.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Whole tree'));
      await tester.pump();
      expect(
        find.text(
          'Also shows your relapses and the cravings you beat. '
          "Your habit's name isn't on it.",
        ),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('Share picture'));
        for (var i = 0; i < 50 && shared.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
      await _advance(tester);
      final sent = shared.single;
      expect(sent['mimeTypes'], ['image/png']);
      expect(
        (sent['text'], sent['subject'], sent['title']),
        (null, null, null),
      );
      final path = (sent['paths']! as List).single as String;
      expect(path, endsWith('/rings.png'));
      expect(File(path).existsSync(), isFalse, reason: 'no copy stays behind');

      // Nothing hides in the file either: only the picture's own parts.
      final parts = <String>{};
      for (var at = 8; at < bytes.length;) {
        final length = ByteData.sublistView(bytes, at, at + 4).getUint32(0);
        parts.add(String.fromCharCodes(bytes, at + 4, at + 8));
        at += length + 12;
      }
      expect(
        parts.difference({'IHDR', 'sBIT', 'sRGB', 'IDAT', 'IEND'}),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('milestones stand in threes, or in pairs with very large text', (
    tester,
  ) async {
    for (final scale in [1.0, 1.5, 2.0]) {
      await _show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: MilestoneGrid(
              seed: 1,
              streak: const Duration(days: 41),
              best: 41,
              kept: 41,
              onOpen: (_) {},
            ),
          ),
        ),
        size: const Size(544, 1136), // a small phone, without the margins
        dpr: 2,
        textScale: scale,
      );
      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(top('One day'), top('Three days'));
      expect(top('One day') < top('One week'), scale == 2, reason: '$scale');
      // TalkBack can open what it calls a button.
      expect(
        tester.getSemantics(find.bySemanticsLabel('One month, reached')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Two months, next')),
        isSemantics(isButton: false, hasTapAction: false),
      );
    }
  });

  testWidgets('everything fits small screens and large text', (tester) async {
    fakeNotifications();
    final store = await _store(_data(41.5, tries: [18, 6], cravings: 9));
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final (name, screen) in [
        ('journey', JourneyScreen(store: store)),
        ('share', ShareScreen(store: store)),
        for (final reached in [true, false])
          (
            'milestone',
            MilestoneScreen(
              store: store,
              milestone: Milestone.last(41)!,
              reached: reached,
            ),
          ),
      ]) {
        await _show(
          tester,
          screen,
          size: const Size(640, 1136),
          dpr: 2,
          textScale: scale,
          still: true,
        );
        expect(tester.takeException(), isNull, reason: '$name at $scale');
        if (name == 'journey') {
          for (var i = 0; i < 8; i++) {
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -450),
            );
            await _advance(tester, 300);
            expect(tester.takeException(), isNull, reason: 'down at $scale');
          }
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });
}
