import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:logger/logger.dart';
import 'package:teditox/src/core/services/file_service.dart'
    show fileAllowedExtensions;
import 'package:teditox/src/core/services/platform_channel.dart';

/// A file handed to the app from another Android app.
class IncomingFile {
  /// Creates an incoming file.
  const IncomingFile(this.path, {this.displayName});

  /// Content URI or filesystem path.
  final String path;

  /// Name from the content resolver, when it had one.
  final String? displayName;
}

/// Structured text formats that are safe to open as plain text.
const _structuredTextMimes = <String>{
  'application/json',
  'application/xml',
  'application/javascript',
  'application/x-sh',
  'application/x-yaml',
  'application/toml',
};

/// Whether [path] from an external open should be loaded into the editor.
///
/// Accepting requires a positive text signal: a `text/*` or known structured
/// MIME type, or a recognized extension. `application/octet-stream` is the
/// generic *binary* type and is deliberately not on that list — opening a ZIP
/// or PDF as text shows mojibake, and saving would overwrite the original.
/// A `content://` URI whose type could not be resolved at all is still
/// accepted, because that is what file managers hand over for "Open with".
bool shouldOpenIncoming(String path, String? mimeType) {
  final mime = mimeType?.toLowerCase();
  if (mime != null) {
    if (mime.startsWith('image/') ||
        mime.startsWith('video/') ||
        mime.startsWith('audio/')) {
      return false;
    }
    if (mime.startsWith('text/')) return true;
    if (_structuredTextMimes.contains(mime)) return true;
  }
  final extension = path.toLowerCase().split('.').last;
  if (extension.isNotEmpty && fileAllowedExtensions.contains(extension)) {
    return true;
  }
  return path.startsWith('content://') &&
      (mime == null || mime == 'application/octet-stream');
}

/// Service for handling incoming file intents from Android.
///
/// Intents are captured natively in `MainActivity` and delivered over the
/// `content_uri` method channel: cold start via `takeIncomingFile`, warm start
/// via `onIncomingFile`. The activity clears the intent's data before Flutter
/// sees it so GoRouter does not treat a `content://` URI as a route, which is
/// also why a share-intent plugin cannot be used here.
///
/// Android-only. On other platforms (Linux desktop, tests, web) [initialize]
/// is a no-op instead of throwing `MissingPluginException`.
class IntentService {
  /// Creates an intent service with the required logger.
  IntentService({required this.logger});

  /// Logger instance for debugging.
  final Logger logger;

  static const MethodChannel _channel = platformChannel;

  Future<void> _ready = Future<void>.value();
  bool _initialized = false;

  /// Completes after the cold-start file intent has been delivered, if any.
  ///
  /// Session restore must wait for this. Otherwise it replaces the file the
  /// user just opened from another app.
  Future<void> get whenReady => _ready;

  /// Whether incoming-intent handling is available on this platform.
  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// Initializes the intent service and sets up listeners for incoming files.
  ///
  /// No-op on platforms without an Android intent channel.
  void initialize({required void Function(IncomingFile file) onFileReceived}) {
    if (!isSupported) {
      logger.d('Intent handling is unsupported on this platform; skipping.');
      return;
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onIncomingFile') {
        _emitMap(call.arguments, onFileReceived);
      }
    });
    _initialized = true;
    _ready = _consumeInitial(onFileReceived);
  }

  /// Drains the intent captured by `MainActivity.onCreate`.
  Future<void> _consumeInitial(
    void Function(IncomingFile file) onFileReceived,
  ) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('takeIncomingFile');
      _emitMap(raw, onFileReceived);
    } on PlatformException catch (e) {
      logger.e('Failed to read the launch file intent: ${e.message}');
    } on MissingPluginException catch (e) {
      logger.w('No native intent channel available: $e');
    }
  }

  void _emitMap(dynamic raw, void Function(IncomingFile file) onFileReceived) {
    if (raw is! Map) return;
    final path = raw['uri'] as String?;
    if (path == null || path.isEmpty) return;
    final mime = raw['mimeType'] as String?;
    if (!shouldOpenIncoming(path, mime)) {
      logger.w('Skipping non-text incoming file: $path ($mime)');
      return;
    }
    final name = raw['displayName'] as String?;
    logger.i('Opening incoming file: $path ($name)');
    onFileReceived(IncomingFile(path, displayName: name));
  }

  /// Disposes the intent service and releases the channel handler.
  void dispose() {
    if (_initialized) {
      _channel.setMethodCallHandler(null);
      _initialized = false;
    }
  }
}
