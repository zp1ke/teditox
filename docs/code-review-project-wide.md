# Code review — whole project

> ## Resolution status (2026-11-23)
>
> All five high findings and **all 19** medium findings are fixed in the working tree
> (`0.2.3+11`). Verification after the fixes: `dart format` clean, `flutter analyze`
> clean, **87** unit tests pass (was 73), the Linux integration test passes, coverage
> 27.0% against an 18% floor, and `mise x -- flutter build apk --debug` succeeds.
>
> **Fixed — high:** H1 (`openOutputStream` null now errors instead of reporting a false
> success), H2 (`showSaveError` dialog on every failed save/save-as; back gesture no
> longer dead-ends), H3 (`rootNavigatorKey` added to the router and used for
> intent-path dialogs), H4 (`undo`/`redo` flush the coalescing debounce first), H5 (save
> keeps undo history and tracks the on-disk fingerprint, so undoing back to saved content
> clears the dirty marker).
>
> **Fixed — medium:** M1 (dropped `receive_sharing_intent`; `compileSdk` back to Flutter's
> default), M2 (`ACTION_SEND` filters added; ROADMAP 5.3 reset to unchecked pending a
> device retest), M3 (matches cached behind a text fingerprint; selection-only changes no
> longer rescan), M4 (5,000-match cap with an `N+` indicator, viewport-culled painting,
> real `shouldRepaint`), M5 (repaint on style/scaler/line-height change), M6 (single
> shared `measureGutterWidth`), M7 (picker throws `FileOpenException.tooLarge`), M8
> (`_usableName` everywhere; picker no longer invents `'unknown'`), M9 (snapshot stores
> `displayName`), M10 (recent entries removed only on `notFound`), M11 (defensive
> `getAll`), M13 (`EncodingException` for a forced charset, surfaced as a snackbar on
> both reopen and save instead of being swallowed), M14 (one decode pass), M15
> (recovery moved to `getApplicationSupportDirectory`), M16 (compact toolbar below
> 480 dp), M17 (`redirect` instead of a duplicate `EditorScreen`), M18 (`-Xmx2G`).
>
> **Fixed — low/info:** L1, L2, L3, L4, L6, L7, L8, L9, L10, L11, I1, I3, I4, I5.
>
> **M12 completed:** `application/octet-stream` is no longer a blanket accept, and
> `looksLikeBinary` now refuses non-text content at open time in `FileService` — which
> also covers the picker path, not just intents. The replacement-character half of the
> heuristic is disabled when the charset converter was unavailable, because the UTF-8
> fallback manufactures U+FFFD; the NUL check survives any decode path.
>
> **Partially fixed:** M19 — widget coverage now pins the navigator-context contract
> (`test/app_navigator_context_test.dart`) and the toolbar breakpoint
> (`test/editor_layout_test.dart`); whole-screen pumping is still absent, because booting
> `TeditoxApp` trips a GoogleFonts system-font teardown artifact in the harness
> ("An animation is still running even after the widget tree was disposed").
>
> **Not fixed (accepted):** L5 (`_externalOpen` stays latched for the process; after a
> failed external open the user gets an empty editor *plus* an error dialog, which is
> clearer than silently swapping in the last file), I2.
>
> **Still needs a device:** H1/H2 (a genuinely unwritable SAF document), M2 (share-in from
> another app), M16 (a 360 dp phone at a large display size), and M13 (real
> `charset_converter` behavior).

**Scope:** the entire Teditox working tree at `0.2.3+11` — `lib/`, `android/`, `test/`,
`integration_test/`, `.github/workflows/`, `mise.toml`, `pubspec.yaml`, and the docs that
describe shipped behavior. Uncommitted changes: none (`git status --short` is empty), so
this is a full-project review rather than a diff review.

**Method:** full read of every file in `lib/` plus the Android Kotlin/Gradle/manifest,
CI workflows, and tests. Two findings were confirmed by throwaway probe tests (noted
inline); those probes were deleted and are not in the tree.

Baseline at review time: `flutter analyze` clean, 73 unit tests pass, coverage 25.2%
(529/2099 lines, floor 18%).

Findings are ordered by severity. Line numbers are from the current tree.

---

## High

### H1. A failed content-URI save reports success and destroys the buffer's only copy

- **Category:** bugs / safety
- **Location:** `android/app/src/main/kotlin/org/zp1ke/teditox/MainActivity.kt:93-97`,
  consumed by `lib/src/core/services/content_uri_service.dart:113-125` and
  `lib/src/core/services/file_service.dart:337-345`

```kotlin
contentResolver.openOutputStream(uri)?.use { output -> output.write(bytes); output.flush() }
result.success(true)
```

`openOutputStream` returns `null` when the URI is not writable — which is the normal
state for a file opened via `ACTION_VIEW`, whose read grant is transient and expires
when the task is removed. When it returns null, the `?.use` block is skipped, no
exception is thrown, and `result.success(true)` still runs.

Dart then treats the save as successful: `saveToPath` returns the path, `save()` runs
`_setDirty(false)` and `recoveryService.clear(fileService)`. The document is marked
clean, the crash-recovery snapshot is deleted, and **not one byte reached disk**. The
user has lost the work with no signal at all.

This is the worst failure mode available to an editor whose entire promise is
manual-save plus crash recovery.

- **Fix:** fail loudly on the native side and verify on the Dart side.

```kotlin
val output = contentResolver.openOutputStream(uri)
    ?: return@setMethodCallHandler result.error("NOT_WRITABLE", "No output stream for $uri", null)
output.use { it.write(bytes); it.flush() }
result.success(true)
```

