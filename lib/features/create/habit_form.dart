import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/streak.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../../widgets/when_picker.dart';

/// What has been typed so far. Kept outside the form, so moving between steps
/// loses nothing.
class HabitDraft {
  HabitDraft({String? name, String? why, this.startedAt})
    : name = TextEditingController(text: name),
      why = TextEditingController(text: why);

  final TextEditingController name;
  final TextEditingController why;

  /// Null means now.
  DateTime? startedAt;

  void dispose() {
    name.dispose();
    why.dispose();
  }
}

/// The habit, its start and the reason. Used for the first habit, a new one and
/// editing (FR-1, FR-9.2).
class HabitForm extends StatefulWidget {
  const HabitForm({
    super.key,
    required this.draft,
    required this.action,
    required this.onSubmit,
    required this.onBack,
    this.edit = false,
    this.firstRelapse,
  });

  final HabitDraft draft;
  final String action;
  final VoidCallback onSubmit;
  final VoidCallback onBack;
  final bool edit;

  /// When editing: the start can't be moved past this.
  final DateTime? firstRelapse;

  @override
  State<HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends State<HabitForm> {
  String _startNote() {
    final start = widget.draft.startedAt;
    if (widget.firstRelapse != null) {
      return 'The centre of your tree. Your current streak still counts from '
          'your last relapse.';
    }
    if (start == null) return 'The clock starts when you press start.';
    return "That's ${Fmt.length(Streak.since(start))} "
        '${widget.edit ? 'so far' : 'already'}.';
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final today = DateTime.now();
    final firstRelapse = widget.firstRelapse;
    return Column(
      children: [
        BackArrow(onTap: widget.onBack),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
            children: [
              Text(
                widget.edit ? 'Edit habit' : 'What are you breaking free from?',
                style: AppType.groteskStyle(
                  size: 32,
                  weight: 500,
                  letterSpacing: -.6,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 24),
              if (widget.edit) const FieldLabel('Habit'),
              FormTextField(
                controller: draft.name,
                hint: 'e.g. No social media',
                label: widget.edit ? null : 'Habit',
              ),
              const SizedBox(height: 28),
              FieldLabel(widget.edit ? 'Started' : 'When did you start?'),
              WhenPicker(
                value: draft.startedAt,
                onChanged: (start) => setState(() => draft.startedAt = start),
                question: 'When did you start?',
                nowLabel: widget.edit ? null : 'Right now',
                earliest: DateTime(today.year - 50),
                latest: firstRelapse,
                tooLate: firstRelapse == null
                    ? ''
                    : 'Your first relapse was on '
                          '${Fmt.moment(firstRelapse.toLocal())}. '
                          'Your start has to be before that.',
                timeOptional: true,
                note: _startNote(),
              ),
              const SizedBox(height: 28),
              const FieldLabel('Your reason'),
              FormTextField(
                controller: draft.why,
                hint: "Why it matters. You'll read this when it's hard.",
                lines: 3,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: ValueListenableBuilder(
            valueListenable: draft.name,
            builder: (context, name, _) => PrimaryButton(
              label: widget.action,
              onTap: name.text.trim().isEmpty ? null : widget.onSubmit,
            ),
          ),
        ),
      ],
    );
  }
}
