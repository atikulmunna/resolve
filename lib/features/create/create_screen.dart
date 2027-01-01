import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/streak.dart';
import '../../data/habit_store.dart';
import '../../theme/app_colors.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/toast.dart';
import 'habit_form.dart';

/// Start a new habit, or edit the current one.
class CreateScreen extends StatefulWidget {
  const CreateScreen({super.key, required this.store, this.edit = false});

  final HabitStore store;

  /// When true, saving keeps the streak and the log (FR-9.2); otherwise it
  /// replaces the habit (FR-1.2).
  final bool edit;

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  late final DateTime? _start = widget.edit
      ? widget.store.firstStartedAt
      : null;
  late final HabitDraft _draft = widget.edit
      ? HabitDraft(
          name: widget.store.habit.name,
          why: widget.store.habit.why,
          startedAt: _start,
        )
      : HabitDraft();

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _save() {
    widget.store.editHabit(
      name: _draft.name.text,
      why: _draft.why.text,
      firstStartedAt: _draft.startedAt == _start ? null : _draft.startedAt,
    );
    Navigator.of(context).pop();
  }

  Future<void> _create() async {
    final store = widget.store;
    // There is only one habit, so a new one replaces everything logged so far.
    if (!await _confirmReplace() || !mounted) return;
    final before = store.snapshot;
    final messenger = ScaffoldMessenger.of(context);
    store.createHabit(
      name: _draft.name.text.trim(),
      why: _draft.why.text,
      startedAt: _draft.startedAt,
    );
    Navigator.of(context).pop();
    showToast(
      messenger,
      'New clock started.',
      onUndo: () => store.restore(before),
    );
  }

  Future<bool> _confirmReplace() {
    final habit = widget.store.habit;
    final streak = Fmt.dh(Streak.since(habit.startedAt).elapsedMs);
    String some(int n, String one, String many) => n == 1 ? '1 $one' : '$n $many';
    final relapses = widget.store.relapseCount;
    final cravings = widget.store.cravings.length;
    final log = [
      'your best streak',
      if (relapses > 0) some(relapses, 'relapse', 'relapses'),
      if (cravings > 0) some(cravings, 'beaten craving', 'beaten cravings'),
      if (widget.store.letter != null) 'your letter',
    ];
    final all = log.length == 1
        ? log.single
        : '${log.take(log.length - 1).join(', ')} and ${log.last}';
    return showConfirmDialog(
      context,
      title: 'Replace your current habit?',
      message: 'This ends your $streak streak on “${habit.name}” and erases '
          '$all. To keep a copy, save a backup in Settings first.',
      confirmLabel: 'Replace',
      cancelLabel: 'Keep my streak',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: HabitForm(
          draft: _draft,
          edit: widget.edit,
          firstRelapse: widget.edit ? store.relapses.lastOrNull?.at : null,
          action: widget.edit ? 'Save changes' : 'Start the clock',
          onSubmit: widget.edit ? _save : _create,
          onBack: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}
