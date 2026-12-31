import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../theme/app_colors.dart';
import 'tree.dart';

/// Draws everything on the tree that doesn't move. Used once per change, into
/// an image, never per frame.
abstract final class TreeArt {
  static ui.Image render(
    Tree tree, {
    required double side,
    required double dpr,
  }) {
    final px = (side * dpr).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..translate(px / 2, px / 2)
      ..scale(dpr);
    _paint(canvas, tree);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(px, px);
    picture.dispose();
    return image;
  }

  static void _paint(Canvas canvas, Tree tree) {
    final bark = tree.outline(tree.edge);
    canvas.drawPath(
      bark,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          tree.edge * 1.08,
          const [Color(0xFF020B08), Color(0xFF04160F), Color(0xFF0A2C20)],
          const [0, .55, 1],
        ),
    );

    final current = tree.attempts.length - 1;
    final first = tree.rings.indexWhere((d) => d.attempt == current);
    final last = tree.rings.length - 1;
    for (var i = 0; i < tree.rings.length; i++) {
      final ring = tree.rings[i];
      // Slow good and lean stretches, like wet and dry years in real wood.
      final grain = .5 + .5 * math.sin(i * .47 + 1.3) * math.sin(i * .19 + .4);
      final Color color;
      double width;
      if (ring.attempt == current) {
        final t = last == first ? 1.0 : (i - first) / (last - first);
        color = Color.lerp(
          const Color(0xFF0B8F66),
          const Color(0xFF7CF0C4),
          math.pow(t, 1.4).toDouble(),
        )!.withValues(alpha: .42 + .34 * grain + .22 * ring.tone);
        width = .85 + .55 * ring.tone + (ring.day % 7 == 0 ? .35 : 0);
      } else {
        color = const Color(
          0xFF3F7D68,
        ).withValues(alpha: .28 + .18 * grain + .22 * ring.tone);
        width = .7 + .4 * ring.tone;
      }
      // Keep dark wood between rings, however tightly they are packed.
      final inner = i == 0 ? 0.0 : tree.rings[i - 1].r;
      canvas.drawPath(
        tree.ringPaths[i],
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.min(width, (ring.r - inner) * .56)
          ..color = color,
      );
    }

    // A scar is brightest until the next ring closes, then settles into the
    // wood. It never disappears.
    final healed = tree.attempts.last.length.inDays > 0 ? 1 : 0;
    for (var i = 0; i < tree.scars.length; i++) {
      final age = tree.scars.length - 1 - i + healed;
      paintScar(
        canvas,
        tree,
        tree.scars[i],
        fade: math.max(.62, 1 - age * .09),
      );
    }

    // One soft light from the upper left, like polished wood.
    canvas.drawPath(
      bark,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-tree.edge * .5, -tree.edge * .62),
          tree.edge * 1.25,
          const [Color(0x1FFFFFFF), Color(0x00FFFFFF)],
        ),
    );
  }

  static void paintScar(
    Canvas canvas,
    Tree tree,
    Scar s, {
    double open = 1,
    double fade = 1,
  }) {
    canvas.drawPath(
      tree.outline(s.r, extra: s.gap * .45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9
        ..color = const Color(0xFFFB7185).withValues(alpha: .30 * fade * open),
    );
    final wound = tree.wound(s, open);
    canvas.drawPath(
      wound,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = math.min(5, s.gap * 1.1)
        ..color = const Color(0xFFEF4444).withValues(alpha: .20 * fade * open),
    );
    canvas.drawPath(
      wound,
      Paint()
        ..color = Color.lerp(
          const Color(0xFF9F4452),
          AppColors.freshScar,
          (fade - .6) / .4,
        )!.withValues(alpha: open),
    );
  }
}

/// The tree as it was a moment ago, shown while a relapse plays out.
typedef FadingTree = ({Tree tree, ui.Image image});

/// Puts the finished tree on screen and paints only what moves on top of it:
/// the minute ring, the heartbeat, and the ring under a finger.
class TreePainter extends CustomPainter {
  TreePainter({
    required super.repaint,
    required this.tree,
    required this.image,
    required this.side,
    required this.elapsedMs,
    required this.grown,
    required this.pick,
    required this.still,
    this.before,
    this.healing,
  });

  final Tree tree;
  final ui.Image image;

  /// Width of [image] in logical pixels.
  final double side;

  final int Function() elapsedMs;
  final Animation<double> grown;
  final TreePick? pick;

  /// Reduced motion: only the minute ring moves.
  final bool still;

  final FadingTree? before;
  final Animation<double>? healing;

  static const double _barkGap = 9;
  static const double _top = -math.pi / 2;

  late final Path _track = tree.outline(tree.edge, extra: _barkGap);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final g = Curves.easeOutCubic.transform(grown.value);
    final edge = tree.edge * g;
    if (edge < 1) return;
    final heal = before == null ? 1.0 : healing?.value ?? 1.0;

