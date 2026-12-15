import 'dart:async';

import 'package:cupertino_native_better/cupertino_native_better.dart'
    show CNToolbar, CNToolbarItem, CNToolbarStyle;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Installs the AppKit window title bar above the shared Flutter content.
class AppWindowTitleBar extends StatefulWidget {
  const AppWindowTitleBar({
    super.key,
    required this.child,
    this.title = 'OpenWearables',
    this.items = const [],
  }) : _syncBackground = false;

  /// Sets the AppKit window's background from the app-level Flutter theme.
  const AppWindowTitleBar.root({super.key, required this.child})
      : title = 'OpenWearables',
        items = const [],
        _syncBackground = true;

  final Widget child;
  final String title;
  final List<CNToolbarItem> items;
  final bool _syncBackground;

  /// Restricts the window toolbar to the native macOS build.
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  @override
  State<AppWindowTitleBar> createState() => _AppWindowTitleBarState();
}

class _AppWindowTitleBarState extends State<AppWindowTitleBar> {
  static const _window = MethodChannel('open_wearable/window_appearance');
  Color? _background;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppWindowTitleBar.isSupported || !widget._syncBackground) return;

    final background = Theme.of(context).scaffoldBackgroundColor;
    if (_background == background) return;
    _background = background;
    unawaited(
      _window.invokeMethod<void>('setBackground', background.toARGB32()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!AppWindowTitleBar.isSupported) return widget.child;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned(
          top: 0,
          left: 0,
          child: CNToolbar(
            title: widget.title,
            style: CNToolbarStyle.unifiedCompact,
            items: widget.items,
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// Shares the shell's section selector with each active page's window toolbar.
class AppWindowSectionNavigation extends InheritedWidget {
  const AppWindowSectionNavigation({
    super.key,
    required this.item,
    required super.child,
  });

  final CNToolbarItem item;

  /// Returns the selector when this page belongs to the home navigation shell.
  static CNToolbarItem? maybeItemOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AppWindowSectionNavigation>()
      ?.item;

  @override
  bool updateShouldNotify(AppWindowSectionNavigation oldWidget) =>
      item != oldWidget.item;
}
