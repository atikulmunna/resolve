import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'phone.dart';

/// The app lock. Off until the user wants it, and opened with whatever opens
/// the phone, so there is no extra password to forget.
///
/// It belongs to this phone: it isn't part of a backup file.
class AppLock extends ChangeNotifier {
  AppLock._();

  static AppLock _instance = AppLock._();
  static AppLock get instance => _instance;

  /// Tests each need their own.
  @visibleForTesting
  static void reset() => _instance = AppLock._();

  static const String _key = 'resolve.lock';

  /// How long the app may be out of sight without locking: long enough to pick
  /// a file or to answer a message.
  static const Duration grace = Duration(minutes: 1);

  bool _on = false;
  bool _locked = false;
  DateTime? _leftAt;

  bool get isOn => _on;

  /// While this is true, nothing private may be on screen.
  bool get isLocked => _locked;

  /// Call before the first frame.
  Future<void> load() async {
    _on = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
    _locked = _on;
    if (_on) Phone.hideInRecents(true);
  }

  /// Returns false when the user couldn't be confirmed.
  Future<bool> turnOn() async {
    if (!await Phone.unlock()) return false;
    await _set(true);
    return true;
  }

  Future<void> turnOff() => _set(false);

  Future<void> _set(bool on) async {
    _on = on;
    _leftAt = null;
    Phone.hideInRecents(on);
    await (await SharedPreferences.getInstance()).setBool(_key, on);
  }

  Future<void> unlock() async {
    if (!_locked || !await Phone.unlock()) return;
    _locked = false;
    // Android 10 and older ask on a page of their own, which can take a while.
    _leftAt = null;
    notifyListeners();
  }

  /// The app went out of sight, [at] some other time only in tests.
  void left([DateTime? at]) => _leftAt = at ?? DateTime.now();

  /// The app is back.
  void cameBack() {
    final leftAt = _leftAt;
    _leftAt = null;
    if (!_on || _locked || leftAt == null) return;
    final away = DateTime.now().difference(leftAt);
    // Negative when the clock was set back in the meantime.
    if (away < grace && !away.isNegative) return;
    _locked = true;
    notifyListeners();
  }

  /// Done when the app is open, for what goes on after another app was used.
  Future<void> whenOpen() {
    if (!_locked) return Future.value();
    final open = Completer<void>();
    void check() {
      if (_locked) return;
      removeListener(check);
      open.complete();
    }

    addListener(check);
    return open.future;
  }
}
