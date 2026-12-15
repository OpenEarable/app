import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/common/app_toolbar_button.dart';
import 'package:open_wearable/widgets/common/app_action_menu.dart';
import 'package:open_wearable/widgets/common/app_navigation_bar.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/log_file_manager.dart';
import '../../models/logger.dart';

class LogFilesScreen extends StatelessWidget {
  const LogFilesScreen({super.key});

  Future<void> _shareFile(File file) async {
    logger.d("Sharing log file: ${file.path}");
    final xFile = XFile(file.path);
    await SharePlus.instance.share(
      ShareParams(
        files: [xFile],
      ),
    );
  }

  String _formatBytes(int bytes) {
    const kb = 1024;
    const mb = kb * 1024;
    if (bytes >= mb) {
      return '${(bytes / mb).toStringAsFixed(1)} MB';
    } else if (bytes >= kb) {
      return '${(bytes / kb).toStringAsFixed(1)} KB';
    } else {
      return '$bytes B';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScrollingScaffold(
      appBar: AppNavigationBar(
        title: const Text('Log files'),
        actions: <Widget>[
          AppToolbarButton(
            label: 'Clear all logs',
            symbol: 'trash',
            icon: Icons.delete,
            onPressed: () async {
              final manager = context.read<LogFileManager>();

              final files = await manager.logFiles;
              if (files.isEmpty) return;

              if (!context.mounted) return;

              final confirmed = await showAdaptiveDialog<bool>(
                context: context,
                barrierDismissible: true,
                builder: (ctx) => AlertDialog.adaptive(
                  title: const Text('Clear all logs?'),
                  content: const Text(
                    'This will permanently delete all log files.',
                  ),
                  actions: [
                    TextButton(
                      child: const Text('Cancel'),
                      onPressed: () => Navigator.of(ctx).pop(false),
                    ),
                    TextButton(
                      child: const Text('Delete'),
                      onPressed: () => Navigator.of(ctx).pop(true),
                    ),
                  ],
                ),
              );

              if (confirmed == true) {
                await manager.clearAllLogs();
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Consumer<LogFileManager>(
          builder: (context, manager, _) {
            // Re-fetch files whenever LogFileManager notifies listeners.
            return FutureBuilder<List<File>>(
              future: manager.logFiles,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(
                    child: CircularProgressIndicator.adaptive(),
                  );
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Failed to load logs: ${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                final files = snapshot.data ?? [];

                if (files.isEmpty) {
                  return const Center(
                    child: Text('No log files available.'),
                  );
                }

                return ListView.separated(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom,
                  ),
                  itemCount: files.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final file = files[index];
                    final stat = file.statSync();
                    final size = _formatBytes(stat.size);
                    final modified = stat.modified;

                    final subtitle =
                        '${modified.toLocal().toIso8601String()} • $size';

                    final fileName =
                        file.path.split(Platform.pathSeparator).last;
                    return ListTile(
                      title: Text(fileName),
                      subtitle: Text(subtitle),
                      leading: const Icon(Icons.insert_drive_file),
                      trailing: AppActionMenu(
                        key: ValueKey(file.path),
                        icon: Icons.more_vert,
                        label: 'Actions for $fileName',
                        actions: [
                          AppMenuAction(
                            label: 'Share',
                            icon: Icons.ios_share,
                            symbol: 'square.and.arrow.up',
                            onPressed: () => _shareFile(file),
                          ),
                          AppMenuAction(
                            label: 'Delete',
                            icon: Icons.delete,
                            symbol: 'trash',
                            isDestructive: true,
                            onPressed: () => manager.deleteLogFile(file),
                          ),
                        ],
                      ),
                      onTap: () => context.push(
                        '/settings/log-files/detail',
                        extra: file,
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}
