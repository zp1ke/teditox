import 'dart:io';
import 'dart:typed_data';

import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';
import 'package:teditox/src/core/services/content_uri_service.dart';
import 'package:teditox/src/core/services/encoding_service.dart';
import 'package:teditox/src/core/utils/line_endings.dart';

/// Allowed file extensions for opening and saving files.
const fileAllowedExtensions = ['txt', 'text', 'log', 'md', 'json', 'csv', ''];

/// Writes [bytes] to a sibling temp file, then renames it over [target].
///
/// If the write fails, [target] is unchanged. Content URIs cannot use this.
Future<void> replaceFileAtomically(File target, List<int> bytes) async {
  final tmp = File('${target.path}.teditox.tmp');
  try {
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
  } on FileSystemException {
    if (tmp.existsSync()) await tmp.delete();
    rethrow;
  }
}

/// Whether decoded text looks like it came from a binary file.
///
/// A correctly decoded text file contains no NUL characters whatever the
/// source charset, so even one is a strong signal, and that holds even after a
/// fallback decode. A high density of U+FFFD means the bytes were not text in
/// the charset we guessed; pass [checkReplacements] as false when the text came
/// from a UTF-8 fallback, because that decode manufactures U+FFFD for bytes
/// that were never invalid text to begin with.
///
/// Refusing these matters because the editor would otherwise show mojibake and,
/// on save, overwrite the original binary with it.
///
/// Only the first [sampleSize] characters are inspected.
bool looksLikeBinary(
  String text, {
  bool checkReplacements = true,
  int sampleSize = 8192,
}) {
  final n = text.length < sampleSize ? text.length : sampleSize;
  if (n == 0) return false;
  var nuls = 0;
  var replacements = 0;
  for (var i = 0; i < n; i++) {
    final unit = text.codeUnitAt(i);
    if (unit == 0) {
      nuls++;
    } else if (unit == 0xFFFD) {
      replacements++;
    }
  }
  if (nuls > 0) return true;
  if (!checkReplacements) return false;
  return replacements * 20 > n; // more than 5% replacement characters
}

