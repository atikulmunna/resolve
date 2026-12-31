import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../theme/app_colors.dart';

/// The app icon, drawing itself once from the core outward: a core, a scar, the
/// ring that healed around it, and today's ring.
///
/// Same shape as `tool/app_icon.py`, in the same units.
class RingsMark extends StatefulWidget {
  const RingsMark({super.key});

  @override
  State<RingsMark> createState() => _RingsMarkState();
}

class _RingsMarkState extends State<RingsMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drawn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _drawn.value = 1;
    } else if (_drawn.isDismissed) {
      _drawn.forward();
    }
  }

  @override
  void dispose() {
    _drawn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Resolve',
    child: RepaintBoundary(
      child: CustomPaint(painter: _MarkPainter(_drawn), size: Size.infinite),
    ),
  );
}

/// The first point of a new tree, with a pulse once a second: waiting to start.
class SeedMark extends StatefulWidget {
  const SeedMark({super.key});

  @override
  State<SeedMark> createState() => _SeedMarkState();
}

class _SeedMarkState extends State<SeedMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _beat
        ..stop()
        ..value = 0;
    } else if (!_beat.isAnimating) {
      _beat.repeat();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(painter: _SeedPainter(_beat), size: Size.infinite),
    ),
  );
}

const double _tau = 2 * math.pi;
const double _scarAngle = -128 * math.pi / 180;

/// A point on the ring of radius [r], waves and scar included.
Offset _point(double r, double angle, [double extra = 0]) {
  var out =
      r *
      (1 +
          1.15 *
              (.034 * math.sin(2 * angle + .7 + r * .02) +
                  .022 * math.sin(3 * angle + 2.3 - r * .03)));
  if (r > 6) {
    final away = (angle - _scarAngle + math.pi) % _tau - math.pi;
    out +=
        2.6 *
        math.exp(-math.pow(away / .7, 2)) *
        math.exp(-(r - 6) / 60);
  }
  final shift = 1 - math.min(1, r / 28);
  return Offset(
    -1.68 * shift + math.cos(angle) * (out + extra),
    1.40 * shift + math.sin(angle) * (out + extra),
  );
}

Path _arc(double r, double from, double sweep) {
  final steps = math.max(2, (sweep / _tau * 140).ceil());
  return Path()..addPolygon([
    for (var i = 0; i <= steps; i++) _point(r, from + sweep * i / steps),
  ], false);
}

Path _scar() {
  final inner = <Offset>[], outer = <Offset>[];
  for (var i = 0; i <= 36; i++) {
    final u = -math.cos(math.pi * i / 36);
    final half =
        1.8 * math.sqrt(math.max(0, 1 - math.pow(u.abs(), 2.4).toDouble()));
    inner.add(_point(6.2, _scarAngle + u * .92, 3.4 - half));
    outer.add(_point(6.2, _scarAngle + u * .92, 3.4 + half));
  }
  return Path()..addPolygon([...inner, ...outer.reversed], true);
}

/// A soft light behind the mark. A gradient, not a blur.
void _glow(Canvas canvas, double radius, double strength) {
  final area = Rect.fromCircle(center: Offset.zero, radius: radius);
  canvas.drawRect(
    area,
    Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.emerald500.withValues(alpha: strength),
          AppColors.emerald500.withValues(alpha: strength * .3),
          AppColors.emerald500.withValues(alpha: 0),
        ],
        stops: const [0, .5, 1],
      ).createShader(area),
  );
}

/// Puts the origin in the middle and fits the icon's 72 units to the box.
void _center(Canvas canvas, Size size) => canvas
  ..translate(size.width / 2, size.height / 2)
  ..scale(math.min(size.shortestSide, 300) / 72);

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.drawn) : super(repaint: drawn);

  final Animation<double> drawn;

  static final Path _wound = _scar();

  double _part(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((drawn.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    _center(canvas, size);
    final core = _part(0, .22), healed = _part(.22, .55);
    final today = _part(.45, 1, Curves.easeInOutCubic);
    _glow(canvas, 46, .20 * _part(0, 1));

    canvas.drawPath(
      _arc(6 * core, 0, _tau),
      Paint()..color = AppColors.emerald500,
    );
    canvas.drawPath(
      _wound,
      Paint()
        ..color = AppColors.freshScar.withValues(alpha: _part(.14, .3)),
    );

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (healed > 0) {
      // It closes around the scar from both sides.
      final half = _tau / 2 * healed;
      canvas.drawPath(
        _arc(15.6, _scarAngle - half, 2 * half),
        line..color = AppColors.emerald400,
      );
    }
    if (today > 0) {
      const top = -_tau / 4;
      final sweep = _tau * .76 * today;
      canvas.drawPath(
        _arc(26.6, top, sweep),
        line..color = const Color(0xFF8AF3CB),
      );
      canvas.drawCircle(
        _point(26.6, top + sweep),
        5 * _part(.45, .6),
        Paint()..color = AppColors.textHi,
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.drawn != drawn;
}

class _SeedPainter extends CustomPainter {
  _SeedPainter(this.beat) : super(repaint: beat);

  final Animation<double> beat;

  @override
  void paint(Canvas canvas, Size size) {
    _center(canvas, size);
    final t = beat.value;
    final pulse = math.exp(-t * 5);
    _glow(canvas, 30 + 4 * pulse, .16 + .14 * pulse);
    // The ring that is about to be.
    canvas.drawPath(
      _arc(6 + 20 * Curves.easeOut.transform(t), 0, _tau),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.emerald300.withValues(
          alpha: t == 0 ? 0 : .5 * (1 - t),
        ),
    );
    canvas.drawPath(
      _arc(6 + .7 * pulse, 0, _tau),
      Paint()..color = AppColors.emerald400,
    );
  }

  @override
  bool shouldRepaint(_SeedPainter old) => old.beat != beat;
}
