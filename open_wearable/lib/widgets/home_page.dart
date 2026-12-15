import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoButton, CupertinoTabBar, CupertinoTheme;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:open_wearable/apps/widgets/apps_page.dart';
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

class HomePage extends StatefulWidget {
  final int initialSectionIndex;

  const HomePage({super.key, this.initialSectionIndex = _overviewIndex});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final SensorPageController _sensorPageController;
  late final List<_HomeDestination> _destinations;
  late final List<Widget> _sections;
  int _selectedIndex = _overviewIndex;

  int _normalizeSectionIndex(int requested) {
    return (requested >= _overviewIndex && requested < _sectionCount)
        ? requested
        : _overviewIndex;
  }

  @override
  void initState() {
    super.initState();

    _selectedIndex = _normalizeSectionIndex(widget.initialSectionIndex);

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

    _selectedIndex = _normalizeSectionIndex(widget.initialSectionIndex);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final platform = Theme.of(context).platform;
        final useCupertino =
            platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
        if (constraints.maxWidth >= _largeScreenBreakpoint) {
          if (useCupertino) return _buildCupertinoSidebar(context);
          return _buildLargeScreenLayout(context);
        }
        return _buildCompactLayout(useCupertino: useCupertino);
      },
    );
  }

  /// Builds compact navigation while keeping the same set of mounted pages.
  Widget _buildCompactLayout({required bool useCupertino}) {
    return Scaffold(
      body: _buildSections(),
      bottomNavigationBar: useCupertino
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

  /// Keeps inactive sections mounted so tab switches preserve their state.
  Widget _buildSections() => IndexedStack(
        index: _selectedIndex,
        children: _sections,
      );

  void _jumpToSection(int index) {
    if (!mounted) return;
    _selectSection(index);
  }

  void _selectSection(int index) {
    if (index < 0 || index >= _sections.length) return;

    if (_selectedIndex != index) {
      setState(() {
        _selectedIndex = index;
      });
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
