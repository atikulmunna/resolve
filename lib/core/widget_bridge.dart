import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:path_provider/path_provider.dart';

import '../features/home/rings/tree.dart';
import '../features/home/rings/tree_painter.dart';
import '../models/snapshot.dart';
import 'streak.dart';

/// Feeds the Android home-screen widget (ResolveWidgetProvider.kt).
///
/// The widget works out the days itself from the saved start, so the rule
/// "streak = now() - startedAt" holds while the app is closed. It can't draw
/// the tree, so the app draws it ahead: a picture for today and for each of the
/// next two weeks.
///
/// Anyone may see a home screen, so the habit's name is never handed over.
abstract final class WidgetBridge {
  /// In full, because a demo build has another package name.
  static const String _provider = 'com.app.resolve.ResolveWidgetProvider';
  static const String _startedAt = 'startedAtMs';
  static const String _pictures = 'pictures';

  /// Where 1.0 kept the habit's name.
  static const String _oldName = 'habitName';

  static const int daysAhead = 14;
  static const Duration _pause = Duration(milliseconds: 80);

  static Future<void> _saving = Future.value();

  /// Bring the widget up to date. Best effort: without a widget, or on a phone
  /// that has none, nothing happens.
  static Future<void> save(Snapshot data) =>
      _saving = _saving.then((_) => _save(data)).catchError((_) {});

  static Future<void> _save(Snapshot data) async {
    final startedAt = data.habit.startedAt;
    await HomeWidget.saveWidgetData<String>(
      _startedAt,
      '${startedAt.millisecondsSinceEpoch}',
    );
    await HomeWidget.saveWidgetData<String>(_oldName, null);
    await HomeWidget.updateWidget(qualifiedAndroidName: _provider);

    final inUse = (await HomeWidget.getInstalledWidgets()).isNotEmpty;
    final now = DateTime.now();
    final ahead = inUse ? daysAhead : 0;
    final name = nameOf(data, ahead, now);
    final root = Directory(
      '${(await getApplicationSupportDirectory()).path}/widget',
    );
    final current = await HomeWidget.getWidgetData<String>(_pictures);
    if (current != name || !Directory('${root.path}/$name').existsSync()) {
      await draw(data, Directory('${root.path}/$name'), ahead, now);
      await HomeWidget.saveWidgetData<String>(_pictures, name);
      await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
      for (final old in root.listSync()) {
        if (old.path != '${root.path}/$name') old.deleteSync(recursive: true);
      }
    }
    final days = Streak.since(startedAt, now: now).days;
    await HomeWidget.scheduleWidgetUpdates([
      for (var i = 1; i <= ahead; i++) startedAt.add(Duration(days: days + i)),
    ], qualifiedAndroidName: _provider);
  }

  /// Changes whenever the pictures would.
  @visibleForTesting
  static String nameOf(Snapshot data, int ahead, DateTime now) => [
    data.habit.treeSeed,
    data.habit.startedAt.millisecondsSinceEpoch,
    data.relapses.length,
    data.relapses.fold(0, (sum, r) => sum + r.reachedMs),
    data.cravings.length,
    data.cravings.fold(0, (sum, c) => sum + (c.strength ?? 0)),
    Streak.since(data.habit.startedAt, now: now).days,
    ahead,
  ].join('_');

  /// One picture a day into [folder], each named after the day of the streak.
  @visibleForTesting
  static Future<void> draw(
    Snapshot data,
    Directory folder,
    int ahead,
    DateTime now,
  ) async {
    const radius = 92.0;
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync(recursive: true);
    final start = data.habit.startedAt;
    final today = Streak.since(start, now: now).days;
    for (var day = today; day <= today + ahead; day++) {
      // One at a time, so that whatever is on screen keeps moving smoothly.
      if (day > today) await Future<void>.delayed(_pause);
      final tree = Tree(
        attempts: Attempt.history(
          data.habit,
          data.relapses,
          now: day == today ? now : start.add(Duration(days: day)),
        ),
        seed: data.habit.treeSeed,
        maxRadius: radius,
        cravings: data.cravings,
      );
      final image = TreeArt.render(tree, side: (radius + 6) * 2, dpr: 2.6);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File('${folder.path}/$day.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    }
  }
}
