# Changelog

All notable changes to Teditox will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Version History Summary

- **Unreleased** - 0.2.3+11, nothing shipped yet
- **v0.2.2+10** Current, Play open testing - Open-with from a file manager when the app was closed
- **v0.2.1+9** - Find and replace, session restore, recent-file title
- **v0.2.0+8** - Flutter 3.50/Dart 3.14, material_ui, modern Android toolchain
- **v0.1.6+7** - Dependency and SDK maintenance
- **v0.1.5+6** - Storage Access Framework (SAF) integration, recent files redesign
- **v0.1.4+5** - File handling fixes
- **v0.1.3+4** - External file handling, UI improvements
- **v0.1.2+3** - Play Store assets, dependency updates
- **v0.1.1+2** - Navigation fixes, privacy policy, CI/CD
- **v0.1.0+1** - Initial release with core features

---

## [Unreleased]

Fixes from the whole-project code review (`docs/code-review-project-wide.md`).
Next Play upload must be newer than `0.2.2+10`.

### Fixed
- A save that could not reach disk no longer reports success. `openOutputStream`
  returning null (a lapsed SAF grant) used to be treated as a successful write, which
  marked the buffer clean and deleted the recovery snapshot without saving anything.
- Failed saves and save-as now show an explanatory dialog instead of failing silently.
  The back gesture no longer dead-ends when a save fails.
- Undo issued within the 500 ms coalescing window no longer corrupts the text. It
  previously inverted a stale delta against newer content ("abcde" undid to "abce") and
  swallowed the pending keystroke.
- Saving no longer wipes the undo history. The configured undo depth now survives a save,
  and undoing back to the on-disk content clears the dirty marker.
- Opening a file from another app that is missing, unreadable, or over the size limit
  shows the error dialog instead of throwing. Dialogs raised from the intent path used a
  context above `MaterialApp`, where localizations do not resolve.
- Picking an oversized file from the system picker now explains the limit and links to
  Settings, matching the recent-files path, instead of doing nothing.
- A transient read failure no longer deletes the file from Recent; only a confirmed
  missing document does.
- A crash-recovered content URI keeps its file name instead of showing "New file".
- Line numbers now repaint when the editor font size or the system display size changes,
  and the gutter width is measured rather than estimated, so wrapped text stays aligned.
- Recent files, save, and startup restore survive a single corrupt stored entry.
- The share sheet reports failure distinctly from "copied to clipboard".
- Unknown routes redirect to the editor instead of building a second editor instance.
- A file that is not text is refused at open time rather than shown as mojibake, so it
  cannot be overwritten by a later save. Detection uses NUL bytes plus
  replacement-character density, and the latter is ignored when the charset converter was
  unavailable and UTF-8 was substituted.

### Changed
- Find is bounded: at most 5,000 matches are collected (the counter shows `N+` when
  truncated), matches are rescanned only when the text or query actually changes, and
  only matches inside the viewport are painted. Previously an open find bar rescanned
  the whole document on every cursor move and repainted every match on every frame.
- Recovery snapshots moved from the cache directory to app support storage, so Android
  cache eviction or "Clear cache" can no longer discard unsaved work.
- Opening a file decodes the buffer once instead of up to three times.
- A charset the user explicitly chose now raises an error rather than silently falling
  back to UTF-8 under the requested label. Auto-detection still degrades gracefully.
- The narrow phone app bar keeps Open, Save, and the actions menu; find, share, undo, and
  redo fold into the menu below 480 dp instead of overflowing a 360 dp screen.
- Shared text is staged under a `teditox_share_` prefix and stale copies are pruned.
- Dropped `receive_sharing_intent` (its intent was cleared before it could read it, and
  it threw on every cold start), plus unused `collection` and `cupertino_ui`. Incoming
  intents are handled natively, so `compileSdk` no longer needs the API 37 override.
- The `content_uri` method channel is a single shared instance
  (`core/services/platform_channel.dart`) instead of being constructed independently by
  three services; native→Dart dispatch is keyed by name, so only one can own the handler.

### Added
- `ACTION_SEND` intent filters, so Teditox now appears in other apps' share sheets.
  Share-in was previously unreachable: only `ACTION_VIEW` was declared.

---

## [0.2.2+10] - 2026-11-23

Open testing on Google Play. Supersedes 0.2.1+9 on that track.

### Fixed
- Opening a file from a file manager when Teditox was not already running opens that
  file instead of a new empty document.

---

## [0.2.1+9] - 2026-11-23

Uploaded to Play open testing, then replaced the same day by 0.2.2+10. Includes the
editor work from Phases A–D, not only the recent-file title fix.

### Added
- Find and replace in the current file. Matches are highlighted, replace-all is one undo
  step, and match case, whole word, and replace stay visibly on while selected.
- Keyboard shortcuts for save, open, new, find, and undo/redo. Listed on the About screen.
- Share sends the current text to another app on Android. Elsewhere it is copied.
- Startup reopens the last file unless a crash snapshot exists or the setting is off.
- The current file can be reopened with a chosen encoding. The next save can use a chosen
  line ending and encoding.

