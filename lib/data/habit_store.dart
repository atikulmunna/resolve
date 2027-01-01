import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/clean_days.dart';
import '../core/danger_hours.dart';
import '../core/milestones.dart';
import '../core/notifications.dart';
import '../core/widget_bridge.dart';
import '../models/craving.dart';
import '../models/habit.dart';
import '../models/letter.dart';
import '../models/mood.dart';
import '../models/relapse.dart';
import '../models/snapshot.dart';
import 'streak_storage.dart';

/// Source of truth for the single habit, its relapses, its beaten cravings and
/// its letter.
///
/// Backed by [StreakStorage]: every mutation persists immediately so the state
/// survives restarts (FR-7). The live streak is always derived from the stored
/// UTC `startedAt`, never a counter, so it is correct after force-quit/reboot.
/// Everything is keyed by habitId so multi-habit is a data change, not a
/// rewrite (SRS §7).
class HabitStore extends ChangeNotifier {
  HabitStore._(
    this._storage,
    Snapshot? data, [
    this.loadStatus = LoadStatus.ok,
  ]) {
    if (data != null) _take(data);
  }

  final StreakStorage? _storage;
  Habit? _habit;
  List<Relapse> _relapses = const [];
  List<Craving> _cravings = const [];
  Letter? _letter;
  String? _letterDraft;

  /// How loading went. When it is [LoadStatus.unreadable] the app must say so
  /// instead of showing onboarding as if this were a first run.
  final LoadStatus loadStatus;

  /// The saved data that couldn't be read, kept so it can be exported.
  String? get damagedDocument => _storage?.damagedDocument;

  /// False for in-memory stores (tests and previews), which must not reach the
  /// platform.
  bool get isPersisted => _storage != null;

  /// Whether a habit has been created yet. False on first launch → the app
  /// shows onboarding instead of Home.
  bool get isConfigured => _habit != null;

  /// The active habit. Only valid once [isConfigured]; the UI that reads this
  /// is gated behind onboarding.
  Habit get habit => _habit!;

  /// Most-recent first. A new list after every change, and never changed itself.
  List<Relapse> get relapses => _relapses;

  /// Every craving beaten, most-recent first. Like [relapses], never changed
  /// itself.
  List<Craving> get cravings => _cravings;

  /// Sealed: only craving mode may show its text.
  Letter? get letter => _letter;

  /// A letter that was started and not sealed yet.
  String? get letterDraft => _letterDraft;

  int get relapseCount => _relapses.length;

  /// Load persisted state. On first run there is no habit yet - returns an
  /// unconfigured store so the app can present the welcome flow.
  static Future<HabitStore> load(StreakStorage storage) async {
    final saved = storage.load();
    final store = HabitStore._(storage, saved.data, saved.status);
    // Rewrite straight away: this moves 1.0.0 data to the current format and
    // replaces a damaged document with the recovered one.
    store._persist();
    return store;
  }

  /// In-memory store seeded with sample data - for tests / previews only
  /// (no persistence).
  factory HabitStore.sample() => HabitStore._(null, _seed());

  /// Everything there is, to back up or to come back to. Only valid once
  /// [isConfigured].
  Snapshot get snapshot => Snapshot(
    habit,
    relapses: _relapses,
    cravings: _cravings,
    letter: _letter,
    letterDraft: _letterDraft,
  );

  void _take(Snapshot data) {
    _habit = data.habit;
    _relapses = _newestFirst(data.relapses, (r) => r.at);
    _cravings = _newestFirst(data.cravings, (c) => c.at);
    _letter = data.letter;
    _letterDraft = data.letterDraft;
  }

  // Persist the full state. Fire-and-forget: storage queues the writes in order,
  // and every mutation calls this right after updating state (NFR-6).
  void _persist() {
    final storage = _storage;
    if (storage == null || !isConfigured) return;
    unawaited(storage.save(snapshot));
  }

  /// Match the scheduled notifications to the current state. Gated to the
  /// persisted store so sample/preview instances never touch platform channels.
  Future<void> syncAlerts() async {
    final habit = _habit;
    if (_storage == null || habit == null) return;
    await NotificationService.instance.sync(habit, dangerHours);
  }

  /// Bring the home-screen widget up to date. Gated like [syncAlerts].
  Future<void> syncWidget() async {
    if (_storage == null || !isConfigured) return;
    await WidgetBridge.save(snapshot);
  }

  /// When the first try began: the centre of the tree.
  DateTime get firstStartedAt => firstStart(habit.startedAt, _relapses);

