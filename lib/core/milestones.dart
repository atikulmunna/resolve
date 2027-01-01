/// A number of clean days in a row worth stopping for.
class Milestone {
  const Milestone(this.days, this.name, this.words);

  final int days;
  final String name;

  /// What the app says when it is reached. Also sent as a notification, so it
  /// never names the habit, a craving or a relapse.
  final String words;

  /// The first year. The Android widget has the same list.
  static const List<Milestone> firstYear = [
    Milestone(1, 'One day', 'A whole day, and a ring that stays.'),
    Milestone(3, 'Three days', 'Three in a row, each one on its own.'),
    Milestone(7, 'One week', 'One of every day, weekend included.'),
    Milestone(
      14,
      'Two weeks',
      'Two Mondays, two Friday nights, two long Sundays.',
    ),
    Milestone(30, 'One month', 'Thirty days ago, this was only a decision.'),
    Milestone(60, 'Two months', 'Sixty rings. Each one took a whole day.'),
    Milestone(90, 'Three months', 'A whole season of days you chose yourself.'),
    Milestone(180, 'Half a year', 'Half the calendar, one day after another.'),
    Milestone(365, 'One year', 'Every date on the calendar, once.'),
  ];

  /// Everything a streak of [days] has behind it, and the next one. After the
  /// first year there is one every year.
  static List<Milestone> track(int days) => [
    ...firstYear,
    for (var years = 2; (years - 1) * 365 <= days; years++)
      Milestone(
        years * 365,
        '$years years',
        'Once more around the calendar. The first rings are still in there.',
      ),
  ];

  static Milestone next(int days) =>
      track(days).firstWhere((m) => m.days > days);

  /// The newest one a streak of [days] has reached.
  static Milestone? last(int days) =>
      track(days).where((m) => m.days <= days).lastOrNull;

  /// The ones a streak of [days] already has behind it.
  static Set<int> within(int days) => {
    for (final m in track(days))
      if (m.days <= days) m.days,
  };
}