    // Soft light around the bark. A gradient, not a blur.
    final halo = edge * 1.34 + 14;
    canvas.drawCircle(
      Offset.zero,
      halo,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          halo,
          const [Color(0x4D10B981), Color(0x1F10B981), Color(0x0010B981)],
          [edge * .86 / halo, edge * 1.08 / halo, 1],
        ),
    );

    canvas.save();
    if (g < 1) canvas.clipPath(tree.outline(edge));
    _image(canvas, image);
    canvas.restore();

    if (heal < 1) _paintRelapse(canvas, heal);
    final settled = g == 1 && heal == 1;
    if (settled && !still && pick == null) _paintHeartbeat(canvas);
    if (pick case final pick?) _paintPick(canvas, pick);
    if (settled || still) {
      _paintMinute(canvas, _track, tree.edge, pick == null ? 1 : .35);
    } else {
      _paintMinute(canvas, tree.outline(edge, extra: _barkGap), edge, 1);
    }
  }

  void _image(Canvas canvas, ui.Image img) {
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: side, height: side),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  /// The scar opens, then the newest rings go quiet from the bark inward.
  void _paintRelapse(Canvas canvas, double heal) {
    final before = this.before!;
    final quiet = Curves.easeInOutCubic.transform(
      ((heal - .34) / .5).clamp(0.0, 1.0),
    );
    if (quiet < 1) {
      canvas.save();
      canvas.clipPath(
        before.tree.outline(math.max(1, before.tree.edge * (1 - quiet))),
      );
      _image(canvas, before.image);
      canvas.restore();
    }
    final open = Curves.easeOutCubic.transform(
      ((heal - .16) / .2).clamp(0.0, 1.0),
    );
    if (open > 0) TreeArt.paintScar(canvas, tree, tree.scars.last, open: open);
  }

  /// Once a second, a faint light travels from the core to the bark.
  void _paintHeartbeat(Canvas canvas) {
    final t = (elapsedMs() % 1000) / 1000;
    final front = Curves.easeOut.transform(t) * tree.edge * 1.05;
    for (var i = 0; i < tree.rings.length; i++) {
      final near = 1 - (tree.rings[i].r - front).abs() / 13;
      if (near <= 0) continue;
      canvas.drawPath(
        tree.ringPaths[i],
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = const Color(
            0xFFB9FFE3,
          ).withValues(alpha: .55 * (1 - t) * near * near),
      );
    }
  }

  void _paintPick(Canvas canvas, TreePick pick) {
    canvas.drawPath(
      tree.outline(tree.edge),
      Paint()..color = const Color(0x99000000),
    );
    if (pick.scar case final scar?) {
      TreeArt.paintScar(canvas, tree, scar);
      return;
    }
    final path = tree.ringPaths[tree.rings.indexOf(pick.ring!)];
    for (final (width, color) in const [
      (7.0, Color(0x3334D399)),
      (2.2, Color(0xFFD8FFF0)),
    ]) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color,
      );
    }
  }

  void _paintMinute(Canvas canvas, Path track, double edge, double strength) {
    final p = (elapsedMs() % 60000) / 60000;

    // Track, so the ring reads as a minute even when it is nearly empty.
    canvas.drawPath(
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Color.fromRGBO(255, 255, 255, .09 * strength),
    );

    // The minute that just finished sinks into the bark.
    final settle = p * 60 / 1.1;
    if (!still && settle < 1) {
      final e = Curves.easeInOut.transform(settle);
      canvas.drawPath(
        tree.outline(edge, extra: _barkGap * (1 - e)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4 * (1 - e) + .6
          ..color = const Color(
            0xFF6EE7B7,
          ).withValues(alpha: (1 - e) * strength),
      );
    }

    final sweep = 2 * math.pi * p;
    if (sweep < .01) return;
    final path = tree.arc(edge, _top, sweep, extra: _barkGap);
    ui.Gradient along(List<Color> colors, List<double> stops) =>
        ui.Gradient.sweep(
          Offset.zero,
          [for (final c in colors) c.withValues(alpha: c.a * strength)],
          stops,
          TileMode.clamp,
          0,
          sweep,
          (Matrix4.identity()..rotateZ(_top)).storage,
        );
    final stroke = Paint()..style = PaintingStyle.stroke;
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = 9
        ..shader = along(const [Color(0x0010B981), Color(0x3810B981)], [0, 1]),
    );
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = 3.4
        ..shader = along(
          const [Color(0x1F10B981), Color(0xFF34D399), Color(0xFFA7F3D0)],
          [0, .7, 1],
        ),
    );

    final head = tree.point(edge, _top + sweep, _barkGap);
    canvas.drawCircle(
      head,
      17,
      Paint()
        ..shader = ui.Gradient.radial(head, 17, [
          const Color(0xFF6EE7B7).withValues(alpha: .55 * strength),
          const Color(0x006EE7B7),
        ]),
    );
    canvas.drawCircle(
      head,
      4.6,
      Paint()..color = const Color(0xFFEAFFF6).withValues(alpha: strength),
    );
  }

  @override
  bool shouldRepaint(TreePainter old) => true;
}
