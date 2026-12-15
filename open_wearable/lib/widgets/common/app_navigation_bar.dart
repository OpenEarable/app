import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoLocalizations,
        CupertinoNavigationBar,
        CupertinoSliverNavigationBar,
        NavigationBarBottomMode;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_toolbar_button.dart';
import 'app_window_title_bar.dart';
import 'native_apple_controls.dart';

/// Uses the platform's navigation bar with shared page titles and actions.
class AppNavigationBar extends StatelessWidget implements PreferredSizeWidget {
  const AppNavigationBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.transitionBetweenRoutes = false,
  });

  final Widget title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool automaticallyImplyLeading;

  /// Pairs this header with another opted-in header during iOS route changes.
  final bool transitionBetweenRoutes;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  /// Returns whether this page uses Apple navigation styling.
  static bool usesCupertino(BuildContext context) =>
      switch (Theme.of(context).platform) {
        TargetPlatform.iOS || TargetPlatform.macOS => true,
        _ => false,
      };

  @override
  Widget build(BuildContext context) {
    if (!usesCupertino(context)) {
      return AppBar(
        title: title,
        leading: leading,
        automaticallyImplyLeading: automaticallyImplyLeading,
        actions: actions,
      );
    }
    return _buildCupertino(context);
  }

  /// Builds a collapsing Apple header or a pinned Material header.
  Widget buildSliver(
    BuildContext context, {
    PreferredSizeWidget? bottom,
    bool scrolledUnder = false,
  }) {
    if (!usesCupertino(context)) {
      return SliverAppBar(
        title: title,
        leading: leading,
        automaticallyImplyLeading: automaticallyImplyLeading,
        actions: actions,
        pinned: true,
        forceElevated: scrolledUnder,
        bottom: bottom,
      );
    }

    return _buildCupertino(context, collapses: true, bottom: bottom);
  }

  /// Shares the native Back command and the toolbar surface across header types.
  Widget _buildCupertino(
    BuildContext context, {
    bool collapses = false,
    PreferredSizeWidget? bottom,
  }) {
    final route = ModalRoute.of(context);
    final windowRoute =
        AppWindowTitleBar.isSupported && route is PageRoute ? route : null;
    final windowBack = _windowBackButton(context, windowRoute);
    final impliesLeading = automaticallyImplyLeading && windowBack == null;
    final sections = windowRoute == null
        ? null
        : AppWindowSectionNavigation.maybeItemOf(context);
    final trailing = _buildCupertinoActions(
      context,
      route: windowRoute,
      nativeBack: windowBack,
    );
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final useSystemBack = isIOS &&
        supportsNativeAppleControls(context) &&
        leading == null &&
        automaticallyImplyLeading &&
        route is PageRoute &&
        route.canPop &&
        !route.fullscreenDialog;
    final effectiveLeading = useSystemBack
        ? _IOSSystemBackButton(
            onBack: () {
              if (route.isCurrent) route.navigator?.maybePop();
            },
          )
        : leading;
    final toolbarBottom = isIOS ? _withToolbarClearance(bottom) : bottom;
    final background = Theme.of(context).scaffoldBackgroundColor;

    if (!collapses) {
      return CupertinoNavigationBar(
        middle: title,
        leading: effectiveLeading,
        automaticallyImplyLeading: impliesLeading,
        transitionBetweenRoutes: transitionBetweenRoutes && isIOS,
        backgroundColor: background,
        border: null,
        trailing: trailing,
        bottom: toolbarBottom,
      );
    }

    if (windowRoute?.isFirst == true && sections != null && leading == null) {
      return PinnedHeaderSliver(
        child: ColoredBox(
          color: background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
              if (toolbarBottom != null) toolbarBottom,
            ],
          ),
        ),
      );
    }

    return CupertinoSliverNavigationBar(
      largeTitle: title,
      alwaysShowMiddle: false,
      leading: effectiveLeading,
      automaticallyImplyLeading: impliesLeading,
      transitionBetweenRoutes: transitionBetweenRoutes && isIOS,
      backgroundColor: background.withValues(alpha: 0.78),
      border: null,
      trailing: trailing,
      bottom: toolbarBottom,
      bottomMode: toolbarBottom == null ? null : NavigationBarBottomMode.always,
    );
  }

  /// Extends the toolbar background without shrinking the button hit targets.
  PreferredSizeWidget _withToolbarClearance(PreferredSizeWidget? bottom) {
    const clearance = 6.0;
    return PreferredSize(
      preferredSize:
          Size.fromHeight(clearance + (bottom?.preferredSize.height ?? 0)),
      child: Padding(
        padding: const EdgeInsets.only(top: clearance),
        child: bottom ?? const SizedBox.shrink(),
      ),
    );
  }

  /// Publishes Back or Cancel to the Mac window toolbar.
  AppToolbarButton? _windowBackButton(
    BuildContext context,
    PageRoute<dynamic>? route,
  ) {
    if (leading != null ||
        !automaticallyImplyLeading ||
        route == null ||
        !route.impliesAppBarDismissal) {
      return null;
    }

    final localizations = CupertinoLocalizations.of(context);
    final close = route.fullscreenDialog;
    return AppToolbarButton(
      label: close
          ? localizations.cancelButtonLabel
          : localizations.backButtonLabel,
      icon: close ? Icons.close : Icons.arrow_back_ios_new,
      symbol: close ? 'xmark' : 'chevron.backward',
      onPressed: () {
        if (route.isCurrent) route.navigator?.maybePop();
      },
    );
  }

  /// Keeps status widgets inline and publishes page commands to the Mac window.
  Widget? _buildCupertinoActions(
    BuildContext context, {
    required PageRoute<dynamic>? route,
    required AppToolbarButton? nativeBack,
  }) {
    final windowActions = route != null
        ? actions?.whereType<AppToolbarButton>().toList() ?? []
        : <AppToolbarButton>[];
    final inlineActions = [
      for (final action in actions ?? const <Widget>[])
        if (!windowActions.contains(action)) action,
    ];
    final trailing = inlineActions.isEmpty
        ? null
        : Material(
            type: MaterialType.transparency,
            child: Row(mainAxisSize: MainAxisSize.min, children: inlineActions),
          );
    if (route == null) return trailing;

    final pageTitle = title;
    final sections = AppWindowSectionNavigation.maybeItemOf(context);
    return AppWindowTitleBar(
      title: (pageTitle is Text ? pageTitle.data : null) ?? 'OpenWearables',
      items: [
        if (nativeBack != null)
          nativeBack.windowItem(
            pageIsCurrent: route.isCurrent,
            isNavigational: true,
          ),
        if (sections != null) sections,
        for (final action in windowActions)
          action.windowItem(pageIsCurrent: route.isCurrent),
      ],
      child: trailing ?? const SizedBox.shrink(),
    );
  }
}

