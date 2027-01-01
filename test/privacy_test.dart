import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resolve/app.dart';
import 'package:resolve/core/app_lock.dart';
import 'package:resolve/core/milestones.dart';
import 'package:resolve/core/widget_bridge.dart';
import 'package:resolve/data/habit_store.dart';
import 'package:resolve/data/streak_storage.dart';
import 'package:resolve/features/craving/craving_screen.dart';
import 'package:resolve/features/home/home_screen.dart';
import 'package:resolve/features/lock/lock_screen.dart';
import 'package:resolve/models/craving.dart';
import 'package:resolve/models/habit.dart';
import 'package:resolve/models/letter.dart';
import 'package:resolve/models/snapshot.dart';
import 'package:resolve/widgets/toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notifications.dart';

/// What Android would answer, and what it was told.
class _FakePhone {
  _FakePhone() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('resolve/phone');
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add((call.method, call.arguments));
      return switch (call.method) {
        'hasScreenLock' => screenLock,
        'unlock' => knowsPin,
        'isDiscreet' => discreet,
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') closed++;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  }

  bool screenLock = true;
  bool knowsPin = true;
  bool discreet = false;
  final calls = <(String, Object?)>[];

  /// How often the app closed itself.
  int closed = 0;

  int count(String method) => calls.where((c) => c.$1 == method).length;
}

const _name = 'No secrets';
const _why = 'My private reason';
const _letter = 'Words for my eyes only';

Snapshot _data({int days = 41, int cravings = 2, int strength = 3}) {
  final start = DateTime.now().toUtc().subtract(Duration(days: days, hours: 3));
  return Snapshot(
    Habit(
      id: 'h',
      name: _name,
      why: _why,
      startedAt: start,
      treeSeed: 29,
      celebratedMilestones: Milestone.within(days),
    ),
    cravings: [
      for (var i = 0; i < cravings; i++)
        Craving(
          id: 'c$i',
          habitId: 'h',
          at: start.add(Duration(hours: 30 * i + 5)),
          lastedMs: 240000,
          strength: strength,
          trigger: Trigger.bored,
        ),
    ],
    letter: Letter(text: _letter, sealedAt: start),
  );
}

Future<void> _advance(WidgetTester tester, [int ms = 1000]) async {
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

Future<HabitStore> _open(
  WidgetTester tester, {
  required bool locked,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.8125;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  fakeNotifications();
  SharedPreferences.setMockInitialValues({
    'resolve.alerts.offered': true,
    'resolve.lock': locked,
  });
  AppLock.reset();
  await AppLock.instance.load();
  final store = HabitStore.sample()..restore(_data());
  await tester.pumpWidget(ResolveApp(store: store));
  await _advance(tester, 1600);
  return store;
}

Future<void> _leaveFor(WidgetTester tester, Duration away) async {
  final binding = tester.binding;
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    binding.handleAppLifecycleStateChanged(state);
  }
  AppLock.instance.left(DateTime.now().subtract(away));
  for (final state in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
}

/// Nothing of the user's own may be anywhere on screen.
void _expectNothingPrivate() {
  for (final words in [_name, _why, _letter, '41', 'I relapsed']) {
    expect(find.textContaining(words), findsNothing, reason: words);
  }
  expect(find.textContaining('letter'), findsNothing);
}

void main() {
  group('the app lock', () {
    testWidgets('is off until it is wanted', (tester) async {
      final phone = _FakePhone();
      await _open(tester, locked: false);
      expect(find.byType(HomeScreen), findsOneWidget);
      await _leaveFor(tester, const Duration(hours: 5));
      await _advance(tester);
      expect(find.byType(LockScreen), findsNothing);
      expect(phone.count('unlock'), 0);
      expect(phone.calls, isNot(contains(('hideInRecents', true))));
    });

    testWidgets('builds nothing behind it until it is open', (tester) async {
      final phone = _FakePhone()..knowsPin = false;
      await _open(tester, locked: true);
      expect(find.text('Locked'), findsOneWidget);
      expect(find.byType(HomeScreen, skipOffstage: false), findsNothing);
      _expectNothingPrivate();
      expect(phone.count('unlock'), 1, reason: 'asks by itself, once');
      expect(phone.calls, contains(('hideInRecents', true)));

      phone.knowsPin = true;
      await _tap(tester, find.text('Unlock'));
      await _advance(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(LockScreen), findsNothing);
    });

    testWidgets('closes again after a minute, not before', (tester) async {
      final phone = _FakePhone();
      await _open(tester, locked: true);
      expect(find.byType(HomeScreen), findsOneWidget);

      await _leaveFor(tester, const Duration(seconds: 40));
      expect(find.byType(LockScreen), findsNothing);

      phone.knowsPin = false;
      await _leaveFor(tester, const Duration(seconds: 70));
      await tester.pump();
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      await _advance(tester);
      _expectNothingPrivate();

      phone.knowsPin = true;
      await _tap(tester, find.text('Unlock'));
      expect(find.byType(LockScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(phone.closed, 0, reason: 'unlocking must not leave the app');
    });

    testWidgets('lets the back button leave the app, not pass it', (
      tester,
    ) async {
      final phone = _FakePhone();
      await _open(tester, locked: true);
      phone.knowsPin = false;
      await _leaveFor(tester, const Duration(minutes: 5));
      await _advance(tester);
      await tester.binding.handlePopRoute();
      await _advance(tester);
      expect(find.byType(LockScreen), findsOneWidget);
      expect(phone.closed, 1);
    });

    testWidgets('takes an open message away', (tester) async {
      final phone = _FakePhone();
      await _open(tester, locked: true);
      showToast(
        ScaffoldMessenger.of(tester.element(find.byType(HomeScreen))),
        'Letter removed.',
      );
      await _advance(tester);
      expect(find.text('Letter removed.'), findsOneWidget);
      phone.knowsPin = false;
      await _leaveFor(tester, const Duration(minutes: 5));
      await tester.pump();
      expect(find.text('Letter removed.'), findsNothing);
      await _advance(tester, 6000);
    });

    testWidgets('closes when the clock was set back', (tester) async {
      _FakePhone().knowsPin = true;
      await _open(tester, locked: true);
      await _leaveFor(tester, const Duration(hours: -2));
      await tester.pump();
      expect(find.byType(LockScreen), findsOneWidget);
      await _advance(tester);
    });

    testWidgets('still lets the user breathe, without anything private', (
      tester,
    ) async {
      final phone = _FakePhone()..knowsPin = false;
      final store = await _open(tester, locked: true);
      await _tap(tester, find.text('Breathe'));
      expect(find.byType(CravingScreen), findsOneWidget);
      _expectNothingPrivate();

      final before = store.cravings.length;
      await _tap(tester, find.text('It passed'));
      await _advance(tester);
      expect(store.cravings.length, before + 1);
      _expectNothingPrivate();
      expect(find.byType(HomeScreen, skipOffstage: false), findsNothing);
      expect(phone.count('unlock'), 1, reason: 'never in front of breathing');
    });

    testWidgets('shows the reason and the letter when it is open', (
      tester,
    ) async {
      _FakePhone();
      await _open(tester, locked: true);
      await _tap(tester, find.text("I'm having a craving"));
      expect(find.textContaining(_why), findsOneWidget);
      expect(find.text('Open your letter'), findsOneWidget);
      expect(find.text('I relapsed'), findsOneWidget);
    });

    testWidgets('fits with very large text', (tester) async {
      _FakePhone().knowsPin = false;
      await _open(tester, locked: true, textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Unlock'), findsOneWidget);
    });

    test('can only be switched on by whoever can unlock the phone', () async {
      final phone = _FakePhone()..knowsPin = false;
      SharedPreferences.setMockInitialValues({});
      AppLock.reset();
      await AppLock.instance.load();
      expect(await AppLock.instance.turnOn(), isFalse);
      expect(AppLock.instance.isOn, isFalse);
      phone.knowsPin = true;
      expect(await AppLock.instance.turnOn(), isTrue);
      expect(AppLock.instance.isLocked, isFalse, reason: 'just unlocked');

      AppLock.reset();
      await AppLock.instance.load();
      expect(AppLock.instance.isLocked, isTrue, reason: 'the next start');
      await AppLock.instance.unlock();
      await AppLock.instance.turnOff();
      AppLock.reset();
      await AppLock.instance.load();
      expect(AppLock.instance.isLocked, isFalse);
    });

    test('makes a restored backup wait', () async {
      _FakePhone();
      SharedPreferences.setMockInitialValues({'resolve.lock': true});
      AppLock.reset();
      await AppLock.instance.load();
      var went = false;
      final wait = AppLock.instance.whenOpen().then((_) => went = true);
      await Future<void>.delayed(Duration.zero);
      expect(went, isFalse);
      await AppLock.instance.unlock();
      await wait;
      expect(went, isTrue);
    });
  });

  group('settings', () {
    Future<void> openSettings(WidgetTester tester) async {
      await _tap(tester, find.byTooltip('Menu'));
      await _tap(tester, find.text('Settings'));
    }

    testWidgets('say what a phone without a screen lock needs', (tester) async {
      final phone = _FakePhone()..screenLock = false;
      await _open(tester, locked: false);
      await openSettings(tester);
      await _tap(tester, find.text('App lock'));
      expect(
        find.text('Set a screen lock in Android settings first.'),
        findsOneWidget,
      );
      expect(phone.count('unlock'), 0);
      expect(AppLock.instance.isOn, isFalse);
      await _advance(tester, 6000);
    });

    testWidgets('explain the discreet icon before changing it', (tester) async {
      final phone = _FakePhone();
      await _open(tester, locked: false);
      await openSettings(tester);
      await _tap(tester, find.text('Discreet icon'));
      expect(find.textContaining('“Rings”'), findsOneWidget);
      expect(phone.count('setDiscreet'), 0);
      await _tap(tester, find.text('Change icon'));
      expect(phone.calls, contains(('setDiscreet', true)));
      await _advance(tester, 6000);
    });
  });

  group('the widget', () {
    test('gets a picture for every day ahead', () async {
      final folder = Directory.systemTemp.createTempSync('resolve_widget');
      addTearDown(() => folder.deleteSync(recursive: true));
      final pictures = Directory('${folder.path}/pictures');
      await WidgetBridge.draw(_data(), pictures, 3, DateTime.now());
      final files = pictures.listSync().cast<File>()
        ..sort((a, b) => a.path.compareTo(b.path));
      expect(
        [for (final f in files) f.uri.pathSegments.last],
        ['41.png', '42.png', '43.png', '44.png'],
      );
      // Each day has one ring more.
      expect({
        for (final f in files) String.fromCharCodes(f.readAsBytesSync()),
      }, hasLength(4));
    });

    test('is never told what the habit is', () async {
      final folder = Directory.systemTemp.createTempSync('resolve_widget');
      addTearDown(() => folder.deleteSync(recursive: true));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      final saved = <String, Object?>{};
      const channel = MethodChannel('home_widget');
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      messenger
        ..setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          final arguments = call.arguments as Map?;
          switch (call.method) {
            case 'saveWidgetData':
              saved[arguments!['id'] as String] = arguments['data'];
            case 'getWidgetData':
              return saved[arguments!['id']];
            case 'getInstalledWidgets':
              return <Object?>[];
          }
          return true;
        })
        ..setMockMethodCallHandler(paths, (_) async => folder.path);
      addTearDown(() {
        messenger
          ..setMockMethodCallHandler(channel, null)
          ..setMockMethodCallHandler(paths, null);
      });

      SharedPreferences.setMockInitialValues({});
      final storage = await StreakStorage.open();
      await storage.save(_data());
      final store = await HabitStore.load(storage);
      await store.syncWidget();

      expect(saved['startedAtMs'], isNotNull);
      expect(saved['pictures'], isNotNull);
      expect(saved['habitName'], isNull, reason: '1.0 kept it here');
      for (final call in calls) {
        for (final secret in [_name, _why, _letter]) {
          expect('${call.arguments}', isNot(contains(secret)));
        }
      }
      // It has to be the class by its full name, or nothing is ever redrawn.
      final provider = File(
        'android/app/src/main/kotlin/com/app/resolve/ResolveWidgetProvider.kt',
      ).readAsStringSync();
      expect(provider, contains('package com.app.resolve\n'));
      for (final method in ['updateWidget', 'scheduleWidgetUpdates']) {
        final call = calls.firstWhere((c) => c.method == method);
        expect(
          (call.arguments as Map)['qualifiedAndroidName'],
          'com.app.resolve.ResolveWidgetProvider',
        );
      }
      final pictures = Directory('${folder.path}/widget/${saved['pictures']}');
      expect(pictures.listSync(), hasLength(1), reason: 'no widget in use');
    });

    test('gets new pictures when the tree changes, and only then', () {
      final now = DateTime.now();
      final data = _data();
      String name(Snapshot data, {int ahead = 14, DateTime? at}) =>
          WidgetBridge.nameOf(data, ahead, at ?? now);
      expect(name(data), name(data));
      expect(
        name(data),
        isNot(
          name(
            Snapshot(
              data.habit,
              cravings: [...data.cravings, ..._data().cravings],
            ),
          ),
        ),
      );
      // Stronger cravings are bigger lights.
      expect(
        name(data),
        isNot(name(Snapshot(data.habit, cravings: _data(strength: 5).cravings))),
      );
      expect(name(data), isNot(name(data, ahead: 0)));
      expect(
        name(data),
        isNot(name(data, at: now.add(const Duration(days: 1)))),
      );
    });
  });

  test('icons placed since 1.0 still find the app', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final alias = RegExp(
      r'<activity-alias\s+android:name="\.MainActivity"[\s\S]*?</activity-alias>',
    ).firstMatch(manifest)?.group(0);
    expect(alias, contains('android.intent.category.LAUNCHER'));
    expect(alias, isNot(contains('android:enabled="false"')));
  });
}
