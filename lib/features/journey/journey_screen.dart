import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/danger_hours.dart';
import '../../core/format.dart';
import '../../core/milestones.dart';
import '../../core/streak.dart';
import '../../core/transitions.dart';
import '../../data/habit_store.dart';
import '../../models/craving.dart';
import '../../models/relapse.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../home/readout.dart';
import '../milestone/milestone_screen.dart';
import '../share/share_screen.dart';
import 'hour_dial.dart';
import 'milestone_grid.dart';

/// Journey (Design Spec §3.5): the whole record, where it leads, when it gets
/// hard, and every try so far. Nothing on it moves.
class JourneyScreen extends StatelessWidget {
  const JourneyScreen({super.key, required this.store});

  final HabitStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) => Column(
            children: [
              _bar(context),
              Expanded(child: _page(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context) => Row(
    children: [
      BackArrow(onTap: () => Navigator.of(context).pop()),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            header: true,
            child: Text(
              'Journey',
              style: AppType.groteskStyle(
                size: 18,
                weight: 500,
                color: const Color(0xD9FFFFFF),
              ),
            ),
          ),
        ),
      ),
      if (ShareScreen.canShare(store))
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: IconButton(
            onPressed: () =>
                Navigator.of(context)
                    .push(SlideUpRoute(child: ShareScreen(store: store))),
            tooltip: 'Share my rings',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.share_outlined, color: Color(0xCCFFFFFF)),
          ),
        ),
    ],
  );

  Widget _page(BuildContext context) {
    final streak = Streak.since(store.habit.startedAt);
    final best = store.habit.bestMs();
    final relapses = store.relapses;
    const sides = EdgeInsets.symmetric(horizontal: 24);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: sides,
          sliver: SliverList.list(
            children: [
              const SizedBox(height: 20),
              _record(best),
              _Heading('Milestones', _ahead(streak)),
              MilestoneGrid(
                seed: store.habit.treeSeed,
                streak: streak.elapsed,
                best: Duration(milliseconds: best).inDays,
                kept: Duration(
                  milliseconds: relapses.fold(
                    streak.elapsedMs,
                    (most, r) => math.max(most, r.reachedMs),
                  ),
                ).inDays,
                onOpen: (m) => showMilestone(context, store, m, reached: false),
              ),
              ..._hardHours(context),
              ..._triggers(),
              const _Heading('Every try'),
            ],
          ),
        ),
        SliverPadding(
          padding: sides,
          // A long history only builds what is on screen.
          sliver: SliverList.builder(
            itemCount: relapses.length + 1,
            itemBuilder: (context, i) => i == 0
                ? _Try(lengthMs: streak.elapsedMs, longestMs: best, ended: null)
                : _Try(
                    lengthMs: relapses[i - 1].reachedMs,
                    longestMs: best,
                    ended: relapses[i - 1],
                  ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }

  // "75 of 79 days clean", then what else there is to be proud of.
  Widget _record(int best) {
    final record = store.cleanDays();
    final passed = [for (final c in store.cravings) c.lastedMs]..sort();
    final beaten = switch (passed.length) {
      0 => '',
      1 => ' 1 craving beaten.',
      2 => ' 2 cravings beaten.',
      final n =>
        ' $n cravings beaten, half of them within '
            '${_minutes(passed[(n - 1) ~/ 2])}.',
    };
    final line =
        'Longest streak: ${Fmt.length(Streak(Duration(milliseconds: best)))}.'
        '$beaten';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Readout.numbers(
          clock: kAlwaysCompleteAnimation,
          read: () => (
            big: '${record.clean}',
            unit: record.clean == 1 ? 'day clean' : 'days clean',
            under: 'of ${record.total}',
            note: '',
            past: true,
            relapse: false,
            spoken: '$record days clean.',
          ),
        ),
        const SizedBox(height: 14),
        Text(line, style: _body),
      ],
    );
  }

  static String _minutes(int ms) {
    final minutes = math.max(1, (ms / Duration.millisecondsPerMinute).ceil());
    return minutes == 1 ? 'a minute' : '$minutes minutes';
  }

  static String _ahead(Streak streak) {
    final next = Milestone.next(streak.days);
    final left = Duration(days: next.days) - streak.elapsed;
    final time = left.inDays > 0
        ? '${left.inDays + 1} days'
        : Fmt.length(Streak(left));
    return '${next.name} in $time.';
  }

  List<Widget> _hardHours(BuildContext context) {
    if (store.cravings.isEmpty && store.relapses.isEmpty) return const [];
    final since = DateTime.now().subtract(DangerHours.recent);
    final beaten = [
      for (final c in store.cravings)
        if (c.at.isAfter(since)) c.at,
    ];
    final relapses = [
      for (final r in store.relapses)
        if (r.at.isAfter(since)) r.at,
    ];
    if (beaten.isEmpty && relapses.isEmpty) {
      return const [
        _Heading(
          'When it gets hard',
          'No cravings and no relapses in the last 60 days.',
        ),
      ];
    }
    final hours = store.dangerHours;
    return [
      _Heading(
        'When it gets hard',
        hours == null
            ? 'The last 60 days. No clear pattern yet.'
            : 'In the last 60 days, at least half of your hard moments came '
                  'between ${hours.from} and ${hours.until}.',
      ),
      const SizedBox(height: 8),
      ExcludeSemantics(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: AspectRatio(
              aspectRatio: 1,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: HourDial(
                    seed: store.habit.treeSeed,
                    beaten: beaten,
                    relapses: relapses,
                    hours: hours,
                    scaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.5),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 22,
        runSpacing: 6,
        children: [
          if (beaten.isNotEmpty)
            _Key(
              const Color(0xFFD8FFF0),
              _some(beaten.length, 'craving beaten', 'cravings beaten'),
            ),
          if (relapses.isNotEmpty)
            _Key(
              AppColors.freshScar,
              _some(relapses.length, 'relapse', 'relapses'),
            ),
        ],
      ),
    ];
  }

  static String _some(int n, String one, String many) =>
      '$n ${n == 1 ? one : many}';

  /// What sets off most cravings, once there are a few to compare.
  List<Widget> _triggers() {
    final counts = <Trigger, int>{};
    for (final c in store.cravings) {
      if (c.trigger case final t?) counts[t] = (counts[t] ?? 0) + 1;
    }
    if (counts.values.fold(0, (sum, n) => sum + n) < 3) return const [];
    final top = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      const _Heading('What sets it off'),
      for (final MapEntry(key: trigger, value: n) in top.take(4))
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Ends(trigger.label, _some(n, 'time', 'times')),
                const SizedBox(height: 8),
                _Bar(part: n / top.first.value, color: AppColors.emerald600),
              ],
            ),
          ),
        ),
    ];
  }
}

