import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/streak.dart';
import '../../data/habit_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../create/habit_form.dart';
import 'widgets/rings_mark.dart';

/// First run: welcome, the habit, then one last look before the clock starts.
/// Finishing calls [HabitStore.createHabit], and the app root swaps to Home.
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key, required this.store});

  final HabitStore store;

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  final HabitDraft _draft = HabitDraft();
  int _step = 0;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _go(int step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _step = step);
  }

  void _start() => widget.store.createHabit(
    name: _draft.name.text.trim(),
    why: _draft.why.text,
    startedAt: _draft.startedAt,
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _go(_step - 1);
      },
      child: Scaffold(
        backgroundColor: AppColors.black,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: switch (_step) {
              0 => _Step(
                key: const ValueKey(0),
                mark: const RingsMark(),
                title: 'Resolve',
                titleSize: 52,
                text:
                    'Every clean day adds a ring. A relapse leaves a scar, '
                    'and you grow around it.',
                action: 'Begin',
                onAction: () => _go(1),
              ),
              1 => HabitForm(
                key: const ValueKey(1),
                draft: _draft,
                action: 'Continue',
                onSubmit: () => _go(2),
                onBack: () => _go(0),
              ),
              _ => _Step(
                key: const ValueKey(2),
                mark: const SeedMark(),
                title: _draft.name.text.trim(),
                titleSize: 32,
                text: _sendOff(),
                action: 'Start the clock',
                onAction: _start,
                onBack: () => _go(1),
              ),
            },
          ),
        ),
      ),
    );
  }

  String _sendOff() {
    final start = _draft.startedAt;
    if (start == null) {
      return 'From the second you press start, the clock never stops. '
          'Good luck.';
    }
    return 'You have ${Fmt.length(Streak.since(start))} behind you already. '
        'The clock carries on from there.';
  }
}

/// A picture, a few words and one button. Laid out like Home.
class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.mark,
    required this.title,
    required this.titleSize,
    required this.text,
    required this.action,
    required this.onAction,
    this.onBack,
  });

  final Widget mark;
  final String title;
  final double titleSize;
  final String text;
  final String action;
  final VoidCallback onAction;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onBack case final back?) BackArrow(onTap: back),
        Expanded(
          // The mark takes what the words leave. With large text on a small
          // screen it stops shrinking, and this scrolls.
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 140),
                        child: mark,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                      child: _words(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: PrimaryButton(label: action, onTap: onAction),
        ),
      ],
    );
  }

  Widget _words() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppType.groteskStyle(
            size: titleSize,
            weight: 500,
            letterSpacing: titleSize * -.025,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          text,
          style: AppType.groteskStyle(
            size: 17,
            color: const Color(0xB3FFFFFF),
            height: 1.5,
          ),
        ),
      ],
    );
  }
}
