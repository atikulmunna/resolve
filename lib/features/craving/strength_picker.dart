import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/craving.dart';
import '../../theme/app_typography.dart';
import '../home/rings/tree_painter.dart';

/// Five lights, from faint to overwhelming: the light this craving becomes on
/// the tree. Tapping the chosen one again clears it.
class StrengthPicker extends StatelessWidget {
  const StrengthPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int? value;
  final ValueChanged<int?> onChanged;

  static const _words = ['Faint', 'Mild', 'Strong', 'Intense', 'Overwhelming'];

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var n = 1; n <= Craving.strongest; n++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: n == value,
                  label: '$n of ${Craving.strongest}, ${_words[n - 1]}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(n == value ? null : n);
                    },
                    child: SizedBox(
                      height: 64,
                      child: CustomPaint(
                        painter: _LightPainter(n, lit: n == value),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              if (value == null) ...[
                Text(_words.first, style: _style),
                const Spacer(),
                Text(_words.last, style: _style),
              ] else
                Expanded(
                  child: Text(
                    _words[value - 1],
                    textAlign: TextAlign.center,
                    style: _style.copyWith(color: const Color(0xE6FFFFFF)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static final _style = AppType.groteskStyle(
    size: 15,
    color: const Color(0x99FFFFFF),
  );
}

class _LightPainter extends CustomPainter {
  const _LightPainter(this.strength, {required this.lit});

  final int strength;
  final bool lit;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(4.4); // the lights are tiny on the tree
    if (lit) {
      TreeArt.paintLight(canvas, Offset.zero, strength);
      return;
    }
    canvas.drawCircle(
      Offset.zero,
      TreeArt.lightSize(strength),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .36
        ..color = const Color(0x80FFFFFF),
    );
  }

  @override
  bool shouldRepaint(_LightPainter old) =>
      old.strength != strength || old.lit != lit;
}