final TextStyle _body = AppType.groteskStyle(
  size: 16,
  color: const Color(0xB3FFFFFF),
  height: 1.5,
);

class _Heading extends StatelessWidget {
  const _Heading(this.title, [this.line]);

  final String title;
  final String? line;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 44, bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: AppType.groteskStyle(size: 22, weight: 500),
          ),
        ),
        if (line case final line?) ...[
          const SizedBox(height: 4),
          Text(line, style: _body),
        ],
      ],
    ),
  );
}

/// Something on the left, something about it on the right.
class _Ends extends StatelessWidget {
  const _Ends(this.left, this.right);

  final String left;
  final String right;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.end,
    spacing: 12,
    children: [
      Text(left, style: AppType.groteskStyle(size: 17, weight: 500)),
      Text(
        right,
        style: AppType.groteskStyle(size: 15, color: const Color(0x99FFFFFF)),
      ),
    ],
  );
}

/// [part] of the full width. With a [cap], it was cut off.
class _Bar extends StatelessWidget {
  const _Bar({required this.part, required this.color, this.cap});

  final double part;
  final Color color;
  final Color? cap;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: part.clamp(.02, 1),
      child: Container(
        height: 8,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
        alignment: Alignment.centerRight,
        child: cap == null
            ? null
            : Container(
                width: 5,
                height: 8,
                decoration: BoxDecoration(
                  color: cap,
                  borderRadius: BorderRadius.circular(2.5),
                ),
              ),
      ),
    ),
  );
}

/// One dot of the dial, and how many there are.
class _Key extends StatelessWidget {
  const _Key(this.color, this.text);

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(right: 9),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        TextSpan(text: text),
      ],
    ),
    style: AppType.groteskStyle(size: 15, color: const Color(0xB3FFFFFF)),
  );
}

/// One try: how long it lasted next to the longest, and how it ended.
class _Try extends StatelessWidget {
  const _Try({
    required this.lengthMs,
    required this.longestMs,
    required this.ended,
  });

  final int lengthMs;
  final int longestMs;

  /// Null while it is still going.
  final Relapse? ended;

  @override
  Widget build(BuildContext context) {
    final ended = this.ended;
    final note = ended?.note?.trim() ?? '';
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Ends(
              Fmt.length(Streak(Duration(milliseconds: lengthMs))),
              ended == null ? 'Now' : 'Until ${Fmt.date(ended.at.toLocal())}',
            ),
            const SizedBox(height: 8),
            _Bar(
              part: longestMs == 0 ? 0 : lengthMs / longestMs,
              color: ended == null
                  ? AppColors.emerald400
                  : const Color(0xFF2B5A4A),
              cap: ended == null ? null : AppColors.freshScar,
            ),
            if (ended != null) ...[
              const SizedBox(height: 9),
              Text.rich(
                TextSpan(
                  text: note.isEmpty
                      ? ended.mood.label
                      : '${ended.mood.label}. ',
                  children: [
                    TextSpan(
                      text: note,
                      style: const TextStyle(color: Color(0x99FFFFFF)),
                    ),
                  ],
                ),
                style: AppType.groteskStyle(
                  size: 15,
                  color: ended.mood.color,
                  height: 1.45,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
