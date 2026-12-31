import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../core/clean_days.dart';
import '../../../models/habit.dart';
import '../../../models/relapse.dart';
import 'tree.dart';
import 'tree_painter.dart';

/// The Growth Rings: the live tree that is Home (Design Spec §2A).
///
/// Owns the layout and the finished picture of the tree, and rebuilds them only
/// when the history, the size or the hour changes. [clock] is Home's one
/// animation clock.
class TreeView extends StatefulWidget {
  const TreeView({
    super.key,
    required this.habit,
    required this.relapses,
    required this.relapsing,
    required this.clock,
    required this.onPick,
    required this.onScarOpened,
  });

  final Habit habit;
  final List<Relapse> relapses;

  /// True from the moment a relapse happens until [onScarOpened].
  final bool relapsing;
  final Listenable clock;

  /// What the finger is on, or null when it lifts.
  final ValueChanged<TreePick?> onPick;

  /// Called after a relapse, at the moment its scar opens.
  final VoidCallback onScarOpened;

  @override
  State<TreeView> createState() => _TreeViewState();
}

class _TreeViewState extends State<TreeView>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _grown = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final AnimationController _healing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
    value: 1,
  )..addListener(_onHeal);

  Tree? _tree;
  ui.Image? _image;
  FadingTree? _before;
  TreePick? _pick;
  Object? _builtFor;
  bool _scarPending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.clock.addListener(_onTick);
  }

  @override
  void didUpdateWidget(TreeView old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock) {
      old.clock.removeListener(_onTick);
      widget.clock.addListener(_onTick);
    }
    if (widget.relapsing && !old.relapsing) {
      _startRelapse(old);
    } else if (old.habit.treeSeed != widget.habit.treeSeed ||
        old.habit.startedAt != widget.habit.startedAt ||
        old.relapses.length != widget.relapses.length ||
        old.relapses.lastOrNull?.start != widget.relapses.lastOrNull?.start) {
      // Another tree, or another past: let it grow in again.
      _endRelapse();
      _grown.value = 0;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The picture lives on the GPU, which may drop it in the background.
    if (state == AppLifecycleState.resumed) setState(() => _builtFor = null);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.clock.removeListener(_onTick);
    _grown.dispose();
    _healing.dispose();
    _image?.dispose();
    _before?.image.dispose();
    super.dispose();
  }

  Duration get _elapsed {
    final e = DateTime.now().difference(widget.habit.startedAt);
    return e.isNegative ? Duration.zero : e;
  }

  int _hour = 0;

  /// Today's wood thickens through the day, and a new ring closes with it.
  void _onTick() {
    if (_pick == null && _elapsed.inHours != _hour) setState(() {});
  }

  void _startRelapse(TreeView old) {
    final tree = _tree;
    _endRelapse();
    if (tree == null || MediaQuery.disableAnimationsOf(context)) {
      _announceScar();
      return;
    }
    final ended = widget.relapses.first.at;
    final after = _layout(widget.habit, widget.relapses, ended);
    final before = Tree(
      attempts: Attempt.history(old.habit, old.relapses, now: ended),
      seed: old.habit.treeSeed,
      maxRadius: tree.maxRadius,
      like: after,
    );
    _before = (tree: before, image: _render(before));
    _scarPending = true;
    _healing.forward(from: 0);
  }

  void _onHeal() {
    if (_scarPending && _healing.value > .17) _announceScar();
    if (_healing.isCompleted) setState(_endRelapse);
  }

  /// After the frame, because this can be reached while Home is building.
  void _announceScar() {
    _scarPending = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      widget.onScarOpened();
    });
  }

  void _endRelapse() {
    if (_scarPending) _announceScar();
    _before?.image.dispose();
    _before = null;
  }

  Tree _layout(Habit habit, List<Relapse> relapses, DateTime now) => Tree(
    attempts: Attempt.history(habit, relapses, now: now),
    seed: habit.treeSeed,
    maxRadius: _radius,
  );

  double _radius = 0;
  double _dpr = 1;
  double get _side => (_radius + 30) * 2;

  ui.Image _render(Tree tree) => TreeArt.render(tree, side: _side, dpr: _dpr);

  void _prepare(double radius, double dpr) {
    _hour = _elapsed.inHours;
    final key = (widget.habit, widget.relapses.length, _hour, radius, dpr);
    if (key == _builtFor) return;
    // Never swap the tree under a finger; the next tick after it lifts will.
    if (_pick != null && radius == _radius) return;
    _builtFor = key;
    _radius = radius;
    _dpr = dpr;
    final tree = _layout(widget.habit, widget.relapses, DateTime.now());
    _image?.dispose();
    _image = _render(tree);
    _tree = tree;
  }

  void _setPick(TreePick? pick) {
    if (pick == _pick) return;
    if (pick != null) HapticFeedback.selectionClick();
    setState(() => _pick = pick);
    widget.onPick(pick);
  }

  void _touch(Offset local, Size size) {
    if (_before != null || !_grown.isCompleted) return;
    _setPick(_tree?.pick(local - size.center(Offset.zero)));
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (still) {
      _grown.value = 1;
    } else if (_grown.isDismissed) {
      _grown.forward();
    }

    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final radius = math.min(size.width / 2 - 30, size.height / 2 - 26);
        // The window can briefly have no size while the app opens.
        if (radius < 20) return const SizedBox.expand();
        _prepare(radius, dpr);
        final tree = _tree!;
        return Semantics(
          image: true,
          label: _describe(tree.scars.length),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (d) => _touch(d.localPosition, size),
            onPanUpdate: (d) => _touch(d.localPosition, size),
            onPanEnd: (_) => _setPick(null),
            onPanCancel: () => _setPick(null),
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: TreePainter(
                  repaint: Listenable.merge([widget.clock, _grown, _healing]),
                  tree: tree,
                  image: _image!,
                  side: _side,
                  elapsedMs: () => _elapsed.inMilliseconds,
                  grown: _grown,
                  pick: _pick,
                  still: still,
                  before: _before,
                  healing: _healing,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _describe(int relapses) {
    final record = CleanDays.of(widget.habit.startedAt, widget.relapses);
    final days = record.total == 0 ? 'No rings yet' : '$record days clean';
    return switch (relapses) {
      0 => days,
      1 => '$days, 1 relapse',
      _ => '$days, $relapses relapses',
    };
  }
}
