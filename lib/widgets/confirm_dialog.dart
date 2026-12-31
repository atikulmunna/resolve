import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Ask before anything that replaces saved progress. Returns true only when the
/// user picks [confirmLabel]; dismissing counts as cancelling.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'CANCEL',
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFF0C1512),
      title: Text(title, style: AppType.oswaldStyle(size: 16, letterSpacing: 1)),
      content: Text(
        message,
        style: AppType.groteskStyle(
          size: 13.5,
          color: AppColors.textMute,
          height: 1.45,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            cancelLabel,
            style: AppType.oswaldStyle(
              size: 12,
              letterSpacing: 1,
              color: AppColors.textMute,
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            confirmLabel,
            style: AppType.oswaldStyle(
              size: 12,
              letterSpacing: 1,
              color: AppColors.danger300,
            ),
          ),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
