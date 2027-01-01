import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../data/habit_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../../widgets/mark_page.dart';
import '../../widgets/toast.dart';
import 'letter_seal.dart';

/// Write a letter to yourself and seal it (FR-11). A sealed letter is never
/// shown here, only in craving mode.
class LetterScreen extends StatefulWidget {
  const LetterScreen({super.key, required this.store});

  final HabitStore store;

  @override
  State<LetterScreen> createState() => _LetterScreenState();
}

class _LetterScreenState extends State<LetterScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _text = TextEditingController(
    text: widget.store.letterDraft,
  );
  final FocusNode _focus = FocusNode();

  late bool _writing =
      widget.store.letter == null || widget.store.letterDraft != null;
  bool _justSealed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Android may close an app in the background. The letter should survive it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) _keepDraft();
  }

  void _keepDraft() {
    if (_writing) widget.store.keepLetterDraft(_text.text);
  }

  void _seal() {
    FocusManager.instance.primaryFocus?.unfocus();
    widget.store.sealLetter(_text.text);
    setState(() {
      _writing = false;
      _justSealed = true;
    });
  }

  void _remove() {
    final store = widget.store;
    final before = store.snapshot;
    final messenger = ScaffoldMessenger.of(context);
    store.removeLetter();
    Navigator.of(context).pop();
    showToast(
      messenger,
      'Letter removed.',
      onUndo: () => store.restore(before),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _keepDraft();
      },
      child: Scaffold(
        backgroundColor: AppColors.black,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            child: _writing ? _writingPage() : _sealedPage(),
          ),
        ),
      ),
    );
  }

  Widget _back() => BackArrow(onTap: () => Navigator.of(context).pop());

  Widget _writingPage() {
    final style = AppType.groteskStyle(size: 19, height: 1.55);
    return Column(
      key: const ValueKey('writing'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _back(),
        Expanded(
          // The whole page is the letter: a tap anywhere starts writing.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _focus.requestFocus,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'A letter to yourself',
                    style: AppType.groteskStyle(
                      size: 32,
                      weight: 500,
                      letterSpacing: -.6,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _quiet(
                    widget.store.letter == null
                        ? 'Write it while you feel strong. Once sealed, it opens '
                              'only during a craving.'
                        : 'Your sealed letter stays until you seal this one.',
                  ),
                  const SizedBox(height: 28),
                  Semantics(
                    label: 'Your letter',
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      minLines: 4,
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                      cursorColor: AppColors.emerald400,
                      style: style,
                      decoration: InputDecoration.collapsed(
                        hintText: 'What do you need to hear when it gets hard?',
                        hintStyle: style.copyWith(
                          color: const Color(0x80FFFFFF),
                        ),
                        hintMaxLines: 4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: ValueListenableBuilder(
            valueListenable: _text,
            builder: (context, value, _) => PrimaryButton(
              label: 'Seal it',
              onTap: value.text.trim().isEmpty ? null : _seal,
            ),
          ),
        ),
      ],
    );
  }

  Widget _sealedPage() {
    final letter = widget.store.letter;
    return MarkPage(
      key: const ValueKey('sealed'),
      leading: _back(),
      mark: SealedLetter(
        seed: widget.store.habit.treeSeed,
        pressIn: _justSealed,
      ),
      words: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _justSealed ? 'Sealed' : 'Your letter is sealed',
            style: AppType.groteskStyle(
              size: 32,
              weight: 500,
              letterSpacing: -.6,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 14),
          _quiet(
            _justSealed || letter == null
                ? 'It opens only during a craving, when you need it most.'
                : 'You wrote it on ${Fmt.date(letter.sealedAt.toLocal())}. It '
                      'opens only during a craving.',
          ),
        ],
      ),
      actions: _justSealed
          ? PrimaryButton(
              label: 'Done',
              onTap: () => Navigator.of(context).pop(),
            )
          : Column(
              children: [
                PrimaryButton(
                  label: 'Write a new one',
                  onTap: () => setState(() => _writing = true),
                ),
                const SizedBox(height: 4),
                SecondaryButton(label: 'Remove it', onTap: _remove),
              ],
            ),
    );
  }

  static Widget _quiet(String text) => Text(
    text,
    style: AppType.groteskStyle(
      size: 17,
      color: const Color(0xB3FFFFFF),
      height: 1.5,
    ),
  );
}
