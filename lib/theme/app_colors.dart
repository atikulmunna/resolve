import 'package:material_ui/material_ui.dart';

/// Design tokens - colors. Mirrors Design Spec §1.1.
/// AMOLED discipline: backgrounds are true black; color is spent only on
/// the emerald accent, scars and moods.
abstract final class AppColors {
  // Canvas
  static const Color black = Color(0xFF000000); // bg/black - AMOLED true black

  // Emerald ramp
  static const Color emerald300 = Color(0xFF6EE7B7); // ring start, highlights
  static const Color emerald400 = Color(0xFF34D399); // PRIMARY accent
  static const Color emerald500 = Color(0xFF10B981); // glow, mid gradient
  static const Color emerald600 = Color(0xFF059669); // CTA / ring end
  static const Color mintNode = Color(0xFFA7F3D0); // orbiting ring node

  // Text
  static const Color textHi = Color(0xFFEAFFF6); // primary numerals / headings

  // Danger
  // Coral-leaning red: separates from emerald on luminance, not just hue, so
  // relapse/alive stays legible under red-green colorblindness.
  static const Color danger400 = Color(0xFFFB7185); // "Crushed" / relapse value
  static const Color coral = Color(0xFFFF8A98); // relapse text on Home
  static const Color freshScar = Color(0xFFFF6B7D); // a new scar on the tree

  // Warn / neutral moods
  static const Color warn = Color(0xFFFBBF24); // "Tempted"
  static const Color neutralMood = Color(0xFF93A29B); // "Okay"

  // Surfaces
  static const Color sheet = Color(0xFF07130F); // menus and dialogs
  static const Color toast = Color(0xFF12241D); // short messages
  static const Color quiet = Color(0xFF0C2F23); // quiet emerald buttons
  static const Color onEmerald = Color(0xFF04140E); // text on emerald
}
