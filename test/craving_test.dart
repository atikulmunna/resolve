import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resolve/app.dart';
import 'package:resolve/data/backup.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/craving/breath.dart';
import 'package:resolve/features/craving/craving_screen.dart';
import 'package:resolve/features/home/home_screen.dart';
import 'package:resolve/features/home/readout.dart';
import 'package:resolve/features/home/rings/tree.dart';
import 'package:resolve/features/home/rings/tree_painter.dart';
import 'package:resolve/features/home/rings/tree_view.dart';
import 'package:resolve/models/craving.dart';
import 'package:resolve/models/mood.dart';
import 'package:resolve/widgets/toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

final _now = DateTime(2027, 1, 20, 12);

Craving _craving(DateTime at, {int? strength}) => Craving(
  id: '$at',
  habitId: 'h',
  at: at.toUtc(),
  lastedMs: 1000,
  strength: strength,
);

/// Tries of these many days, the last one running until [_now].
Tree _tree(List<double> tries, List<Craving> cravings) {
  var end = _now;
  final attempts = <Attempt>[];
  for (final days in tries.reversed) {
    final length = Duration(minutes: (days * Duration.minutesPerDay).round());
    attempts.insert(0, Attempt(end.subtract(length), length));
    end = end.subtract(length);
  }
  return Tree(attempts: attempts, seed: 7, maxRadius: 160, cravings: cravings);
}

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

/// What the app told Android [about] something. By default, every time it asked
/// to keep the screen on, or stopped asking.
List<Object?> _watchPhone([String about = 'keepAwake']) {
  const channel = MethodChannel('resolve/phone');
  final calls = <Object?>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method == about) calls.add(call.arguments);
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return calls;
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
  fakeNotifications();
  final store = HabitStore.sample();
  await tester.pumpWidget(ResolveApp(store: store));
  await _advance(tester, 1600);
  await _tap(tester, find.text("I'm having a craving"));
  return store;
}

