import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import 'app.dart';
import 'core/app_lock.dart';
import 'core/milestones.dart';
import 'data/habit_store.dart';
import 'data/streak_storage.dart';
import 'features/craving/craving_screen.dart';
import 'models/craving.dart';
import 'models/habit.dart';
import 'models/letter.dart';
import 'models/mood.dart';
import 'models/relapse.dart';
import 'models/snapshot.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load persisted state before first paint so the timer is correct
  // immediately on launch (FR-7 / NFR-3).
  final storage = await StreakStorage.open();
  final store = await HabitStore.load(storage);
  await AppLock.instance.load();

  // Demo/marketing build: seed a streak 10s shy of 30 days (so the milestone
  // page opens by itself) plus mock relapses for the tree + Journey. Enabled
  // only with `--dart-define=SEED_DEMO=true`; a no-op in normal builds.
  if (const bool.fromEnvironment('SEED_DEMO')) {
    _seedDemo(store);
  }

  if (store.isConfigured) {
    // Neither of these may hold up the first frame, and the pictures for the
    // widget wait until the tree has grown in.
    unawaited(store.syncAlerts());
    Timer(const Duration(seconds: 3), store.syncWidget);
  }

  // Portrait only (SRS §2.3).
  unawaited(
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]),
  );

  // Draw behind the system bars, with light icons on black.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // The widget's "Breathe" opens craving mode (resolve://panic), whether the app
  // was running or not. Also while it is locked.
  void handlePanic(Uri? uri) {
    if (uri?.host != 'panic' || !store.isConfigured) return;
    // The tap can arrive before the news that the app is back in front. Lock
    // first if it has to, so that the breathing opens in front of that.
    AppLock.instance.cameBack();
    // Defer to after the frame so the navigator/Home is mounted.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null) showCraving(ctx, store);
    });
  }

  HomeWidget.widgetClicked.listen(handlePanic);
  unawaited(HomeWidget.initiallyLaunchedFromHomeWidget().then(handlePanic));

  runApp(ResolveApp(store: store));
}

/// Overwrite the store with a demo streak + mock relapse history for screenshots.
/// Re-seeds on every launch so the near-milestone crossing can be re-captured.
void _seedDemo(HabitStore store) {
  final now = DateTime.now().toUtc();
  final start = now.subtract(
    const Duration(days: 29, hours: 23, minutes: 59, seconds: 50),
  );

  // A relapse at a given days-ago and local hour, so Journey's time-of-day
  // insight has spread.
  DateTime at(int daysAgo, int hour) {
    final d = DateTime.now().subtract(Duration(days: daysAgo));
    return DateTime(d.year, d.month, d.day, hour, 30).toUtc();
  }

  // Each try starts where the one before it ended. Most-recent first.
  final log = [
    (
      start,
      Mood.tempted,
      'Late-night boredom scroll after everyone went to bed.',
    ),
    (at(47, 15), Mood.crushed, 'Rough day at work, wanted to numb out.'),
    (at(68, 8), Mood.okay, 'Opened the app on autopilot before I noticed.'),
    (at(85, 21), Mood.tempted, 'Reflex reach while waiting in a queue.'),
  ];
  const habitId = 'demo-habit';
  final relapses = <Relapse>[
    for (final (i, (at, mood, note)) in log.indexed)
      Relapse(
        id: 'd${i + 1}',
        habitId: habitId,
        at: at,
        reachedMs: i + 1 < log.length
            ? at.difference(log[i + 1].$1).inMilliseconds
            : const Duration(days: 6).inMilliseconds,
        mood: mood,
        note: note,
      ),
  ];
  final cravings = <Craving>[
    for (final (i, (daysAgo, hour, strength, trigger)) in const [
      (1, 22, 3, Trigger.bored),
      (3, 21, 5, Trigger.stressed),
      (6, 23, 4, Trigger.tired),
      (8, 14, 2, Trigger.people),
      (12, 22, 4, Trigger.bored),
      (17, 20, 3, Trigger.lonely),
      (21, 23, 5, Trigger.bored),
      (38, 21, 2, Trigger.reminder),
      (55, 22, 4, Trigger.bored),
    ].indexed)
      Craving(
        id: 'c$i',
        habitId: habitId,
        at: at(daysAgo, hour),
        lastedMs: Duration(minutes: 4 + i % 5).inMilliseconds,
        strength: strength,
        trigger: trigger,
      ),
  ];
  final habit = Habit(
    id: habitId,
    name: 'No Social Media',
    why: 'Reclaim my attention and my evenings.',
    startedAt: start,
    treeSeed: 29,
    bestStreakMs: [for (final r in relapses) r.reachedMs].reduce(math.max),
    celebratedMilestones: Milestone.within(29),
  );

  final letter = Letter(
    text:
        "You know this feeling. It comes, it gets loud, and then it goes. "
        "Every time.\n\nRight now I'm writing this after a whole evening with a "
        "book, and I feel like myself again. Don't trade that for ten minutes "
        "of scrolling.\n\nPut the phone in the other room. I'm proud of you.",
    sealedAt: at(12, 22),
  );
  store.restore(
    Snapshot(habit, relapses: relapses, cravings: cravings, letter: letter),
  );
}
