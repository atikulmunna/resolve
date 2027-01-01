import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// The one main action on a screen. Faded and inert when [onTap] is null.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.emerald400,
        foregroundColor: AppColors.onEmerald,
        disabledBackgroundColor: AppColors.quiet,
        disabledForegroundColor: const Color(0x80FFFFFF),
        minimumSize: const Size.fromHeight(60),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: const StadiumBorder(),
        textStyle: AppType.groteskStyle(size: 18, weight: 600),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// A quiet action under a [PrimaryButton].
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xB3FFFFFF),
        minimumSize: const Size.fromHeight(50),
        textStyle: AppType.groteskStyle(size: 16, weight: 500),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// One option among a few.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = AppColors.emerald300,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? color.withValues(alpha: .14) : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? color : const Color(0x2EFFFFFF)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 10),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  style: AppType.groteskStyle(
                    size: 16,
                    weight: 500,
                    color: selected ? color : const Color(0xCCFFFFFF),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a field or a row of choices is for.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: AppType.groteskStyle(
        size: 16,
        weight: 500,
        color: const Color(0xB3FFFFFF),
      ),
    ),
  );
}

class FormTextField extends StatelessWidget {
  const FormTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.label,
    this.lines = 1,
  });

  final TextEditingController controller;
  final String hint;

  /// Read out by screen readers when no [FieldLabel] sits above.
  final String? label;

  /// How many lines to show before typing. One line stays one line.
  final int lines;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: color),
    );
    return Semantics(
      label: label,
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines == 1 ? 1 : 6,
        textCapitalization: TextCapitalization.sentences,
        cursorColor: AppColors.emerald400,
        style: AppType.groteskStyle(size: 17, height: 1.45),
        decoration: InputDecoration(
          hintText: hint,
          hintMaxLines: 4,
          hintStyle: AppType.groteskStyle(
            size: 17,
            color: const Color(0x80FFFFFF),
            height: 1.45,
          ),
          filled: true,
          fillColor: const Color(0x0FFFFFFF),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 15,
          ),
          enabledBorder: border(Colors.transparent),
          focusedBorder: border(AppColors.emerald400),
        ),
      ),
    );
  }
}

/// The way back out of a full screen.
class BackArrow extends StatelessWidget {
  const BackArrow({
    super.key,
    required this.onTap,
    this.icon = Icons.arrow_back,
  });

  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: IconButton(
        onPressed: onTap,
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: Icon(icon, color: const Color(0xCCFFFFFF)),
      ),
    ),
  );
}
