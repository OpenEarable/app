import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/common/app_navigation_bar.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/log_file_manager.dart';
import '../../models/logger.dart';
import 'log_file_detail_screen.dart';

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
    return Scaffold(
      appBar: AppNavigationBar(
        title: const Text('Log files'),
        actions: <Widget>[
          IconButton(
            padding: EdgeInsets.zero,
            icon: Icon(Icons.delete),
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
                  itemCount: files.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final file = files[index];
                    final stat = file.statSync();
                    final size = _formatBytes(stat.size);
                    final modified = stat.modified;

                    final subtitle =
                        '${modified.toLocal().toIso8601String()} • $size';

                    final fileName = file.path.split(Platform.pathSeparator).last;
                    return ListTile(
                      title: Text(fileName),
                      subtitle: Text(subtitle),
                      leading: const Icon(Icons.insert_drive_file),
                      trailing: PopupMenuButton<_LogFileAction>(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.more_vert),
                        tooltip: 'Actions for $fileName',
                        position: PopupMenuPosition.under,
                        onSelected: (action) async {
                          switch (action) {
                            case _LogFileAction.share:
                              await _shareFile(file);
                            case _LogFileAction.delete:
                              await manager.deleteLogFile(file);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: _LogFileAction.share,
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.ios_share),
                              title: Text('Share'),
                            ),
                          ),
                          PopupMenuItem(
                            value: _LogFileAction.delete,
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.delete),
                              title: Text('Delete'),
                            ),
                          ),
                        ],
                      ),
                      onTap: () => context.push(
                        '/view',
                        extra: LogFileDetailScreen(file: file),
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

/// Commands available for a single log file.
enum _LogFileAction { share, delete }
