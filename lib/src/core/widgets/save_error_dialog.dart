import 'package:material_ui/material_ui.dart';
import 'package:teditox/src/core/localization/app_localizations.dart';
import 'package:teditox/src/core/services/file_service.dart';

/// Tells the user a save did not reach disk.
///
/// A silent failure here is data loss: the buffer would stay dirty with no
/// explanation, and the back gesture would dead-end. The message states that
/// the changes are still in the editor so the user knows to Save As.
Future<void> showSaveError(
  BuildContext context, {
  required String? fileName,
  required String? path,
}) {
  final loc = AppLocalizations.of(context);
  final name = fileName?.trim().isNotEmpty == true
      ? fileName!.trim()
      : (path == null
            ? loc.save_error_unknown
            : (displayNameForPath(path) ?? loc.save_error_unknown));
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      semanticLabel: loc.save_error,
      title: Text(loc.save_error),
      content: Text(loc.save_error_message(name)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(loc.ok),
        ),
      ],
    ),
  );
}
