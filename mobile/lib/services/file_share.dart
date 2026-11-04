import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// What happened when the system share sheet closed.
enum FileShareOutcome { shared, dismissed, unavailable }

/// Hands a generated text file to the system share sheet, where the admin
/// can save it to Files/Drive or send it to another app. Tests override
/// [fileSharerProvider] so no platform channel is needed.
class FileSharer {
  const FileSharer();

  Future<FileShareOutcome> shareText({
    required String fileName,
    required String contents,
    required String mimeType,
    String? subject,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(utf8.encode(contents), mimeType: mimeType)],
        fileNameOverrides: [fileName],
        subject: subject,
      ),
    );
    return switch (result.status) {
      ShareResultStatus.success => FileShareOutcome.shared,
      ShareResultStatus.dismissed => FileShareOutcome.dismissed,
      ShareResultStatus.unavailable => FileShareOutcome.unavailable,
    };
  }
}

final fileSharerProvider = Provider<FileSharer>((ref) => const FileSharer());
