import 'package:material_ui/material_ui.dart';

/// Text that follows the shared [clock] but only rebuilds when the string
/// actually changes, instead of on every frame.
class LiveText extends StatefulWidget {
  const LiveText({
    super.key,
    required this.clock,
    required this.text,
    this.style,
    this.textAlign,
  });

  final Listenable clock;
  final String Function() text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  State<LiveText> createState() => _LiveTextState();
}

class _LiveTextState extends State<LiveText> {
  late String _shown = widget.text();

  @override
  void initState() {
    super.initState();
    widget.clock.addListener(_tick);
  }

  @override
  void didUpdateWidget(LiveText old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock) {
      old.clock.removeListener(_tick);
      widget.clock.addListener(_tick);
    }
    _shown = widget.text();
  }

  @override
  void dispose() {
    widget.clock.removeListener(_tick);
    super.dispose();
  }

  void _tick() {
    final next = widget.text();
    if (next != _shown) setState(() => _shown = next);
  }

  @override
  Widget build(BuildContext context) =>
      Text(_shown, style: widget.style, textAlign: widget.textAlign);
}