/// Forwards UIKit's back action to the Flutter navigator that owns this page.
class _IOSSystemBackButton extends StatefulWidget {
  const _IOSSystemBackButton({required this.onBack});

  final VoidCallback onBack;

  @override
  State<_IOSSystemBackButton> createState() => _IOSSystemBackButtonState();
}

class _IOSSystemBackButtonState extends State<_IOSSystemBackButton> {
  static const _viewType = 'open_wearable/system_back_button';
  MethodChannel? _channel;

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  /// Routes the native back event through the current widget callback.
  void _connect(int id) {
    if (!mounted) return;
    _channel?.setMethodCallHandler(null);
    _channel = MethodChannel('$_viewType/$id')
      ..setMethodCallHandler((call) async {
        if (call.method == 'back') widget.onBack();
      });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 76,
        height: 44,
        child: UiKitView(
          viewType: _viewType,
          layoutDirection: Directionality.of(context),
          onPlatformViewCreated: _connect,
        ),
      );
}

/// Adds a collapsing title to pages with a primary vertical scroll view.
class AppScrollingScaffold extends StatelessWidget {
  const AppScrollingScaffold({
    super.key,
    required this.appBar,
    required this.body,
  });

  final AppNavigationBar appBar;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    if (!AppNavigationBar.usesCupertino(context)) {
      return Scaffold(appBar: appBar, body: body);
    }

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (context, scrolledUnder) => [
          appBar.buildSliver(context),
        ],
        body: Builder(
          builder: (context) => MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: body,
          ),
        ),
      ),
    );
  }
}
