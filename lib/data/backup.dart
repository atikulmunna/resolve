import 'dart:convert';

import 'package:file_picker/file_picker.dart';

import '../core/share_file.dart';
import '../models/snapshot.dart';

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
  static String encode(Snapshot data) {
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'resolve',
      'version': version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      ...data.toJson(),
    });
  }

  /// Parse a backup document. Throws [FormatException] on anything that isn't a
  /// recognizable Resolve backup, so the UI can show a clean error.
  static Snapshot decode(String raw) {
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
    return Snapshot.fromJson(parsed);
  }

  /// Write the backup to a temp file and open the system share sheet.
  static Future<void> share(Snapshot data) =>
      _shareFile('resolve-backup', 'Resolve backup', encode(data));

  /// Share saved data that couldn't be read, exactly as it was stored.
  static Future<void> shareDamaged(String document) =>
      _shareFile('resolve-damaged', 'Resolve damaged data', document);

  static Future<void> _shareFile(String name, String subject, String content) {
    final stamp = DateTime.now().toIso8601String().split('T').first; // yyyy-MM-dd
    return shareFile(
      name: '$name-$stamp.json',
      bytes: utf8.encode(content),
      mimeType: 'application/json',
      subject: subject,
    );
  }

  /// Prompt the user to pick a backup file and decode it. Returns null if the
  /// picker was cancelled; throws [FormatException] on an unreadable file.
  static Future<Snapshot?> pickAndDecode() async {
    // FileType.any (not custom/json): Android's document picker is unreliable
    // filtering on a .json extension, so we validate the content ourselves.
    final picked = await FilePicker.pickFile();
    if (picked == null) return null;
    // Pictures and the like aren't text. Let [decode] explain that.
    return decode(
      utf8.decode(await picked.readAsBytes(), allowMalformed: true),
    );
  }
}
