import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resolve/core/format.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/home/home_screen.dart';
import 'package:resolve/features/home/rings/tree_view.dart';
import 'package:resolve/models/mood.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

Future<void> _advance(WidgetTester tester, [int ms = 800]) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<HabitStore> _open(
  WidgetTester tester, {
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
  final store = HabitStore.sample();
  await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
  await _advance(tester, 1500);
  return store;
}

void main() {
  testWidgets('shows the habit, the streak and the next ring', (tester) async {
    await _open(tester);
    expect(find.text('No Social Media'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('days'), findsOneWidget);
    expect(find.textContaining('Ring 13 closes in 19\u00A0h'), findsOneWidget);
    expect(find.text("I'm having a craving"), findsOneWidget);
  });

  group('milestone alerts', () {
    Future<FakeNotifications> open(WidgetTester tester, Duration streak) async {
      final fake = fakeNotifications();
      final start = DateTime.now().toUtc().subtract(streak).toIso8601String();
      SharedPreferences.setMockInitialValues({
        'resolve.habit.v1':
            '{"id":"h","name":"n","startedAt":"$start",'
            '"celebratedMilestones":[1]}',
      });
      final store = await HabitStore.load(await StreakStorage.open());
      await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
      await _advance(tester);
      return fake;
    }

    testWidgets('are not mentioned before the first ring closes',
        (tester) async {
      final fake = await open(tester, const Duration(hours: 23));
      expect(find.byType(AlertDialog), findsNothing);
      expect(fake.permissionAsked, 0);
    });

    testWidgets('are offered once, and no means no', (tester) async {
      final fake = await open(tester, const Duration(days: 2));
      await tester.tap(find.text('No thanks'));
      await _advance(tester);
      expect(fake.permissionAsked, 0);

      await tester.pumpWidget(const SizedBox());
      final store = await HabitStore.load(await StreakStorage.open());
      await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
      await _advance(tester);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('ask Android only after a yes', (tester) async {
      final fake = await open(tester, const Duration(days: 2));
      expect(fake.permissionAsked, 0);
      await tester.tap(find.text('Yes, tell me'));
      await _advance(tester);
      expect(fake.permissionAsked, 1);
    });
  });

  testWidgets('a relapse keeps the old streak until the scar opens',
      (tester) async {
    final store = await _open(tester);
    store.logRelapse(mood: Mood.okay);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('12'), findsOneWidget);
    await _advance(tester, 1200);
    expect(find.text('0'), findsOneWidget);
    // 45 days since the first start, and each relapse took one.
    expect(find.text('Still 42 of 46 days clean.'), findsOneWidget);
    await _advance(tester, 2500);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with reduced motion a relapse shows at once', (tester) async {
    final store = await _open(tester, still: true);
    store.logRelapse(mood: Mood.okay);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging over the rings shows a past day without moving the tree',
      (tester) async {
    await _open(tester);
    final tree = find.byType(TreeView);
    final size = tester.getSize(tree);
    final finger = await tester.startGesture(
      tester.getCenter(tree) + const Offset(0, 60),
    );
    await finger.moveBy(const Offset(0, 25));
    await tester.pump();
    expect(find.textContaining('closes in'), findsNothing);
    expect(
      find.textContaining(RegExp(r'^(A clean day|Relapsed at)')),
      findsOneWidget,
    );
    expect(tester.getSize(tree), size);
    await finger.up();
    await tester.pump();
    expect(find.textContaining('Ring 13 closes in'), findsOneWidget);
  });

  testWidgets('fits small screens and large text', (tester) async {
    for (final scale in [1.0, 1.3, 2.0]) {
      await _open(
        tester,
        size: const Size(640, 1136),
        dpr: 2,
        textScale: scale,
      );
      expect(tester.takeException(), isNull, reason: 'text scale $scale');
      expect(tester.getSize(find.byType(TreeView)).height, greaterThan(100));
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('times follow the clock the phone uses', () {
    String both(int hour, int minute) {
      final t = DateTime(2027, 1, 1, hour, minute);
      return '${Fmt.time(t, use24: true)} ${Fmt.time(t, use24: false)}';
    }

    expect(both(0, 5), '00:05 12:05\u00A0AM');
    expect(both(12, 0), '12:00 12:00\u00A0PM');
    expect(both(23, 40), '23:40 11:40\u00A0PM');
  });

  test('dates show the year only when it is not this year', () {
    final now = DateTime(2027, 1, 1);
    expect(Fmt.date(DateTime(2027, 3, 4), now: now), '4 March');
    expect(Fmt.date(DateTime(2026, 12, 10), now: now), '10 December 2026');
  });
}
