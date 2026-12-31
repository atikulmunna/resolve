import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/streak.dart';
import '../../data/habit_store.dart';
import '../../models/mood.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../../widgets/toast.dart';
import '../../widgets/when_picker.dart';

/// Log a relapse, now or after the fact. Closing the sheet any other way
/// changes nothing (FR-3.4).
Future<void> showRelapseSheet(BuildContext context, HabitStore store) async {
  final messenger = ScaffoldMessenger.of(context);
  final entry = await showModalBottomSheet<_Entry>(
    context: context,
    backgroundColor: AppColors.sheet,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _RelapseSheet(store: store),
  );
  if (entry == null) return;

  final habit = store.habit;
  final relapses = store.relapses;
  store.logRelapse(mood: entry.mood, note: entry.note, at: entry.at);
  // A relapse in the past may not change anything on Home, so say it worked.
  if (entry.at != null) {
    showToast(
      messenger,
      'Relapse added.',
      onUndo: () => store.restore(habit, relapses),
    );
  }
}

/// [at] is null for a relapse that happened just now.
typedef _Entry = ({Mood mood, String note, DateTime? at});

class _RelapseSheet extends StatefulWidget {
  const _RelapseSheet({required this.store});

  final HabitStore store;

  @override
  State<_RelapseSheet> createState() => _RelapseSheetState();
}

class _RelapseSheetState extends State<_RelapseSheet> {
  final TextEditingController _note = TextEditingController();
  Mood? _mood;
  DateTime? _at;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String _consequence() {
    final startedAt = widget.store.habit.startedAt;
    final at = _at;
    if (at == null) {
      return 'Your streak of ${Fmt.length(Streak.since(startedAt))} ends and the '
          'clock starts again. Your rings stay.';
    }
    if (at.isBefore(startedAt)) {
      return 'This goes into an earlier try. Your current streak stays as it '
          'is.';
    }
    return 'Your streak will count from then: '
        '${Fmt.length(Streak.since(at))}.';
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.store.firstStartedAt;
    final mood = _mood;
    return SingleChildScrollView(
      // Lift the sheet above the keyboard.
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Log a relapse',
            style: AppType.groteskStyle(
              size: 26,
              weight: 500,
              letterSpacing: -.4,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 18),
          const FieldLabel('When did it happen?'),
          WhenPicker(
            value: _at,
            onChanged: (at) => setState(() => _at = at),
            question: 'When did it happen?',
            nowLabel: 'Just now',
            earliest: first,
            tooEarly:
                'You started on ${Fmt.moment(first.toLocal())}. '
                'Pick a later time.',
            note: _consequence(),
          ),
          const SizedBox(height: 24),
          FieldLabel(
            _at == null ? 'How are you feeling?' : 'How did you feel?',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in Mood.values)
                ChoicePill(
                  label: m.label,
                  color: m.color,
                  selected: m == mood,
                  onTap: () => setState(() => _mood = m),
                ),
            ],
          ),
          const SizedBox(height: 24),
          const FieldLabel('What set it off?'),
          FormTextField(controller: _note, hint: 'Optional'),
          const SizedBox(height: 24),
          PrimaryButton(
            label: 'Log relapse',
            onTap: mood == null
                ? null
                : () => Navigator.of(
                    context,
                  ).pop<_Entry>((mood: mood, note: _note.text, at: _at)),
          ),
          const SizedBox(height: 4),
          SecondaryButton(
            label: 'Stay strong',
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