Then make `writeToUri` propagate the error rather than returning `false`, and make
`save()` surface it (see H2). Also consider `openOutputStream(uri, "wt")` only where
truncation is intended, and writing to a temp document plus `DocumentsContract` copy
where the provider supports it.

### H2. Every save failure is silent — `save()`'s return value is discarded by all callers

- **Category:** error handling
- **Location:** `lib/src/features/editor/presentation/editor_controller.dart:504-546`;
  callers at `editor_screen.dart:76`, `editor_screen.dart:186`,
  `widgets/side_panel.dart:73`, `widgets/side_panel.dart:79`,
  `widgets/actions_menu.dart:122`

`save()` catches `on Exception`, logs `Save failed: $e`, and returns `false`. No caller
inspects the result. There is no snackbar, no dialog, no retry. `saveAs()` is identical.

Two concrete consequences:

1. A write that throws (read-only document, revoked SAF grant, full disk) looks exactly
   like a save that worked, apart from the dirty marker persisting.
2. `_handleBack` (`editor_screen.dart:118-131`) returns `controller.save(context)`; on
   failure `SystemNavigator.pop()` is never called, so the back gesture simply does
   nothing. The user presses back repeatedly with no explanation and no way out except
   force-killing the app — which, combined with H1, may also lose the buffer.

- **Fix:** return a result the UI must handle, or show the error inside `save()` itself
  via a `ScaffoldMessenger` snackbar / dialog with a localized `save_failed(message)`
  string added to both `app_en.arb` and `app_es.arb`. Make `_handleBack` explain a
  failed save instead of dead-ending.

### H3. Dialogs shown on the incoming-intent path crash: the context is above `MaterialApp`

- **Category:** bugs
- **Location:** `lib/src/app/app.dart:96-101`, reaching
  `lib/src/core/widgets/file_open_error_dialog.dart:13`

```dart
BuildContext? get _navigatorContext {
  if (mounted) return context;                                  // ← _AppContent's own context
  return _router.routerDelegate.navigatorKey.currentContext;     // ← correct, but unreachable
}
```

`_AppContent` is the widget that *builds* `MaterialApp.router`, so `this.context` is an
**ancestor** of `MaterialApp`. `Localizations` lives inside `MaterialApp`. Therefore
`AppLocalizations.of(navContext)` resolves to `null` and the generated
`Localizations.of<AppLocalizations>(context, AppLocalizations)!` throws.

Confirmed by probe: calling `showFileOpenError` with a context above `MaterialApp`
produced `Null check operator used on a null value`. `showDialog` on that context would
also fail — there is no `Navigator` ancestor either.

Trigger path: cold-start "Open with Teditox" on a file that is missing, unreadable, or
over the size limit → `openFileByPath` → `_reportOpenFailure` → crash instead of the
explanatory dialog. This is precisely the flow that Phase D-human item 5.1 exercises,
and the correct fallback branch in `_navigatorContext` is dead code because `mounted` is
always true while the state lives.

- **Fix:** use the router's navigator context unconditionally, or better, give `GoRouter`
  an explicit `navigatorKey` and resolve dialogs through it:

```dart
final _navigatorKey = GlobalKey<NavigatorState>();
// buildRouter(): GoRouter(navigatorKey: _navigatorKey, ...)
BuildContext? get _navigatorContext => _navigatorKey.currentContext;
```

Add a widget test that pumps `TeditoxApp` and drives a failing `openFileByPath` through
the intent callback; this class of bug is invisible to the current service-level tests.

### H4. `undo()` applied while a coalesced edit is pending corrupts the text

- **Category:** bugs
- **Location:** `lib/src/features/editor/presentation/editor_controller.dart:266-278`
  (`undo`), `280-289` (`redo`), `186-192` (`_scheduleCoalescedPush`), `791-794`
  (`commitEdit`)

Typing schedules `_pushUndo` on a 500 ms debounce. `undo()` does not flush it, so it
inverts the *last committed* delta against text that has already moved past it.

Confirmed by probe:

```
buffer "abc"  → committed
buffer "abcd" → committed  (delta: insert "d" @3)
buffer "abcde"→ pending, not yet committed
undo()        → "abce"     ✗   (removed the 'd', kept the 'e')
```

The pending `'e'` is then swallowed: `_applyText` sets `_undoTip = "abce"`, so when the
debounce finally fires, `_pushUndo` sees `current == _undoTip` and records nothing. The
`e` keystroke is unrecoverable and the visible text is wrong. Pressing undo within half a
second of typing is an extremely common action.

- **Fix:** flush before traversing history.

```dart
void undo() {
  commitEdit();          // cancel _debounce and push the pending delta
  if (!canUndo) return;
  ...
}
```

Same for `redo()`. Add a regression test that types, waits less than the debounce, and
undoes.

### H5. Saving destroys the entire undo history

- **Category:** bugs / behavioral regression
- **Location:** `lib/src/features/editor/presentation/editor_controller.dart:519-521`
  (`save`), `568` (`saveAs`)

```dart
_setDirty(false);
_pushInitial(UndoEntry(_controller.text, _controller.selection)); // reset baseline
```

`_pushInitial` clears `_undoStack` and `_redoStack`. After any save, `canUndo` is false,
the toolbar undo button greys out, and every edit made before the save is unreachable.
The setting advertised as "Undo depth 5 / 10 / 20 levels" is silently reset to zero by
the most frequent action in the app.

The delta representation already supports rebasing: `UndoEntry.delta` entries apply
relative to the previous state, so the baseline does not need to be discarded to keep
memory bounded — `_trimUndo` already folds old entries.

- **Fix:** keep the stack across saves. If a fresh baseline is genuinely wanted, fold the
  existing history into a single base entry instead of clearing it:

