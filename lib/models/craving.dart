/// What set a craving off.
enum Trigger {
  bored('Bored'),
  stressed('Stressed'),
  tired('Tired'),
  lonely('Lonely'),
  angry('Angry'),
  people('With people'),
  reminder('Saw a reminder'),
  habit('Out of habit');

  const Trigger(this.label);

  final String label;

  /// Null for one this version doesn't know.
  static Trigger? fromKey(String? key) =>
      Trigger.values.where((t) => t.name == key).firstOrNull;
}

/// A craving that was beaten. One that wasn't is a relapse.
class Craving {
  const Craving({
    required this.id,
    required this.habitId,
    required this.at,
    required this.lastedMs,
    this.strength,
    this.trigger,
  });

  /// [strength] runs from 1 to this.
  static const int strongest = 5;

  final String id;
  final String habitId;

  /// When it began (UTC).
  final DateTime at;
  final int lastedMs;

  /// Null when it wasn't rated.
  final int? strength;
  final Trigger? trigger;

  Craving describedAs({int? strength, Trigger? trigger}) => Craving(
    id: id,
    habitId: habitId,
    at: at,
    lastedMs: lastedMs,
    strength: strength,
    trigger: trigger,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'habitId': habitId,
    'at': at.toUtc().toIso8601String(),
    'lastedMs': lastedMs,
    'strength': strength,
    'trigger': trigger?.name,
  };

  factory Craving.fromJson(Map<String, dynamic> json) => Craving(
    id: json['id'] as String,
    habitId: json['habitId'] as String,
    at: DateTime.parse(json['at'] as String).toUtc(),
    lastedMs: json['lastedMs'] as int? ?? 0,
    strength: (json['strength'] as int?)?.clamp(1, strongest),
    trigger: Trigger.fromKey(json['trigger'] as String?),
  );
}
