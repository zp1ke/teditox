import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:teditox/src/core/services/file_service.dart';
import 'package:teditox/src/core/services/platform_channel.dart';

/// What happened when the user asked to share.
enum ShareOutcome {
  /// The system share sheet was shown.
  shared,

  /// There is no share sheet here, so the text was copied instead.
  copied,

  /// Nothing was sent and nothing was copied.
  failed,
}

/// Shares the current buffer with another app.
///
/// Android sends a cache file via `ACTION_SEND`. Other platforms copy the text
/// to the clipboard, because there is no share sheet.
class ShareService {
  /// Creates a share service.
  ShareService({required this.fileService, required this.logger});

  /// Used to locate the cache directory.
  final FileService fileService;

  /// Logger for share failures.
  final Logger logger;

  static const MethodChannel _channel = platformChannel;

  /// Prefix for the temporary files handed to the share sheet.
  static const _prefix = 'teditox_share_';

  /// Shares [text] under [fileName].
  ///
  /// Returns [ShareOutcome.failed] when nothing reached the user, so the UI
  /// never claims the text was copied when it was not.
  Future<ShareOutcome> shareText({
    required String text,
    required String fileName,
  }) async {
    if (!kIsWeb && Platform.isAndroid) {
      return await _shareViaAndroid(text, fileName);
    }
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return ShareOutcome.copied;
    } on Exception catch (e) {
      logger.e('Clipboard share failed: $e');
      return ShareOutcome.failed;
    }
  }

  Future<ShareOutcome> _shareViaAndroid(String text, String fileName) async {
    try {
      final cache = await fileService.getCacheDir();
      // Clears payloads left by earlier shares. The file staged below is NOT
      // deleted here: the chooser hands the receiving app a content URI that it
      // reads after this call returns, so removing it early would break the
      // share. Stale copies are reclaimed on the next share instead.
      await _pruneStaleFiles(cache);
      // Only the sanitized base name is used, and it is placed under a fixed
      // prefix so stale payloads can be recognised and removed.
      final safeName = fileName
          .replaceAll(RegExp('[^A-Za-z0-9._ -]'), '_')
          .replaceAll(RegExp(r'^\.+'), '_');
      final name = safeName.isEmpty ? 'document.txt' : safeName;
      final staged = File('${cache.path}/$_prefix$name');
      await staged.writeAsString(text, flush: true);
      await _channel.invokeMethod<void>('shareFile', {
        'path': staged.path,
        'text': text,
      });
      return ShareOutcome.shared;
    } on Exception catch (e) {
      logger.e('Share failed: $e');
      return ShareOutcome.failed;
    }
  }

  /// Removes share payloads left behind by an earlier share, crash, or kill.
  Future<void> _pruneStaleFiles(Directory cache) async {
    try {
      if (!cache.existsSync()) return;
      await for (final entry in cache.list()) {
        final segments = entry.uri.pathSegments;
        final name = segments.isEmpty ? '' : segments.last;
        if (entry is File && name.startsWith(_prefix)) {
          entry.deleteSync();
        }
      }
    } on Exception catch (e) {
      logger.w('Could not prune stale share files: $e');
    }
  }
}