### Changed
- The line-number gutter paints only the visible lines instead of rebuilding a widget per
  line on every keystroke.
- Undo history keeps one base copy plus the changed span, instead of a full copy of the
  buffer per step.
- Word, character, and line counts update about 250 ms after typing, and only when the
  counter is enabled.
- Crash-recovery writes happen only while the buffer is dirty and the text has changed,
  and they replace the previous snapshot atomically.
- Encoding detection recognises Windows-1252, ISO-8859-1, and UTF-16 without a BOM,
  instead of treating every file without a BOM as UTF-8.
- Recent files that no longer exist are removed. Opening a file that is too large explains
  the limit and links to Settings.
- Saves of normal files are atomic.
- Wide screens remember whether the navigation panel is open. Phones use a drawer.
- Recent files and open errors show a file name and folder, not a raw path.
- The status bar wraps instead of clipping at large text sizes. Locales remain English
  and Spanish.
- Unsaved changes are marked on the file-name row, which stays visible above the keyboard.

### Fixed
- Opening a file from the recent-files list now shows its real name in the editor title.
  Plain file paths previously carried no display name, so every recently opened file was
  labelled "New File". The name stored with the recent entry is preferred over a later
  content-resolver query, which can return a document id or a blank string. Content URIs
  are no longer given a title invented from the URI itself.
- A deleted shared document is reported as missing and dropped from Recent, including when
  Android returns ENOENT rather than a not-found error.
- Opening a file from another app no longer leaves Settings and other in-app navigation
  stuck on the content URI.

---

## [0.2.0+8] - 2025-11-20

Maintenance release focused on keeping Teditox buildable and shippable on current
Flutter/Android tooling. No intentional UI redesign; behaviour is unchanged apart from
the fixes listed below.

### Changed
- Upgraded to **Flutter 3.50.1 / Dart 3.14**.
- Migrated from the deprecated `package:flutter/material.dart` to the `material_ui` /
  `cupertino_ui` packages (Material/Cupertino were unbundled from the Flutter SDK).
- Updated all direct dependencies to their latest versions, including `go_router` 18,
  `flex_color_scheme` 9, `dynamic_color` 2.1, `google_fonts` 9, `package_info_plus` 10,
  `get_it` 9.3, `logger` 2.8, `intl` 0.20.3 and `charset_converter` 2.5.
- Modernized the Android toolchain: Gradle 9.5, Android Gradle Plugin 9.3.1,
  Kotlin 2.4.20, Java 17 bytecode target (built with JDK 21), `compileSdk` 37.
- Removed the unused `freezed` / `build_runner` code-generation toolchain.
- Release builds now fall back to debug signing when no keystore is configured, so
  contributors can build locally.

### Fixed
- `IntentService` no longer throws `MissingPluginException` on non-Android platforms
  (Linux desktop, tests); incoming share/open-with intents remain Android-only.
- Corrected the integration test, which asserted a lowercase app title and could never
  pass.

### Added
- Continuous integration now enforces formatting and a test-coverage floor, and builds a
  debug APK on every push/PR.
- Android emulator integration tests (weekly and on demand).
- Automated publishing to the Google Play internal testing track from the release
  workflow when a service-account key is configured.
- Dependabot configuration for pub, GitHub Actions and the Android bundler setup.

---

## [0.1.6+7] - 2025-10-12

### Changed
- Dependency and SDK maintenance.

## [0.1.5+6] - 2025-10-12

### Changed
- Replaced file_picker with native Android Storage Access Framework (SAF) implementation for direct file operations
- Removed file_picker dependency as it's no longer needed with intent handling
- Redesigned recent files list with card-based layout, file type icons, and improved typography for better readability

### Fixed
- Incorrect filename display showing content URI identifier (e.g., "14") instead of actual filename when opening or saving files on Android
- File path handling where content URIs were not properly resolved to display names
- Recent files list now displays actual filenames instead of document identifiers for files opened through Storage Access Framework
- Files saved via Storage Access Framework (SAF) now correctly show their actual names in all contexts instead of document identifiers
- License registry asset paths for bundled fonts to ensure proper attribution in app settings
- Files not being added to recent files list when opened or saved - all file operations now properly track recently accessed files

## [0.1.4+5] - 2025-10-10

### Changed
- Updated flutter version to 3.35.6

### Fixed
- Editor controller triggering unnecessary rebuilds on focus changes instead of text changes
- Performance issues from excessive ChangeNotifier notifications
- Saving issue where content was not persisted to disk due to incorrect file picker path handling

## [0.1.3+4] - 2025-10-09

### Added
- External file open intent handling for Android
- Support for opening files from external applications (file managers, email attachments, etc.)

### Changed
- Improved line number synchronization and display accuracy
- Enhanced text area focus management for better user experience
- Standardized Java version to 11 across Android build configuration

### Fixed
- Line number alignment issues during scrolling
- Text area focus behavior when switching between files

