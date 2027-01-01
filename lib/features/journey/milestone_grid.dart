import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/milestones.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../home/rings/tree.dart';

enum _State { reached, before, next, ahead }

/// Every milestone as a small trunk: lit when this streak got there, old wood
/// when an earlier one did, and filling up for the next.
class MilestoneGrid extends StatelessWidget {
  const MilestoneGrid({
    super.key,
    required this.seed,
    required this.streak,
    required this.best,
    required this.onOpen,
  });

  final int seed;
  final Duration streak;

  /// The longest streak ever, in days.
  final int best;

  /// Called for one that was reached.
  final ValueChanged<Milestone> onOpen;

  static const int _columns = 3;

  @override
  Widget build(BuildContext context) {
    final next = Milestone.next(streak.inDays);
    final all = Milestone.track(math.max(best, streak.inDays));
    _State stateOf(Milestone m) => streak.inDays >= m.days
        ? _State.reached
        : best >= m.days
        ? _State.before
        : m.days == next.days
        ? _State.next
        : _State.ahead;
    return Column(
      children: [
        for (var i = 0; i < all.length; i += _columns)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var j = i; j < i + _columns; j++)
                Expanded(
                  child: j < all.length
                      ? _Mark(
                          seed: seed,
                          milestone: all[j],
                          state: stateOf(all[j]),
                          part:
                              streak.inMinutes /
                              (next.days * Duration.minutesPerDay),
                          isNext: all[j].days == next.days,
                          onOpen: onOpen,
                        )
                      : const SizedBox(),
                ),
            ],
          ),
      ],
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({
    required this.seed,
    required this.milestone,
    required this.state,
    required this.part,
    required this.isNext,
    required this.onOpen,
  });

  final int seed;
  final Milestone milestone;
  final _State state;

  /// How far the streak is towards the next milestone, 0..1.
  final double part;
  final bool isNext;
  final ValueChanged<Milestone> onOpen;

  @override
  Widget build(BuildContext context) {
    final done = state == _State.reached || state == _State.before;
    final (:number, :name) = switch (state) {
      _State.reached => (number: AppColors.textHi, name: AppColors.textHi),
      _State.before || _State.next => (
        number: const Color(0xCCFFFFFF),
        name: const Color(0xB3FFFFFF),
      ),
      _State.ahead => (
        number: const Color(0x80FFFFFF),
        name: const Color(0x80FFFFFF),
      ),
    };
    return Semantics(
      button: done,
      label:
          '${milestone.name}, ${switch (state) {
            _State.reached => 'reached',
            _State.before => 'reached in an earlier try',
            _State.next => 'next',
            _State.ahead => 'not reached yet',
          }}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: done ? () => onOpen(milestone) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            children: [
              SizedBox.square(
                dimension: 76,
                child: CustomPaint(
                  painter: _TrunkPainter(
                    seed: seed,
                    state: state,
                    part: isNext ? part : null,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${milestone.days}',
                        textScaler: TextScaler.noScaling, // already big
                        style: AppType.groteskStyle(
                          size: 22,
                          weight: 500,
                          color: number,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                milestone.name,
                textAlign: TextAlign.center,
                style: AppType.groteskStyle(size: 14, color: name),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrunkPainter extends CustomPainter {
  _TrunkPainter({required this.seed, required this.state, required this.part});

  final int seed;
  final _State state;

  /// Progress around the outline, or null without any.
  final double? part;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final edge = size.shortestSide / 2 - 3;
    Path ring(double r) => Tree.wave(
      seed,
      r,
    ).transform((Matrix4.identity()..scaleByDouble(r, r, 1, 1)).storage);
    void stroke(Path path, double width, Color color) => canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width
        ..color = color,
    );

    final outline = ring(edge);
    final lit = state == _State.reached;
    if (lit || state == _State.before) {
      canvas.drawPath(
        outline,
        Paint()..color = Color(lit ? 0xFF0A2C20 : 0xFF050F0C),
      );
      for (final (r, strength) in const [(.95, 1.0), (.84, .75), (.74, .5)]) {
        stroke(
          ring(edge * r),
          lit ? 1.6 : 1.1,
          (lit ? AppColors.emerald400 : const Color(0xFF3F7D68)).withValues(
            alpha: strength,
          ),
        );
      }
    } else {
      stroke(outline, 1.2, const Color(0x2EFFFFFF));
    }
    if (part case final part?) {
      // The outline starts at the right; a day starts at the top.
      final line = outline.computeMetrics().single;
      final from = line.length * .75, to = from + line.length * part;
      final done = line.extractPath(from, math.min(to, line.length));
      if (to > line.length) {
        done.addPath(line.extractPath(0, to - line.length), Offset.zero);
      }
      stroke(done, 3.2, AppColors.emerald400);
    }
  }

  @override
  bool shouldRepaint(_TrunkPainter old) =>
      old.state != state || old.part != part;
}
