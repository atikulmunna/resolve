import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../home/rings/tree.dart';

enum BreathPhase {
  inhale('Breathe in', 4),
  hold('Hold', 7),
  exhale('Breathe out', 8);

  const BreathPhase(this.label, this.seconds);

  final String label;
  final int seconds;
}

/// Where the 4-7-8 breath is, worked out from how long it has been going.
class Breath {
  const Breath._(this.phase, this.into);

  factory Breath.at(Duration elapsed) {
    var s = (elapsed.inMilliseconds / 1000) % _cycle;
    for (final phase in BreathPhase.values) {
      if (s < phase.seconds) return Breath._(phase, s);
      s -= phase.seconds;
    }
    return const Breath._(BreathPhase.inhale, 0);
  }

  static final int _cycle = BreathPhase.values.fold(
    0,
    (sum, phase) => sum + phase.seconds,
  );

  final BreathPhase phase;

  /// Seconds into [phase].
  final double into;

  /// Whole seconds left in [phase], counting down to 1.
  int get left => phase.seconds - into.floor();

  /// How full the lungs are, 0..1.
  double get fill {
    final t = Curves.easeInOut.transform(into / phase.seconds);
    return switch (phase) {
      BreathPhase.inhale => t,
      BreathPhase.hold => 1,
      BreathPhase.exhale => 1 - t,
    };
  }
}

/// Rings that open from the core as you breathe in and close as you breathe
/// out. They have the outline of the user's own tree.
class BreathPainter extends CustomPainter {
  BreathPainter({
    required super.repaint,
    required this.seed,
    required this.breath,
    required this.still,
  });

  final int seed;
  final Breath Function() breath;

  /// Reduced motion: the rings stay open and only their light follows the
  /// breath.
  final bool still;

  static const int _count = 9;

  /// Each ring's outline at radius 1. Drawn scaled, so nothing is recomputed
  /// per frame.
  late final List<Path> _outlines = [
    for (var i = 0; i < _count; i++) Tree.wave(seed, 12.0 + 16 * i),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final reach = math.min(size.shortestSide / 2 - 18, 158.0);
    if (reach < 20) return;
    final b = breath();
    final fill = b.fill;
    final opened = still ? 1.0 : fill;

    final halo = reach * (.62 + .5 * opened);
    canvas.drawCircle(
      Offset.zero,
      halo,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          halo,
          [
            const Color(0xFF10B981).withValues(alpha: .14 + .20 * fill),
            const Color(0xFF10B981).withValues(alpha: .05 + .07 * fill),
            const Color(0x0010B981),
          ],
          const [0, .55, 1],
        ),
    );

    for (var i = _count - 1; i >= 0; i--) {
      final out = (i + 1) / _count;
      // The inner rings open first and close last.
      final open = Curves.easeInOut.transform(
        (opened * 1.45 - .45 * i / (_count - 1)).clamp(0.0, 1.0),
      );
      final r = reach * ui.lerpDouble(.09 + .15 * out, .13 + .87 * out, open)!;
      // While holding, a light travels outward once a second, as on Home.
      final near = b.phase == BreathPhase.hold && !still
          ? math.max(0.0, 1 - ((b.into % 1) * (_count + 2) - 1 - i).abs() / 1.6)
          : 0.0;
      canvas.save();
      canvas.scale(r);
      canvas.drawPath(
        _outlines[i],
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1.7 + 1.1 * near) / r
          ..color = Color.lerp(
            Color.lerp(
              const Color(0xFF0B8F66),
              const Color(0xFF7CF0C4),
              i / (_count - 1),
            ),
            const Color(0xFFD8FFF0),
            near * (1 - b.into % 1),
          )!.withValues(alpha: .30 + .62 * (still ? fill : open)),
      );
      canvas.restore();
    }

    canvas.save();
    canvas.scale(reach * (.055 + .02 * fill));
    canvas.drawPath(
      _outlines.first,
      Paint()
        ..color = Color.lerp(
          const Color(0xFF10B981),
          const Color(0xFFA7F3D0),
          fill,
        )!,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(BreathPainter old) =>
      old.seed != seed || old.still != still;
}
