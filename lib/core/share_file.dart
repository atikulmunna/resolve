import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Open the system share sheet with one file, [name]d as the receiver sees it.
Future<void> shareFile({
  required String name,
  required Uint8List bytes,
  required String mimeType,
  String? subject,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name');
  try {
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType)],
        subject: subject,
      ),
    );
  } finally {
    // The plugin hands out its own copy and replaces that one next time.
    if (file.existsSync()) file.deleteSync();
  }
}
