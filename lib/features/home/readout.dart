import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/clean_days.dart';
import '../../core/format.dart';
import '../../core/streak.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import 'rings/tree.dart';

/// Everything written under the tree. A record, so two equal ones compare equal
/// and nothing is rebuilt until a digit changes.
typedef Reading = ({
  String big,
  String unit,
  String under,
  String note,
  bool past,
  bool relapse,
  String spoken,
});

/// What Home says about the live streak. [record] is only read on a streak's
/// first day, when the earlier days matter most. [hardUntil] is when the danger
/// hours end, while they last.
Reading liveReading(
  Streak streak,
  CleanDays Function() record, {
  String? hardUntil,
}) {
  final days = streak.days;
  final left =
      const Duration(days: 1) -
      Duration(milliseconds: streak.elapsedMs % Duration.millisecondsPerDay);
  final closes = 'closes in ${left.inHours} h ${left.inMinutes % 60} min.';
  final whole = days == 0 ? record() : null;
  final String note;
  if (whole != null && whole.clean > 0) {
    note = 'Still $whole days clean.';
  } else if (hardUntil != null) {
    note = 'Often a hard stretch, until $hardUntil.';
  } else if (whole != null && whole.total == 0) {
    note = 'Your first ring $closes';
  } else {
    note = 'Ring ${days + 1} $closes';
  }
  final unit = days == 1 ? 'day' : 'days';
  return (
    big: '$days',
    unit: unit,
    under:
        '${Streak.two(streak.hours)}:${Streak.two(streak.minutes)}:'
        '${Streak.two(streak.seconds)}',
    note: note,
    past: false,
    relapse: false,
    spoken:
        '$days $unit, ${streak.hours} hours and ${streak.minutes} minutes. '
        '$note',
  );
}

/// What Home says about the ring or scar under a finger.
Reading pickReading(TreePick pick, {required int currentAttempt}) {
  final scar = pick.scar;
  final ring = pick.ring;
  final day = scar?.reachedDays ?? ring!.day;
  final attempt = scar?.attempt ?? ring!.attempt;
  final unit = attempt == currentAttempt
      ? (day == 1 ? 'day in' : 'days in')
      : '${day == 1 ? 'day' : 'days'} into try ${attempt + 1}';
  final date = Fmt.date(scar?.at ?? ring!.date);
  final String under, note;
  if (scar != null) {
    under = date;
    final time = Fmt.time(scar.at);
    note = day == 0
        ? 'Relapsed at $time.'
        : 'Relapsed at $time. The days still count.';
  } else {
    under = ring!.span == 1 ? date : '${ring.span} days to $date';
    final beaten = switch (ring.beaten) {
      0 => '',
      1 => ' 1 craving beaten.',
      final n => ' $n cravings beaten.',
    };
    note =
        (ring.span == 1 ? 'A clean day.' : '${ring.span} clean days.') + beaten;
  }
  return (
    big: '$day',
    unit: unit,
    under: under,
    note: note,
    past: true,
    relapse: scar != null,
    spoken: '$day $unit, $under. $note',
  );
}

/// The number, the time and one line of text. Follows [clock], but only
/// rebuilds when [read] returns something new.
class Readout extends StatefulWidget {
  const Readout({super.key, required this.clock, required this.read})
    : _numbersOnly = false;

  /// Without the line of text, and read aloud whenever [Reading.spoken]
  /// changes.
  const Readout.numbers({super.key, required this.clock, required this.read})
    : _numbersOnly = true;

  final Listenable clock;
  final Reading Function() read;
  final bool _numbersOnly;

  @override
  State<Readout> createState() => _ReadoutState();
}

class _ReadoutState extends State<Readout> {
  late Reading _shown = widget.read();

  @override
  void initState() {
    super.initState();
    widget.clock.addListener(_tick);
  }

  @override
  void didUpdateWidget(Readout old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock) {
      old.clock.removeListener(_tick);
      widget.clock.addListener(_tick);
    }
    _shown = widget.read();
  }

  @override
  void dispose() {
    widget.clock.removeListener(_tick);
    super.dispose();
  }

  void _tick() {
    final next = widget.read();
    if (next != _shown) setState(() => _shown = next);
  }

  @override
  Widget build(BuildContext context) {
    final r = _shown;
    // Fixed heights: the tree above fills what is left, so it must not resize
    // when the words change.
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final lines = scale > 1.1 ? 2 : 1;
    return Semantics(
      label: r.spoken,
      liveRegion: widget._numbersOnly,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Shrinks rather than wraps: four-digit streaks and large text.
          SizedBox(
            height: math.max(112 * .86, 55 * scale + 9),
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    r.big,
                    textScaler: TextScaler.noScaling, // already 112px
                    style: AppType.groteskStyle(
                      size: 112,
                      weight: 500,
                      letterSpacing: -3.5,
                      height: .86,
                    ),
                  ),
                  const SizedBox(width: 18),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.unit,
                          style: AppType.groteskStyle(
                            size: 22,
                            weight: 500,
                            height: 1.25,
                          ),
                        ),
                        Text(
                          r.under,
                          style: AppType.groteskStyle(
                            size: 22,
                            color: r.past
                                ? AppColors.emerald300
                                : const Color(0x99FFFFFF),
                            height: 1.25,
                            tabular: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!widget._numbersOnly) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 24 * scale * lines,
              child: Text(
                r.note,
                maxLines: lines,
                overflow: TextOverflow.ellipsis,
                style: AppType.groteskStyle(
                  size: 16,
                  color: r.relapse ? AppColors.coral : const Color(0xB3FFFFFF),
                  height: 1.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
