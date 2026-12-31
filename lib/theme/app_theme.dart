import 'package:material_ui/material_ui.dart';
import 'app_colors.dart';
import 'app_typography.dart';

/// The single dark theme. AMOLED-black scaffold, emerald seed.
abstract final class AppTheme {
  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.black,
      colorScheme: base.colorScheme.copyWith(
        brightness: Brightness.dark,
        primary: AppColors.emerald400,
        onPrimary: AppColors.onEmerald,
        // The next five are the calendar and the clock.
        primaryContainer: AppColors.quiet,
        onPrimaryContainer: AppColors.emerald300,
        tertiaryContainer: AppColors.quiet,
        onTertiaryContainer: AppColors.emerald300,
        surfaceContainerHigh: AppColors.sheet,
        surfaceContainerHighest: AppColors.toast,
        secondary: AppColors.emerald300,
        surface: AppColors.black,
        onSurface: AppColors.textHi,
        onSurfaceVariant: const Color(0xB3FFFFFF),
        outline: const Color(0x40FFFFFF),
        outlineVariant: const Color(0x1FFFFFFF),
        error: AppColors.coral,
      ),
      canvasColor: AppColors.black,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      textTheme: base.textTheme.apply(
        fontFamily: AppType.grotesk,
        bodyColor: AppColors.textHi,
        displayColor: AppColors.textHi,
      ),
    );
  }
}
