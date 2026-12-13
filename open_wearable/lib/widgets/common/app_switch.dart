import 'package:cupertino_native_better/cupertino_native_better.dart'
    show CNSwitch;
import 'package:material_ui/material_ui.dart';

import 'native_apple_controls.dart';

/// Uses the system switch on supported Apple versions and Flutter elsewhere.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    this.activeThumbColor,
    this.activeTrackColor,
    this.inactiveThumbColor,
    this.materialTapTargetSize,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;
  final Color? activeThumbColor;
  final Color? activeTrackColor;
  final Color? inactiveThumbColor;
  final MaterialTapTargetSize? materialTapTargetSize;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    if (supportsNativeAppleControls(context)) {
      return CNSwitch(
        value: value,
        semanticLabel: semanticLabel,
        enabled: onChanged != null,
        color: activeTrackColor,
        onChanged: onChanged ?? (_) {},
      );
    }

    return Switch.adaptive(
      value: value,
      onChanged: onChanged,
      activeThumbColor: activeThumbColor,
      activeTrackColor: activeTrackColor,
      inactiveThumbColor: inactiveThumbColor,
      materialTapTargetSize: materialTapTargetSize,
    );
  }
}

/// Preserves settings-row taps and gives the native switch an accessible name.
class AppSwitchListTile extends StatelessWidget {
  const AppSwitchListTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.secondary,
    this.contentPadding,
    this.dense,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Text title;
  final Widget? subtitle;
  final Widget? secondary;
  final EdgeInsetsGeometry? contentPadding;
  final bool? dense;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    if (!supportsNativeAppleControls(context)) {
      return SwitchListTile.adaptive(
        value: value,
        onChanged: onChanged,
        title: title,
        subtitle: subtitle,
        secondary: secondary,
        contentPadding: contentPadding,
        dense: dense,
      );
    }

    return ListTile(
      leading: secondary,
      title: title,
      subtitle: subtitle,
      enabled: onChanged != null,
      dense: dense,
      contentPadding: contentPadding,
      onTap: onChanged == null ? null : () => onChanged(!value),
      trailing: AppSwitch(
        value: value,
        onChanged: onChanged,
        semanticLabel: title.semanticsLabel ??
            title.data ??
            title.textSpan?.toPlainText() ??
            '',
      ),
    );
  }
}
