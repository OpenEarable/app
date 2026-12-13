import 'package:cupertino_native_better/cupertino_native_better.dart'
    show CNTabBarRouteObserver;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/models/app_upgrade_registry.dart';
import 'package:open_wearable/apps/widgets/apps_page.dart';
import 'package:open_wearable/widgets/devices/connect_devices_page.dart';
import 'package:open_wearable/widgets/devices/devices_page.dart';
import 'package:open_wearable/widgets/devices/device_detail/device_detail_page.dart';
import 'package:open_wearable/widgets/fota/firmware_update.dart';
import 'package:open_wearable/widgets/fota/fota_slots_page.dart';
import 'package:open_wearable/widgets/fota/fota_warning_page.dart';
import 'package:open_wearable/widgets/home_page.dart';
import 'package:open_wearable/widgets/home_page_overview.dart';
import 'package:open_wearable/widgets/logging/log_file_detail_screen.dart';
import 'package:open_wearable/widgets/logging/log_files_screen.dart';
import 'package:open_wearable/widgets/sensors/local_recorder/local_recorder_all_recordings_page.dart';
import 'package:open_wearable/widgets/sensors/sensor_page.dart';
import 'package:open_wearable/widgets/settings/connectors_page.dart';
import 'package:open_wearable/widgets/settings/general_settings_page.dart';
import 'package:open_wearable/widgets/settings/settings_page.dart';
import 'package:open_wearable/widgets/startup/startup_loading_page.dart';
import 'package:open_wearable/widgets/updates/app_upgrade_history_page.dart';
import 'dart:io' show File, Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:open_wearable/widgets/updates/app_upgrade_page.dart';

/// Global navigator key for go_router
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();
VoidCallback? startupRouteReadyCallback;
bool _unsupportedFotaDialogVisible = false;

