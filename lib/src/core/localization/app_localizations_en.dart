// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get advanced => 'Advanced';

  @override
  String get app_name => 'TeditoX';

  @override
  String get new_file => 'New File';

  @override
  String get open => 'Open';

  @override
  String get save => 'Save';

  @override
  String get save_as => 'Save As';

  @override
  String get settings => 'Settings';

  @override
  String get recent_files => 'Recent Files';

  @override
  String get modified => 'Modified';

  @override
  String get saved => 'Saved';

  @override
  String get encoding => 'Encoding';

  @override
  String get line_endings => 'Line endings';

  @override
  String get wrap_lines => 'Wrap lines';

  @override
  String get line_numbers => 'Line numbers';

  @override
  String get theme => 'Theme';

  @override
  String get font => 'Font';

  @override
  String get editor_font_size => 'Editor font size';

  @override
  String get word_count => 'Word/Char/Line count';

  @override
  String get clear => 'Clear';

  @override
  String get clear_recent_files => 'Clear Recent Files';

  @override
  String get clear_recent_files_confirmation =>
      'Are you sure you want to clear all recent files? This action cannot be undone.';

  @override
  String get restore => 'Restore';

  @override
  String get discard => 'Discard';

  @override
  String get unsaved_recovery_found => 'Unsaved recovery found';

  @override
  String get confirm => 'Confirm';

  @override
  String get cancel => 'Cancel';

  @override
  String get unsaved_changes => 'Unsaved changes';

  @override
  String get unsaved_changes_message =>
      'You have unsaved changes. Save before leaving?';

  @override
  String get remove => 'Remove';

  @override
  String get details => 'Details';

  @override
  String get last_opened => 'Last opened';

  @override
  String get last_modified => 'Last modified';

  @override
  String get size => 'Size';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get editor => 'Editor';

  @override
  String get about => 'About';

  @override
  String get undo_depth => 'Undo depth';

  @override
  String get max_file_size => 'Max file size';

  @override
  String get light => 'Light';

  @override
  String get dark => 'Dark';

  @override
  String get system => 'System';

  @override
  String get language => 'Language';

  @override
  String get english => 'English';

  @override
  String get spanish => 'Spanish';

  @override
  String get more_actions => 'More actions';

  @override
  String get new_file_name => 'untitled.txt';

  @override
  String get file_operations => 'File Operations';

  @override
  String get navigation => 'Navigation';

  @override
  String get version => 'Version';

  @override
  String get license => 'License';

  @override
  String get privacy_policy => 'Privacy Policy';

  @override
  String get view_license => 'View License';

  @override
  String get view_privacy_policy => 'View Privacy Policy';

  @override
  String get app_description => 'Simple plain text editor';

  @override
  String get third_party_licenses => 'Third-party licenses';

  @override
  String get view_third_party_licenses => 'View Third-party Licenses';

  @override
  String could_not_launch_url(String url) {
    return 'Could not launch $url';
  }

  @override
  String get undo => 'Undo';

  @override
  String get redo => 'Redo';

  @override
  String get no_recent_files => 'No recent files';

  @override
  String get open_file_error => 'Error opening file';

  @override
  String open_file_error_message(String path) {
    return 'An error occurred while trying to open the file at $path.';
  }

  @override
  String get ok => 'OK';

  @override
  String file_too_large(String limit) {
    return 'This file is larger than the $limit limit. You can raise it in Settings.';
  }

  @override
  String file_not_found(String name) {
    return 'Could not find $name. It was removed from recent files.';
  }

  @override
  String file_unreadable(String name) {
    return 'Could not read $name.';
  }

  @override
  String get file_unreadable_unknown => 'this file';

  @override
  String get reopen_with_encoding => 'Reopen with encoding';

  @override
  String get restore_last_file => 'Reopen last file on startup';

  @override
  String get find => 'Find';

  @override
  String get find_hint => 'Find';

  @override
  String get find_next => 'Next match';

  @override
  String get find_previous => 'Previous match';

  @override
  String get find_match_case => 'Match case';

  @override
  String get find_whole_word => 'Whole word';

  @override
  String get find_no_matches => 'No matches';

  @override
  String find_match_count(int current, int total) {
    return '$current/$total';
  }

  @override
  String get replace => 'Replace';

  @override
  String get replace_hint => 'Replace';

  @override
  String get replace_all => 'Replace all';

  @override
  String get close => 'Close';

  @override
  String get share => 'Share';

  @override
  String get share_copied =>
      'Sharing is not available here. The text was copied instead.';

  @override
  String get convert_format => 'Save as encoding';

  @override
  String convert_format_applied(String endings, String encoding) {
    return 'Next save will use $endings and $encoding.';
  }

  @override
  String get keyboard_shortcuts =>
      'Shortcuts: Ctrl/Cmd+S save, Shift+S save as, O open, N new, F find, Z undo, Shift+Z or Y redo, Esc close find.';

  @override
  String get show_side_panel => 'Show navigation panel';

  @override
  String get hide_side_panel => 'Hide navigation panel';

  @override
  String get shared_document => 'Shared document';

  @override
  String get save_error => 'Error saving file';

  @override
  String save_error_message(String name) {
    return '$name was not saved. The file may be read-only, or access to it may have expired. Your changes are still in the editor.';
  }

  @override
  String get save_error_unknown => 'This file';

  @override
  String get share_failed => 'Sharing failed. The text was not sent or copied.';

  @override
  String encoding_failed(String encoding) {
    return '$encoding could not be used for this file. The file was left unchanged.';
  }

  @override
  String file_looks_binary(String name) {
    return '$name does not look like a text file, so it was not opened. Editing it here could corrupt it.';
  }
}
