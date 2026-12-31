import 'package:material_ui/material_ui.dart';

import '../../data/backup.dart';
import '../../data/habit_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../../widgets/toast.dart';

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
      showToast(messenger, e.message);
    } catch (_) {
      showToast(messenger, "Couldn't read that file.");
    }
  }

  Future<void> _saveCopy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final document = store.damagedDocument;
    try {
      if (document == null) throw StateError('nothing set aside');
      await Backup.shareDamaged(document);
    } catch (_) {
      showToast(messenger, "Couldn't save a copy.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 56, 24, 20),
                children: [
                  Text(
                    "We couldn't read your saved streak",
                    style: AppType.groteskStyle(
                      size: 32,
                      weight: 500,
                      letterSpacing: -.6,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Nothing has been deleted. The saved file is still on this '
                    'phone, but part of it is damaged. If you have a backup, '
                    'restore it to carry on where you were.',
                    style: AppType.groteskStyle(
                      size: 17,
                      color: const Color(0xB3FFFFFF),
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
              child: Column(
                children: [
                  PrimaryButton(
                    label: 'Restore a backup',
                    onTap: () => _import(context),
                  ),
                  const SizedBox(height: 4),
                  SecondaryButton(
                    label: 'Save a copy of the damaged file',
                    onTap: () => _saveCopy(context),
                  ),
                  SecondaryButton(label: 'Start fresh', onTap: onStartFresh),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
