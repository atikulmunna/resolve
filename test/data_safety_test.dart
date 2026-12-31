import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resolve/app.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/home/home_screen.dart';
import 'package:resolve/features/onboarding/onboarding_flow.dart';
import 'package:resolve/features/recovery/recovery_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app animates forever, so step through time instead of settling.
Future<void> _advance(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

Future<HabitStore> _submitNewHabit(WidgetTester tester) async {
  _phoneSize(tester);
  final store = HabitStore.sample();
  await tester.pumpWidget(ResolveApp(store: store));
  await _advance(tester);
  await tester.tap(find.text('NEW'));
  await _advance(tester);
  await tester.enterText(find.byType(TextField).first, 'No Smoking');
  await tester.pump();
  await tester.tap(find.text('START THE CLOCK'));
  await _advance(tester);
  return store;
}

void main() {
  testWidgets('a new habit warns first, and cancelling changes nothing',
      (tester) async {
    final store = await _submitNewHabit(tester);
    expect(find.text('Replace your current habit?'), findsOneWidget);
    expect(find.textContaining('3 logged relapses'), findsOneWidget);
    expect(store.relapseCount, 3, reason: 'nothing is erased before the answer');

    await tester.tap(find.text('KEEP MY STREAK'));
    await _advance(tester);
    expect(store.habit.name, 'No Social Media');
    expect(store.relapseCount, 3);
  });

  testWidgets('replacing a habit can be undone', (tester) async {
    final store = await _submitNewHabit(tester);
    final before = HabitStore.sample().habit;

    await tester.tap(find.text('REPLACE'));
    await _advance(tester);
    expect(store.habit.name, 'No Smoking');
    expect(store.relapseCount, 0);

    await tester.tap(find.text('UNDO'));
    await _advance(tester);
    expect(store.habit.name, 'No Social Media');
    expect(store.relapseCount, 3);
    expect(store.habit.bestStreakMs, before.bestStreakMs);
    expect(
      store.habit.startedAt.difference(before.startedAt).inMinutes.abs(),
      lessThan(1),
    );
  });

  testWidgets('unreadable data shows recovery, not onboarding', (tester) async {
    _phoneSize(tester);
    SharedPreferences.setMockInitialValues({'resolve.state.v2': 'not json'});
    final store = await HabitStore.load(await StreakStorage.open());
    await tester.pumpWidget(ResolveApp(store: store));
    await _advance(tester);
    expect(find.byType(RecoveryScreen), findsOneWidget);
    expect(find.byType(OnboardingFlow), findsNothing);

    await tester.tap(find.text('Start fresh'));
    await _advance(tester);
    expect(find.byType(OnboardingFlow), findsOneWidget);
  });

  testWidgets('a first run still goes to onboarding', (tester) async {
    _phoneSize(tester);
    SharedPreferences.setMockInitialValues({});
    final store = await HabitStore.load(await StreakStorage.open());
    await tester.pumpWidget(ResolveApp(store: store));
    await _advance(tester);
    expect(find.byType(OnboardingFlow), findsOneWidget);
    expect(find.byType(RecoveryScreen), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);
  });
}