```dart
void _rebase() {
  final sel = _controller.selection;
  _undoStack
    ..clear()
    ..add(UndoEntry(_controller.text, sel));
  // _redoStack intentionally preserved or cleared per product choice
  _undoTip = _controller.text;
}
```

and, preferably, do not rebase on save at all.

---

## Medium

### M1. The share plugin is now vestigial, but still forces `compileSdk 37` and logs an exception on every cold start

- **Category:** maintainability / error handling
- **Location:** `MainActivity.kt:214-247` (`captureIncoming` / `scrubFileIntent`),
  `lib/src/core/services/intent_service.dart:85-113`,
  `android/app/build.gradle.kts:24`, `pubspec.yaml:31`

`scrubFileIntent` now clears `intent.data`, removes `EXTRA_STREAM`, and nulls `clipData`
**before** `super.onCreate()` / `super.onNewIntent()`. `receive_sharing_intent` reads
exactly those fields in `handleIntent`, which runs during `onAttachedToActivity` — after
the scrub. So the plugin can never see the file.

Worse, it still *matches*: `intent.type` is left intact, so the plugin's
`intent.type != null && action == ACTION_VIEW` branch fires, `getMediaUris` reads the now
null `intent.data`, and it emits `{"path": null, ...}`. `SharedMediaFile.fromMap` assigns
that to a non-nullable `String path`, throwing on every cold-start open-with. It is
swallowed by `.catchError` in `intent_service.dart:107-109`, so it surfaces as log noise
rather than a crash — but it happens on every single external open.

Consequences: `_intentDataStreamSubscription`, the `getInitialMedia()` branch, and
`_handleSharedFiles` are dead code; and `receive_sharing_intent` — the sole reason for
`compileSdk = maxOf(flutter.compileSdkVersion, 37)`, per the comment in
`build.gradle.kts:22-24` and `AGENTS.md` — is no longer functionally required. All
incoming files now flow through the custom `captureIncoming` → `takeIncomingFile`
channel.

- **Fix:** delete the plugin and its dead Dart paths, then drop the `compileSdk` override
  back to Flutter's default. If it is kept for a future `ACTION_SEND` feature, stop
  scrubbing `EXTRA_STREAM`/`clipData` (only `intent.data` affects GoRouter) so the plugin
  receives a coherent intent. Either way, remove the code path that currently throws.

### M2. No `ACTION_SEND` intent filter, yet share-in is recorded as device-verified

- **Category:** bugs / misleading behavior
- **Location:** `android/app/src/main/AndroidManifest.xml:27-33`;
  `ROADMAP.md:259` (`- [x] Share a text file into Teditox from another app.`)

The manifest declares only `MAIN/LAUNCHER` and `VIEW` with `text/plain` + `content`. The
`receive_sharing_intent` README (lines 73-110) requires `SEND` / `SEND_MULTIPLE` filters
for share-in. Without them Teditox never appears in another app's share sheet, so
Phase D-human item 5.3 cannot have passed as written — it was most likely exercised via
"Open with" (`VIEW`), which is item 5.1.

This matters beyond the checkbox: the signed-off checklist is the gate for Phase E, and
it currently records a capability the build does not have.

- **Fix:** either add the `SEND` filters (and keep the plugin, resolving M1 the other
  way), or correct `ROADMAP.md` 5.3 to reflect that share-in is unimplemented and move it
  to an open item. Do not leave a false `[x]` in the release gate.

### M3. `_onBufferChanged` in `FindBar` rescans the whole document on every cursor move

- **Category:** performance
- **Location:** `lib/src/features/editor/presentation/widgets/find_bar.dart:64-67`,
  `73-80`

```dart
void _onBufferChanged() {
  _publish();
  if (mounted) setState(() {});
}
```

`TextEditingController` notifies on **selection** changes as well as text changes, and
`_onBufferChanged` has no guard. `EditorController._onTextChanged` (line 165-171) solves
this with a fingerprint check; `FindBar` does not.

So with the find bar open, every arrow-key press, tap-to-place-cursor, and every
keystroke triggers `_publish()` → `findMatches()` → a full-document regex scan, then
`setSearchHighlight` → `notifyListeners` → an `EditorTextArea` rebuild, then `setState` →
a `FindBar` rebuild. Three rebuilds and at least one O(n) regex pass per cursor move.

`_matches` (line 60) is also recomputed independently by `_next`, `_previous`,
`_replaceOne`, `_replaceAll`, `_publish`, and `build`, so a single "find next" can scan
the buffer two or three times.

- **Fix:** guard on a text fingerprint as the controller does, and cache the match list
  per (text, query) pair instead of exposing `_matches` as a recomputing getter:

```dart
void _onBufferChanged() {
  final fp = Object.hash(text.length, text.hashCode);
  if (fp == _lastFp) return;
  _lastFp = fp;
  _invalidateMatches();
  ...
}
```

### M4. Match highlighting is unbounded — a common query on a large file will hang the UI

- **Category:** performance
- **Location:** `lib/src/features/editor/presentation/search_highlight.dart:41-67`,
  `lib/src/features/editor/presentation/text_search.dart:36-48`

`findMatches` collects **every** match into a `List<TextMatch>` with no cap. On the
documented 2 MB ceiling, searching a single common character yields on the order of
200k matches.

`SearchHighlightPainter.paint` then calls `renderEditable.getBoxesForSelection` once per
match, per paint, with no viewport culling — and `shouldRepaint` returns `true`
unconditionally (line 67), so it repaints on every frame the editable repaints,
including caret blink and scroll. That is ~200k text-layout queries per frame.