## [0.1.2+3] - 2025-09-10

### Added
- `cupertino_icons` dependency for better cross-platform icon support
- Spanish feature graphics for Google Play Store localization
- English and Spanish Play Store descriptions
- Complete Play Store marketing assets (feature graphics, screenshots)

### Changed
- Updated `file_picker` to latest version for improved file selection
- Updated `package_info_plus` for better app metadata handling
- Upgraded Android libraries for better compatibility
- Updated `build_runner` and `freezed` dependencies for latest code generation features
- Updated Flutter SDK to 3.35.5

### Fixed
- Font warning during Android app bundle builds
- Material Icons and Cupertino Icons detection issues

## [0.1.1+2] - 2025-08-22

### Added
- **Privacy Policy** - Comprehensive privacy documentation
- **Navigation improvements** - Better back button and gesture handling on Android
- **Error handling localization** - Translated error messages for file operations
- **Play Store assets** - App icons, feature graphics, and marketing materials
- **GitHub Actions CI/CD** - Automated build and release workflow
- **Release notes** - Initial release documentation in English and Spanish

### Changed
- Improved routing and navigation with GoRouter integration
- Enhanced PopScope handling for Android back gesture support
- Updated application ID and package structure for better organization

### Fixed
- App closing unexpectedly when navigating back from recent files screen via gesture
- Navigation stack issues with GoRouter

## [0.1.0+1] - 2025-08-15

### Added - Initial Release

#### Core Editor Features
- **Plain text editing** with full UTF-8 support
- **Multiple encoding support** - UTF-8, UTF-16 LE/BE, ISO-8859-1, Windows-1252, ASCII
- **Line ending detection and conversion** - LF, CRLF, CR with normalization options
- **Undo/Redo** - Configurable depth (default 5) using ring buffer implementation
- **Manual save model** - Explicit save actions with dirty state indicator
- **Line numbers** - Optional display for code editing
- **Statistics** - Real-time character, word, and line counters

#### File Management
- **Create new files** - Start with empty buffer
- **Open files** - Via file picker with encoding selection
- **Save files** - Manual save with overwrite protection
- **Save As** - Export to new location with encoding choice
- **Recent files** - List of up to 10 recently opened files with metadata
- **Crash recovery** - Automatic snapshot for unsaved buffer recovery

#### User Interface
- **Material 3 Design** - Modern Android UI with smooth animations
- **Dynamic Color** - Android 12+ system color integration
- **Theme modes** - Light, Dark, and System-adaptive themes
- **Multiple fonts** - Bundled fonts including:
  - Fira Code (programming font with ligatures)
  - Inter (modern sans-serif)
  - JetBrains Mono (monospace for coding)
  - Nata Sans (readable sans-serif)
  - Open Sans (clean, friendly sans-serif)
  - Roboto (Material Design default)
  - Source Code Pro (Adobe's monospace)
- **Adjustable font size** - User-configurable text scaling
- **Native splash screen** - Professional app launch experience
- **Adaptive icons** - Android 12+ themed icons

#### Internationalization
- **English localization** (en) - Primary language
- **Spanish localization** (es) - Full translation
- **Extensible i18n system** - ARB-based localization framework

#### Settings & Preferences
- **Theme selection** - Light, Dark, System modes
- **Editor preferences** - Font family, size, line numbers
- **Encoding defaults** - Preferred text encoding
- **Line ending preferences** - LF/CRLF/CR handling
- **Recent files management** - Clear history option
- **Persistent settings** - Saved via shared_preferences

#### Technical Architecture
- **Provider** - State management pattern
- **GetIt** - Service locator for dependency injection
- **GoRouter** - Declarative routing and navigation
- **Freezed** - Immutable data classes and unions
- **Build runner** - Code generation for models and localizations
- **Very Good Analysis** - Strict linting rules for code quality
- **Unit tests** - Core functionality test coverage
- **Integration tests** - End-to-end app flow testing

#### Platform Support
- **Android** - Primary target with full feature support
  - Signed release builds
  - Material 3 with Dynamic Color
  - Adaptive icons and splash screens
- **Linux** - Desktop support for development and testing

#### Developer Tools
- **GitHub Actions** - CI/CD pipeline for automated testing and builds
- **Flutter Launcher Icons** - Automated icon generation
- **Flutter Native Splash** - Splash screen generation
- **Code generation** - Freezed models and localizations
- **Coverage reporting** - Test coverage tracking

### Platform Requirements
- **Android**: Android 6.0 (API 23) or higher
- **Linux**: Desktop Linux distributions
- **Flutter SDK**: 3.35.5+
- **Dart SDK**: 3.9.0+

---

## Legend

- **Added** - New features
- **Changed** - Changes in existing functionality
- **Deprecated** - Soon-to-be removed features
- **Removed** - Removed features
- **Fixed** - Bug fixes
- **Security** - Vulnerability fixes

---

*For detailed commit history, see the [Git log](https://github.com/zp1ke/teditox/commits/main).*