  /// The whole record: clean days out of all days since [firstStartedAt].
  CleanDays cleanDays({DateTime? now}) =>
      CleanDays.of(habit.startedAt, _relapses, now: now);

  /// When the hard moments tend to come: beaten cravings and relapses together.
  /// Null without a clear pattern.
  DangerHours? get dangerHours => DangerHours.find([
    for (final c in _cravings) c.at,
    for (final r in _relapses) r.at,
  ]);

  /// Whether the habit was set up since the app was opened.
  bool get isNew => _isNew;
  bool _isNew = false;

  /// Create (or replace) the habit and start its clock, now or at an earlier
  /// [startedAt] (FR-1.2/1.3). A fresh habit starts with no best streak and an
  /// empty log. Keeps the same habitId so downstream data stays keyed
  /// consistently (SRS §7).
  void createHabit({required String name, String? why, DateTime? startedAt}) {
    final now = _whole(DateTime.now());
    final start = _notAfter(startedAt, now);
    _habit = Habit(
      id: _habit?.id ?? 'habit-${now.microsecondsSinceEpoch}',
      name: name,
      why: _orNull(why),
      startedAt: start,
      treeSeed: now.millisecondsSinceEpoch,
      celebratedMilestones: _behind(start, now),
    );
    _relapses = const [];
    _cravings = const [];
    _letter = null;
    _letterDraft = null;
    _isNew = true;
    _changed();
  }

  /// Edit the name and reason without touching the streak (FR-9.2).
  ///
  /// [firstStartedAt] corrects when it all began. Without relapses that is the
  /// current streak; otherwise it is the first try, and the streak stays.
  void editHabit({
    required String name,
    String? why,
    DateTime? firstStartedAt,
  }) {
    final current = _habit;
    if (current == null) return;
    var startedAt = current.startedAt;
    var celebrated = current.celebratedMilestones;
    var best = current.bestStreakMs;
    if (firstStartedAt != null) {
      final now = _whole(DateTime.now());
      if (_relapses.isEmpty) {
        startedAt = _notAfter(firstStartedAt, now);
        celebrated = _behind(startedAt, now);
      } else {
        final first = _relapses.last;
        final start = _notAfter(firstStartedAt, first.at);
        final log = [
          ..._relapses.take(_relapses.length - 1),
          first.withReached(first.at.difference(start).inMilliseconds),
        ];
        best = _best(log);
        _relapses = List.unmodifiable(log);
      }
    }
    _habit = Habit(
      id: current.id,
      name: name.trim(),
      why: _orNull(why),
      startedAt: startedAt,
      treeSeed: current.treeSeed,
      bestStreakMs: best,
      celebratedMilestones: celebrated,
    );
    _changed();
  }

  /// Remember that the milestone at [days] was celebrated in the current
  /// streak, so it never fires twice (FR-4.2). The ones before it are done as
  /// well. Cleared on relapse.
  void markCelebrated(int days) {
    final current = _habit;
    if (current == null) return;
    _habit = current.copyWith(celebratedMilestones: Milestone.within(days));
    _persist();
    notifyListeners();
  }

  /// Log a relapse, now or at an earlier moment [at] (FR-3.3).
  ///
  /// It ends the try that was running then. In the current one, the streak
  /// counts from that moment. In an earlier one, that try becomes two and the
  /// current streak stays as it is.
  void logRelapse({required Mood mood, String? note, DateTime? at}) {
    final current = _habit;
    if (current == null) return;
    final now = _whole(DateTime.now());
    var when = _notAfter(at, now);
    if (at != null && when.isBefore(firstStartedAt)) when = firstStartedAt;

    // The relapse that came next, if there is one. The log is newest first.
    final next = at == null
        ? -1
        : _relapses.lastIndexWhere((r) => r.at.isAfter(when));
    final start = next < 0 ? current.startedAt : _relapses[next].start;
    final log = [
      ..._relapses.take(next < 0 ? 0 : next),
      if (next >= 0)
        _relapses[next].withReached(
          _relapses[next].at.difference(when).inMilliseconds,
        ),
      Relapse(
        id: 'r${now.microsecondsSinceEpoch}',
        habitId: current.id,
        at: when,
        reachedMs: math.max(0, when.difference(start).inMilliseconds),
        mood: mood,
        note: _orNull(note),
      ),
      ..._relapses.skip(next + 1),
    ];
    final best = _best(log);
    _relapses = List.unmodifiable(log);
    _habit = next < 0
        ? current.copyWith(
            startedAt: when,
            bestStreakMs: best,
            celebratedMilestones: _behind(when, now),
          )
        : current.copyWith(bestStreakMs: best);
    _changed();
  }

