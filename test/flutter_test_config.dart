import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lay tests out with the app's real fonts. The default test font draws every
/// glyph as a wide square, which reports overflows no phone would show.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (family, asset) in [
    ('Oswald', 'assets/fonts/Oswald.ttf'),
    ('SpaceGrotesk', 'assets/fonts/SpaceGrotesk.ttf'),
  ]) {
    await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
  }
  await testMain();
}
