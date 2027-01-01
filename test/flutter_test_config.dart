import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lay tests out with the app's real fonts. The default test font draws every
/// glyph as a wide square, which reports overflows no phone would show.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final font = rootBundle.load('assets/fonts/SpaceGrotesk.ttf');
  await (FontLoader('SpaceGrotesk')..addFont(font)).load();
  // Android's side of the app says no to everything, unless a test says
  // otherwise. Without any answer, widget tests would wait forever.
  setUp(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('resolve/phone'),
          (_) async => null,
        ),
  );
  await testMain();
}
