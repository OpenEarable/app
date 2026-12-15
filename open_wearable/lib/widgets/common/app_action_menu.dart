import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

/// An action shared by the native Apple menu and the Flutter popup.
class AppMenuAction {
  const AppMenuAction({
    required this.label,
    required this.icon,
    required this.symbol,
    required this.onPressed,
    this.isDestructive = false,
  });

  final String label;
  final IconData icon;
  final String symbol;
  final Future<void> Function() onPressed;
  final bool isDestructive;
}

/// Shows the system menu on supported Apple versions and an anchored popup elsewhere.
class AppActionMenu extends StatelessWidget {
  const AppActionMenu({
    super.key,
    required this.label,
    required this.actions,
    required this.icon,
  });

  final String label;
  final List<AppMenuAction> actions;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    if (!kIsWeb &&
        (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) &&
        PlatformVersion.shouldUseNativeControls) {
      return CNPopupMenuButton.icon(
        buttonIcon: const CNSymbol('ellipsis'),
        buttonStyle: CNButtonStyle.plain,
        semanticLabel: label,
        preserveTopToBottomOrder: true,
        items: [
          for (final action in actions)
            CNPopupMenuItem(
              label: action.label,
              icon: CNSymbol(action.symbol),
              isDestructive: action.isDestructive,
            ),
        ],
        onSelected: (index) async {
          if (!context.mounted || index < 0 || index >= actions.length) return;
          await actions[index].onPressed();
        },
      );
    }

    return PopupMenuButton<AppMenuAction>(
      icon: Icon(icon),
      tooltip: label,
      position: PopupMenuPosition.under,
      onSelected: (action) async {
        if (context.mounted) await action.onPressed();
      },
      itemBuilder: (context) => [
        for (final action in actions)
          PopupMenuItem(
            value: action,
            child: Row(
              children: [
                Icon(action.icon),
                const SizedBox(width: 12),
                Flexible(child: Text(action.label)),
              ],
            ),
          ),
      ],
    );
  }
}
