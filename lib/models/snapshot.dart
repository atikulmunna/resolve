import 'craving.dart';
import 'habit.dart';
import 'letter.dart';
import 'relapse.dart';

/// Everything Resolve knows, as one unit: what is saved, backed up, restored
/// and undone. Both logs are newest first.
class Snapshot {
  const Snapshot(
    this.habit, {
    this.relapses = const [],
    this.cravings = const [],
    this.letter,
    this.letterDraft,
  });

  final Habit habit;
  final List<Relapse> relapses;
  final List<Craving> cravings;
  final Letter? letter;

  /// A letter that isn't sealed yet.
  final String? letterDraft;

  Map<String, dynamic> toJson() => {
    'habit': habit.toJson(),
    'relapses': [for (final r in relapses) r.toJson()],
    'cravings': [for (final c in cravings) c.toJson()],
    'letter': letter?.toJson(),
    'letterDraft': letterDraft,
  };

  /// Throws when something can't be read. With [onDamaged], only a damaged
  /// habit does: anything else that is damaged is reported and left out.
  factory Snapshot.fromJson(
    Map<String, dynamic> json, {
    void Function()? onDamaged,
  }) {
    T? part<T>(Object? saved, T Function(Map<String, dynamic>) read) {
      if (saved == null) return null;
      try {
        return read(saved as Map<String, dynamic>);
      } catch (_) {
        if (onDamaged == null) rethrow;
        onDamaged();
        return null;
      }
    }

    List<T> log<T>(String key, T Function(Map<String, dynamic>) read) => [
      for (final entry in json[key] as List? ?? const [])
        // An empty entry is damage too.
        ?part(entry ?? const <String, dynamic>{}, read),
    ];

    final draft = json['letterDraft'];
    return Snapshot(
      Habit.fromJson(json['habit'] as Map<String, dynamic>),
      relapses: log('relapses', Relapse.fromJson),
      // 1.0 had no cravings, and 1.0.5 no letter.
      cravings: log('cravings', Craving.fromJson),
      letter: part(json['letter'], Letter.fromJson),
      letterDraft: draft is String ? draft : null,
    );
  }
}