void _showUnsupportedFotaDialog() {
  if (_unsupportedFotaDialogVisible) {
    return;
  }
  _unsupportedFotaDialogVisible = true;

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) {
      _unsupportedFotaDialogVisible = false;
      return;
    }

    try {
      await showAdaptiveDialog<void>(
        context: ctx,
        barrierDismissible: true,
        builder: (_) => AlertDialog.adaptive(
          title: Text('Firmware Update'),
          content: Text(
            'Firmware update is not supported on this platform. '
            'Please use an Android device or J-Link to update the firmware.',
          ),
          actions: <Widget>[
            TextButton(
              child: Text('OK'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      );
    } finally {
      _unsupportedFotaDialogVisible = false;
    }
  });
}

const _homeLocations = ['/', '/devices', '/sensors', '/apps', '/settings'];
final _sensorPageController = SensorPageController();

/// Resolves links from releases that selected a home section by query string.
int _parseHomeSectionIndex(String? tabParam) {
  if (tabParam == null || tabParam.isEmpty) {
    return 0;
  }

  switch (tabParam.toLowerCase()) {
    case 'overview':
      return 0;
    case 'devices':
      return 1;
    case 'sensors':
      return 2;
    case 'apps':
      return 3;
    case 'settings':
      return 4;
    default:
      final parsed = int.tryParse(tabParam);
      if (parsed == null || parsed < 0 || parsed > 4) {
        return 0;
      }
      return parsed;
  }
}

/// Router configuration for the app
final GoRouter router = GoRouter(
  navigatorKey: rootNavigatorKey,
  observers: [CNTabBarRouteObserver()],
  initialLocation: '/startup',
  routes: [
    GoRoute(
      path: '/startup',
      name: 'startup',
      builder: (context, state) => StartupLoadingPage(
        onReady: startupRouteReadyCallback,
      ),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          HomePage(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              name: 'home',
              redirect: (_, state) {
                final section = _parseHomeSectionIndex(
                  state.uri.queryParameters['tab'],
                );
                return section == 0 ? null : _homeLocations[section];
              },
              builder: (context, state) {
                final shell = StatefulNavigationShell.of(context);
                return OverviewPage(
                  onDeviceSectionRequested: () => shell.goBranch(1),
                  onConnectRequested: () => context.push('/connect-devices'),
                  onSensorTabRequested: (index) {
                    _sensorPageController.openTab(index);
                    shell.goBranch(2, initialLocation: true);
                  },
                );
              },
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/devices',
              builder: (_, __) => const DevicesPage(),
              routes: [
                GoRoute(
                  path: 'detail',
                  name: 'device-detail',
                  redirect: (_, state) =>
                      state.extra is Wearable ? null : '/devices',
                  builder: (_, state) =>
                      DeviceDetailPage(device: state.extra as Wearable),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/sensors',
              builder: (_, __) => SensorPage(controller: _sensorPageController),
              routes: [
                GoRoute(
                  path: 'recordings',
                  name: 'recordings',
                  builder: (_, state) => LocalRecorderAllRecordingsPage(
                    isRecording: state.extra == true,
                  ),
                ),
                GoRoute(
                  path: 'live-data',
                  redirect: (_, state) =>
                      state.extra is Widget ? null : '/sensors',
                  builder: (_, state) => state.extra as Widget,
                ),
                GoRoute(
                  path: 'general-settings',
                  builder: (_, __) => const GeneralSettingsPage(),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/apps', builder: (_, __) => const AppsPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => SettingsPage(
                onLogsRequested: () => context.push('/settings/log-files'),
                onConnectRequested: () => context.push('/connect-devices'),
                onGeneralSettingsRequested: () =>
                    context.push('/settings/general'),
                onConnectorsRequested: () =>
                    context.push('/settings/connectors'),
              ),
              routes: [
                GoRoute(
                  path: 'log-files',
                  name: 'log-files',
                  builder: (_, __) => const LogFilesScreen(),
                  routes: [
                    GoRoute(
                      path: 'detail',
                      redirect: (_, state) =>
                          state.extra is File ? null : '/settings/log-files',
                      builder: (_, state) =>
                          LogFileDetailScreen(file: state.extra as File),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'general',
                  name: 'settings/general',
                  builder: (_, __) => const GeneralSettingsPage(),
                ),
                GoRoute(
                  path: 'connectors',
                  name: 'settings/connectors',
                  redirect: (_, __) => kIsWeb ? '/settings/general' : null,
                  builder: (_, __) => const ConnectorsPage(),
                ),
                GoRoute(
                  path: 'about',
                  builder: (_, __) => const AboutPage(),
                ),
                GoRoute(
                  path: 'whats-new',
                  name: 'whats-new',
                  builder: (_, state) {
                    final version = state.uri.queryParameters['version'];
                    final highlight = version == null
                        ? null
                        : AppUpgradeRegistry.forVersion(version);
                    return highlight == null
                        ? const AppUpgradeHistoryPage()
                        : AppUpgradePage(highlight: highlight);
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/connect-devices',
      name: 'connect-devices',
      builder: (context, state) => const ConnectDevicesPage(),
    ),
    GoRoute(
      path: '/device-detail',
      redirect: (_, state) => state.extra is Wearable ? null : '/devices',
      builder: (_, state) =>
          DeviceDetailPage(device: state.extra as Wearable),
    ),
    GoRoute(path: '/log-files', redirect: (_, __) => '/settings/log-files'),
    GoRoute(path: '/recordings', redirect: (_, __) => '/sensors/recordings'),
    GoRoute(
      path: '/whats-new',
      redirect: (_, state) =>
          state.uri.replace(path: '/settings/whats-new').toString(),
    ),
    GoRoute(
      path: '/settings/app-close',
      redirect: (_, __) => '/settings/general',
    ),
    GoRoute(
      path: '/connectors',
      redirect: (_, __) => kIsWeb ? '/settings/general' : null,
      builder: (_, __) => const ConnectorsPage(),
    ),
    GoRoute(
      path: '/fota',
      name: 'fota',
      redirect: (context, state) {
        final bool isAndroid = !kIsWeb && Platform.isAndroid;
        final bool isIOS = !kIsWeb && Platform.isIOS;

        if (!isAndroid && !isIOS) {
          _showUnsupportedFotaDialog();
          return '/?tab=devices';
        }

        return null;
      },
      builder: (context, state) => const FotaWarningPage(),
    ),
    GoRoute(
      path: '/fota/update',
      name: 'fota/update',
      pageBuilder: (context, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        child: const FirmwareUpdateWidget(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          final slideAnimation = Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved);

          return FadeTransition(
            opacity: curved,
            child: SlideTransition(position: slideAnimation, child: child),
          );
        },
      ),
    ),
    GoRoute(
      path: '/fota/slots',
      name: 'fota/slots',
      redirect: (_, state) => state.extra is Wearable ? null : '/devices',
      builder: (_, state) => FotaSlotsPage(device: state.extra as Wearable),
    ),
    GoRoute(
      path: '/view',
      name: 'view',
      redirect: (_, state) => state.extra is Widget ? null : '/',
      builder: (_, state) => state.extra as Widget,
    ),
  ],
);
