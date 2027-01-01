import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_lock.dart';
import '../../core/format.dart';
import '../../core/phone.dart';
import '../../core/streak.dart';
import '../../core/transitions.dart';
import '../../data/habit_store.dart';
import '../../models/craving.dart';
import '../../models/letter.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../../widgets/mark_page.dart';
import '../home/readout.dart';
import '../letter/letter_screen.dart';
import '../letter/letter_seal.dart';
import '../relapse/relapse_sheet.dart';
import 'breath.dart';
import 'strength_picker.dart';

const _routeName = 'craving';

/// Open craving mode (FR-10). It starts at once: no questions until it is over.
Future<void> showCraving(BuildContext context, HabitStore store) async {
  final navigator = Navigator.of(context);
  // The widget's button can be tapped while this is already open.
  var open = false;
  navigator.popUntil((route) {
    open = route.settings.name == _routeName;
    return true;
  });
  if (open) return;

  // An Undo still on offer would take the new craving away as well.
  ScaffoldMessenger.of(context).clearSnackBars();
  final slipped = await navigator.push<bool>(
    PageRouteBuilder(
      settings: const RouteSettings(name: _routeName),
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (_, _, _) => CravingScreen(store: store),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
    ),
  );
  if ((slipped ?? false) && context.mounted) {
    await showRelapseSheet(context, store);
  }
}

/// First breathing, with the user's own reason, for as long as it takes. Their
/// letter can be opened here and nowhere else. Then, once it has passed, how
/// strong it was and what set it off.
///
/// "It passed" saves the craving straight away. The details are optional and
/// each is saved as it is tapped, so closing the app loses nothing.
///
/// It also opens while the app is locked. Then it leaves out everything that is
/// the user's own: the reason, the letter and the numbers.
class CravingScreen extends StatefulWidget {
  const CravingScreen({super.key, required this.store});

  final HabitStore store;

  @override
  State<CravingScreen> createState() => _CravingScreenState();
}

