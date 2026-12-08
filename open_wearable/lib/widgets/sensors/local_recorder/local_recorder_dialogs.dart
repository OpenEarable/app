import 'package:material_ui/material_ui.dart';

class LocalRecorderDialogs {
  static Future<bool> askOverwriteConfirmation(
    BuildContext context,
    String dirPath,
  ) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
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
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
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
