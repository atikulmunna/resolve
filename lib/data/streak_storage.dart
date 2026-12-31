import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/snapshot.dart';

/// How a [StreakStorage.load] went. Only [empty] means "first run": saved data
/// that can't be read must never be mistaken for no data, or onboarding would
/// overwrite it.
enum LoadStatus {
  /// Nothing has ever been saved.
  empty,

  /// Everything was read.
  ok,

  /// Something was damaged, but the streak was restored from the last good copy
  /// or with the unreadable log entries left out.
  recovered,

  /// Saved data exists, but none of it could be read.
  unreadable,
}

/// [data] is null when the status is empty or unreadable.
typedef LoadResult = ({LoadStatus status, Snapshot? data});

/// Local, offline-only persistence (FR-7). No data leaves the device (FR-7.2).
/// The live timer is reconstructed from the stored UTC `startedAt`, so it is
/// correct after force-quit or reboot (NFR-3).
///
/// The habit and its logs are saved as one JSON document in one write, so
/// a kill mid-save can't leave a reset timer without its logged relapse (NFR-6).
/// The previous good document is kept as a fallback, and anything unreadable is
/// set aside in [_kDamaged] before new data is written.
class StreakStorage {
  StreakStorage(this._prefs);

  final SharedPreferences _prefs;

  static const _kState = 'resolve.state.v2';
  static const _kPrevious = 'resolve.state.v2.previous';
  static const _kDamaged = 'resolve.state.damaged';

  // Written by 1.0.0 as two separate values.
  static const _kLegacyHabit = 'resolve.habit.v1';
  static const _kLegacyRelapses = 'resolve.relapses.v1';

  /// The last document known to be readable; becomes the fallback copy on the
  /// next save.
  String? _lastGood;

  /// Saves run one at a time, in order.
  Future<void> _queue = Future.value();

  static Future<StreakStorage> open() async =>
      StreakStorage(await SharedPreferences.getInstance());

  LoadResult load() {
    final candidates = <String>[
      ?_readString(_kState),
      ?_readString(_kPrevious),
      ?_legacyDocument(),
    ];
    if (candidates.isEmpty) {
      return (status: LoadStatus.empty, data: null);
    }

    for (var i = 0; i < candidates.length; i++) {
      final parsed = _parse(candidates[i]);
      if (parsed == null) continue;
      final intact = i == 0 && parsed.skipped == 0;
      if (intact) {
        _lastGood = candidates[i];
      } else {
        _setAside(candidates.first);
      }
      return (
        status: intact ? LoadStatus.ok : LoadStatus.recovered,
        data: parsed.data,
      );
    }

    _setAside(candidates.first);
    return (status: LoadStatus.unreadable, data: null);
  }

  /// The unreadable document that was set aside, if any, so it can be exported.
  String? get damagedDocument => _readString(_kDamaged);

  /// Persist the full state. Called after every mutation.
  Future<void> save(Snapshot data) {
    final document = jsonEncode(data);
    return _queue = _queue.then((_) => _write(document)).catchError((_) {});
  }

  Future<void> _write(String document) async {
    if (document == _readString(_kState)) return;
    final previous = _lastGood;
    if (previous != null && previous != document) {
      await _prefs.setString(_kPrevious, previous);
    }
    if (!await _prefs.setString(_kState, document)) return;
    _lastGood = document;

    // Only drop the 1.0.0 values once the new document is safely written.
    if (_prefs.containsKey(_kLegacyHabit)) await _prefs.remove(_kLegacyHabit);
    if (_prefs.containsKey(_kLegacyRelapses)) {
      await _prefs.remove(_kLegacyRelapses);
    }
  }

  void _setAside(String document) {
    _queue = _queue
        .then((_) => _prefs.setString(_kDamaged, document))
        .then<void>((_) {})
        .catchError((_) {});
  }

  /// 1.0.0 data in the current shape. Entries that aren't valid JSON are passed
  /// through as plain strings, so they count as skipped instead of vanishing.
  String? _legacyDocument() {
    final habit = _readString(_kLegacyHabit);
    if (habit == null) return null;
    List<String> relapses;
    try {
      relapses = _prefs.getStringList(_kLegacyRelapses) ?? const [];
    } catch (_) {
      // Not a list any more. Keep whatever is there as one damaged entry.
      relapses = ['${_prefs.get(_kLegacyRelapses)}'];
    }
    return jsonEncode({
      'habit': _decodeOrRaw(habit),
      'relapses': [for (final r in relapses) _decodeOrRaw(r)],
    });
  }

  String? _readString(String key) {
    try {
      return _prefs.getString(key);
    } catch (_) {
      return null; // stored under another type
    }
  }

  static Object? _decodeOrRaw(String raw) {
    try {
      return jsonDecode(raw);
    } catch (_) {
      return raw;
    }
  }

  /// Null when the habit itself can't be read. A damaged log entry is skipped
  /// and counted, so one bad entry can't take the streak with it.
  static ({Snapshot data, int skipped})? _parse(String document) {
    try {
      var skipped = 0;
      final data = Snapshot.fromJson(
        jsonDecode(document) as Map<String, dynamic>,
        onDamaged: () => skipped++,
      );
      return (data: data, skipped: skipped);
    } catch (_) {
      return null;
    }
  }
}
