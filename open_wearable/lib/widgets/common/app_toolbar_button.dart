import 'package:cupertino_native_better/cupertino_native_better.dart'
    show CNButton, CNButtonConfig, CNButtonStyle, CNSymbol, CNToolbarButton;
import 'package:material_ui/material_ui.dart';

import 'native_apple_controls.dart';

/// Shares a toolbar command between native Apple controls and Flutter buttons.
class AppToolbarButton extends StatelessWidget {
  const AppToolbarButton({
    super.key,
    required this.label,
    required this.icon,
    this.symbol,
    required this.onPressed,
    this.color,
  });

  final String label;
  final IconData icon;
  final String? symbol;
  final VoidCallback? onPressed;
  final Color? color;

  /// Supplies a system symbol when available, otherwise keeps the original icon.
  CNSymbol? get _nativeSymbol =>
      symbol == null ? null : CNSymbol(symbol!, color: color);

  /// Creates the AppKit item for a top-level page's window toolbar.
  CNToolbarButton windowItem({
    required bool pageIsCurrent,
    bool isNavigational = false,
  }) =>
      CNToolbarButton(
        label: label,
        tooltip: label,
        icon: _nativeSymbol,
        customIcon: symbol == null ? icon : null,
        enabled: pageIsCurrent && onPressed != null,
        isNavigational: isNavigational,
        onPressed: pageIsCurrent ? onPressed : null,
      );

  @override
  Widget build(BuildContext context) {
    if (supportsNativeAppleControls(context)) {
      return CNButton.icon(
        icon: _nativeSymbol,
        customIcon: symbol == null ? icon : null,
        semanticLabel: label,
        enabled: onPressed != null,
        onPressed: onPressed,
        config: CNButtonConfig(
          style: Theme.of(context).platform == TargetPlatform.iOS
              ? CNButtonStyle.glass
              : CNButtonStyle.plain,
        ),
      );
    }

    return IconButton(
      icon: Icon(icon, color: color),
      tooltip: label,
      onPressed: onPressed,
    );
  }
}
