import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../core/danger_hours.dart';
import '../../core/format.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../home/rings/tree.dart';

/// The day as a ring, midnight at the top like on the tree. Every dot is one
/// hard moment at its time of day; where they pile up, it is often hard.
class HourDial extends CustomPainter {
  HourDial({
    required this.seed,
    required this.beaten,
    required this.relapses,
    required this.hours,
    required this.scaler,
  });

  /// For the outline of the user's own tree.
  final int seed;
  final List<DateTime> beaten;
  final List<DateTime> relapses;

  /// The danger hours, if there is a pattern.
  final DangerHours? hours;
  final TextScaler scaler;

  static const double _top = -math.pi / 2;
  static double _angle(num minute) =>
      _top + 2 * math.pi * minute / Duration.minutesPerDay;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final reach = size.shortestSide / 2;
    final r = reach * .68;
    final trunk = Tree.wave(
      seed,
      r,
    ).transform((Matrix4.identity()..scaleByDouble(r, r, 1, 1)).storage);

    if (hours case final hours?) {
      final from = _angle(hours.start), sweep = _angle(hours.minutes) - _top;
      final slice = Path()
        ..moveTo(0, 0)
        ..arcTo(
          Rect.fromCircle(center: Offset.zero, radius: reach),
          from,
          sweep,
          false,
        )
        ..close();
      canvas
        ..save()
        ..clipPath(slice)
        ..drawCircle(
          Offset.zero,
          reach,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset.zero,
              reach,
              const [Color(0x0010B981), Color(0x5C10B981)],
              [.45, 1],
            ),
        )
        ..drawPath(trunk, _line(4, AppColors.emerald400))
        ..restore();
    }
    canvas.drawPath(trunk, _line(1.4, const Color(0x59FFFFFF)));

    for (var hour = 0; hour < 24; hour += 6) {
      final dir = Offset.fromDirection(_angle(hour * 60));
      canvas.drawLine(
        dir * (r * .87),
        dir * (r * .93),
        _line(1.4, const Color(0x80FFFFFF)),
      );
      final text = TextPainter(
        text: TextSpan(
          text: Fmt.hour(hour),
          style: AppType.groteskStyle(size: 13, color: const Color(0x99FFFFFF)),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      // Inside the ring, its near edge always as far from the line.
      final half = Offset(text.width / 2, text.height / 2);
      final depth = r * .82 - (dir.dx.abs() > .5 ? half.dx : half.dy);
      text
        ..paint(canvas, dir * depth - half)
        ..dispose();
    }

    _dots(canvas, r + 11, reach);
  }

  /// Stacked outward, half an hour to a stack, relapses closest to the ring.
  void _dots(Canvas canvas, double from, double reach) {
    final stacks = <int, List<bool>>{};
    for (final (moments, relapse) in [(relapses, true), (beaten, false)]) {
      for (final m in moments) {
        final t = m.toLocal();
        final slot = (t.hour * 60 + t.minute) ~/ 30;
        (stacks[slot] ??= []).add(relapse);
      }
    }
    final tallest = stacks.values.fold(1, (n, s) => math.max(n, s.length));
    final step = math.min(10.0, (reach - from) / tallest);
    for (final MapEntry(key: slot, value: stack) in stacks.entries) {
      final dir = Offset.fromDirection(_angle(slot * 30 + 15));
      for (final (i, relapse) in stack.indexed) {
        canvas.drawCircle(
          dir * (from + i * step),
          math.min(4, step * .42),
          Paint()
            ..color = relapse ? AppColors.freshScar : const Color(0xFFD8FFF0),
        );
      }
    }
  }

  static Paint _line(double width, Color color) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = color;

  @override
  bool shouldRepaint(HourDial old) =>
      old.beaten != beaten ||
      old.relapses != relapses ||
      old.hours != hours ||
      old.scaler != scaler;
}