class _CravingScreenState extends State<CravingScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// Only says "draw again". The breath is read from the wall clock.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  final DateTime _openedAt = DateTime.now();

  Timer? _secondTap;

  /// A phone forgotten on this screen should still be able to sleep.
  final Timer _sleepAgain = Timer(
    const Duration(minutes: 20),
    () => Phone.keepAwake(false),
  );

  BreathPhase _phase = BreathPhase.inhale;

  /// The letter is open. Breathing waits behind it.
  bool _reading = false;

  /// Settled when it opens, because unlocking happens behind it.
  final bool _private = AppLock.instance.isLocked;

  /// The saved craving, once it has passed.
  String? _id;
  int? _strength;
  Trigger? _trigger;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Phone.keepAwake(true);
    _clock
      ..addListener(_onTick)
      ..repeat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sleepAgain.cancel();
    _secondTap?.cancel();
    Phone.keepAwake(false);
    _clock.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_id != null || _reading) return;
    if (state == AppLifecycleState.resumed) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      _stop();
    }
  }

  Duration get _elapsed {
    final e = DateTime.now().difference(_openedAt);
    return e.isNegative ? Duration.zero : e;
  }

  Breath _breath() => Breath.at(_elapsed);

  /// A tap in the hand at every change and a second one for holding, so it can
  /// be followed with eyes closed.
  void _onTick() {
    final phase = _breath().phase;
    if (phase == _phase) return;
    _phase = phase;
    HapticFeedback.lightImpact();
    if (phase != BreathPhase.hold) return;
    _secondTap = Timer(
      const Duration(milliseconds: 160),
      HapticFeedback.lightImpact,
    );
  }

  void _stop() {
    _clock.stop();
    _secondTap?.cancel();
  }

  void _passed() {
    HapticFeedback.mediumImpact();
    _stop();
    Phone.keepAwake(false);
    setState(() {
      _reading = false;
      _id = widget.store.beatCraving(since: _openedAt);
    });
  }

  void _openLetter() {
    HapticFeedback.mediumImpact();
    _stop();
    setState(() => _reading = true);
  }

  void _closeLetter() {
    _phase = _breath().phase; // no tap for the phases that went by meanwhile
    _clock.repeat();
    setState(() => _reading = false);
  }

  void _describe({int? strength, Trigger? trigger}) {
    setState(() {
      _strength = strength;
      _trigger = trigger;
    });
    widget.store.describeCraving(_id!, strength: strength, trigger: trigger);
  }

  @override
  Widget build(BuildContext context) {
    final letter = _private ? null : widget.store.letter;
    return PopScope(
      canPop: !_reading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeLetter();
      },
      child: Scaffold(
        backgroundColor: AppColors.black,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            child: _id != null
                ? _afterwards()
                : _reading && letter != null
                ? _opened(letter)
                : _breathing(letter),
          ),
        ),
      ),
    );
  }

  Reading _count() {
    final b = _breath();
    final e = _elapsed;
    return (
      big: '${b.left}',
      unit: b.phase.label,
      under: '${e.inMinutes}:${Streak.two(e.inSeconds % 60)} so far',
      note: '',
      past: false,
      relapse: false,
      spoken: '${b.phase.label}, ${b.phase.seconds} seconds',
    );
  }

  Widget _breathing(Letter? letter) {
    final why = _private ? '' : widget.store.habit.why?.trim() ?? '';
    return MarkPage(
      key: const ValueKey('breathing'),
      leading: BackArrow(
        icon: Icons.close,
        onTap: () => Navigator.of(context).pop(),
      ),
      mark: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: BreathPainter(
              repaint: _clock,
              seed: widget.store.habit.treeSeed,
              breath: _breath,
              still: MediaQuery.disableAnimationsOf(context),
            ),
          ),
        ),
      ),
      words: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Readout.numbers(clock: _clock, read: _count),
          const SizedBox(height: 16),
          Text(
            why.isEmpty
                ? 'It builds, it peaks and it fades. You only have to outlast '
                      'it.'
                : '“$why”',
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: AppType.groteskStyle(size: 19, height: 1.4),
          ),
        ],
      ),
      actions: Column(
        children: [
          if (letter != null) ...[
            _letterButton(),
            const SizedBox(height: 10),
          ],
          PrimaryButton(label: 'It passed', onTap: _passed),
          if (!_private) ...[
            const SizedBox(height: 4),
            SecondaryButton(
              label: 'I relapsed',
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
        ],
      ),
    );
  }

  Widget _letterButton() => FilledButton.icon(
    onPressed: _openLetter,
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.quiet,
      foregroundColor: AppColors.emerald300,
      minimumSize: const Size.fromHeight(60),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      shape: const StadiumBorder(),
      textStyle: AppType.groteskStyle(size: 18, weight: 600),
    ),
    icon: SealIcon(seed: widget.store.habit.treeSeed),
    label: const Text('Open your letter'),
  );

  Widget _opened(Letter letter) {
    return Column(
      key: const ValueKey('letter'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackArrow(onTap: _closeLetter),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            children: [
              Text(
                'You wrote this on ${Fmt.date(letter.sealedAt.toLocal())}',
                style: AppType.groteskStyle(
                  size: 16,
                  color: const Color(0x99FFFFFF),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                letter.text,
                style: AppType.groteskStyle(size: 22, height: 1.5),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(
            children: [
              PrimaryButton(label: 'It passed', onTap: _passed),
              const SizedBox(height: 4),
              SecondaryButton(
                label: 'Back to breathing',
                onTap: _closeLetter,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _afterwards() {
    final beaten = widget.store.cravings;
    final lasted = Fmt.length(
      Streak(
        Duration(
          milliseconds: beaten.firstWhere((c) => c.id == _id).lastedMs,
        ),
      ),
    );
    return Column(
      key: const ValueKey('afterwards'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 56, 24, 12),
            children: [
              Text(
                'You outlasted it',
                style: AppType.groteskStyle(
                  size: 32,
                  weight: 500,
                  letterSpacing: -.6,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _private
                    ? 'It took $lasted.'
                    : beaten.length == 1
                    ? 'It took $lasted. Your first beaten craving is now a '
                          'light on your tree.'
                    : 'It took $lasted. That makes ${beaten.length} beaten, '
                          'each one a light on your tree.',
                style: AppType.groteskStyle(
                  size: 17,
                  color: const Color(0xB3FFFFFF),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              const FieldLabel('How strong was it?'),
              StrengthPicker(
                value: _strength,
                onChanged: (strength) =>
                    _describe(strength: strength, trigger: _trigger),
              ),
              const SizedBox(height: 30),
              const FieldLabel('What set it off?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in Trigger.values)
                    ChoicePill(
                      label: t.label,
                      selected: t == _trigger,
                      onTap: () => _describe(
                        strength: _strength,
                        trigger: t == _trigger ? null : t,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Both are optional. The stronger it was, the bigger its light, '
                'and Journey shows what sets most of them off.',
                style: AppType.groteskStyle(
                  size: 15,
                  color: const Color(0x99FFFFFF),
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(
            children: [
              PrimaryButton(
                label: 'Done',
                onTap: () => Navigator.of(context).pop(),
              ),
              // Nobody knows better what will help next time.
              if (!_private && widget.store.letter == null) ...[
                const SizedBox(height: 4),
                SecondaryButton(
                  label: 'Write a letter for next time',
                  onTap: () => Navigator.of(context).pushReplacement(
                    SlideUpRoute<void>(
                      child: LetterScreen(store: widget.store),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
