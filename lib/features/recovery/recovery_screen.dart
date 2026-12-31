import 'package:material_ui/material_ui.dart';

import '../../data/backup.dart';
import '../../data/habit_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/overlay_scaffold.dart';
import '../onboarding/onboarding_flow.dart' show PrimaryButton;

/// Shown instead of onboarding when saved data exists but can't be read, so a
/// damaged file is never mistaken for a first run.
class RecoveryScreen extends StatelessWidget {
  const RecoveryScreen({
    super.key,
    required this.store,
    required this.onStartFresh,
  });

  final HabitStore store;
  final VoidCallback onStartFresh;

  Future<void> _import(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = await Backup.pickAndDecode();
      if (data != null) store.restore(data.habit, data.relapses);
    } on FormatException catch (e) {
      _toast(messenger, e.message);
    } catch (_) {
      _toast(messenger, "Couldn't read that file.");
    }
  }

  Future<void> _saveCopy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final document = store.damagedDocument;
    try {
      if (document == null) throw StateError('nothing set aside');
      await Backup.shareDamaged(document);
    } catch (_) {
      _toast(messenger, "Couldn't save a copy.");
    }
  }

  void _toast(ScaffoldMessengerState messenger, String message) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF0C1512),
          content: Text(message, style: AppType.groteskStyle(size: 13)),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return OverlayScaffold(
      title: 'YOUR DATA',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
        children: [
          Text(
            "We couldn't read\nyour saved streak.",
            style: AppType.groteskStyle(
              size: 26,
              weight: 700,
              letterSpacing: -0.5,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Nothing has been deleted. The saved file is still on this phone, '
            'but part of it is damaged. If you have a backup, restore it to '
            'carry on where you were.',
            style: AppType.groteskStyle(
              size: 15,
              color: Colors.white.withValues(alpha: 0.62),
              height: 1.6,
            ),
          ),
        ],
      ),
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
        child: Column(
          children: [
            PrimaryButton(
              label: 'RESTORE A BACKUP',
              onTap: () => _import(context),
            ),
            const SizedBox(height: 6),
            _secondary('Save a copy of the damaged file', () => _saveCopy(context)),
            _secondary('Start fresh', onStartFresh),
          ],
        ),
      ),
    );
  }

  Widget _secondary(String label, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        child: Text(
          label,
          style: AppType.groteskStyle(size: 14, color: AppColors.textMute),
        ),
      );
}
