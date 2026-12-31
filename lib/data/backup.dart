import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/habit.dart';
import '../models/relapse.dart';

/// Backup export / import (Tier-3). Resolve is offline and single-device, so a
/// lost or wiped phone means a lost streak history, emotionally brutal for
/// exactly this kind of app. This serializes the entire state to a portable
/// JSON file the user can save/share, and restores it back.
///
/// Reuses the models' existing `toJson` / `fromJson` end-to-end, so the backup
/// format tracks persistence automatically.
class Backup {
  Backup._();

  static const int version = 1;

  /// Encode the full state to a pretty JSON document.
  static String encode(Habit habit, List<Relapse> relapses) {
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'resolve',
      'version': version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'habit': habit.toJson(),
      'relapses': relapses.map((r) => r.toJson()).toList(),
    });
  }

  /// Parse a backup document. Throws [FormatException] on anything that isn't a
  /// recognizable Resolve backup, so the UI can show a clean error.
  static ({Habit habit, List<Relapse> relapses}) decode(String raw) {
    final Object? parsed;
    try {
      parsed = jsonDecode(raw);
    } catch (_) {
      throw const FormatException('That file is not valid JSON.');
    }
    if (parsed is! Map<String, dynamic> ||
        parsed['habit'] is! Map<String, dynamic>) {
      throw const FormatException('That is not a Resolve backup.');
    }
    final habit = Habit.fromJson(parsed['habit'] as Map<String, dynamic>);
    final relapses = <Relapse>[
      for (final r in (parsed['relapses'] as List? ?? []))
        Relapse.fromJson(r as Map<String, dynamic>),
    ];
    return (habit: habit, relapses: relapses);
  }

  /// Write the backup to a temp file and open the system share sheet.
  static Future<void> share(Habit habit, List<Relapse> relapses) =>
      _shareFile('resolve-backup', 'Resolve backup', encode(habit, relapses));

  /// Share saved data that couldn't be read, exactly as it was stored.
  static Future<void> shareDamaged(String document) =>
      _shareFile('resolve-damaged', 'Resolve damaged data', document);

  static Future<void> _shareFile(
    String name,
    String subject,
    String content,
  ) async {
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().toIso8601String().split('T').first; // yyyy-MM-dd
    final file = File('${dir.path}/$name-$stamp.json');
    await file.writeAsString(content);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: subject,
      ),
    );
  }

  /// Prompt the user to pick a backup file and decode it. Returns null if the
  /// picker was cancelled; throws [FormatException] on an unreadable file.
  static Future<({Habit habit, List<Relapse> relapses})?> pickAndDecode() async {
    // FileType.any (not custom/json): Android's document picker is unreliable
    // filtering on a .json extension, so we validate the content ourselves.
    final picked = await FilePicker.pickFile();
    if (picked == null) return null;
    return decode(utf8.decode(await picked.readAsBytes()));
  }
}