  /// Save a craving that was beaten, from the moment it began until now.
  /// Returns its id for [describeCraving].
  String beatCraving({required DateTime since}) {
    final now = _whole(DateTime.now());
    final at = _notAfter(since, now);
    final craving = Craving(
      id: 'c${DateTime.now().microsecondsSinceEpoch}',
      habitId: habit.id,
      at: at,
      lastedMs: now.difference(at).inMilliseconds,
    );
    _cravings = _newestFirst([craving, ..._cravings], (c) => c.at);
    _persist();
    unawaited(syncAlerts()); // the danger hours may have moved
    unawaited(syncWidget()); // and there is a new light
    notifyListeners();
    return craving.id;
  }

  /// Add how strong a saved craving was and what set it off.
  void describeCraving(String id, {int? strength, Trigger? trigger}) {
    _cravings = List.unmodifiable([
      for (final c in _cravings)
        c.id == id ? c.describedAs(strength: strength, trigger: trigger) : c,
    ]);
    _persist();
    notifyListeners();
  }

  /// Close the letter. It replaces an earlier one.
  void sealLetter(String text) {
    _letter = Letter(text: text.trim(), sealedAt: _whole(DateTime.now()));
    _letterDraft = null;
    _persist();
    notifyListeners();
  }

  /// Remember an unfinished letter. An empty one is forgotten.
  void keepLetterDraft(String text) {
    final draft = _orNull(text);
    if (draft == _letterDraft) return;
    _letterDraft = draft;
    _persist();
    notifyListeners();
  }

  void removeLetter() {
    _letter = null;
    _letterDraft = null;
    _persist();
    notifyListeners();
  }

  /// Replace everything, from a backup or to undo a change.
  void restore(Snapshot data) {
    _take(data);
    _changed();
  }

  void _changed() {
    _persist();
    unawaited(syncAlerts());
    unawaited(syncWidget());
    notifyListeners();
  }

  /// The longest finished try in [log]. If the saved best was longer than
  /// anything in the old log, its entry was lost to damage: keep it.
  int _best(List<Relapse> log) {
    int longest(List<Relapse> log) =>
        log.fold(0, (best, r) => math.max(best, r.reachedMs));
    final saved = _habit?.bestStreakMs ?? 0;
    return math.max(longest(log), saved > longest(_relapses) ? saved : 0);
  }

  static DateTime _notAfter(DateTime? time, DateTime limit) =>
      time == null || time.isAfter(limit) ? limit : _whole(time);

  /// In UTC and whole milliseconds, the precision streaks are saved in, so
  /// splitting a try never loses a fraction.
  static DateTime _whole(DateTime time) => DateTime.fromMillisecondsSinceEpoch(
    time.millisecondsSinceEpoch,
    isUtc: true,
  );

  static Set<int> _behind(DateTime start, DateTime now) =>
      Milestone.within(now.difference(start).inDays);

  static String? _orNull(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  static List<T> _newestFirst<T>(List<T> log, DateTime Function(T) at) =>
      List.unmodifiable([...log]..sort((a, b) => at(b).compareTo(at(a))));

  /// A 12d 4h 37m streak on "No Social Media" after three relapses.
  static Snapshot _seed() {
    const habitId = 'sample-habit';
    final startedAt = DateTime.now().toUtc().subtract(
      const Duration(days: 12, hours: 4, minutes: 37),
    );
    final relapses = <Relapse>[];
    void before(Duration reached, Mood mood, String note) => relapses.add(
      Relapse(
        id: 'r${relapses.length + 1}',
        habitId: habitId,
        at: relapses.isEmpty ? startedAt : relapses.last.start,
        reachedMs: reached.inMilliseconds,
        mood: mood,
        note: note,
      ),
    );
    before(
      const Duration(days: 6, hours: 3),
      Mood.tempted,
      'Late-night boredom scroll after everyone went to bed.',
    );
    before(
      const Duration(days: 9),
      Mood.crushed,
      'Rough day at work, wanted to numb out.',
    );
    before(
      const Duration(days: 18, hours: 5),
      Mood.okay,
      'Opened the app on autopilot before I noticed.',
    );
    final habit = Habit(
      id: habitId,
      name: 'No Social Media',
      why: 'Reclaim my attention and my evenings.',
      startedAt: startedAt,
      treeSeed: 29,
      bestStreakMs: relapses.last.reachedMs,
      celebratedMilestones: Milestone.within(12),
    );
    return Snapshot(habit, relapses: relapses);
  }
}