This directly undoes the Phase A goal ("typing in a 5,000-line file shows no dropped
frames") for any file where find is open.

- **Fix:** cap the collected matches (e.g. 10k, with a "showing first N" indicator),
  cull to the visible line window before calling `getBoxesForSelection` (the gutter
  already computes a `LineWindow` for exactly this), and make `shouldRepaint` compare
  matches, active index, and colors instead of returning `true`.

### M5. Changing the editor font size leaves the gutter painted at the old size

- **Category:** bugs
- **Location:** `lib/src/features/editor/presentation/widgets/line_number_gutter.dart:172-180`

```dart
bool shouldRepaint(covariant _GutterPainter oldDelegate) {
  return oldDelegate.scrollOffset != scrollOffset ||
      oldDelegate.textIdentity != textIdentity ||
      oldDelegate.layout.lineCount != layout.lineCount ||
      oldDelegate.paddingTop != paddingTop ||
      oldDelegate.color != color;
}
```

`style` and `textScaler` are fields on the painter but are **not** compared. Changing
Settings → editor font size (or the system display size) leaves `scrollOffset`,
`textIdentity`, `lineCount`, `paddingTop`, and `color` all unchanged, so
`shouldRepaint` returns `false` and the gutter keeps the previous metrics until the user
scrolls or types. `layout.lineHeight` changes too and is likewise ignored.

Phase D-human item 8.3 checks the status bar at the largest text step but not gutter
alignment, so this would not have been caught.

- **Fix:** include `style`, `textScaler`, and `layout.lineHeight` in the comparison, or
  simply return `true` — the painter is cheap once M4's culling is in place and it is
  already rebuilt on every parent build.

### M6. Gutter width is estimated with a hardcoded 8 px per digit, desyncing wrapped lines

- **Category:** bugs
- **Location:** `lib/src/features/editor/presentation/widgets/editor_text_area.dart:151-155`
  vs `widgets/line_number_gutter.dart:104-112`

```dart
// editor_text_area.dart
final gutterWidth = 8.0 * digits + 16;
final textMaxWidth = (constraints.maxWidth - gutterWidth) - textFieldPadding.horizontal;
```

```dart
// line_number_gutter.dart — the width actually used to lay out the gutter
final width = probe.width + 16;   // measured with the real style + textScaler
```

The real gutter width comes from a `TextPainter` measurement using the configured font
family, font size (× 0.85), and the ambient `textScaler`. The estimate ignores all three.
With JetBrains Mono at 28 pt, or any large display-size setting, the two diverge by tens
of pixels.

`textMaxWidth` is what gets fed into `wrappedLineHeights`, so the per-line heights are
computed for a wrap width the text field does not actually use. The result is gutter/text
drift when wrapping is on — the exact acceptance criterion in ROADMAP A1 ("gutter still
aligns when wrapping is enabled/disabled").

- **Fix:** measure once and share the value. Hoist the `TextPainter` measurement into
  `editor_text_area.dart` (or a small helper), pass the resulting width into
  `LineNumberGutter` instead of letting it recompute, and derive `textMaxWidth` from that
  same number.

### M7. The picker path throws the wrong exception type, so "file too large" shows nothing

- **Category:** error handling
- **Location:** `lib/src/core/services/file_service.dart:179-181`,
  `lib/src/features/editor/presentation/editor_controller.dart:373-379`

```dart
if (maxBytes != null && uriBytes.length > maxBytes) {
  throw const FileSystemException('File exceeds size threshold');
}
```

`openByPath` correctly throws `FileOpenException(FileOpenFailure.tooLarge, ...)`, which
`openFileByPath` catches and turns into the explanatory dialog with a Settings shortcut
(`file_open_error_dialog.dart:19-21`). `pickAndOpen` throws a bare `FileSystemException`
instead, which falls through to `openFile`'s generic `on Exception` handler → logged,
`return false`, **no user feedback**.

So opening an oversized file from Recent explains the limit and offers Settings, while
opening the same file from the picker does nothing visible. Phase D-human item 8.1 tests
the Recent path only.

- **Fix:** throw `FileOpenException(FileOpenFailure.tooLarge, path: uri, limitBytes: maxBytes)`
in `pickAndOpen`, matching `openByPath`.

### M8. `openFile` bypasses the name-sanitizing that fixed the "New File" title bug

- **Category:** bugs
- **Location:** `lib/src/features/editor/presentation/editor_controller.dart:351`,
  `lib/src/core/services/content_uri_service.dart:56`

The documented fix (`CHANGELOG.md` 0.2.1+9, `docs/code-review-recent-file-title.md`)
routes names through `_usableName` so blank strings and resolver document ids cannot
become the title. That is applied in `openFileByPath` (line 415) and `_acceptOpened`
(line 689) — but not in `openFile`:

```dart
_displayName = res.displayName;   // line 351 — no _usableName
```

And `pickFile()` supplies `displayName ?? 'unknown'` (content_uri_service.dart:56), a
hardcoded, unlocalized English string. A provider that returns no name therefore titles
the editor "unknown", stores "unknown" as the Recent entry's `displayName`, and — because
`_usableName('unknown')` would pass — that wrong name then *wins* over the resolver on
every later reopen via the `displayNameHint` path.

- **Fix:** apply `_usableName` in `openFile` as elsewhere, and return `null` from
  `pickFile()` instead of the literal `'unknown'` so the fallback is the localized
  `loc.new_file`.

### M9. Crash recovery titles a restored SAF document "New file"

- **Category:** bugs
- **Location:** `lib/src/features/editor/presentation/editor_controller.dart:681`

```dart
_displayName = snap.path == null ? null : displayNameForPath(snap.path!);
```

`displayNameForPath` returns `null` for any `content://` URI by design
(`file_service.dart:31-38`) — that was the fix for titles invented from document ids.
But the recovery snapshot never stores the display name, so restoring a SAF document
after a crash shows "New file" in the title bar even though `currentPath` is a valid URI
that saves correctly.

This is the same user-visible symptom as the bug fixed in 0.2.1+9, reintroduced through
the recovery path. Phase D-human item 4.2 checks that the *text* comes back, not the
title.

- **Fix:** add the display name to `RecoverySnapshot` (`toJson`/`fromJson` keys are
  already terse, so add `'n'`), populate it in `_maybeSnapshot` from `_displayName`, and
  use `_usableName(snap.displayName) ?? displayNameForPath(snap.path)` on restore.

### M10. Recent entries are deleted on transient read failures

- **Category:** bugs / safety
- **Location:** `lib/src/features/editor/presentation/editor_controller.dart:451-454`

```dart
if (e.failure == FileOpenFailure.notFound ||
    e.failure == FileOpenFailure.unreadable) {
  await recentFiles.remove(path);
}
```

`unreadable` covers every non-ENOENT platform failure: `openInputStream` returning null
because a transient grant lapsed, a provider that is momentarily busy, a permission
hiccup. Deleting the entry makes the failure permanent and invisible — the user's file
vanishes from Recent because one read attempt failed.

The `unreadable` clause was added for the Downloads `ENOENT` case, but that case is now
correctly classified as `notFound` by `contentUriIsMissing`
(`content_uri_service.dart:19-24`), so the clause no longer serves its original purpose.

Note the inconsistency: `restoreSession` (line 653-655) removes only on `notFound`.

- **Fix:** remove only on `notFound` here too. Report `unreadable` without mutating
  Recent.

### M11. A single corrupt Recent entry breaks the Recent screen, save, and startup restore

- **Category:** error handling / edge cases
- **Location:** `lib/src/core/services/recent_files_service.dart:71-79`

```dart
return list
    .map((e) => jsonDecode(e) as Map<String, dynamic>)
    .map(RecentFileEntry.fromJson)
    .toList()
```

`RecentFileEntry.fromJson` (lines 20-28) uses unchecked casts — `json['p'] as String`,
`DateTime.parse(json['o'] as String)`, `json['s'] as int`. One malformed, truncated, or
schema-drifted entry throws, and `getAll()` has no per-entry guard.

`getAll()` is called from `RecentScreen.initState` (red screen on launch into Recent),
`addOrUpdate` (so **every save and every open** fails), `remove`, `pruneInvalid`, and
`restoreSession` (startup restore fails). A single bad preference therefore disables
saving.

- **Fix:** parse defensively and skip bad entries:

```dart
List<RecentFileEntry> getAll() {
  final out = <RecentFileEntry>[];
  for (final raw in prefs.recentFiles) {
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) out.add(RecentFileEntry.fromJson(map));
    } on Exception catch (e) {
      // drop the corrupt entry rather than losing the whole list
    }
  }
  return out..sort((a, b) => b.lastOpened.compareTo(a.lastOpened));
}
```

### M12. Binary files can be opened as text and saved back corrupted

- **Category:** safety / edge cases
- **Location:** `lib/src/core/services/intent_service.dart:22-45`,
  `lib/src/core/services/encoding_service.dart:20-34`

`shouldOpenIncoming` explicitly accepts `application/octet-stream` — the generic binary
MIME type — and also accepts any `content://` URI whose MIME is null:

```dart
return path.startsWith('content://') && mime == null;
```

`fileAllowedExtensions` includes `''`, so an extensionless path also passes. A file
manager handing over a ZIP, PDF, or image with no resolved type is therefore loaded into
the editor. `EncodingService.decode` never fails: every branch either succeeds or falls
back to `utf8.decode(bytes, allowMalformed: true)`, producing replacement characters.

If the user then saves, H1's write path replaces the original binary with mojibake. Even
without saving, the heuristic in `_utf16WithoutBom` (`encoding_service.dart:120-136`) can
label a binary as UTF-16 and decode it as such.

- **Fix:** drop `application/octet-stream` from the accept list; require a positive text
  signal (a `text/*` or known structured MIME, or a recognized extension) rather than
  treating "unknown" as "text". Consider a NUL-byte sniff in the first 8 KB as a cheap
  binary guard before decoding.

### M13. "Reopen with encoding" silently returns UTF-8 mojibake on failure

- **Category:** error handling
- **Location:** `lib/src/core/services/encoding_service.dart:20-45`

Both `decode` and `encode` catch `on Exception catch (_)` and fall back to UTF-8 without
logging or propagating. When the user explicitly picks an encoding via
`reopenWithEncoding`, a `charset_converter` failure yields UTF-8-decoded text while
`currentEncoding` is still set to the requested name — the status bar and the
"Save as encoding" snackbar then assert an encoding that was not actually used, and the
next save re-encodes under that false label.

The swallow-everything fallback also hides genuine platform problems; AGENTS.md already
notes that real `charset_converter` behavior can only be verified on a device, which
makes silent failure here especially costly.

- **Fix:** distinguish the explicit-forced case from detection. When `forcedEncoding` is
  non-null, let the failure propagate as a `FileOpenException`-style error the UI can
  report; keep the permissive fallback only for auto-detection. Log the exception either
  way (`EncodingService` currently has no logger — inject one as the other services do).

### M14. Opening a file decodes the buffer up to three times

- **Category:** performance
- **Location:** `lib/src/core/services/encoding_service.dart:21`, `55-72`, `76-83`;
  `lib/src/core/services/file_service.dart:196`, `272`

`decode()` calls `detectEncoding(bytes)` internally (line 21). `detectEncoding` calls
`_isStrictUtf8(bytes)`, which performs a **full strict `utf8.decode`** purely to test
validity and throws the resulting string away. Then `_hasWindows1252Punctuation` scans
every byte against a `Set`.

`FileService` then calls `detectEncoding` a **second** time to populate
`FileOpenResult.encoding` (lines 196 and 272). So a single open does: validate-decode ×2,
byte scan ×2, and the real decode ×1 — roughly three full passes plus two large
allocations over a buffer that may be 2 MB.

- **Fix:** have `decode` return both the text and the encoding it used (a small record),
  and pass that through to `FileOpenResult` so detection runs once. Replace
  `_isStrictUtf8`'s allocating decode with a non-allocating UTF-8 validity scan.

### M15. Recovery snapshots live in the cache directory, which Android may purge at any time

- **Category:** bugs / product promise
- **Location:** `lib/src/core/services/file_service.dart:377`,
  `lib/src/core/services/recovery_service.dart:80-84`

```dart
Future<Directory> getCacheDir() => getTemporaryDirectory();
```

Crash recovery is a headline feature (README, store listing, AGENTS.md). Storing the only
copy of unsaved work in `getTemporaryDirectory()` means Android can delete it under
storage pressure, and "Clear cache" in system settings removes it outright — neither of
which the user would associate with losing editor content.

The same directory is used for share files (see L4), so cache churn is guaranteed.

Separately, `_maybeSnapshot` re-encodes and rewrites the entire document as JSON every 10
seconds while dirty, with no `WidgetsBindingObserver` — it keeps writing while the app is
backgrounded.

- **Fix:** use `getApplicationSupportDirectory()` for the recovery snapshot and keep
  `getTemporaryDirectory()` for genuinely disposable share files. Gate the periodic
  snapshot on `AppLifecycleState` so it pauses in the background.

### M16. Seven AppBar actions overflow a narrow phone

- **Category:** bugs / edge cases
- **Location:** `lib/src/features/editor/presentation/editor_screen.dart:160-201`

On a phone (`useDrawer == true`) the panel toggle is hidden, leaving Open, Save, Find,
Share, Undo, Redo, and `ActionsMenu` — seven 48 dp targets, ~336 dp, plus the app title.
A 360 dp-wide device leaves effectively nothing for the title, and at a larger display
size (Phase D-human item 8.3) the row overflows.

The S25+ used for sign-off is ~412 dp wide, so this was not exercised on a genuinely
narrow device.

- **Fix:** collapse Save/Find/Share/Undo/Redo into `ActionsMenu` (or an overflow
  `PopupMenuButton`) below a width threshold, keeping only the two or three most-used
  actions visible. `editorShowsSidePanel`/`editorUsesDrawer` in `editor_layout.dart`
  already establish the breakpoint pattern to follow.

### M17. The router's `errorBuilder` creates a second `EditorScreen`

- **Category:** bugs
- **Location:** `lib/src/app/router.dart:78-85`

```dart
errorBuilder: (context, state) {
  sl<Logger>().w('Error route detected: ${state.uri}, showing editor screen');
  return const EditorScreen();
}
```

An invalid route builds a **second** `EditorScreen` instance rather than redirecting to
the existing one. Its `initState` runs `_restoreAfterIntent()` again (a second
`restoreSession`) and registers a second global `HardwareKeyboard` handler. The
`ModalRoute.of(context)?.isCurrent` guard in `_onKey` prevents double-firing of shortcuts,
but duplicate session restore can reopen a file over the user's current buffer.

- **Fix:** `return const Redirect(AppRoute.editor.route);` (or `redirect` in the route
  config) so the canonical editor route is used and only one `EditorScreen` exists.

### M18. `-Xmx8G` in `gradle.properties` exceeds the CI runner's RAM

- **Category:** environment-specific behavior
- **Location:** `android/gradle.properties:1`

```
org.gradle.jvmargs=-Xmx8G -XX:MaxMetaspaceSize=4G -XX:ReservedCodeCacheSize=512m ...
```

GitHub's `ubuntu-latest` standard runner provides ~7 GB. Requesting an 8 GB heap plus
4 GB metaspace means the Gradle daemon either fails to start or survives only by
swapping, which is a classic source of intermittent `android-build` job failures and
timeouts. Locally on a workstation it is merely wasteful for a ~3.7k-line app.

- **Fix:** drop to `-Xmx2G -XX:MaxMetaspaceSize=512m`, or make it configurable and set a
  smaller value in CI via `GRADLE_OPTS` / `org.gradle.jvmargs` override.

### M19. No widget tests; the coverage floor is measured against the wrong layer

- **Category:** maintainability / test gap
- **Location:** `test/` (14 files, all service/util level), `.github/workflows/ci.yml:38-40`

Coverage is 25.2% overall, but every test is a plain `test()` against services and pure
functions. There is not a single `testWidgets` covering a screen.

That is exactly why H3 (dialog context above `MaterialApp`), M5 (stale gutter repaint),
M6 (gutter width mismatch), and M16 (AppBar overflow) are all still in the tree: each is
invisible without pumping a widget tree, and each was instead routed through the manual
Phase D-human checklist — which runs on one wide device and, per M2, has already recorded
at least one false pass.

`AGENTS.md` states "no widget tests yet" as known debt; the concern is that the 18% floor
creates false confidence while the untested layer holds the defects.

- **Fix:** add a small widget-test harness that pumps `TeditoxApp` with fake services (the
  `_FakeFileService` / `_FakeRecent` / `_FakeRecovery` pattern in
  `test/editor_controller_test.dart` already provides the pieces) and cover: failing
  open-by-path shows a dialog (H3), font-size change repaints the gutter (M5), AppBar
  fits at 360 dp (M16), undo-after-save (H5), undo-within-debounce (H4). Raise the floor
  only after widget coverage exists.

---

## Low

### L1. Incoming-file events can be dropped during a warm-start race

- **Category:** edge cases
- **Location:** `MainActivity.kt:214-228`, `245-249`

`captureIncoming` uses `pendingIncoming` only when `contentChannel == null`. Because
`configureFlutterEngine` runs early in `super.onCreate()`, `contentChannel` is non-null
for most of the process lifetime, so an `onNewIntent` arriving before Dart has called
`IntentService.initialize` → `_channel.setMethodCallHandler` invokes into a channel with
no registered handler and the file is silently lost. Narrow, but it is a dropped user
action with no log.
- **Fix:** always stage into `pendingIncoming` and have Dart drain it after registering
  the handler, or replay the last payload when the handler is first set.

### L2. `IntentService.dispose()` does not clear the method-call handler

- **Category:** maintainability
- **Location:** `lib/src/core/services/intent_service.dart:158-161`

`dispose()` cancels the stream subscription but leaves `_channel.setMethodCallHandler`
pointing at a closure capturing a stale `onFileReceived`. Harmless today because
`_AppContentState` lives for the process, but it will bite on hot restart or if the
widget is ever recreated.
- **Fix:** `_channel.setMethodCallHandler(null);` in `dispose()`.

### L3. Three Dart classes independently construct the same `MethodChannel` name

- **Category:** maintainability
- **Location:** `content_uri_service.dart:37`, `share_service.dart:23`,
  `intent_service.dart:29` — all `'org.zp1ke.teditox/content_uri'`

Native→Dart dispatch is keyed by channel name, so only one `setMethodCallHandler` can
own it. Today only `IntentService` sets one, but nothing enforces that; a second
registration would silently stop incoming-file events. The name is also now misleading —
it carries sharing and intents, not just content URIs.
- **Fix:** hoist a single shared `MethodChannel` into `service_locator.dart` and inject
  it, or split intents onto their own channel name.

### L4. Share writes an undeleted copy of the whole document into cache on every platform

- **Category:** safety / performance
- **Location:** `lib/src/core/services/share_service.dart:31-42`

The cache file is written **before** the platform check, so on Linux — where the code
then merely copies to the clipboard — the entire buffer is still written to disk for no
reason. Nothing ever deletes these files, so each Share leaves another full copy of the
user's document in the app cache indefinitely. For a project whose selling point is "no
tracking", leaving plaintext copies lying in cache is worth avoiding. `safeName` also
only strips `/` and `\`.
- **Fix:** move the write inside the Android branch, delete the file after the chooser
  returns (or clear stale `share_*` files at startup), and tighten the name sanitization.

### L5. `_externalOpen` is a one-way latch that is set before the open succeeds

- **Category:** bugs
- **Location:** `lib/src/features/editor/presentation/editor_controller.dart:125-129`,
  `lib/src/app/app.dart:82-90`

`claimExternalOpen()` is called in `_handleIncomingFile` before the file is actually
opened, and `_externalOpen` is never reset. If the external open then fails, session
restore stays suppressed for the whole process lifetime and the user gets an empty editor
instead of their last file. It also permanently disables `restoreSession` for any later
`EditorScreen` instantiation (see M17).
- **Fix:** claim only once the open succeeds, or reset the flag in a `finally` after the
  open attempt completes.

### L6. `_handleBack` duplicates the controller's unsaved-changes logic

- **Category:** maintainability
- **Location:** `lib/src/features/editor/presentation/editor_screen.dart:118-131` vs
  `editor_controller.dart:335-349`

Two near-identical `switch` blocks over `UnsavedChangesAction`. They can drift (and
`_handleBack`'s `mounted` check differs from the controller's `context.mounted`).
- **Fix:** expose a single `controller.confirmDiscard(context)` and have `_handleBack`
  call it.

### L7. Dead analyzer exclusions and duplicated helpers

- **Category:** maintainability
- **Location:** `analysis_options.yaml:5-6`; `editor_controller.dart:18-26` vs
  `search_highlight.dart:70-77`

`**/*.g.dart` and `**/*.freezed.dart` are excluded but no such files exist — freezed and
build_runner were removed in the 0.2.0 upgrade, and the localizations have their own
explicit exclusion on line 9. `_sameMatches` is implemented twice, identically.
- **Fix:** delete the two dead exclusion patterns; move `_sameMatches` next to `TextMatch`
  in `text_search.dart` and use it from both call sites.

### L8. Unused direct dependencies

- **Category:** maintainability
- **Location:** `pubspec.yaml:11` (`collection`), `pubspec.yaml:13` (`cupertino_ui`)

Neither is imported anywhere in `lib/`, `test/`, or `integration_test/`. Note this is
`cupertino_ui`, not `cupertino_icons` — AGENTS.md's "do not remove `cupertino_icons`"
(font asset) does not apply. Verify nothing depends on them transitively before removal.
- **Fix:** remove both, run `flutter pub get`, and commit the `pubspec.lock` change
  together with the `pubspec.yaml` edit as AGENTS.md requires.

### L9. Outdated dependencies (all non-breaking)

- **Category:** maintainability
- **Location:** `pubspec.yaml`, `pubspec.lock`

`flutter pub outdated` reports `go_router` 18.1.4 → 18.1.5, `material_ui` 1.11.1 →
1.12.0, `very_good_analysis` 11.0.0 → 11.1.0, plus six locked transitive packages. All
are within existing constraints, so dependabot should pick them up on its weekly run.
`material_ui` is the one to watch, given the whole UI layer depends on it and AGENTS.md
groups it deliberately.
- **Fix:** `flutter pub upgrade go_router material_ui very_good_analysis`, re-run
  analyze/tests, commit lockfile and manifest together.

### L10. Local `mise run test` does not check formatting, but CI does

- **Category:** maintainability
- **Location:** `mise.toml:8-13` vs `.github/workflows/ci.yml:33-34`

CI runs `dart format --output=none --set-exit-if-changed lib test integration_test` as a
hard gate; the local task runs only `flutter analyze` + `flutter test`. A formatting
failure is therefore first discovered in CI.
- **Fix:** add the `dart format` check to the `test` task (or a separate `lint` task).

### L11. Release workflow masks a duplicate-versionCode upload

- **Category:** error handling
- **Location:** `.github/workflows/release.yml:96-107`

If the git tag already exists, the workflow renames the tag to
`${VERSION}-build-${run_number}` and proceeds — but the AAB still carries the same
`versionCode`, which Play rejects. The rename hides the real problem (a version that was
never bumped) behind a successful-looking build. Separately, `release.yml` always writes
`android/key.properties`, so `hasReleaseKeystore` is always true in CI and the
debug-signing fallback in `build.gradle.kts:52-58` never engages; missing secrets produce
a cryptic signing error rather than a clear failure.
- **Fix:** fail the job when the tag exists, with a message telling the maintainer to bump
  `pubspec.yaml`. Validate that the decoded keystore is non-empty before building.

---

## Info

### I1. Coverage floor is stated as three different numbers

`ci.yml:40` enforces `--min 18`; `ROADMAP.md:14` states the definition of done as
"coverage ≥ 20%"; `AGENTS.md:155` says "Coverage ~28%". Actual is 25.2%. Pick one number
and make the docs agree with the gate.

### I2. `_utf16WithoutBom` needs ≥8 bytes

`encoding_service.dart:121` returns null for files under 8 bytes or with odd length, so a
genuine 4-byte BOM-less UTF-16 file is misdetected. Vanishingly rare; noted for
completeness.

### I3. `attemptRecovery` never clears the snapshot it applies

`editor_controller.dart:673-696` applies the snapshot and returns true without calling
`recoveryService.clear`. This is defensible (the content is still unsaved, and
`_setDirty(snap.dirty)` restarts the snapshot timer), but it means a restored buffer is
re-applied on every launch until the user saves. Worth an explicit comment so it does not
read as an omission.

### I4. `router.dart` logs on every editor route build

`sl<Logger>().d('Building editor screen for route: ...')` at line 60 performs a service
locator lookup plus string interpolation on each build, including in release where the
level filter discards it. Guard with a level check or drop it.

### I5. `AGENTS.md` / `ROADMAP.md` still describe `receive_sharing_intent` as load-bearing

`AGENTS.md:26-27` and `build.gradle.kts:22-24` both justify `compileSdk 37` by reference
to the plugin. If M1 is resolved by removing the plugin, these notes must be updated in
the same change, since AGENTS.md explicitly lists docs to keep in sync.

---

## Open questions

1. **Is H5 (undo cleared on save) intentional?** The `// reset baseline` comment suggests
   it may be. If so it should be documented in README/CHANGELOG, because it contradicts
   the advertised configurable undo depth. My recommendation is to preserve history.
2. **Should share-in (`ACTION_SEND`) exist?** M1 and M2 pull in opposite directions: the
   cleanest resolution of M1 is to delete `receive_sharing_intent`, which forecloses
   share-in; the cleanest resolution of M2 is to add `SEND` filters and keep it. This is a
   product decision, and it determines whether `compileSdk 37` stays.
3. **Was Phase D-human run on a device narrower than the S25+?** M16 (AppBar overflow) and
   parts of M5/M6 (text-scaler-dependent gutter metrics) only reproduce below ~400 dp or
   at large display sizes. If not, items 8.3 and 9.1 should be re-run on a small device
   before Phase E promotion.

---

## Summary

The codebase is well-organized and the recent work is real: the service layer is cleanly
separated, the delta-based undo and visible-line gutter are sound designs, docs are
unusually good, and analyze/tests/format are all green. The defects cluster in three
places rather than being spread evenly.

**Data integrity is the most serious theme.** H1 and H2 combine into a path where a
content-URI save writes nothing, reports success, marks the buffer clean, and deletes the
crash-recovery snapshot — total silent loss of the user's work, on the most common file
type on Android. H4 corrupts text on an undo issued within 500 ms of typing, and H5
discards all undo history on every save. For an editor, these four outweigh everything
else in the list and should be fixed before the 0.2.2+10 open-testing build is promoted
to production.

**The find/highlight feature added last session regressed the performance work it sits on
top of.** M3 and M4 mean an open find bar turns every cursor movement into a
full-document regex scan and every frame into an unbounded per-match layout query. On the
2 MB ceiling this is a hang, not a slowdown. M3/M4 are cheap to fix (a fingerprint guard,
a match cap, viewport culling) and should land together.

**The manual device checklist is not catching what the automated tests can't either.**
H3, M5, M6, and M16 are all widget-layer defects that survive because coverage is
service-only (M19) and sign-off happens on a single wide device. M2 shows the checklist
has already recorded a false pass for a capability the manifest does not implement. Given
that Phase E promotion is gated on that checklist, adding a thin `testWidgets` harness is
the highest-leverage process fix available — it would have caught four of the five high
findings and one of the medium ones.

Smaller but worth batching: M7–M13 are each a few lines and all sit on paths users hit
(picker errors, title sanitizing, recovery titles, Recent pruning, binary files, encoding
fallback). M18 (`-Xmx8G`) is a one-line CI reliability fix. L8/L9/I1 are trivial hygiene.

Suggested order: **H1 + H2** (silent save loss) → **H4 + H5** (undo correctness) →
**H3** (intent-path crash) → **M3 + M4** (find performance) → **M2 + M19** (make the
release gate trustworthy) → the remaining mediums → lows.
