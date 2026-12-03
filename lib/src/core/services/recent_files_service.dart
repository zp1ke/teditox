import 'dart:convert';
import 'dart:io';

import 'package:teditox/src/core/services/preferences_service.dart';

/// Represents a single entry in the recent files list.
class RecentFileEntry {
  /// Creates a new recent file entry.
  RecentFileEntry({
    required this.path,
    required this.lastOpened,
    required this.fileSize,
    required this.encoding,
    required this.lineEnding,
    this.displayName,
  });

  /// Creates a new recent file entry from a JSON map.
  factory RecentFileEntry.fromJson(Map<String, dynamic> json) =>
      RecentFileEntry(
        path: json['p'] as String,
        lastOpened: DateTime.parse(json['o'] as String),
        fileSize: json['s'] as int,
        encoding: json['e'] as String,
        lineEnding: json['l'] as String,
        displayName: json['d'] as String?,
      );

  /// The file path of the recent file.
  final String path;

  /// The last opened timestamp of the recent file.
  final DateTime lastOpened;

  /// The file size of the recent file.
  final int fileSize;

  /// The encoding of the recent file.
  final String encoding;

  /// The line ending style of the recent file.
  final String lineEnding;

  /// The display name of the file (actual filename).
  final String? displayName;

  /// Converts the recent file entry to a JSON-compatible map.
  Map<String, dynamic> toJson() => {
    'p': path,
    'o': lastOpened.toIso8601String(),
    's': fileSize,
    'e': encoding,
    'l': lineEnding,
    if (displayName != null) 'd': displayName,
  };
}

/// Service for managing recent files.
class RecentFilesService {
  /// Creates a new instance of [RecentFilesService].
  RecentFilesService({required this.prefs});

  /// The preferences service used by this service.
  final PreferencesService prefs;

  static const _maxDefault = 10;

  /// Retrieves all recent file entries.
  ///
  /// A single corrupt or schema-drifted entry is dropped rather than throwing:
  /// `getAll` is on the path for the Recent screen, every save, and startup
  /// restore, so one bad preference would otherwise disable saving.
  List<RecentFileEntry> getAll() {
    final entries = <RecentFileEntry>[];
    for (final raw in prefs.recentFiles) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          entries.add(RecentFileEntry.fromJson(decoded));
        }
      } on Exception {
        // Skip the unreadable entry and keep the rest of the list usable.
        continue;
      }
    }
    return entries..sort((a, b) => b.lastOpened.compareTo(a.lastOpened));
  }

  /// Adds a new recent file entry or updates an existing one.
  Future<void> addOrUpdate(
    RecentFileEntry entry, {
    int max = _maxDefault,
  }) async {
    final all = getAll();
    final filtered = all.where((e) => e.path != entry.path).toList()
      ..insert(0, entry);
    if (filtered.length > max) filtered.removeRange(max, filtered.length);
    final store = filtered
        .map((e) => jsonEncode(e.toJson()))
        .toList(growable: false);
    await prefs.setRecentFiles(store);
  }

  /// Removes a recent file entry.
  Future<void> remove(String path) async {
    final updated = getAll()
        .where((element) => element.path != path)
        .map((e) => e.toJson());
    await prefs.setRecentFiles(updated.map(jsonEncode).toList(growable: false));
  }

  /// Clears all recent file entries.
  Future<void> clearAll() async {
    await prefs.setRecentFiles([]);
  }

  /// Drops recent entries whose plain path no longer exists.
  ///
  /// `content://` URIs cannot be stat'ed reliably, so they are kept until an
  /// open fails and the caller removes them.
  Future<void> pruneInvalid() async {
    final all = getAll();
    final kept = <RecentFileEntry>[];
    for (final entry in all) {
      if (entry.path.startsWith('content://') ||
          File(entry.path).existsSync()) {
        kept.add(entry);
      }
    }
    if (kept.length == all.length) return;
    await prefs.setRecentFiles([
      for (final entry in kept) jsonEncode(entry.toJson()),
    ]);
  }
}
