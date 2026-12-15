import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/common/app_text_field.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';

/// Row that shows the current file prefix of an [EdgeRecorderManager]
/// and lets the user change it.
class EdgeRecorderPrefixRow extends StatefulWidget {
  const EdgeRecorderPrefixRow({
    super.key,
    required this.manager,
    this.pairedManager,
  });

  final EdgeRecorderManager manager;
  final EdgeRecorderManager? pairedManager;

  @override
  State<EdgeRecorderPrefixRow> createState() => _RecorderPrefixRowState();
}

class _RecorderPrefixRowState extends State<EdgeRecorderPrefixRow> {
  late Future<String> _prefixFuture;
  late final TextEditingController _editPrefixController;

  @override
  void initState() {
    super.initState();
    _editPrefixController = TextEditingController();
    _loadPrefix();
  }

  @override
  void dispose() {
    _editPrefixController.dispose();
    super.dispose();
  }

  void _loadPrefix() {
    _prefixFuture = widget.manager.filePrefix;
  }

  Future<void> _showEditDialog(String current) async {
    _editPrefixController.value = TextEditingValue(
      text: current,
      selection: TextSelection.collapsed(offset: current.length),
    );
    final result = await showAdaptiveDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog.adaptive(
        title: Text('Set Recording Prefix'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This prefix is placed before the current time on the device when recordings are created.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              'Format: <prefix> + <device-time>',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            AppTextField(
              controller: _editPrefixController,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Prefix'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            child: Text('Cancel'),
            onPressed: () => Navigator.pop(context, false),
          ),
          TextButton(
            child: Text('Save'),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );

    if (result == true) {
      final prefix = _editPrefixController.text.trim();
      if (prefix.isEmpty || prefix.length > 63) {
        await _showError('Enter a prefix between 1 and 63 characters.');
        return;
      }
      // The device API writes character codes directly, not UTF-8.
      if (RegExp(r'[^\x20-\x7e]|[<>:"/\\|?*]').hasMatch(prefix)) {
        await _showError('Use ASCII characters without <>:"/\\|?*.');
        return;
      }
      final failures = <String>[];
      Future<void> write(EdgeRecorderManager manager, String label) async {
        try {
          await manager.setFilePrefix(prefix);
        } catch (_) {
          failures.add(label);
        }
      }

      await Future.wait([
        write(widget.manager,
            widget.pairedManager == null ? 'device' : 'first device',),
        if (widget.pairedManager != null)
          write(widget.pairedManager!, 'paired device'),
      ]);
      if (!mounted) {
        return;
      }
      setState(_loadPrefix);
      if (failures.isNotEmpty) {
        await _showError(
            'Could not update ${failures.join(' and ')}. Check the connection and try again.',);
      }
    }
  }

  Future<void> _showError(String message) => showAdaptiveDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (context) => AlertDialog.adaptive(
          title: Text('Prefix not saved'),
          content: Text(message),
          actions: [
            TextButton(
              child: Text('OK'),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _prefixFuture,
      builder: (context, snapshot) {
        final isDone = snapshot.connectionState == ConnectionState.done;
        final rawPrefix = snapshot.data ?? '';
        final prefix = rawPrefix.trim();
        final hasPrefix = prefix.isNotEmpty;

        return ListTile(
          title: Text('On-Device Filename Prefix'),
          subtitle: Text(
            hasPrefix
                ? 'Used as: "$prefix" + <device-time>'
                : 'Used as: <prefix> + <device-time>',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          trailing: isDone
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(hasPrefix ? prefix : '(empty)'),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _showEditDialog(prefix),
                      child: Icon(
                        Icons.edit,
                        size: 18,
                      ),
                    ),
                  ],
                )
              : const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                ),
          onTap: isDone ? () => _showEditDialog(prefix) : null,
        );
      },
    );
  }
}
