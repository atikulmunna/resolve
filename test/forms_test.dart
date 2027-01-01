import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resolve/app.dart';
import 'package:resolve/core/format.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/home/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

Future<void> _advance(WidgetTester tester, [int ms = 800]) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pump();
  await tester.tap(what);
  await _advance(tester);
}

void _screen(
  WidgetTester tester, {
  Size size = const Size(1080, 2340),
  double dpr = 2.8125,
  double textScale = 1,
}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = dpr;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

Future<HabitStore> _home(WidgetTester tester, {HabitStore? store}) async {
  _screen(tester);
  fakeNotifications();
  final s = store ?? HabitStore.sample();
  await tester.pumpWidget(ResolveApp(store: s));
  await _advance(tester, 1600);
  return s;
}

Future<void> _menu(WidgetTester tester, String item) async {
  await _tap(tester, find.byIcon(Icons.more_horiz));
  await _tap(tester, find.text(item));
}

/// Goes back whole months in the open calendar and picks the 1st.
Future<DateTime> _firstOfMonth(WidgetTester tester, int monthsBack) async {
  for (var i = 0; i < monthsBack; i++) {
    await tester.tap(find.byIcon(Icons.chevron_left));
    await _advance(tester, 500);
  }
  await tester.tap(find.text('1').last);
  await tester.pump();
  await tester.tap(find.text('OK'));
  await _advance(tester);
  final now = DateTime.now();
  return DateTime(now.year, now.month - monthsBack);
}

void main() {
  testWidgets('first run with a start in the past', (tester) async {
    _screen(tester);
    final fake = fakeNotifications();
    SharedPreferences.setMockInitialValues({});
    final store = await HabitStore.load(await StreakStorage.open());
    await tester.pumpWidget(ResolveApp(store: store));
    await _advance(tester, 2500);
    await _tap(tester, find.text('Begin'));

    await tester.enterText(find.byType(TextField).first, 'No smoking');
    await tester.pump();
    await _tap(tester, find.text('Earlier'));
    final day = await _firstOfMonth(tester, 2);
    await _tap(tester, find.text('Not sure'));
    expect(find.text('Earlier'), findsNothing);
    expect(find.textContaining("That's "), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse, reason: 'no keyboard');

    await _tap(tester, find.text('Continue'));
    expect(find.text('No smoking'), findsOneWidget);
    expect(find.textContaining('behind you'), findsOneWidget);

    // Back and forward again keeps everything.
    await tester.binding.handlePopRoute();
    await _advance(tester);
    expect(find.text('No smoking'), findsOneWidget);
    expect(find.textContaining("That's "), findsOneWidget);
    await _tap(tester, find.text('Continue'));
    await _tap(tester, find.text('Start the clock'));
    await _advance(tester, 1500);

    expect(find.byType(HomeScreen), findsOneWidget);
    final start = store.habit.startedAt.toLocal();
    expect((start.year, start.month, start.day), (day.year, day.month, 1));
    final days = DateTime.now().difference(start).inDays;
    expect(find.text('$days'), findsOneWidget);
    // Nothing pops up over the new tree: no question, no old celebration.
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Keep going'), findsNothing);
    expect(fake.permissionAsked, 0);
  });

  testWidgets('a relapse just now', (tester) async {
    final store = await _home(tester);
    await _menu(tester, 'Log a relapse');
    expect(find.textContaining('Your streak of 12 days ends'), findsOneWidget);
    await _tap(tester, find.text('Log relapse'));
    expect(store.relapseCount, 3, reason: 'a mood is needed first');
    await _tap(tester, find.text('Tempted'));
    await _tap(tester, find.text('Log relapse'));
    await _advance(tester, 3200);
    expect(store.relapseCount, 4);
    expect(find.text('Still 42 of 46 days clean.'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('a relapse from before, and undoing it', (tester) async {
    final start = DateTime.now().subtract(const Duration(days: 100));
    final store = HabitStore.sample()
      ..createHabit(name: 'n', startedAt: start);
    await _home(tester, store: store);
    final before = store.habit;
    await _menu(tester, 'Log a relapse');
    await _tap(tester, find.text('Earlier'));
    final day = await _firstOfMonth(tester, 1);
    await _tap(tester, find.text('OK'));
    expect(find.textContaining('Your streak will count from then'),
        findsOneWidget);
    expect(find.text('How did you feel?'), findsOneWidget);
    await _tap(tester, find.text('Okay'));
    await _tap(tester, find.text('Log relapse'));
    await _advance(tester, 1500);

    final at = store.relapses.single.at.toLocal();
    expect((at.month, at.day), (day.month, 1));
    expect(store.habit.startedAt, store.relapses.single.at);
    final days = DateTime.now().difference(at).inDays;
    expect(find.text('$days'), findsOneWidget, reason: 'shown at once');
    // The message must not hide the number it changed.
    final message = find.descendant(
      of: find.byType(SnackBar),
      matching: find.byType(Material),
    );
    expect(
      tester.getRect(message.first).top,
      greaterThan(tester.getRect(find.text('$days')).bottom - 8),
    );
    expect(find.text('Relapse added.'), findsOneWidget);

    await _tap(tester, find.text('Undo'));
    expect(store.relapseCount, 0);
    expect(store.habit.startedAt, before.startedAt);
    expect(find.text('100'), findsOneWidget);
  });

  testWidgets('cancelling the time leaves a relapse at "just now"',
      (tester) async {
    await _home(tester);
    await _menu(tester, 'Log a relapse');
    await _tap(tester, find.text('Earlier'));
    await _tap(tester, find.text('OK'));
    await _tap(tester, find.text('Cancel'));
    expect(find.text('Earlier'), findsOneWidget);
    expect(find.textContaining('Your streak of 12 days ends'), findsOneWidget);
  });

  testWidgets('a relapse before the start is refused with the reason',
      (tester) async {
    // Started a minute from midnight, so an earlier time that day exists.
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day - 40, 23, 59);
    final store = HabitStore.sample()
      ..createHabit(name: 'n', startedAt: start);
    await _home(tester, store: store);
    await _menu(tester, 'Log a relapse');
    await _tap(tester, find.text('Earlier'));
    // The start's own day, typed in.
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await _advance(tester);
    await tester.enterText(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.byType(TextField),
      ),
      '${start.month}/${start.day}/${start.year}',
    );
    await _tap(tester, find.text('OK'));
    await _tap(tester, find.text('OK')); // the current time of day
    if (now.hour == 23 && now.minute == 59) return;
    expect(
      find.textContaining('You started on ${Fmt.moment(start)}'),
      findsOneWidget,
    );
    expect(find.text('Earlier'), findsOneWidget, reason: 'not accepted');
  });

  testWidgets('editing shows the first start and leaves it alone',
      (tester) async {
    final store = await _home(tester);
    final before = store.habit;
    final first = store.firstStartedAt;
    await _menu(tester, 'Edit habit');
    expect(find.text(Fmt.moment(first.toLocal())), findsOneWidget);
    expect(find.textContaining('still counts from your last relapse'),
        findsOneWidget);

    // Through both pickers without changing anything.
    await _tap(tester, find.text(Fmt.moment(first.toLocal())));
    await _tap(tester, find.text('OK'));
    await _tap(tester, find.text('OK'));
    await tester.enterText(find.byType(TextField).first, 'Renamed');
    await tester.pump();
    await _tap(tester, find.text('Save changes'));
    expect(store.habit.name, 'Renamed');
    expect(store.habit.startedAt, before.startedAt);
    expect(store.firstStartedAt, first);
    expect(find.text('Renamed'), findsOneWidget);
  });

  testWidgets('Journey shows days clean', (tester) async {
    await _home(tester);
    await _menu(tester, 'Journey');
    expect(find.text('42'), findsOneWidget);
    expect(find.text('days clean'), findsOneWidget);
    expect(find.text('of 45'), findsOneWidget);
  });

  testWidgets('every step fits small screens and large text', (tester) async {
    for (final scale in [1.0, 1.3, 2.0]) {
      _screen(
        tester,
        size: const Size(640, 1136),
        dpr: 2,
        textScale: scale,
      );
      fakeNotifications();
      SharedPreferences.setMockInitialValues({});
      final store = await HabitStore.load(await StreakStorage.open());
      await tester.pumpWidget(ResolveApp(store: store));
      await _advance(tester, 2500);
      expect(tester.takeException(), isNull, reason: 'welcome at $scale');
      await _tap(tester, find.text('Begin'));
      await tester.enterText(
        find.byType(TextField).first,
        'No scrolling through my phone in bed after midnight',
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'form at $scale');
      await _tap(tester, find.text('Continue'));
      expect(tester.takeException(), isNull, reason: 'send-off at $scale');
      await _tap(tester, find.text('Start the clock'));
      await _advance(tester, 1500);
      await _menu(tester, 'Log a relapse');
      expect(tester.takeException(), isNull, reason: 'relapse at $scale');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
