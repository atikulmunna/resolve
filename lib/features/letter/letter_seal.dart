import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../theme/app_colors.dart';
import '../home/rings/tree.dart';

/// A closed envelope, held shut by a wax seal with the outline of the user's
/// own tree. With [pressIn] the seal is pressed on as it appears.
class SealedLetter extends StatefulWidget {
  const SealedLetter({super.key, required this.seed, this.pressIn = false});

  final int seed;
  final bool pressIn;

  @override
  State<SealedLetter> createState() => _SealedLetterState();
}

class _SealedLetterState extends State<SealedLetter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.pressIn || MediaQuery.disableAnimationsOf(context)) {
      _press.value = 1;
      return;
    }
    _press
      ..addListener(_feelContact)
      ..forward();
  }

  /// One firm tap as the seal meets the paper.
  void _feelContact() {
    if (_press.value < _EnvelopePainter.contact) return;
    _press.removeListener(_feelContact);
    HapticFeedback.heavyImpact();
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _EnvelopePainter(Seal(widget.seed), _press),
      ),
    ),
  );
}

/// The seal alone, small enough for a button.
class SealIcon extends StatelessWidget {
  const SealIcon({super.key, required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(26), painter: _SealIconPainter(seed));
}

/// Wax pressed with the rings of one tree.
class Seal {
  Seal(int seed)
    : _edge = Tree.wave(seed, 150),
      _rings = [for (var i = 0; i < 3; i++) Tree.wave(seed, 30.0 + 40 * i)];

  /// Outlines at radius 1.
  final Path _edge;
  final List<Path> _rings;

  void paint(Canvas canvas, Offset at, double radius) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(radius);
    // Lit from the upper left, like the tree.
    const light = Offset(-.45, -.55);
    canvas.drawPath(
      _edge,
      Paint()
        ..shader = ui.Gradient.radial(
          light,
          1.75,
          const [Color(0xFF5FE3B3), AppColors.emerald500, Color(0xFF075E45)],
          const [0, .42, 1],
        ),
    );
    // The pressed part lies lower, so its light is the other way round.
    canvas.save();
    canvas.scale(.80);
    canvas.drawPath(
      _edge,
      Paint()
        ..shader = ui.Gradient.linear(light, -light, const [
          Color(0xFF08704F),
          Color(0xFF1FBF8C),
        ]),
    );
    canvas.restore();
    for (final (i, ring) in _rings.indexed) {
      final r = .20 + .19 * i;
      canvas.save();
      canvas.scale(r);
      canvas.drawPath(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .055 / r
          ..color = const Color(0xFFB9F8DF).withValues(alpha: .85),
      );
      canvas.restore();
    }
    canvas.restore();
  }
}

class _EnvelopePainter extends CustomPainter {
  _EnvelopePainter(this.seal, this.press) : super(repaint: press);

  final Seal seal;
  final Animation<double> press;

  /// When the seal meets the paper, as a part of [press].
  static const double contact = .34;

  static const Size _paper = Size(268, 178);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final scale = math.min(
      (size.width - 48) / _paper.width,
      (size.height - 24) / _paper.height,
    );
    if (scale <= 0) return;
    canvas.scale(math.min(scale, 1.16));

    final t = press.value;
    final down = (t / contact).clamp(0.0, 1.0);
    final after = ((t - contact) / (1 - contact)).clamp(0.0, 1.0);

    final box = Rect.fromCenter(
      center: Offset.zero,
      width: _paper.width,
      height: _paper.height,
    );
    final paper = RRect.fromRectAndRadius(box, const Radius.circular(14));
    canvas.drawCircle(
      Offset.zero,
      190,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, 190, [
          AppColors.emerald500.withValues(alpha: .20 * down),
          AppColors.emerald500.withValues(alpha: 0),
        ]),
    );
    canvas.drawRRect(paper, Paint()..color = const Color(0xFF0A1B15));

    final fold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF2C5A49);
    canvas.save();
    canvas.clipRRect(paper);
    canvas.drawPath(
      Path()
        ..moveTo(box.left, box.bottom)
        ..lineTo(-22, 4)
        ..moveTo(box.right, box.bottom)
        ..lineTo(22, 4),
      fold,
    );
    final flap = Path()
      ..moveTo(box.left, box.top)
      ..lineTo(-16, 10)
      ..quadraticBezierTo(0, 21, 16, 10)
      ..lineTo(box.right, box.top);
    canvas.drawPath(flap, Paint()..color = const Color(0xFF0F271E));
    canvas.drawPath(flap, fold);
    canvas.restore();
    canvas.drawRRect(paper, fold);

    if (down == 0) return;
    const at = Offset(0, 8);
    if (after > 0 && after < 1) {
      canvas.drawCircle(
        at,
        36 + 74 * Curves.easeOutCubic.transform(after),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = AppColors.mintNode.withValues(alpha: .6 * (1 - after)),
      );
    }
    final lift = 1 - Curves.easeInCubic.transform(down);
    if (lift > 0) {
      canvas.saveLayer(
        Rect.fromCircle(center: at, radius: 90),
        Paint()..color = Color.fromRGBO(0, 0, 0, math.min(1, down * 2.2)),
      );
    }
    seal.paint(canvas, at, 36 * (1 + .75 * lift));
    if (lift > 0) canvas.restore();
  }

  @override
  bool shouldRepaint(_EnvelopePainter old) => old.press != press;
}

class _SealIconPainter extends CustomPainter {
  const _SealIconPainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) =>
      Seal(seed).paint(canvas, size.center(Offset.zero), size.width * .47);

  @override
  bool shouldRepaint(_SealIconPainter old) => old.seed != seed;
}
