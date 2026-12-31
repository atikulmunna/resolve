import 'package:material_ui/material_ui.dart';

import 'data/habit_store.dart';
import 'data/streak_storage.dart';
import 'features/home/home_screen.dart';
import 'features/onboarding/onboarding_flow.dart';
import 'features/recovery/recovery_screen.dart';
import 'theme/app_theme.dart';

/// Navigator for the whole app, so out-of-tree events (the home-screen widget's
/// PANIC deep link) can push routes without a BuildContext.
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

  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Resolve',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey,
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
