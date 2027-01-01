import 'dart:async';

import 'package:flutter/services.dart';

/// What only Android can do for the app. The other side is ResolveActivity.kt.
abstract final class Phone {
  static const _channel = MethodChannel('resolve/phone');

  static Future<bool> _ask(String question) async {
    try {
      return await _channel.invokeMethod<bool>(question) ?? false;
    } catch (_) {
      return false;
    }
  }

  static void _tell(String what, bool on) =>
      unawaited(_channel.invokeMethod<void>(what, on).catchError((_) {}));

  /// Keeps the screen on while there is something to follow without touching it.
  static void keepAwake(bool on) => _tell('keepAwake', on);

  /// A tap in the hand, or two quick ones. Unlike [HapticFeedback], it can also be
  /// felt by people who switched off vibration for touches.
  static void tap({bool twice = false}) => _tell('tap', twice);

  /// Whether the phone itself is protected by a PIN, a pattern or a password.
  static Future<bool> hasScreenLock() => _ask('hasScreenLock');

  /// Let Android ask for the fingerprint, face or PIN. True if it was right, or
  /// if the phone has no screen lock to ask for.
  static Future<bool> unlock() => _ask('unlock');

  /// Keeps the app's picture out of the list of recent apps.
  static void hideInRecents(bool on) => _tell('hideInRecents', on);

  /// Whether the launcher shows the discreet name and icon. Android remembers
  /// this, so the app doesn't have to.
  static Future<bool> isDiscreet() => _ask('isDiscreet');

  /// It happens as soon as the user leaves the app.
  static void setDiscreet(bool on) => _tell('setDiscreet', on);
}
