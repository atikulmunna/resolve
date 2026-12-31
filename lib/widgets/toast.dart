import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// A short message at the bottom of the screen. With [onUndo] it stays longer
/// and offers a way back.
void showToast(
  ScaffoldMessengerState messenger,
  String message, {
  VoidCallback? onUndo,
}) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        backgroundColor: AppColors.toast,
        duration: Duration(seconds: onUndo == null ? 4 : 10),
        persist: false,
        content: Text(message, style: AppType.groteskStyle(size: 15)),
        action: onUndo == null
            ? null
            : SnackBarAction(
                label: 'Undo',
                textColor: AppColors.emerald400,
                onPressed: onUndo,
              ),
      ),
    );
}
