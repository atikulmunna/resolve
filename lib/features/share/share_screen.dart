import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/share_file.dart';
import '../../data/habit_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/form_parts.dart';
import '../../widgets/mark_page.dart';
import '../../widgets/toast.dart';
import 'share_picture.dart';

/// Shows the picture exactly as it will be sent, and what it gives away.
class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key, required this.store});

  final HabitStore store;

  /// Whether there is a ring to show yet.
  static bool canShare(HabitStore store) =>
      SharePicture.streak(store) != null || SharePicture.whole(store) != null;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  late final SharePicture? _streak = SharePicture.streak(widget.store);
  late final SharePicture? _whole = SharePicture.whole(widget.store);

  /// Starts with the one that gives away least.
  late SharePicture _picture = (_streak ?? _whole)!;
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final image = await _picture.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await shareFile(
        name: 'rings.png',
        bytes: data!.buffer.asUint8List(),
        mimeType: 'image/png',
      );
    } catch (_) {
      if (mounted) {
        showToast(ScaffoldMessenger.of(context), "Couldn't share the picture.");
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  /// What someone else can read from it.
  String get _shows {
    if (_whole == null) return '';
    if (_picture == _streak) return 'Without relapses or cravings. ';
    final store = widget.store;
    final parts = [
      if (store.relapses.isNotEmpty) 'your relapses',
      if (store.cravings.isNotEmpty) 'the cravings you beat',
    ];
    return 'Also shows ${parts.join(' and ')}. ';
  }

  @override
  Widget build(BuildContext context) {
    final picture = _picture;
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: MarkPage(
          leading: BackArrow(onTap: () => Navigator.of(context).pop()),
          mark: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: Center(
              child: AspectRatio(
                aspectRatio: SharePicture.page.aspectRatio,
                child: Semantics(
                  image: true,
                  label:
                      'The picture: your rings, and ${picture.big} '
                      '${picture.unit} ${picture.under}.',
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0x24FFFFFF)),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: picture,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          words: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_streak != null && _whole != null) ...[
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (label, choice) in [
                      ('This streak', _streak),
                      ('Whole tree', _whole),
                    ])
                      ChoicePill(
                        label: label,
                        selected: picture == choice,
                        onTap: () => setState(() => _picture = choice),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              Text(
                "${_shows}Your habit's name isn't on it.",
                style: AppType.groteskStyle(
                  size: 16,
                  color: const Color(0xB3FFFFFF),
                  height: 1.5,
                ),
              ),
            ],
          ),
          actions: PrimaryButton(
            label: 'Share picture',
            onTap: _busy ? null : _share,
          ),
        ),
      ),
    );
  }
}
