import 'dart:async';

import 'package:flutter/services.dart';

/// Keeps the screen on while there is something to follow without touching it.
abstract final class KeepAwake {
  static const _channel = MethodChannel('resolve/screen');

  static void set(bool on) => unawaited(
    _channel.invokeMethod<void>('keepAwake', on).catchError((_) {}),
  );
}
