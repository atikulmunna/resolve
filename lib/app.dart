import 'package:material_ui/material_ui.dart';

import 'core/app_lock.dart';
import 'data/habit_store.dart';
import 'data/streak_storage.dart';
import 'features/home/home_screen.dart';
import 'features/lock/lock_screen.dart';
import 'features/onboarding/onboarding_flow.dart';
import 'features/recovery/recovery_screen.dart';
import 'theme/app_theme.dart';

/// Navigator for the whole app, so out-of-tree events (the home-screen widget's
/// "Breathe" link) can push routes without a BuildContext.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// Root of the Resolve app. Offline-first, no backend, single dark theme.
/// The [store] is loaded from persistence in `main` before first paint.
class ResolveApp extends StatefulWidget {
  const ResolveApp({super.key, required this.store});

  final HabitStore store;

  @override
  State<ResolveApp> createState() => _ResolveAppState();
}

class _ResolveAppState extends State<ResolveApp> {
  /// Set once the user chooses to move on from unreadable data.
  bool _startFresh = false;

  final AppLock _lock = AppLock.instance;

  /// Nothing behind the lock is built before it was open once.
  late bool _opened = !_lock.isLocked;

  final _messages = GlobalKey<ScaffoldMessengerState>();

  /// The lock in front of whatever was open when it closed.
  Route<void>? _closed;

  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onHide: _lock.left,
    onShow: _lock.cameBack,
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
    _lock.addListener(_onLock);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _lock.removeListener(_onLock);
    widget.store.dispose();
    super.dispose();
  }

  void _onLock() {
    final navigator = rootNavigatorKey.currentState;
    if (!_lock.isLocked) {
      if (_closed case final route? when route.isActive) {
        route.isCurrent ? navigator?.pop() : navigator?.removeRoute(route);
      }
      _closed = null;
      setState(() => _opened = true);
    } else if (_opened && _closed == null) {
      // A message would stay readable on top, with its Undo.
      _messages.currentState
        ?..clearSnackBars()
        ..removeCurrentSnackBar();
      // At once: not one frame of what is behind it.
      navigator?.push(
        _closed = PageRouteBuilder(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: const Duration(milliseconds: 300),
          pageBuilder: (_, _, _) => LockScreen(store: widget.store),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Resolve',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey,
      scaffoldMessengerKey: _messages,
      theme: AppTheme.dark,
      // First run shows the welcome flow; once a habit exists (created during
      // onboarding, or loaded from storage), the timer's Home is revealed.
      home: AnimatedBuilder(
        animation: widget.store,
        builder: (context, _) {
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 600),
            switchInCurve: Curves.easeOut,
            child: _screen(),
          );
        },
      ),
    );
  }

  Widget _screen() {
    final store = widget.store;
    if (!_opened) return LockScreen(key: const ValueKey('lock'), store: store);
    if (store.isConfigured) {
      return HomeScreen(key: const ValueKey('home'), store: store);
    }
    if (store.loadStatus == LoadStatus.unreadable && !_startFresh) {
      return RecoveryScreen(
        key: const ValueKey('recovery'),
        store: store,
        onStartFresh: () => setState(() => _startFresh = true),
      );
    }
    return OnboardingFlow(key: const ValueKey('onboarding'), store: store);
  }
}
