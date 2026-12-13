import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/common/app_toolbar_button.dart';
import 'package:open_wearable/widgets/common/app_navigation_bar.dart';
import 'package:flutter/widget_previews.dart';
import 'package:provider/provider.dart';

import 'package:open_wearable/view_models/label_group_provider.dart';

import '../../../../models/labels/label.dart';
import '../../../../models/labels/label_group.dart';
import 'label_group_editor_page.dart';

/// A page that lists all label groups and allows managing them.
class LabelGroupsPage extends StatelessWidget {
  const LabelGroupsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LabelGroupProvider>();
    final groups = provider.labelGroups;
    final colorScheme = Theme.of(context).colorScheme;

    return AppScrollingScaffold(
      appBar: AppNavigationBar(
        title: const Text('Label Groups'),
        actions: [
          AppToolbarButton(
            label: 'Create',
            symbol: 'plus',
            icon: Icons.add,
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const LabelGroupEditorPage(),
                ),
              );
            },
          ),
        ],
      ),
      body: groups.isEmpty
          ? const Center(
              child: Text('No label groups yet. Tap + to create one.'),
            )
          : ListView.separated(
              itemCount: groups.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final group = groups[index];
                return ListTile(
                  title: Text(group.name),
                  subtitle: Text('${group.labels.length} labels'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  LabelGroupEditorPage(initialGroup: group),
                            ),
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: Icon(
                          Icons.delete_outline,
                          color: colorScheme.error,
                        ),
                        onPressed: () async {
                          final ok = await showAdaptiveDialog<bool>(
                                context: context,
                                barrierDismissible: true,
                                builder: (_) => AlertDialog.adaptive(
                                  title: const Text('Delete label group?'),
                                  content: Text(
                                    'Delete "${group.name}"? This cannot be undone.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor: colorScheme.error,
                                      ),
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              ) ??
                              false;

                          if (!ok) return;
                          if (!context.mounted) return;
                          await context
                              .read<LabelGroupProvider>()
                              .deleteGroup(group);
                        },
                      ),
                    ],
                  ),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            LabelGroupEditorPage(initialGroup: group),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

@Preview(name: 'LabelGroupsPage')
Widget labelGroupsPagePreview() {
  final provider = LabelGroupProvider();
  provider.addOrUpdateGroup(
    LabelGroup(
      name: 'Activities',
      labels: [
        Label(name: 'Walking', color: Colors.green),
        Label(name: 'Running', color: Colors.red),
      ],
    ),
  );
  provider.addOrUpdateGroup(
    LabelGroup(
      name: 'Postures',
      labels: [
        Label(name: 'Sitting', color: Colors.blue),
        Label(name: 'Standing', color: Colors.orange),
      ],
    ),
  );
  return ChangeNotifierProvider<LabelGroupProvider>.value(
    value: provider,
    child: const Scaffold(
      body: LabelGroupsPage(),
    ),
  );
}
