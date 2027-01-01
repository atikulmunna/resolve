import 'package:material_ui/material_ui.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

enum HomeAction { journey, letter, edit, settings, relapse }

enum SettingsAction {
  milestones,
  dangerHours,
  lock,
  discreet,
  newHabit,
  saveBackup,
  restoreBackup,
}

/// The (⋯) menu: the user's own reason, then where they can go.
///
/// [letter] says how far the letter is, if there is one.
Future<HomeAction?> showHomeMenu(
  BuildContext context, {
  String? why,
  String? letter,
}) {
  final reason = why?.trim() ?? '';
  return _showMenu(
    context,
    heading: reason.isEmpty ? null : '“$reason”',
    items: [
      (HomeAction.journey, 'Journey', null),
      (HomeAction.letter, 'Letter to yourself', letter),
      (HomeAction.edit, 'Edit habit', null),
      (HomeAction.settings, 'Settings', null),
      (HomeAction.relapse, 'Log a relapse', null),
    ],
    serious: HomeAction.relapse,
  );
}

Future<SettingsAction?> showSettingsMenu(
  BuildContext context, {
  required bool milestonesOn,
  required bool dangerHoursOn,
  required bool lockOn,
  required bool discreetOn,
}) {
  String state(bool on) => on ? 'On' : 'Off';
  return _showMenu(
    context,
    heading: 'Settings',
    items: [
      (SettingsAction.milestones, 'Milestone alerts', state(milestonesOn)),
      (SettingsAction.dangerHours, 'Danger hours', state(dangerHoursOn)),
      (SettingsAction.lock, 'App lock', state(lockOn)),
      (SettingsAction.discreet, 'Discreet icon', state(discreetOn)),
      (SettingsAction.saveBackup, 'Save a backup', null),
      (SettingsAction.restoreBackup, 'Restore a backup', null),
      (SettingsAction.newHabit, 'Start a new habit', null),
    ],
  );
}

Future<T?> _showMenu<T>(
  BuildContext context, {
  required String? heading,
  required List<(T, String, String?)> items,
  T? serious,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: AppColors.sheet,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (heading != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                child: Text(
                  heading,
                  style: AppType.groteskStyle(
                    size: 19,
                    weight: 500,
                    height: 1.4,
                  ),
                ),
              ),
            for (final (value, label, state) in items)
              InkWell(
                onTap: () => Navigator.of(context).pop(value),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 54),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: AppType.groteskStyle(
                            size: 17,
                            weight: 500,
                            color: value == serious
                                ? AppColors.coral
                                : const Color(0xCCFFFFFF),
                          ),
                        ),
                      ),
                      if (state != null)
                        Text(
                          state,
                          style: AppType.groteskStyle(
                            size: 16,
                            color: const Color(0x99FFFFFF),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    ),
  );
}
