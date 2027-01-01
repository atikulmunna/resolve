import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'form_parts.dart';

/// Picks a moment that has already happened: now, or an earlier date and time.
///
/// Null means now. Only a moment between [earliest] and [latest] is accepted;
/// anything else explains itself and leaves the last valid choice in place.
class WhenPicker extends StatefulWidget {
  const WhenPicker({
    super.key,
    required this.value,
    required this.onChanged,
    required this.question,
    required this.earliest,
    this.latest,
    this.nowLabel,
    this.tooEarly = '',
    this.tooLate = '',
    this.timeOptional = false,
    this.note,
  });

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  /// Shown on top of the calendar.
  final String question;

  final DateTime earliest;

  /// Now, when null.
  final DateTime? latest;

  /// The choice that means now. Null when there has to be a date.
  final String? nowLabel;

  final String tooEarly;
  final String tooLate;

  /// Whether the time can be left open, for things that began long ago.
  final bool timeOptional;

  /// What the current choice leads to.
  final String? note;

  @override
  State<WhenPicker> createState() => _WhenPickerState();
}

class _WhenPickerState extends State<WhenPicker> {
  String? _problem;

  Future<void> _pick() async {
    // Or the keyboard comes back when the dialogs close.
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final earliest = widget.earliest.toLocal();
    final latest = widget.latest?.toLocal() ?? now;
    final from = _between(widget.value?.toLocal() ?? now, earliest, latest);
    final day = await showDatePicker(
      context: context,
      helpText: widget.question,
      initialDate: from,
      firstDate: earliest,
      lastDate: latest,
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      helpText: 'At what time?',
      cancelText: widget.timeOptional ? 'Not sure' : null,
      initialTime: TimeOfDay.fromDateTime(from),
    );
    if (!mounted || (time == null && !widget.timeOptional)) return;

    final t = time ?? TimeOfDay.fromDateTime(from);
    var picked = DateTime(day.year, day.month, day.day, t.hour, t.minute);
    if (time == null) picked = _between(picked, earliest, latest);
    // The clock has no seconds. Leaving it alone must not shift the moment.
    if (!picked.isAfter(from) && from.difference(picked).inSeconds < 60) {
      picked = from;
    }
    final problem = picked.isAfter(DateTime.now())
        ? "That hasn't happened yet. Pick an earlier time."
        : widget.latest != null && picked.isAfter(latest)
        ? widget.tooLate
        : picked.isBefore(earliest)
        ? widget.tooEarly
        : null;
    setState(() => _problem = problem);
    if (problem == null) widget.onChanged(picked.toUtc());
  }

  static DateTime _between(DateTime t, DateTime first, DateTime last) =>
      t.isBefore(first) ? first : (t.isAfter(last) ? last : t);

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final message = _problem ?? widget.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (widget.nowLabel case final now?)
              ChoicePill(
                label: now,
                selected: value == null,
                onTap: () {
                  setState(() => _problem = null);
                  widget.onChanged(null);
                },
              ),
            ChoicePill(
              label: value == null ? 'Earlier' : Fmt.moment(value.toLocal()),
              selected: value != null,
              onTap: _pick,
            ),
          ],
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: AppType.groteskStyle(
                  size: 15,
                  color: _problem == null
                      ? const Color(0x99FFFFFF)
                      : AppColors.coral,
                  height: 1.45,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
