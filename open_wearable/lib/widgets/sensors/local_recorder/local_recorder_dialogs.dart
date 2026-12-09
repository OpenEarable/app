import 'package:material_ui/material_ui.dart';

class LocalRecorderDialogs {
  static Future<bool> askOverwriteConfirmation(
    BuildContext context,
    String dirPath,
  ) async {
    return await showAdaptiveDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => AlertDialog.adaptive(
            title: Text('Directory not empty'),
            content: Text(
                '"$dirPath" already contains files or folders.\n\n'
                'New sensor files will be added; existing files with the same '
                'names will be overwritten. Continue anyway?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Continue'),
              ),
            ],
          ),
        ) ??
        false;
  }

  static Future<void> showErrorDialog(
    BuildContext context,
    String message,
  ) async {
    await showAdaptiveDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => AlertDialog.adaptive(
        title: Text('Error'),
        content: Text(message),
        actions: [
          TextButton(
            child: Text('OK'),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}
