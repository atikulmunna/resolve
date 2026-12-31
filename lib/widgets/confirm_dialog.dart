import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Ask before going ahead. Returns true only when the user picks
/// [confirmLabel]; dismissing counts as cancelling. [destructive] marks
/// anything that replaces saved progress.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = true,
}) async {
  Widget action(BuildContext context, String label, Color color, bool result) =>
      TextButton(
        onPressed: () => Navigator.of(context).pop(result),
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        child: Text(
          label,
          style: AppType.groteskStyle(size: 15, weight: 600, color: color),
        ),
      );

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.sheet,
      title: Text(
        title,
        style: AppType.groteskStyle(size: 19, weight: 600, height: 1.3),
      ),
      content: Text(
        message,
        style: AppType.groteskStyle(
          size: 15,
          color: const Color(0xB3FFFFFF),
          height: 1.45,
        ),
      ),
      actions: [
        action(context, cancelLabel, const Color(0xB3FFFFFF), false),
        action(
          context,
          confirmLabel,
          destructive ? AppColors.coral : AppColors.emerald300,
          true,
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