/// Trimmed [value] when it is a usable name, otherwise null.
///
/// The picker used to substitute the literal 'unknown', which then persisted
/// into the recent list and won over the resolver on every later reopen.
String? _usableDisplayName(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

/// File name for a filesystem path, or null.
///
/// Returns the last non-empty segment of the file URI. `content://` URIs are
/// not filesystem paths — their names come from the content resolver — so this
/// returns null for them instead of a document id.
String? displayNameForPath(String path) {
  if (path.startsWith('content://')) return null;
  final segments = File(
    path,
  ).uri.pathSegments.where((segment) => segment.isNotEmpty);
  if (segments.isEmpty) return null;
  return segments.last;
}

/// A write that did not reach disk.
///
/// Distinct from [FileSystemException] so callers can tell "the platform
/// refused the write" from "we could not even attempt it".
class FileSaveException implements Exception {
  /// Creates a save failure for [path].
  const FileSaveException(this.path, [this.reason]);

  /// Path or content URI that could not be written.
  final String path;

  /// Underlying message, when known.
  final String? reason;

  @override
  String toString() => 'FileSaveException($path, reason: $reason)';
}

/// Why opening a file was refused or failed.
enum FileOpenFailure {
  /// The file is larger than the configured limit.
  tooLarge,

  /// The path does not exist.
  notFound,

  /// The bytes could not be read.
  unreadable,

  /// The content is not text, so opening it would risk corrupting it on save.
  binary,
}

/// A classified failure while opening a file.
class FileOpenException implements Exception {
  /// Creates a classified open failure.
  const FileOpenException(this.failure, {this.path, this.limitBytes});

  /// What went wrong.
  final FileOpenFailure failure;

  /// Path that was requested, when known.
  final String? path;

  /// Configured size limit, set for [FileOpenFailure.tooLarge].
  final int? limitBytes;

  @override
  String toString() => 'FileOpenException($failure, path: $path)';
}

/// Result of a file open operation.
class FileOpenResult {
  /// Creates a new instance of [FileOpenResult].
  FileOpenResult({
    required this.content,
    required this.path,
    required this.encoding,
    required this.lineEndingStyle,
    required this.bytes,
    this.isContentUri = false,
    this.contentUri,
    this.displayName,
  });

  /// The content of the file.
  final String content;

  /// The path to the file (may be a cache path on Android).
  final String path;

  /// The encoding used to read the file.
  final String encoding;

  /// The line ending style used in the file.
  final LineEndingStyle lineEndingStyle;

  /// The raw bytes of the file.
  final List<int> bytes;

  /// Whether this file was opened from a content:// URI.
  final bool isContentUri;

  /// The actual content URI if this was opened from SAF (Android).
  final String? contentUri;

  /// The display name of the file from the content provider.
  final String? displayName;
}

/// Result of a file save operation.
class FileSaveResult {
  /// Creates a new instance of [FileSaveResult].
  FileSaveResult({
    required this.path,
    required this.isContentUri,
    required this.bytesWritten,
    this.contentUri,
    this.displayName,
  });

  /// The path to the saved file (may be a document identifier on Android).
  final String path;

  /// Whether this is a content URI that requires "Save As" for future saves.
  final bool isContentUri;

  /// The actual content URI if saved via SAF (Android).
  final String? contentUri;

  /// The display name of the saved file.
  final String? displayName;

  /// Bytes actually written, after encoding and line-ending conversion.
  ///
  /// A character count is wrong for UTF-16 and CRLF, which is what the recent
  /// files list displays.
  final int bytesWritten;
}

/// Service for handling file operations.
class FileService {
  /// Creates a new instance of [FileService].
  FileService({
    required this.encodingService,
    required this.contentUriService,
    required this.logger,
  });

  /// The encoding service used for text encoding and decoding.
  final EncodingService encodingService;

  /// The content URI service for Android SAF operations.
  final ContentUriService contentUriService;

  /// The logger used for logging events and errors.
  final Logger logger;

  /// Picks a file and opens it for reading.
  Future<FileOpenResult?> pickAndOpen({
    String? forcedEncoding,
    int? maxBytes,
  }) async {
    // Use our custom content URI service instead of file_picker
    final result = await contentUriService.pickFile();
    if (result == null) {
      return null; // User cancelled
    }

    final uri = result['uri']!;
    final displayName = result['displayName']!;

    final Uint8List uriBytes;
    try {
      final read = await contentUriService.readFromUri(uri);
      if (read == null) {
        throw const ContentUriReadException('empty read', missing: false);
      }
      uriBytes = read;
    } on ContentUriReadException catch (e) {
      throw FileOpenException(
        e.missing ? FileOpenFailure.notFound : FileOpenFailure.unreadable,
        path: uri,
      );
    }

    if (maxBytes != null && uriBytes.length > maxBytes) {
      // Must be a FileOpenException: openFile() only turns that type into the
      // explanatory dialog. A bare FileSystemException fell through to a
      // generic catch and the picker silently did nothing.
      throw FileOpenException(
        FileOpenFailure.tooLarge,
        path: uri,
        limitBytes: maxBytes,
      );
    }

    final decoded = await encodingService.decode(
      uriBytes,
      forcedEncoding: forcedEncoding,
    );
    final content = decoded.text;
    final usedEncoding = decoded.encoding;
    if (looksLikeBinary(content, checkReplacements: !decoded.fellBack)) {
      logger.w('Refusing to open non-text content: $uri');
      throw FileOpenException(FileOpenFailure.binary, path: uri);
    }
    final le = detectLineEndings(content);

    logger.d(
      'Opened file: $uri (displayName: $displayName, size: ${uriBytes.length})',
    );

    return FileOpenResult(
      content: content,
      path: uri,
      encoding: usedEncoding,
      lineEndingStyle: le,
      bytes: uriBytes,
      isContentUri: true,
      contentUri: uri,
      displayName: _usableDisplayName(displayName),
    );
  }

  /// Opens a file directly by its path.
  /// Supports both regular file paths and Android content:// URIs.
  Future<FileOpenResult?> openByPath({
    required String path,
    String? forcedEncoding,
    int? maxBytes,
  }) async {
    try {
      List<int> bytes;
      String? contentUri;
      String? displayName;
      final isContentUri = path.startsWith('content://');

      if (isContentUri) {
        // Use content URI service to read directly
        contentUri = path;
        final Uint8List uriBytes;
        try {
          final read = await contentUriService.readFromUri(path);
          if (read == null) {
            throw const ContentUriReadException('empty read', missing: false);
          }
          uriBytes = read;
        } on ContentUriReadException catch (e) {
          throw FileOpenException(
            e.missing ? FileOpenFailure.notFound : FileOpenFailure.unreadable,
            path: path,
          );
        }
        bytes = uriBytes;

        // Try to take persistable permission
        await contentUriService.takePersistableUriPermission(path);

        // Get display name
        displayName = await contentUriService.getDisplayName(path);

        logger.d('Opened content URI: $path (displayName: $displayName)');
      } else {
        // Regular file path
        final file = File(path);
        if (!file.existsSync()) {
          throw FileOpenException(FileOpenFailure.notFound, path: path);
        }
        bytes = await file.readAsBytes();
        // Derive a display name so callers (e.g. the editor title) do not have
        // to treat plain paths as unnamed "new file" buffers.
        displayName = displayNameForPath(path);
      }

      if (maxBytes != null && bytes.length > maxBytes) {
        throw FileOpenException(
          FileOpenFailure.tooLarge,
          path: path,
          limitBytes: maxBytes,
        );
      }

      final decoded = await encodingService.decode(
        bytes,
        forcedEncoding: forcedEncoding,
      );
      if (looksLikeBinary(decoded.text, checkReplacements: !decoded.fellBack)) {
        logger.w('Refusing to open non-text content: $path');
        throw FileOpenException(FileOpenFailure.binary, path: path);
      }
      final le = detectLineEndings(decoded.text);

      return FileOpenResult(
        content: decoded.text,
        path: path,
        encoding: decoded.encoding,
        lineEndingStyle: le,
        bytes: bytes,
        isContentUri: isContentUri,
        contentUri: contentUri,
        displayName: _usableDisplayName(displayName),
      );
    } catch (e) {
      logger.e('Failed to open file at path $path: $e');
      rethrow;
    }
  }

  /// Saves a new file with the specified content and encoding.
  ///
  /// Returns null if the user cancels, otherwise returns a FileSaveResult
  /// with the path and content URI information.
  Future<FileSaveResult?> saveNew({
    required String initialName,
    required String content,
    required String encoding,
    required LineEndingStyle lineEndingStyle,
  }) async {
    final bytes = await _bytes(
      content: content,
      lineEndingStyle: lineEndingStyle,
      encoding: encoding,
    );

    // Use our custom content URI service instead of file_picker
    final result = await contentUriService.createFile(initialName);
    if (result == null) {
      return null; // User cancelled
    }

    final uri = result['uri']!;
    final displayName = result['displayName']!;

    // Write the bytes to the content URI
    final success = await contentUriService.writeToUri(
      uri,
      Uint8List.fromList(bytes),
    );

    if (!success) {
      throw const FileSystemException('Failed to write to content URI');
    }

    logger.d(
      'Saved file: $uri (displayName: $displayName, size: ${bytes.length})',
    );

    return FileSaveResult(
      path: uri,
      isContentUri: true,
      contentUri: uri,
      displayName: displayName,
      bytesWritten: bytes.length,
    );
  }

  /// Saves the content to the path with the given encoding and line ending.
  ///
  /// For content URIs, uses the ContentUriService to write directly. Returns
  /// the number of bytes written. Throws when nothing reached disk, so a
  /// caller never mistakes a failed write for a successful one.
  Future<int> saveToPath({
    required String path,
    required String content,
    required String encoding,
    required LineEndingStyle lineEndingStyle,
  }) async {
    final bytes = await _bytes(
      content: content,
      lineEndingStyle: lineEndingStyle,
      encoding: encoding,
    );

    if (path.startsWith('content://')) {
      // Use content URI service for direct write
      final success = await contentUriService.writeToUri(
        path,
        Uint8List.fromList(bytes),
      );
      if (!success) {
        throw FileSaveException(path);
      }
      logger.d('Wrote ${bytes.length} bytes to content URI: $path');
    } else {
      // Write beside the target, then rename. A crash mid-write then leaves
      // the user's file intact. Content URIs cannot be replaced this way.
      await replaceFileAtomically(File(path), bytes);
    }

    return bytes.length;
  }

  Future<List<int>> _bytes({
    required String content,
    required LineEndingStyle lineEndingStyle,
    required String encoding,
  }) {
    // Prepare the content with proper line endings and encoding
    final normalized = normalizeLineEndings(content, lineEndingStyle);
    return encodingService.encode(normalized, encoding);
  }

  /// Gets the directory for disposable cache files (share payloads).
  Future<Directory> getCacheDir() => getTemporaryDirectory();

  /// Gets the directory for data the app must not lose.
  ///
  /// Android can purge the cache at any time, so anything the user cares about
  /// belongs here instead.
  Future<Directory> getDataDir() => getApplicationSupportDirectory();
}
