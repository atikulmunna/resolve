import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/app_lock.dart';
import '../../core/clean_days.dart';
import '../../core/danger_hours.dart';
import '../../core/milestones.dart';
import '../../core/notifications.dart';
import '../../core/phone.dart';
import '../../core/streak.dart';
import '../../core/transitions.dart';
import '../../data/backup.dart';
import '../../data/habit_store.dart';
import '../../data/streak_storage.dart';
import '../../models/snapshot.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/toast.dart';
import '../craving/craving_screen.dart';
import '../create/create_screen.dart';
import '../journey/journey_screen.dart';
import '../letter/letter_screen.dart';
import '../milestone/milestone_screen.dart';
import '../relapse/relapse_sheet.dart';
import 'home_menu.dart';
import 'readout.dart';
import 'rings/tree.dart';
import 'rings/tree_view.dart';

/// Home: the Growth Rings (Design Spec §2A). The tree, the time, one line of
/// text and one button; everything else is behind the menu.
///
/// Owns the single animation clock: a repeating controller that only says
/// "draw again". Every value is read from the wall clock as
/// `now() - startedAt`, so it is right after backgrounding, force-quit or a
/// reboot. The clock stops when the app leaves the foreground.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final HabitStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  TreePick? _pick;

  /// The danger hours, while their heads-up is on.
  DangerHours? _hours;

  // After a relapse, the finished streak stays on screen until its scar opens.
  late DateTime _startedAt;
  late int _relapseCount;
  ({Streak streak, CleanDays record})? _finished;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Read now, not on first use: by then a relapse would have changed them.
    _startedAt = widget.store.habit.startedAt;
    _relapseCount = widget.store.relapseCount;
    widget.store.addListener(_onStore);
    _clock
      ..addListener(_maybeCelebrate)
      ..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _readHours();
      _greet();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.store.removeListener(_onStore);
    _clock.dispose();
    super.dispose();
  }

  void _onStore() {
    final store = widget.store;
    final habit = store.habit;
    // Only for a relapse that happened just now. One logged after the fact
    // simply redraws the tree.
    if (store.relapseCount == _relapseCount + 1 &&
        store.relapses.first.at == habit.startedAt &&
        Streak.since(habit.startedAt).elapsed < const Duration(seconds: 5)) {
      _finished = (
        streak: Streak.since(_startedAt, now: habit.startedAt),
        record: CleanDays.of(
          _startedAt,
          store.relapses.sublist(1),
          now: habit.startedAt,
        ),
      );
    }
    _startedAt = habit.startedAt;
    _relapseCount = store.relapseCount;
    setState(() {});
    _readHours();
  }

  Future<void> _readHours() async {
    final store = widget.store;
    final on =
        store.isPersisted &&
        await NotificationService.instance.isOn(Alert.dangerHours);
    if (mounted) setState(() => _hours = on ? store.dangerHours : null);
  }

  /// Show a milestone the first time the live streak is seen past it. Only the
  /// newest one: after an update or a long break, the smaller ones are old
  /// news. `markCelebrated` saves that it was shown; a relapse re-arms them.
  void _maybeCelebrate() {
    final habit = widget.store.habit;
    final m = Milestone.last(Streak.since(habit.startedAt).days);
    if (m == null || habit.celebratedMilestones.contains(m.days)) return;
    // Wait for an open menu, question or relapse sheet.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    widget.store.markCelebrated(m.days);
    showMilestone(context, widget.store, m, reached: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_clock.isAnimating) _clock.repeat();
      // Keep the heads-ups coming while the app is in use. They may also have
      // been switched off in Android's settings.
      widget.store.syncAlerts();
      _readHours();
    } else {
      _clock.stop();
      // Keep the home-screen widget current for the next time it is seen. Only
      // once: leaving and coming back pass through several states.
      if (state == AppLifecycleState.paused) widget.store.syncWidget();
    }
  }

  Future<void> _greet() async {
    if (widget.store.loadStatus == LoadStatus.recovered) {
      _toast(
        'Some saved data was damaged. Your streak was recovered, but a recent '
        'change may be missing.',
      );
      return;
    }
    // Ask about each alert once, and one at a time. Milestones wait until the
    // first ring has closed: by then the question means something, and it never
    // stands in front of the first launch. A habit set up this minute with an
    // old start date can wait as well.
    final store = widget.store;
    if (!store.isPersisted || store.isNew) return;
    final alerts = NotificationService.instance;
    if (Streak.since(store.habit.startedAt).days >= 1 &&
        await alerts.shouldOffer(Alert.milestones)) {
      await _offer(
        Alert.milestones,
        title: 'Hear about your milestones?',
        message:
            'Resolve can send one notification when you reach a milestone.',
        yes: 'Yes, tell me',
      );
      return;
    }
    final hours = store.dangerHours;
    if (hours != null && await alerts.shouldOffer(Alert.dangerHours)) {
      await _offerHours(hours);
    }
  }

  Future<void> _offerHours(DangerHours hours) => _offer(
    Alert.dangerHours,
    title: 'Want a heads-up?',
    message:
        'At least half of your hard moments come between ${hours.from} and '
        '${hours.until}. Resolve can send a silent notification shortly '
        'before. This was worked out on your phone and stays there.',
    yes: 'Yes, remind me',
  );

  Future<void> _offer(
    Alert alert, {
    required String title,
    required String message,
    required String yes,
  }) async {
    // Never in front of a celebration, or of craving mode opened from the
    // widget. There will be another time.
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final accepted = await showConfirmDialog(
      context,
      title: title,
      message: message,
      confirmLabel: yes,
      cancelLabel: 'No thanks',
      destructive: false,
    );
    await _switch(alert, accepted);
  }

  /// Switch [alert] on or off. Returns false when Android doesn't allow it.
  Future<bool> _switch(Alert alert, bool on) async {
    final alerts = NotificationService.instance;
    var allowed = true;
    if (on) {
      allowed = await alerts.turnOn(alert);
    } else {
      await alerts.turnOff(alert);
    }
    if (!allowed) {
      _toast('Allow notifications in Android settings first.');
    }
    await widget.store.syncAlerts();
    await _readHours();
    return allowed;
  }

  Future<void> _openMenu() async {
    final store = widget.store;
    final action = await showHomeMenu(
      context,
      why: store.habit.why,
      letter: store.letterDraft != null
          ? 'Draft'
          : store.letter != null
          ? 'Sealed'
          : null,
    );
    if (action == null || !mounted) return;
    // An old Undo must not reach past what happens next.
    ScaffoldMessenger.of(context).clearSnackBars();
    switch (action) {
      case HomeAction.journey:
        _push(JourneyScreen(store: widget.store));
      case HomeAction.letter:
        _push(LetterScreen(store: widget.store));
      case HomeAction.edit:
        _push(CreateScreen(store: widget.store, edit: true));
      case HomeAction.settings:
        await _openSettings();
      case HomeAction.relapse:
        await showRelapseSheet(context, widget.store);
    }
  }

  Future<void> _openSettings() async {
    final alerts = NotificationService.instance;
    final milestonesOn = await alerts.isOn(Alert.milestones);
    final hoursOn = await alerts.isOn(Alert.dangerHours);
    final discreet = await Phone.isDiscreet();
    if (!mounted) return;
    final action = await showSettingsMenu(
      context,
      milestonesOn: milestonesOn,
      dangerHoursOn: hoursOn,
      lockOn: AppLock.instance.isOn,
      discreetOn: discreet,
    );
    if (!mounted) return;
    switch (action) {
      case SettingsAction.milestones:
        if (await _switch(Alert.milestones, !milestonesOn)) {
          _toast('Milestone alerts are ${milestonesOn ? 'off' : 'on'}.');
        }
      case SettingsAction.dangerHours:
        final hours = widget.store.dangerHours;
        if (hoursOn) {
          await _switch(Alert.dangerHours, false);
          _toast('The heads-up is off.');
        } else if (hours != null) {
          await _offerHours(hours);
        } else {
          _toast('No clear pattern yet. Keep logging cravings.');
        }
      case SettingsAction.lock:
        await _switchLock();
      case SettingsAction.discreet:
        await _switchDiscreet(!discreet);
      case SettingsAction.newHabit:
        _push(CreateScreen(store: widget.store));
      case SettingsAction.saveBackup:
        await _saveBackup();
      case SettingsAction.restoreBackup:
        await _restoreBackup();
      case null:
        break;
    }
  }

  Future<void> _switchLock() async {
    final lock = AppLock.instance;
    if (lock.isOn) {
      await lock.turnOff();
      _toast('App lock is off.');
    } else if (!await Phone.hasScreenLock()) {
      _toast('Set a screen lock in Android settings first.');
    } else if (await lock.turnOn()) {
      _toast('App lock is on. Breathing stays open.');
    }
  }

  Future<void> _switchDiscreet(bool on) async {
    final confirmed = await showConfirmDialog(
      context,
      title: on ? 'Use a discreet icon?' : 'Back to the Resolve icon?',
      message: on
          ? 'Your launcher will show this app as “Rings”, with a plain icon. '
                'You may have to put it on your home screen again. '
                "Notifications and Android's settings still say Resolve."
          : 'Your launcher will show this app as “Resolve” again. You may have '
                'to put it on your home screen again.',
      confirmLabel: 'Change icon',
      destructive: false,
    );
    if (!confirmed) return;
    Phone.setDiscreet(on);
    _toast('Your launcher now calls the app ${on ? 'Rings' : 'Resolve'}.');
  }

  void _push(Widget screen) =>
      Navigator.of(context).push(SlideUpRoute(child: screen));

  Future<void> _saveBackup() async {
    try {
      await Backup.share(widget.store.snapshot);
    } catch (_) {
      _toast("Couldn't save the backup.");
    }
  }

  Future<void> _restoreBackup() async {
    final Snapshot? data;
    try {
      data = await Backup.pickAndDecode();
    } on FormatException catch (e) {
      _toast(e.message);
      return;
    } catch (_) {
      _toast("Couldn't read that file.");
      return;
    }
    if (data == null) return; // cancelled
    // Picking a file can take long enough for the app to lock.
    await AppLock.instance.whenOpen();
    if (!mounted) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Restore this backup?',
      message:
          'This replaces your current streak and everything you have logged. '
          'It cannot be undone.',
      confirmLabel: 'Restore',
    );
    if (!confirmed || !mounted) return;
    widget.store.restore(data);
    _toast('Backup restored.');
  }

  void _toast(String message) {
    if (mounted) showToast(ScaffoldMessenger.of(context), message);
  }

  Reading _read() {
    final store = widget.store;
    if (_pick case final pick?) {
      return pickReading(pick, currentAttempt: store.relapseCount);
    }
    if (_finished case final finished?) {
      return liveReading(finished.streak, () => finished.record);
    }
    final hours = _hours;
    return liveReading(
      Streak.since(store.habit.startedAt),
      store.cleanDays,
      hardUntil: hours != null && hours.contains(DateTime.now())
          ? hours.until
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final habit = store.habit;
    return Scaffold(
      backgroundColor: AppColors.black,
      // A bottom bar, so messages float above the button. One line of message
      // fits under the day count.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: _cravingButton(),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      habit.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.groteskStyle(
                        size: 18,
                        weight: 500,
                        color: const Color(0xD9FFFFFF),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _openMenu,
                    tooltip: 'Menu',
                    iconSize: 26,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(
                      Icons.more_horiz,
                      color: Color(0xCCFFFFFF),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: TreeView(
                habit: habit,
                relapses: store.relapses,
                cravings: store.cravings,
                relapsing: _finished != null,
                clock: _clock,
                onPick: (pick) => setState(() => _pick = pick),
                onScarOpened: () {
                  if (mounted) setState(() => _finished = null);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 22),
              child: SizedBox(
                width: double.infinity,
                child: Readout(clock: _clock, read: _read),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cravingButton() {
    return Material(
      color: AppColors.quiet,
      borderRadius: BorderRadius.circular(30),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showCraving(context, widget.store),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          // As tall as its text needs. Without the factor it would fill the
          // screen.
          child: Center(
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Text(
                "I'm having a craving",
                textAlign: TextAlign.center,
                style: AppType.groteskStyle(
                  size: 18,
                  weight: 600,
                  color: AppColors.emerald300,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
