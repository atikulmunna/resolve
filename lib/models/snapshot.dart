import 'craving.dart';
import 'habit.dart';
import 'relapse.dart';

/// Everything Resolve knows, as one unit: what is saved, backed up, restored
/// and undone. Both logs are newest first.
class Snapshot {
  const Snapshot(
    this.habit, {
    this.relapses = const [],
    this.cravings = const [],
  });

  final Habit habit;
  final List<Relapse> relapses;
  final List<Craving> cravings;

  Map<String, dynamic> toJson() => {
    'habit': habit.toJson(),
    'relapses': [for (final r in relapses) r.toJson()],
    'cravings': [for (final c in cravings) c.toJson()],
  };

  /// Throws when something can't be read. With [onDamaged], only a damaged
  /// habit does: a damaged log entry is reported and left out.
  factory Snapshot.fromJson(
    Map<String, dynamic> json, {
    void Function()? onDamaged,
  }) {
    List<T> log<T>(String key, T Function(Map<String, dynamic>) read) {
      final entries = <T>[];
      for (final entry in json[key] as List? ?? const []) {
        try {
          entries.add(read(entry as Map<String, dynamic>));
        } catch (_) {
          if (onDamaged == null) rethrow;
          onDamaged();
        }
      }
      return entries;
    }

    return Snapshot(
      Habit.fromJson(json['habit'] as Map<String, dynamic>),
      relapses: log('relapses', Relapse.fromJson),
      // Not there before 2.0.
      cravings: log('cravings', Craving.fromJson),
    );
  }
}