void main() {
  group('the breath', () {
    ({BreathPhase phase, int left, double fill}) at(double seconds) {
      final b = Breath.at(Duration(milliseconds: (seconds * 1000).round()));
      return (phase: b.phase, left: b.left, fill: b.fill);
    }

    test('goes 4 in, 7 held, 8 out, and round again', () {
      expect(at(0), (phase: BreathPhase.inhale, left: 4, fill: 0.0));
      expect(at(3.99).left, 1);
      expect(at(4), (phase: BreathPhase.hold, left: 7, fill: 1.0));
      expect(at(10.99).left, 1);
      expect(at(11), (phase: BreathPhase.exhale, left: 8, fill: 1.0));
      expect(at(18.99).fill, closeTo(0, .01));
      expect(at(19), at(0));
      expect(at(19 * 200 + 5), at(5));
    });

    test('never jumps', () {
      var last = at(0).fill;
      for (var s = 0.0; s < 40; s += .02) {
        expect((at(s).fill - last).abs(), lessThan(.02), reason: '$s s');
        last = at(s).fill;
      }
    });
  });

  group('lights on the tree', () {
    test('sit on the ring of their day, at their time of day', () {
      final at = _now.subtract(const Duration(days: 3, hours: 6)); // 06:00
      final tree = _tree([5.5], [_craving(at)]);
      final light = tree.lights.single;
      final ring = tree.rings.singleWhere((r) => r.r == light.r);
      // 5.5 days ago to 3.25 days ago is 2.25 days in: the third day.
      expect(ring.day, 3);
      expect(ring.beaten, 1);
      expect(light.angle, closeTo(0, 1e-9)); // 6 in the morning, on the right
      expect(tree.rings.fold(0, (sum, r) => sum + r.beaten), 1);
    });

    test('of today sit on the bark until the ring closes', () {
      final cravings = [_craving(_now.subtract(const Duration(hours: 1)))];
      final today = _tree([2.5], cravings);
      expect(today.lights.single.r, today.edge);
      expect(today.lights.single.current, isTrue);
      expect(today.rings.every((r) => r.beaten == 0), isTrue);
    });

    test('of a day that ended in a relapse stay, by the scar', () {
      // The first try ended 1.2 days ago, 3.5 days in.
      final at = _now.subtract(const Duration(days: 1, hours: 6));
      final tree = _tree([3.5, 1.2], [_craving(at)]);
      expect(tree.lights.single.r, tree.scars.single.r);
      expect(tree.lights.single.current, isFalse);
    });

    test('follow their days into shared rings', () {
      final cravings = [
        for (var d = 0; d < 700; d += 10)
          _craving(_now.subtract(Duration(days: d, hours: 1))),
      ];
      final tree = _tree([700.5], cravings);
      expect(tree.lights, hasLength(70));
      // All but today's are counted on a ring.
      expect(tree.rings.fold(0, (sum, r) => sum + r.beaten), 69);
      for (final light in tree.lights) {
        expect(tree.point(light.r, light.angle).distance, lessThan(170.5));
      }
    });

    test('from before the start are left out, not misplaced', () {
      final tree = _tree(
        [2.0],
        [_craving(_now.subtract(const Duration(days: 9)))],
      );
      expect(tree.lights, isEmpty);
    });

    test('are mentioned when the ring is touched', () {
      final at = _now.subtract(const Duration(days: 2, hours: 6));
      final tree = _tree(
        [5.5],
        [_craving(at), _craving(at.add(const Duration(hours: 1)))],
      );
      String note(DayRing r) =>
          pickReading((ring: r, scar: null), currentAttempt: 0).note;
      expect(
        note(tree.rings.firstWhere((r) => r.beaten > 0)),
        'A clean day. 2 cravings beaten.',
      );
      expect(note(tree.rings.first), 'A clean day.');
    });
  });

  group('saved cravings', () {
    test('survive a restart and a backup', () async {
      fakeNotifications();
      SharedPreferences.setMockInitialValues({});
      final store = await HabitStore.load(await StreakStorage.open());
      store.createHabit(name: 'n');
      final id = store.beatCraving(
        since: DateTime.now().subtract(const Duration(minutes: 3)),
      );
      store
        ..describeCraving(id, strength: 4, trigger: Trigger.tired)
        ..logRelapse(mood: Mood.okay);
      await pumpEventQueue();

      final reopened = await HabitStore.load(await StreakStorage.open());
      final saved = reopened.cravings.single;
      expect(saved.strength, 4);
      expect(saved.trigger, Trigger.tired);
      expect(Duration(milliseconds: saved.lastedMs).inMinutes, 3);

      final backup = Backup.decode(Backup.encode(reopened.snapshot));
      expect(backup.cravings.single.toJson(), saved.toJson());
      expect(backup.relapses, hasLength(1));
    });

    test('that are damaged are left out without losing the rest', () async {
      SharedPreferences.setMockInitialValues({
        'resolve.state.v2':
            '{"habit":{"id":"h","name":"n","startedAt":"2027-01-01T00:00:00Z"},'
            '"relapses":[],"cravings":['
            '{"id":"a","habitId":"h","at":"not a date"},'
            '{"id":"b","habitId":"h","at":"2027-01-01T01:00:00Z",'
            '"lastedMs":5,"strength":9,"trigger":"from a later version"}]}',
      });
      final loaded = (await StreakStorage.open()).load();
      expect(loaded.status, LoadStatus.recovered);
      final kept = loaded.data!.cravings.single;
      expect(kept.id, 'b');
      expect(kept.strength, Craving.strongest);
      expect(kept.trigger, isNull);
    });

    test('go with their habit, and come back with Undo', () {
      final store = HabitStore.sample()..beatCraving(since: DateTime.now());
      final before = store.snapshot;
      store.createHabit(name: 'another');
      expect(store.cravings, isEmpty);
      store.restore(before);
      expect(store.cravings, hasLength(1));
    });
  });

  // Android drops the usual feedback when vibration for touches is off.
  testWidgets('breathing can be felt whatever touches do', (tester) async {
    final taps = _watchPhone('tap');
    await _open(tester);
    expect(taps, isEmpty);
    // The breath follows the real clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4100)),
    );
    await tester.pump();
    expect(find.text('Hold'), findsOneWidget);
    expect(taps, [true], reason: 'two taps mean hold');
  });

  testWidgets('a choice can be felt', (tester) async {
    final felt = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    await _open(tester);
    await _tap(tester, find.text('It passed'));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _tap(tester, find.text('Bored'));
    await _tap(tester, find.bySemanticsLabel('4 of 5, Intense'));
    expect(felt, List.filled(2, 'HapticFeedbackType.selectionClick'));
  });

  testWidgets('breathing starts at once, and beating it is saved at once', (
    tester,
  ) async {
    final screen = _watchPhone();
    final store = await _open(tester);
    expect(find.text('Breathe in'), findsOneWidget);
    expect(
      find.text('“Reclaim my attention and my evenings.”'),
      findsOneWidget,
    );
    expect(screen, [true]);

    await _tap(tester, find.text('It passed'));
    expect(store.cravings, hasLength(1), reason: 'before any question');
    expect(screen.last, false);
    expect(find.textContaining('Your first beaten craving'), findsOneWidget);

    await _tap(tester, find.bySemanticsLabel('4 of 5, Intense'));
    await _tap(tester, find.text('Bored'));
    await _tap(tester, find.text('Tired'));
    expect(store.cravings.single.strength, 4);
    expect(store.cravings.single.trigger, Trigger.tired);
    await _tap(tester, find.text('Tired'));
    expect(store.cravings.single.trigger, isNull, reason: 'tapped off');
    expect(store.cravings.single.strength, 4);

    await _tap(tester, find.text('Done'));
    await _advance(tester, 2500);
    expect(find.byType(CravingScreen), findsNothing);
    final tree = tester.widget<TreeView>(find.byType(TreeView));
    expect(tree.cravings, hasLength(1));
    expect(find.bySemanticsLabel(RegExp('1 craving beaten')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the new light flares once Home can be seen again', (
    tester,
  ) async {
    await _open(tester);
    double flare() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint, skipOffstage: false))
        .map((w) => w.painter)
        .whereType<TreePainter>()
        .single
        .spark
        .value;
    await _tap(tester, find.text('It passed'));
    await _advance(tester, 5000); // choosing what set it off takes a while
    await tester.tap(find.text('Done'));
    await _advance(tester, 900);
    expect(flare(), inExclusiveRange(.2, .8));
    await _advance(tester, 2000);
    expect(flare(), 1);
  });

  testWidgets('an older Undo cannot take the new craving away', (tester) async {
    final store = await _open(tester);
    await tester.binding.handlePopRoute();
    await _advance(tester);
    final before = store.snapshot;
    showToast(
      ScaffoldMessenger.of(tester.element(find.byType(HomeScreen))),
      'Letter removed.',
      onUndo: () => store.restore(before),
    );
    await _advance(tester);
    expect(find.text('Undo'), findsOneWidget);
    await _tap(tester, find.text("I'm having a craving"));
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('closing it saves nothing', (tester) async {
    final screen = _watchPhone();
    final store = await _open(tester);
    await _tap(tester, find.byIcon(Icons.close));
    expect(find.byType(CravingScreen), findsNothing);
    expect(store.cravings, isEmpty);
    expect(screen, [true, false]);
  });

  testWidgets('a relapse goes on to the relapse sheet', (tester) async {
    final store = await _open(tester);
    await _tap(tester, find.text('I relapsed'));
    expect(find.byType(CravingScreen), findsNothing);
    expect(find.text('Log a relapse'), findsOneWidget);
    expect(store.cravings, isEmpty);
    await _tap(tester, find.text('Okay'));
    await _tap(tester, find.text('Log relapse'));
    expect(store.relapseCount, 4);
  });

  testWidgets('the widget button does not open it twice', (tester) async {
    final store = await _open(tester);
    showCraving(rootNavigatorKey.currentContext!, store);
    await _advance(tester);
    expect(find.byType(CravingScreen, skipOffstage: false), findsOneWidget);
    await _tap(tester, find.byIcon(Icons.close));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(CravingScreen), findsNothing);
  });

  testWidgets('works with reduced motion, small screens and large text', (
    tester,
  ) async {
    for (final (scale, still) in [(1.0, true), (1.3, false), (2.0, true)]) {
      await _open(
        tester,
        size: const Size(640, 1136),
        dpr: 2,
        textScale: scale,
        still: still,
      );
      expect(tester.takeException(), isNull, reason: 'breathing at $scale');
      final mark = tester.getSize(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is BreathPainter,
        ),
      );
      expect(math.min(mark.width, mark.height), greaterThan(100));
      await _tap(tester, find.text('It passed'));
      expect(tester.takeException(), isNull, reason: 'afterwards at $scale');
      await _tap(tester, find.text('Done'));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Journey counts them and names the usual trigger', (
    tester,
  ) async {
    final store = await _open(tester);
    await _tap(tester, find.byIcon(Icons.close));
    for (final t in [Trigger.bored, Trigger.tired, Trigger.bored]) {
      final id = store.beatCraving(since: DateTime.now());
      store.describeCraving(id, trigger: t);
    }
    await _advance(tester);
    await _tap(tester, find.byIcon(Icons.more_horiz));
    await _tap(tester, find.text('Journey'));
    expect(
      find.textContaining('3 cravings beaten, half of them within a minute.'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('Tired'), 300);
    final most = tester.getTopLeft(find.text('Bored'));
    expect(most.dy, lessThan(tester.getTopLeft(find.text('Tired')).dy));
    expect(find.text('2 times'), findsOneWidget);
  });
}
