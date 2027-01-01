/// A letter from the user to themselves. Once sealed, only craving mode shows
/// its [text].
class Letter {
  const Letter({required this.text, required this.sealedAt});

  final String text;

  /// UTC.
  final DateTime sealedAt;

  Map<String, dynamic> toJson() => {
    'text': text,
    'sealedAt': sealedAt.toUtc().toIso8601String(),
  };

  factory Letter.fromJson(Map<String, dynamic> json) => Letter(
    text: json['text'] as String,
    sealedAt: DateTime.parse(json['sealedAt'] as String).toUtc(),
  );
}
