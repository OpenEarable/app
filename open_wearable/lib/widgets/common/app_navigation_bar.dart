import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoNavigationBar;
import 'package:material_ui/material_ui.dart';

/// Uses the platform's navigation bar with shared page titles and actions.
class AppNavigationBar extends StatelessWidget implements PreferredSizeWidget {
  const AppNavigationBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.automaticallyImplyLeading = true,
  });

  final Widget title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool automaticallyImplyLeading;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    switch (Theme.of(context).platform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return Material(
          type: MaterialType.transparency,
          child: CupertinoNavigationBar(
            middle: title,
            leading: leading,
            automaticallyImplyLeading: automaticallyImplyLeading,
            transitionBetweenRoutes: false,
            trailing: actions == null
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: actions!),
          ),
        );
      default:
        return AppBar(
          title: title,
          leading: leading,
          automaticallyImplyLeading: automaticallyImplyLeading,
          actions: actions,
        );
    }
  }
}
