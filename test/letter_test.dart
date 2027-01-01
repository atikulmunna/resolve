import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resolve/app.dart';
import 'package:resolve/data/backup.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/craving/craving_screen.dart';
import 'package:resolve/features/home/home_screen.dart';
import 'package:resolve/features/letter/letter_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

const _words = 'Put the phone in the other room.';

Future<void> _advance(WidgetTester tester, [int ms = 1000]) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  final what = find.text(label);
  await tester.ensureVisible(what);
  await tester.pump();
  await tester.tap(what);
  await _advance(tester);
}

Future<void> _menu(WidgetTester tester, String label) async {
  await tester.tap(find.byIcon(Icons.more_horiz));
  await _advance(tester);
  await _tap(tester, label);
}

/// Android's own back button or gesture.
Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _advance(tester);
}

Future<HabitStore> _open(
  WidgetTester tester, {
  String? letter,
  Size size = const Size(1080, 2340),
  double dpr = 2.8125,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = dpr;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  fakeNotifications();
  final store = HabitStore.sample();
  if (letter != null) store.sealLetter(letter);
  await tester.pumpWidget(ResolveApp(store: store));
  await _advance(tester, 1600);
  return store;
}

/// Nothing on or behind the screen shows or reads out the letter.
void _expectHidden() {
  expect(
    find.textContaining(_words, findRichText: true, skipOffstage: false),
    findsNothing,
  );
  expect(find.bySemanticsLabel(RegExp(_words)), findsNothing);
}

void main() {
  group('the saved letter', () {
    setUp(() {
      fakeNotifications();
      SharedPreferences.setMockInitialValues({});
    });

    Future<HabitStore> reopen() async {
      await pumpEventQueue();
      return HabitStore.load(await StreakStorage.open());
    }

    test('survives a restart and a backup', () async {
      (await reopen())
        ..createHabit(name: 'n')
        ..sealLetter('  $_words\n\nReally.  ');
      final store = await reopen();
      expect(store.letter!.text, '$_words\n\nReally.');
      expect(DateTime.now().difference(store.letter!.sealedAt).inMinutes, 0);
      final backup = Backup.decode(Backup.encode(store.snapshot));
      expect(backup.letter!.toJson(), store.letter!.toJson());
    });

    test('stays sealed while a new one is being written', () async {
      (await reopen())
        ..createHabit(name: 'n')
        ..sealLetter('old')
        ..keepLetterDraft('ne');
      var store = await reopen();
      expect((store.letter!.text, store.letterDraft), ('old', 'ne'));
      store.sealLetter('new');
      store = await reopen();
      expect((store.letter!.text, store.letterDraft), ('new', null));
    });

    test('goes with its habit, and comes back with Undo', () {
      final store = HabitStore.sample()
        ..sealLetter(_words)
        ..keepLetterDraft('draft');
      final before = store.snapshot;
      store.createHabit(name: 'another');
      expect((store.letter, store.letterDraft), (null, null));
      store.restore(before);
      expect((store.letter!.text, store.letterDraft), (_words, 'draft'));
    });

    test('is not expected in data from 1.0.5', () async {
      final saved = HabitStore.sample().snapshot.toJson()
        ..remove('letter')
        ..remove('letterDraft');
      SharedPreferences.setMockInitialValues({
        'resolve.state.v2': jsonEncode(saved),
      });
      final loaded = (await StreakStorage.open()).load();
      expect(loaded.status, LoadStatus.ok);
      expect(loaded.data!.relapses, hasLength(3));
      expect(loaded.data!.letter, isNull);
    });

    test('that is damaged does not take the streak with it', () async {
      SharedPreferences.setMockInitialValues({
        'resolve.state.v2':
            '{"habit":{"id":"h","name":"n","startedAt":"2027-01-01T00:00:00Z"},'
            '"relapses":[null],"letter":{"text":5},"letterDraft":7}',
      });
      final loaded = (await StreakStorage.open()).load();
      expect(loaded.status, LoadStatus.recovered);
      expect(loaded.data!.habit.name, 'n');
      expect(loaded.data!.relapses, isEmpty);
      expect((loaded.data!.letter, loaded.data!.letterDraft), (null, null));
    });
  });

  testWidgets('a letter is written, sealed, and opens only during a craving', (
    tester,
  ) async {
    final store = await _open(tester);
    await _menu(tester, 'Letter to yourself');
    await tester.tap(find.text('Seal it'));
    await _advance(tester);
    expect(store.letter, isNull, reason: 'nothing written yet');

    await tester.enterText(find.byType(TextField), _words);
    await _advance(tester, 200);
    await _tap(tester, 'Seal it');
    expect(store.letter!.text, _words);
    expect(find.text('Sealed'), findsOneWidget);
    _expectHidden();
    await _tap(tester, 'Done');
    expect(find.byType(LetterScreen), findsNothing);
    _expectHidden();

    await tester.tap(find.byIcon(Icons.more_horiz));
    await _advance(tester);
    expect(find.text('Sealed'), findsOneWidget);
    await _tap(tester, 'Letter to yourself');
    expect(find.text('Your letter is sealed'), findsOneWidget);
    _expectHidden();
    await _systemBack(tester);

    await _tap(tester, "I'm having a craving");
    _expectHidden();
    await _tap(tester, 'Open your letter');
    expect(find.text(_words), findsOneWidget);

    // Back leads to the breathing, not out of craving mode.
    await _systemBack(tester);
    expect(find.byType(CravingScreen), findsOneWidget);
    _expectHidden();
    expect(find.text('I relapsed'), findsOneWidget);

    await _tap(tester, 'Open your letter');
    await _tap(tester, 'It passed');
    expect(store.cravings, hasLength(1));
    _expectHidden();
    expect(find.text('Write a letter for next time'), findsNothing);
    await _systemBack(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(CravingScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unfinished letter is kept', (tester) async {
    final store = await _open(tester);
    await _menu(tester, 'Letter to yourself');
    await tester.enterText(find.byType(TextField), 'Dear');
    await _systemBack(tester);
    expect(store.letterDraft, 'Dear');
    expect(tester.takeException(), isNull);

    await _menu(tester, 'Letter to yourself');
    expect(find.text('Dear'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Dear me');
    // The app goes to the background, where Android may end it.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(store.letterDraft, 'Dear me');
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await _advance(tester);

    await tester.enterText(find.byType(TextField), '  ');
    await _systemBack(tester);
    expect(store.letterDraft, isNull);
  });

  testWidgets('a sealed letter can be replaced or removed', (tester) async {
    final store = await _open(tester, letter: _words);
    await _menu(tester, 'Letter to yourself');
    await _tap(tester, 'Write a new one');
    _expectHidden();
    expect(
      find.text('Your sealed letter stays until you seal this one.'),
      findsOneWidget,
    );
    // Changing your mind leaves the old one alone.
    await _systemBack(tester);
    expect((store.letter!.text, store.letterDraft), (_words, null));

    await _menu(tester, 'Letter to yourself');
    await _tap(tester, 'Remove it');
    expect(store.letter, isNull);
    await _tap(tester, 'Undo');
    expect(store.letter!.text, _words);
  });

  testWidgets('beating a craving is the moment to write one', (tester) async {
    final store = await _open(tester);
    await _tap(tester, "I'm having a craving");
    expect(find.text('Open your letter'), findsNothing);
    await _tap(tester, 'It passed');
    await _tap(tester, 'Write a letter for next time');
    expect(find.byType(LetterScreen), findsOneWidget);
    expect(find.byType(CravingScreen), findsNothing);
    expect(store.cravings, hasLength(1));
    await tester.enterText(find.byType(TextField), _words);
    await _advance(tester, 200);
    await _tap(tester, 'Seal it');
    await _tap(tester, 'Done');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(store.letter!.text, _words);
  });

  testWidgets('breathing goes on quietly behind an open letter', (
    tester,
  ) async {
    var taps = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') taps++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _open(tester, letter: _words);
    await _tap(tester, "I'm having a craving");
    await _tap(tester, 'Open your letter');
    final opened = taps;
    // Coming back from the background must not start it again.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await _advance(tester, 3000);
    expect(taps, opened);
    expect(tester.binding.transientCallbackCount, 0, reason: 'nothing moves');
    await _tap(tester, 'Back to breathing');
    expect(tester.binding.transientCallbackCount, greaterThan(0));
  });

  testWidgets('a new habit says the letter goes too', (tester) async {
    await _open(tester, letter: _words);
    await _menu(tester, 'Settings');
    await _tap(tester, 'Start a new habit');
    await tester.enterText(find.byType(TextField).first, 'Another');
    await _advance(tester, 200);
    await _tap(tester, 'Start the clock');
    expect(find.textContaining('3 relapses and your letter'), findsOneWidget);
  });

  testWidgets('fits small screens, large text and a long letter', (
    tester,
  ) async {
    final long = List.filled(60, _words).join(' ');
    for (final scale in [1.0, 1.3, 2.0]) {
      final store = await _open(
        tester,
        size: const Size(640, 1136),
        dpr: 2,
        textScale: scale,
      );
      await _menu(tester, 'Letter to yourself');
      tester.view.viewInsets = const FakeViewPadding(bottom: 520); // keyboard
      await tester.enterText(find.byType(TextField), long);
      await _advance(tester);
      expect(tester.takeException(), isNull, reason: 'writing at $scale');
      tester.view.viewInsets = FakeViewPadding.zero;
      await _advance(tester);
      await _tap(tester, 'Seal it');
      expect(tester.takeException(), isNull, reason: 'sealed at $scale');
      await _tap(tester, 'Done');
      await _tap(tester, "I'm having a craving");
      expect(tester.takeException(), isNull, reason: 'breathing at $scale');
      await _tap(tester, 'Open your letter');
      expect(find.text(long), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'reading at $scale');
      expect(store.letter!.text, long);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
