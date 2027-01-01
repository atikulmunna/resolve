import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_lock.dart';
import '../../data/habit_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../../widgets/mark_page.dart';
import '../craving/craving_screen.dart';
import '../home/rings/tree.dart';

/// In front of everything while the app is locked. It shows nothing about the
/// habit, and still helps at once: breathing needs no unlocking.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.store});

  final HabitStore store;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: _askSoon,
    onHide: () {
      if (!_asking) _asked = false;
    },
  );

  /// The question comes by itself once each time the app is opened. After that
  /// it is up to the button.
  bool _asked = false;
  bool _asking = false;
  Timer? _soon;

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  /// Also runs when a screen in front of this one opens or closes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ModalRoute.isCurrentOf(context);
    _askSoon();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _soon?.cancel();
    super.dispose();
  }

  /// A moment later, because the widget's button may be about to open the
  /// breathing in front of this.
  void _askSoon() {
    if (_asked) return;
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 350), () {
      final state = WidgetsBinding.instance.lifecycleState;
      // Android only asks while the app is in front.
      if (state != null && state != AppLifecycleState.resumed) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _unlock();
    });
  }

  Future<void> _unlock() async {
    if (_asking) return;
    _asked = _asking = true;
    await AppLock.instance.unlock();
    _asking = false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      // Back leaves the app instead of showing what is behind this. Unlocking
      // ends up here too, with the page already gone.
      onPopInvokedWithResult: (gone, _) {
        if (!gone) SystemNavigator.pop();
      },
      child: Scaffold(
        backgroundColor: AppColors.black,
        body: SafeArea(
          child: MarkPage(
            mark: const ExcludeSemantics(
              child: CustomPaint(painter: _ClosedPainter()),
            ),
            words: Text(
              'Locked',
              style: AppType.groteskStyle(size: 32, weight: 500),
            ),
            actions: Column(
              children: [
                PrimaryButton(label: 'Unlock', onTap: _unlock),
                if (widget.store.isConfigured) ...[
                  const SizedBox(height: 4),
                  SecondaryButton(
                    label: 'Breathe',
                    onTap: () => showCraving(context, widget.store),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A trunk from the outside: bark, and nothing of what is in it. Its shape is
/// not the user's own.
class _ClosedPainter extends CustomPainter {
  const _ClosedPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final r = size.shortestSide * .24;
    for (final (part, color) in const [
      (1.0, AppColors.emerald400),
      (.9, Color(0x6634D399)),
    ]) {
      canvas
        ..save()
        ..scale(r * part)
        ..drawPath(
          Tree.wave(7, r),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4 / (r * part)
            ..color = color,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ClosedPainter old) => false;
}
