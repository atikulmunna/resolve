import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/milestones.dart';
import '../../core/transitions.dart';
import '../../data/habit_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../../widgets/mark_page.dart';
import '../home/readout.dart';
import '../home/rings/tree.dart';
import '../home/rings/tree_painter.dart';
import '../share/share_screen.dart';

/// Show a milestone over everything else (Design Spec §3.6). [reached] is true
/// at the moment itself, and false when looking back from Journey.
Future<void> showMilestone(
  BuildContext context,
  HabitStore store,
  Milestone milestone, {
  required bool reached,
}) => Navigator.of(context).push(
  PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 400),
    pageBuilder: (_, _, _) =>
        MilestoneScreen(store: store, milestone: milestone, reached: reached),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  ),
);

/// The streak grows again, ring by ring from its first day, until the ring of
/// the milestone closes and keeps its light.
class MilestoneScreen extends StatefulWidget {
  const MilestoneScreen({
    super.key,
    required this.store,
    required this.milestone,
    required this.reached,
  });

  final HabitStore store;
  final Milestone milestone;
  final bool reached;

  @override
  State<MilestoneScreen> createState() => _MilestoneScreenState();
}

class _MilestoneScreenState extends State<MilestoneScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _growth = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  )..addListener(_onGrow);

  // The picture lives on the GPU, which may drop it in the background.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () => setState(_forget),
  );

  late final List<Attempt> _attempts = Attempt.history(
    widget.store.habit,
    widget.store.relapses,
    now: DateTime.now(),
  );

  /// The newest try that got this far.
  late final int _attempt = _attempts.lastIndexWhere(
    (a) => a.length.inDays >= widget.milestone.days,
  );

  _Scene? _scene;

  double _dpr = 1;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dpr = MediaQuery.devicePixelRatioOf(context);
    if (MediaQuery.disableAnimationsOf(context)) {
      _growth.value = 1;
    } else if (_growth.isDismissed) {
      _growth.forward();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _growth.dispose();
    _forget();
    super.dispose();
  }

  void _forget() {
    _scene?.image.dispose();
    _scene = null;
  }

  void _onGrow() {
    if (_closed || _growth.value < _GrowthPainter.closes) return;
    _closed = true;
    if (widget.reached) HapticFeedback.heavyImpact();
  }

  /// Called while painting, because only then the size is known.
  _Scene? _prepare(Size size) {
    final radius = math.min(size.width / 2 - 30, size.height / 2 - 26);
    if (radius < 20) return null;
    final side = (radius + 30) * 2;
    if (_scene case final scene? when scene.side == side) return scene;
    _scene?.image.dispose();
    final tree = Tree(
      attempts: _attempts,
      seed: widget.store.habit.treeSeed,
      maxRadius: radius,
      cravings: widget.store.cravings,
    );
    return _scene = (
      tree: tree,
      image: TreeArt.render(tree, side: side, dpr: _dpr),
      side: side,
      from: tree.startOf(_attempt),
      ring: tree.ringOf(_attempt, widget.milestone.days)!,
    );
  }

  /// The day whose ring is lighting up, and its date.
  Reading _read() {
    final goal = widget.milestone.days;
    final start = _attempts[_attempt].start;
    final day = (goal * _GrowthPainter.grown(_growth.value)).floor();
    final date = start.add(Duration(days: day));
    final end = start.add(Duration(days: goal));
    return (
      big: '$day',
      unit: day == 1 ? 'day' : 'days',
      // While it counts, a year would only make the line jump.
      under: day == goal ? Fmt.date(end) : Fmt.date(date, now: date),
      note: '',
      past: true,
      relapse: false,
      // Not the counting, only where it ends.
      spoken: '$goal ${goal == 1 ? 'day' : 'days'}, ${Fmt.date(end)}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final milestone = widget.milestone;
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: MarkPage(
          leading: widget.reached
              ? null
              : BackArrow(onTap: () => Navigator.of(context).pop()),
          mark: ExcludeSemantics(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _GrowthPainter(growth: _growth, scene: _prepare),
              ),
            ),
          ),
          words: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Readout.numbers(clock: _growth, read: _read),
              const SizedBox(height: 16),
              Text.rich(
                TextSpan(
                  text: '${milestone.name}. ',
                  children: [
                    TextSpan(
                      text: milestone.words,
                      style: const TextStyle(color: Color(0xB3FFFFFF)),
                    ),
                  ],
                ),
                style: AppType.groteskStyle(size: 18, height: 1.5),
              ),
            ],
          ),
          actions: widget.reached
              ? Column(
                  children: [
                    PrimaryButton(
                      label: 'Keep going',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(height: 4),
                    SecondaryButton(
                      label: 'Share my rings',
                      onTap: () => Navigator.of(context).push(
                        SlideUpRoute(child: ShareScreen(store: widget.store)),
                      ),
                    ),
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ),
    );
  }
}

/// [from] is the radius at which the try begins, [ring] the one of the
/// milestone, and [side] the width of [image] in logical pixels.
typedef _Scene = ({
  Tree tree,
  ui.Image image,
  double side,
  double from,
  DayRing ring,
});

/// The finished tree, dim, with light growing through the rings of one try.
class _GrowthPainter extends CustomPainter {
  _GrowthPainter({required this.growth, required this.scene})
    : super(repaint: growth);

  final Animation<double> growth;
  final _Scene? Function(Size) scene;

  /// When the last ring closes. After that its light runs outward once.
  static const double closes = .7;

  /// How much of the way the light has gone at [t], 0..1.
  static double grown(double t) => t >= closes
      ? 1
      : Curves.easeInOutCubic.transform((t - .08).clamp(0, 1) / (closes - .08));

  @override
  void paint(Canvas canvas, Size size) {
    final scene = this.scene(size);
    if (scene == null) return;
    final (:tree, :image, :side, :from, :ring) = scene;
    void draw(double strength) => canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: side, height: side),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, strength),
    );

    canvas.translate(size.width / 2, size.height / 2);
    TreeArt.paintHalo(canvas, tree.edge);
    draw(.3);

    final front = ui.lerpDouble(from, ring.r, grown(growth.value))!;
    if (front < 1) return;
    final edge = tree.outline(front);
    canvas.save();
    canvas.clipPath(edge);
    draw(1);
    canvas.restore();
    TreeArt.paintLit(canvas, edge);

    final out = (growth.value - closes) / (1 - closes);
    if (out <= 0 || out >= 1) return;
    canvas.drawPath(
      tree.outline(ring.r, extra: 46 * Curves.easeOutCubic.transform(out)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1 - out) + .4
        ..color = const Color(0xFFA7F3D0).withValues(alpha: .8 * (1 - out)),
    );
  }

  @override
  bool shouldRepaint(_GrowthPainter old) => true;
}
