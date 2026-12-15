import 'package:cupertino_native_better/cupertino_native_better.dart'
    show
        CNTabBar,
        CNTabBarItem,
        CNToolbarGroupRole,
        CNToolbarSegment,
        CNToolbarSegmentedGroup;
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoButton, CupertinoTabBar, CupertinoTheme;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:open_wearable/apps/widgets/apps_page.dart';
import 'package:open_wearable/widgets/common/app_window_title_bar.dart';
import 'package:open_wearable/widgets/common/native_apple_controls.dart';
import 'package:open_wearable/widgets/devices/devices_page.dart';
import 'package:open_wearable/widgets/home_page_overview.dart';
import 'package:open_wearable/widgets/settings/settings_page.dart';

import 'sensors/sensor_page.dart';

const int _overviewIndex = 0;
const int _devicesIndex = 1;
const int _sensorsIndex = 2;
const int _sectionCount = 5;

const double _largeScreenBreakpoint = 960;
const String _appIconAsset =
    'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png';

/// Displays the main tab or sidebar chrome around the active section.
class HomePage extends StatefulWidget {
  final int initialSectionIndex;

  /// The app router supplies a shell. The screenshot preview can host pages directly.
  final StatefulNavigationShell? navigationShell;

  const HomePage({
    super.key,
    this.initialSectionIndex = _overviewIndex,
    this.navigationShell,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final SensorPageController _sensorPageController;
  late final List<_HomeDestination> _destinations;
  late final List<Widget> _sections;
  final _sectionContainerKey = GlobalKey();
  int _previewIndex = _overviewIndex;

  int get _selectedIndex =>
      widget.navigationShell?.currentIndex ?? _previewIndex;

  int _normalizeSectionIndex(int requested) {
    return (requested >= _overviewIndex && requested < _sectionCount)
        ? requested
        : _overviewIndex;
  }

  @override
  void initState() {
    super.initState();

    _previewIndex = _normalizeSectionIndex(widget.initialSectionIndex);

    _sensorPageController = SensorPageController();

    _destinations = const [
      _HomeDestination(
        title: 'Overview',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
      ),
      _HomeDestination(
        title: 'Devices',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
      ),
      _HomeDestination(
        title: 'Sensors',
        icon: Icons.ssid_chart_outlined,
        selectedIcon: Icons.ssid_chart,
      ),
      _HomeDestination(
        title: 'Apps',
        icon: Icons.apps_outlined,
        selectedIcon: Icons.apps,
      ),
      _HomeDestination(
        title: 'Settings',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
      ),
    ];

    if (widget.navigationShell != null) return;

    _sections = [
      OverviewPage(
        onDeviceSectionRequested: () => _jumpToSection(_devicesIndex),
        onConnectRequested: _openConnectDevices,
        onSensorTabRequested: _openSensorsTab,
      ),
      const DevicesPage(),
      SensorPage(controller: _sensorPageController),
      const AppsPage(),
      SettingsPage(
        onLogsRequested: _openLogFiles,
        onConnectRequested: _openConnectDevices,
        onGeneralSettingsRequested: _openGeneralSettings,
        onConnectorsRequested: _openConnectors,
      ),
    ];
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSectionIndex == widget.initialSectionIndex) {
      return;
    }

    _previewIndex = _normalizeSectionIndex(widget.initialSectionIndex);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final platform = Theme.of(context).platform;
        if (platform == TargetPlatform.macOS) {
          if (AppWindowTitleBar.isSupported &&
              supportsNativeAppleControls(context)) {
            return _buildMacLayout(showLabels: constraints.maxWidth >= 760);
          }
          return _buildCupertinoSidebar(context);
        }
        final useCupertino = platform == TargetPlatform.iOS;
        if (constraints.maxWidth >= _largeScreenBreakpoint) {
          if (useCupertino) return _buildCupertinoSidebar(context);
          return _buildLargeScreenLayout(context);
        }
        return _buildCompactLayout(context, useCupertino: useCupertino);
      },
    );
  }

  /// Keeps section navigation in the window toolbar at every Mac window width.
  Widget _buildMacLayout({required bool showLabels}) {
    return AppWindowSectionNavigation(
      item: CNToolbarSegmentedGroup(
        id: 'app-sections',
        label: 'App sections',
        role: CNToolbarGroupRole.tabs,
        centered: true,
        selectedIndices: {_selectedIndex},
        onSelected: _selectSection,
        segments: [
          for (final (index, destination) in _destinations.indexed)
            CNToolbarSegment(
              label: destination.title,
              tooltip: destination.title,
              customIcon: showLabels
                  ? null
                  : index == _selectedIndex
                      ? destination.selectedIcon
                      : destination.icon,
            ),
        ],
      ),
      child: _buildSections(),
    );
  }

  /// Builds compact navigation while keeping the same set of mounted pages.
  Widget _buildCompactLayout(
    BuildContext context, {
    required bool useCupertino,
  }) {
    final nativeTabs = useCupertino && supportsNativeAppleControls(context);
    final iosNativeTabs =
        nativeTabs && Theme.of(context).platform == TargetPlatform.iOS;
    final keyboardVisible =
        iosNativeTabs && MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      extendBody: iosNativeTabs,
      body: _buildSections(),
      bottomNavigationBar: keyboardVisible
          ? null
          : nativeTabs
              ? _buildNativeTabBar(context)
              : useCupertino
                  ? CupertinoTabBar(
                      currentIndex: _selectedIndex,
                      onTap: _selectSection,
                      items: [
                        for (final destination in _destinations)
                          BottomNavigationBarItem(
                            icon: Icon(destination.icon),
                            activeIcon: Icon(destination.selectedIcon),
                            label: destination.title,
                          ),
                      ],
                    )
                  : NavigationBar(
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: _selectSection,
                      destinations: [
                        for (final destination in _destinations)
                          NavigationDestination(
                            icon: Icon(destination.icon),
                            selectedIcon: Icon(destination.selectedIcon),
                            label: destination.title,
                          ),
                      ],
                    ),
    );
  }

  /// Lets the native bar manage the home-indicator clearance itself: its
  /// measured height already includes the bottom safe area on iOS 26, so
  /// adding Flutter padding underneath would push the glass capsule too far
  /// up. `SafeArea(top: false)` only covers the landscape side insets and
  /// keeps the bottom inset deterministic for the native view.
  Widget _buildNativeTabBar(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      child: CNTabBar(
        currentIndex: _selectedIndex,
        onTap: _selectSection,
        items: [
          for (final destination in _destinations)
            CNTabBarItem(
              label: destination.title,
              customIcon: destination.icon,
              activeCustomIcon: destination.selectedIcon,
            ),
        ],
      ),
    );
  }

  /// Builds a labeled Apple sidebar for wide windows and tablets.
  Widget _buildCupertinoSidebar(BuildContext context) {
    final theme = CupertinoTheme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            SizedBox(
              width: 200,
              child: ColoredBox(
                color: theme.barBackgroundColor,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 8, 8, 16),
                      child: _AppRailLogo(extended: true),
                    ),
                    for (final (index, destination) in _destinations.indexed)
                      Semantics(
                        selected: _selectedIndex == index,
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          foregroundColor: theme.textTheme.textStyle.color,
                          color: _selectedIndex == index
                              ? theme.primaryColor.withValues(alpha: 0.15)
                              : null,
                          onPressed: () => _selectSection(index),
                          child: Row(
                            children: [
                              Icon(
                                _selectedIndex == index
                                    ? destination.selectedIcon
                                    : destination.icon,
                              ),
                              const SizedBox(width: 8),
                              Flexible(child: Text(destination.title)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _buildSections()),
          ],
        ),
      ),
    );
  }

  Widget _buildLargeScreenLayout(BuildContext context) {
    final bool useExtendedRail = MediaQuery.of(context).size.width >= 1280;

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _selectSection,
              labelType: useExtendedRail ? null : NavigationRailLabelType.all,
              extended: useExtendedRail,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: _AppRailLogo(extended: useExtendedRail),
              ),
              destinations: _destinations
                  .map(
                    (destination) => NavigationRailDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.selectedIcon),
                      label: Text(destination.title),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _buildSections()),
          ],
        ),
      ),
    );
  }

  /// Keeps the active navigator mounted when the window changes layout.
  Widget _buildSections() => KeyedSubtree(
        key: _sectionContainerKey,
        child: widget.navigationShell ??
            IndexedStack(
              index: _selectedIndex,
              children: [
                for (final (index, section) in _sections.indexed)
                  TickerMode(enabled: index == _selectedIndex, child: section),
              ],
            ),
      );

  void _jumpToSection(int index) {
    if (!mounted) return;
    _selectSection(index);
  }

  /// Restores the selected branch's stack when switching sections.
  void _selectSection(int index) {
    if (index < 0 || index >= _sectionCount || index == _selectedIndex) return;
    final shell = widget.navigationShell;
    if (shell != null) {
      shell.goBranch(index);
    } else {
      setState(() => _previewIndex = index);
    }
  }

  void _openConnectDevices() {
    if (!mounted) return;
    context.push('/connect-devices');
  }

  void _openSensorsTab(int tabIndex) {
    if (!mounted) return;
    _selectSection(_sensorsIndex);
    _sensorPageController.openTab(tabIndex);
  }

  void _openLogFiles() {
    if (!mounted) return;
    context.push('/log-files');
  }

  void _openGeneralSettings() {
    if (!mounted) return;
    context.push('/settings/general');
  }

  void _openConnectors() {
    if (!mounted) return;
    context.push('/settings/connectors');
  }
}

class _HomeDestination {
  final String title;
  final IconData icon;
  final IconData selectedIcon;

  const _HomeDestination({
    required this.title,
    required this.icon,
    required this.selectedIcon,
  });
}

class _AppRailLogo extends StatelessWidget {
  final bool extended;

  const _AppRailLogo({
    required this.extended,
  });

  @override
  Widget build(BuildContext context) {
    final icon = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.asset(
        _appIconAsset,
        width: 32,
        height: 32,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'OpenWearables app icon',
      ),
    );

    if (!extended) {
      return icon;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            'OpenWearables',
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ],
    );
  }
}
