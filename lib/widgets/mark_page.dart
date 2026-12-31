import 'package:material_ui/material_ui.dart';

/// A picture, a few words and what to do next. Laid out like Home.
class MarkPage extends StatelessWidget {
  const MarkPage({
    super.key,
    this.leading,
    required this.mark,
    required this.words,
    required this.actions,
  });

  final Widget? leading;

  /// Has to paint at any size, like a [CustomPaint] without a child.
  final Widget mark;
  final Widget words;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?leading,
        Expanded(
          // The mark takes what the words leave. With large text on a small
          // screen it stops shrinking, and this scrolls.
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 140),
                        child: mark,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                      child: words,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: actions,
        ),
      ],
    );
  }
}
