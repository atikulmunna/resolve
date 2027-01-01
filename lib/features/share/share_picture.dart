import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../data/habit_store.dart';
import '../../models/craving.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../home/rings/tree.dart';
import '../home/rings/tree_painter.dart';

/// A picture of the rings to show someone else.
///
/// It has no way to contain the habit's name or reason: it only gets the rings
/// and the numbers.
class SharePicture extends CustomPainter {
  SharePicture._(this._tree, this.big, this.unit, this.under);

  /// Only the streak that is running: no scars, and nothing about cravings.
  /// Null on its first day.
  static SharePicture? streak(HabitStore store) {
    final now = Attempt.history(store.habit, const [], now: DateTime.now());
    final days = now.single.length.inDays;
    if (days == 0) return null;
    return SharePicture._(
      _plant(store, now, const []),
      '$days',
      days == 1 ? 'day' : 'days',
      'in a row',
    );
  }

  /// Everything on the tree. Null when that says no more than [streak], or when
  /// there is no ring yet.
  static SharePicture? whole(HabitStore store) {
    final record = store.cleanDays();
    if (store.relapses.isEmpty && store.cravings.isEmpty) return null;
    if (record.clean == 0) return null;
    final all = Attempt.history(
      store.habit,
      store.relapses,
      now: DateTime.now(),
    );
    return SharePicture._(
      _plant(store, all, store.cravings),
      '${record.clean}',
      record.clean == 1 ? 'day clean' : 'days clean',
      'of ${record.total}',
    );
  }

  static Tree _plant(
    HabitStore store,
    List<Attempt> attempts,
    List<Craving> cravings,
  ) => Tree(
    attempts: attempts,
    seed: store.habit.treeSeed,
    maxRadius: 160,
    cravings: cravings,
  );

  final Tree _tree;
  final String big;
  final String unit;
  final String under;

  /// The page it is laid out on, and what that becomes in the file.
  static const Size page = Size(400, 500);
  static const double _scale = 2.7;

  /// 1080 by 1350.
  Future<ui.Image> toImage() async {
    final size = page * _scale;
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      size.width.round(),
      size.height.round(),
    );
    picture.dispose();
    return image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / page.width)
      ..drawRect(Offset.zero & page, Paint()..color = AppColors.black)
      ..save()
      ..clipRect(Offset.zero & page)
      ..translate(page.width / 2, 196);
    TreeArt.paintHalo(canvas, _tree.edge);
    TreeArt.paint(canvas, _tree);
    canvas.restore();

    const left = 30.0, bottom = 470.0;
    final number = _text(
      big,
      AppType.groteskStyle(
        size: 92,
        weight: 500,
        letterSpacing: -3,
        height: .86,
      ),
    );
    number.paint(canvas, Offset(left, bottom - number.height));
    final words = _text(
      '$unit\n',
      AppType.groteskStyle(size: 19, weight: 500, height: 1.25),
      then: TextSpan(
        text: under,
        style: const TextStyle(color: AppColors.emerald300),
      ),
    );
    words.paint(
      canvas,
      Offset(left + number.width + 14, bottom - 7 - words.height),
    );
    final name = _text(
      'Resolve',
      AppType.groteskStyle(size: 15, color: const Color(0x99FFFFFF)),
    );
    name.paint(
      canvas,
      Offset(page.width - left - name.width, bottom - 7 - name.height),
    );
    for (final text in [number, words, name]) {
      text.dispose();
    }
  }

  static TextPainter _text(String text, TextStyle style, {TextSpan? then}) =>
      TextPainter(
        text: TextSpan(text: text, style: style, children: [?then]),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  bool shouldRepaint(SharePicture old) => old != this;
}
