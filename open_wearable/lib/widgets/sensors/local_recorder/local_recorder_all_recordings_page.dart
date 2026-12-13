import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/common/app_toolbar_button.dart';
import 'package:open_wearable/widgets/common/app_navigation_bar.dart';
import 'package:open_wearable/widgets/sensors/local_recorder/local_recorder_file_actions.dart';
import 'package:open_wearable/widgets/sensors/local_recorder/local_recorder_models.dart';
import 'package:open_wearable/widgets/sensors/local_recorder/local_recorder_recording_folder_card.dart';
import 'package:open_wearable/widgets/sensors/local_recorder/local_recorder_storage.dart';
import 'package:open_wearable/widgets/sensors/sensor_page_spacing.dart';

class LocalRecorderAllRecordingsPage extends StatefulWidget {
  final bool isRecording;

  const LocalRecorderAllRecordingsPage({
    super.key,
    required this.isRecording,
  });

  @override
  State<LocalRecorderAllRecordingsPage> createState() =>
      _LocalRecorderAllRecordingsPageState();
}

class _LocalRecorderAllRecordingsPageState
    extends State<LocalRecorderAllRecordingsPage> {
  final Set<String> _expandedFolders = {};
  final Set<String> _selectedFolderPaths = {};
  List<LocalRecorderRecordingFolder> _recordings =
      <LocalRecorderRecordingFolder>[];
  bool _isLoading = true;
  bool _isBusy = false;
  bool _isSelectionMode = false;

  bool get _selectionMode => _isSelectionMode;

  @override
  void initState() {
    super.initState();
    _loadRecordings();
  }

  Future<void> _loadRecordings() async {
    final recordings = await listRecordingFolders();
    if (!mounted) return;
    setState(() {
      _recordings = recordings;
      _expandedFolders.removeWhere(
        (path) => !_recordings.any((entry) => entry.path == path),
      );
      _selectedFolderPaths.removeWhere(
        (path) => !_recordings.any((entry) => entry.path == path),
      );
      _isLoading = false;
    });
  }

  Future<void> _shareFolder(LocalRecorderRecordingFolder folder) async {
    try {
      await localRecorderShareFolder(folder);
    } catch (e) {
      await _showErrorDialog('Failed to share folder: $e');
    }
  }

  Future<void> _shareFile(LocalRecorderRecordingFile file) async {
    try {
      await localRecorderShareFile(file);
    } catch (e) {
      await _showErrorDialog('Failed to share file: $e');
    }
  }

  Future<void> _openFile(LocalRecorderRecordingFile file) async {
    try {
      await localRecorderOpenRecordingFile(file);
    } catch (_) {
      await _showErrorDialog(
        'Could not open this recording. Use Share file to open it with another app.',
      );
    }
  }

  Future<void> _shareSelectedFolders() async {
    if (_isBusy || _selectedFolderPaths.isEmpty) return;
    setState(() => _isBusy = true);
    try {
      for (final path in _selectedFolderPaths) {
        final folder = _recordings.firstWhere((entry) => entry.path == path);
        await localRecorderShareFolder(folder);
      }
    } catch (e) {
      await _showErrorDialog('Failed to share selected recordings: $e');
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _deleteSelectedFolders() async {
    if (_isBusy || _selectedFolderPaths.isEmpty) return;

    final count = _selectedFolderPaths.length;
    final shouldDelete = await showAdaptiveDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (_) => AlertDialog.adaptive(
            title: Text('Delete recordings?'),
            content: Text(
              'This will permanently delete $count recording folder${count == 1 ? '' : 's'}.',
            ),
            actions: [
              TextButton(
                child: Text('Cancel'),
                onPressed: () => Navigator.pop(context, false),
              ),
              TextButton(
                child: Text('Delete'),
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
        ) ??
        false;

    if (!shouldDelete) return;

    setState(() => _isBusy = true);
    try {
      for (final path in _selectedFolderPaths.toList()) {
        await deleteRecordingFolder(path);
      }
      _selectedFolderPaths.clear();
      _isSelectionMode = false;
      await _loadRecordings();
    } catch (e) {
      await _showErrorDialog('Failed to delete selected recordings: $e');
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _deleteSingleFolder(LocalRecorderRecordingFolder folder) async {
    final name = folder.name;
    final shouldDelete = await showAdaptiveDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (_) => AlertDialog.adaptive(
            title: Text('Delete recording?'),
            content: Text(
              'This will permanently delete "$name" and all contained files.',
            ),
            actions: [
              TextButton(
                child: Text('Cancel'),
                onPressed: () => Navigator.pop(context, false),
              ),
              TextButton(
                child: Text('Delete'),
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
        ) ??
        false;

    if (!shouldDelete) return;
    try {
      await deleteRecordingFolder(folder.path);
      if (!mounted) return;
      setState(() {
        _expandedFolders.remove(folder.path);
        _selectedFolderPaths.remove(folder.path);
        _recordings.removeWhere((entry) => entry.path == folder.path);
      });
    } catch (e) {
      await _showErrorDialog('Failed to delete recording: $e');
    }
  }

  Future<void> _showErrorDialog(String message) async {
    if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AppScrollingScaffold(
      appBar: AppNavigationBar(
        title: Text(
          _selectionMode && _selectedFolderPaths.isNotEmpty
              ? '${_selectedFolderPaths.length} selected'
              : 'All recordings',
        ),
        actions: [
          if (_selectionMode && _selectedFolderPaths.isNotEmpty)
            AppToolbarButton(
              label: 'Share selected recordings',
              symbol: 'square.and.arrow.up',
              icon: Icons.ios_share,
              onPressed: _isBusy ? null : _shareSelectedFolders,
            ),
          if (_selectionMode && _selectedFolderPaths.isNotEmpty)
            AppToolbarButton(
              label: 'Delete selected recordings',
              symbol: 'trash',
              icon: Icons.delete_outline,
              color: colorScheme.error,
              onPressed: _isBusy ? null : _deleteSelectedFolders,
            ),
          if (_selectionMode)
            AppToolbarButton(
              label: 'Cancel selection',
              symbol: 'xmark',
              icon: Icons.close,
              onPressed: _isBusy
                  ? null
                  : () => setState(() {
                        _selectedFolderPaths.clear();
                        _isSelectionMode = false;
                      }),
            ),
          if (!_selectionMode)
            AppToolbarButton(
              label: 'Select recordings',
              symbol: 'checklist',
              icon: Icons.checklist,
              onPressed: _isBusy
                  ? null
                  : () => setState(() {
                        _isSelectionMode = true;
                      }),
            ),
          AppToolbarButton(
            label: 'Refresh recordings',
            symbol: 'arrow.clockwise',
            icon: Icons.refresh,
            onPressed: _isBusy ? null : _loadRecordings,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator.adaptive())
          : RefreshIndicator.adaptive(
              onRefresh: _loadRecordings,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: SensorPageSpacing.pageListPadding.add(
                  EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                ),
                itemCount: _recordings.length,
                itemBuilder: (context, index) {
                  final folder = _recordings[index];
                  final isCurrent = widget.isRecording && index == 0;
                  final isExpanded = _expandedFolders.contains(folder.path);
                  final files = isExpanded
                      ? folder.files
                      : <LocalRecorderRecordingFile>[];
                  final isSelected = _selectedFolderPaths.contains(folder.path);

                  return LocalRecorderRecordingFolderCard(
                    folder: folder,
                    isCurrentRecording: isCurrent,
                    isExpanded: isExpanded,
                    files: files,
                    updatedLabel:
                        'Updated ${localRecorderFormatDateTime(folder.updatedAt)}',
                    selectionMode: _selectionMode,
                    isSelected: isSelected,
                    onSelectionToggle: isCurrent
                        ? null
                        : () {
                            setState(() {
                              if (isSelected) {
                                _selectedFolderPaths.remove(folder.path);
                              } else {
                                _selectedFolderPaths.add(folder.path);
                              }
                              if (_selectedFolderPaths.isEmpty) {
                                _isSelectionMode = false;
                              }
                            });
                          },
                    onToggleExpanded: () {
                      setState(() {
                        if (isExpanded) {
                          _expandedFolders.remove(folder.path);
                        } else {
                          _expandedFolders.add(folder.path);
                        }
                      });
                    },
                    onShareFolder: () => _shareFolder(folder),
                    onDeleteFolder: () => _deleteSingleFolder(folder),
                    onShareFile: _shareFile,
                    onOpenFile: _openFile,
                    formatFileSize: localRecorderFormatFileSize,
                  );
                },
              ),
            ),
    );
  }
}
