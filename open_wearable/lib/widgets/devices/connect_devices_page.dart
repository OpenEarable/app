import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:open_wearable/widgets/common/app_toolbar_button.dart';
import 'package:open_wearable/widgets/common/app_text_field.dart';
import 'package:open_wearable/widgets/common/app_navigation_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/common/app_switch.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart' hide logger;
import 'package:open_wearable/models/permissions_helper.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:universal_ble/universal_ble.dart';
import 'package:open_wearable/models/connect_devices_scan_session.dart';
import 'package:open_wearable/models/device_name_formatter.dart';
import 'package:open_wearable/models/this_device_wearable.dart';
import 'package:open_wearable/models/wearable_display_group.dart';
import 'package:open_wearable/view_models/sensor_recorder_provider.dart';
import 'package:open_wearable/view_models/wearables_provider.dart';
import 'package:open_wearable/widgets/devices/devices_page.dart';
import 'package:open_wearable/widgets/recording_activity_indicator.dart';
import 'package:provider/provider.dart';

import '../../models/logger.dart';
import '../../models/wearable_connector.dart';

/// Page for connecting to devices
///
/// All BLE devices are listed and tapping on it will connect to the device.
/// Connected Wearables are added to the [WearablesProvider].
class ConnectDevicesPage extends StatefulWidget {
  const ConnectDevicesPage({super.key});

  @override
  State<ConnectDevicesPage> createState() => _ConnectDevicesPageState();
}

class _ConnectDevicesPageState extends State<ConnectDevicesPage> {
  bool _hasBlePermissions = false;
  bool _hasMicPermission = true;
  bool _showOnlyOpenEarableDevices = false;
  String _deviceNameFilterText = 'OpenEarable';
  final Map<String, bool> _connectingDevices = {};

  late ConnectDevicesScanSnapshot _scanSnapshot;
  late final VoidCallback _scanSnapshotListener;
  DiscoveredDevice? _thisDeviceEntry;

  @override
  void initState() {
    super.initState();
    _scanSnapshot = ConnectDevicesScanSession.snapshot;
    _scanSnapshotListener = () {
      if (!mounted) {
        return;
      }
      setState(() {
        _scanSnapshot = ConnectDevicesScanSession.snapshot;
      });
    };

    ConnectDevicesScanSession.notifier.addListener(_scanSnapshotListener);
    unawaited(_checkPermissions());
    unawaited(_addThisDeviceToDiscovered());
  }

  Future<bool> _checkPermissions() async {
    try {
      final hasBle = await _hasBlePermissionsGranted();
      final micGranted = defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.windows
          ? await Permission.microphone.isGranted
          : true;
      if (!mounted) return hasBle;
      setState(() {
        _hasBlePermissions = hasBle;
        _hasMicPermission = micGranted;
      });
      return hasBle;
    } catch (_) {
      // conservative default on error
      if (!mounted) return true;
      setState(() {
        _hasBlePermissions = true;
        _hasMicPermission = true;
      });
      return true;
    }
  }

  Future<bool> _hasBlePermissionsGranted() async {
    return await PermissionsHelper.hasBlePermissions();
  }

  Future<void> _requestBlePermissions() async {
    await PermissionsHelper.requestBlePermissions();
    final hasBlePermissions = await _checkPermissions();
    if (hasBlePermissions) {
      await _startScanningIfAllowed(clearPrevious: true);
    }
  }

  Future<void> _requestMicPermission() async {
    try {
      await Permission.microphone.request();
    } catch (_) {}
    await _checkPermissions();
  }

  Future<void> _startScanningIfAllowed({bool clearPrevious = false}) async {
    if (_scanSnapshot.isScanning) {
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS && !_hasBlePermissions) {
      return;
    }

    final hasBlePermissions = await _checkPermissions();
    if (!hasBlePermissions) {
      return;
    }

    await ConnectDevicesScanSession.startScanning(clearPrevious: clearPrevious);
  }

  @override
  Widget build(BuildContext context) {
    final wearablesProvider = context.watch<WearablesProvider>();
    final connectedWearables = wearablesProvider.wearables;
    final connectedDeviceIds =
        connectedWearables.map((wearable) => wearable.deviceId).toSet();
    final connectedGroups = orderWearableGroupsForOverview(
      connectedWearables
          .map((wearable) => WearableDisplayGroup.single(wearable: wearable))
          .toList(),
    );

    final scannedDevices = _scanSnapshot.discoveredDevices
        .where((device) => !connectedDeviceIds.contains(device.id))
        .toList();
    final thisDeviceEntry = _thisDeviceEntry;
    final allAvailableDevices = [
      if (thisDeviceEntry != null &&
          !connectedDeviceIds.contains(thisDeviceEntry.id))
        thisDeviceEntry,
      ...scannedDevices.where((device) => device.id != thisDeviceEntry?.id),
    ];
    final availableDevices = _showOnlyOpenEarableDevices
        ? allAvailableDevices
            .where((device) => device.name.contains(_deviceNameFilterText))
            .toList()
        : allAvailableDevices;

    return AppScrollingScaffold(
      appBar: AppNavigationBar(
        title: const Text('Connect Devices'),
        actions: [
          const AppBarRecordingIndicator(),
          if (_scanSnapshot.isScanning)
            const SizedBox(
              width: 44,
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                ),
              ),
            )
          else
            AppToolbarButton(
              label: 'Scan for devices',
              icon: Icons.bluetooth_searching,
              onPressed: () => _startScanningIfAllowed(clearPrevious: true),
            ),
        ],
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: () async {
          if (!_scanSnapshot.isScanning) {
            await _startScanningIfAllowed(clearPrevious: true);
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            12,
            10,
            12,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (!_hasBlePermissions)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    Icons.bluetooth,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Enable Bluetooth & Location'),
                  subtitle: const Text(
                    'Allow Bluetooth and Location so the app can find and connect to your wearable.',
                  ),
                  trailing: ElevatedButton(
                    onPressed: _requestBlePermissions,
                    child: const Text('Enable'),
                  ),
                ),
              ),
            if (!_hasMicPermission &&
                (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.windows))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    Icons.mic,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Enable Microphone'),
                  subtitle: const Text(
                    'OpenWearables can record audio from the device microphone for synchronized audio data. Grant microphone access to enable this.',
                  ),
                  trailing: ElevatedButton(
                    onPressed: _requestMicPermission,
                    child: const Text('Enable'),
                  ),
                ),
              ),
            _buildScanStatusCard(
              context,
              connectedCount: connectedWearables.length,
              discoveredCount: availableDevices.length,
            ),
            const SizedBox(height: 12),
            _buildSectionHeader(
              context,
              title: 'Connected',
              count: connectedWearables.length,
            ),
            if (connectedWearables.isEmpty)
              _buildEmptyCard(
                context,
                title: 'No devices connected',
                subtitle: 'Tap a discovered device below to connect.',
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < connectedGroups.length; i++) ...[
                    DeviceRow(
                      group: connectedGroups[i],
                      cardMargin: EdgeInsets.zero,
                    ),
                    if (i < connectedGroups.length - 1)
                      const SizedBox(height: 8),
                  ],
                ],
              ),
            const SizedBox(height: 12),
            _buildSectionHeader(
              context,
              title: 'Available',
              count: availableDevices.length,
              trailing: _buildOpenEarableFilterToggle(context),
            ),
            if (availableDevices.isEmpty)
              _buildEmptyCard(
                context,
                title: _scanSnapshot.isScanning
                    ? 'Scanning for devices...'
                    : 'No devices found',
                subtitle: _emptyAvailableDevicesMessage(),
              )
            else
              ...availableDevices.map((device) {
                final isThisDevice = device.id == _thisDeviceEntry?.id;
                final connect = isThisDevice
                    ? () => _connectToThisDevice(context)
                    : () => _connectToDevice(device, context);

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(
                      isThisDevice ? Icons.smartphone : Icons.bluetooth,
                    ),
                    title: Text(
                      _deviceName(device, isThisDevice: isThisDevice),
                    ),
                    subtitle: Text(device.id),
                    trailing: _buildTrailingWidget(device, onConnect: connect),
                    onTap:
                        _connectingDevices[device.id] == true ? null : connect,
                  ),
                );
              }),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: _scanSnapshot.isScanning
                  ? null
                  : () => _startScanningIfAllowed(clearPrevious: true),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_scanSnapshot.isScanning)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    )
                  else
                    const Icon(Icons.bluetooth_searching),
                  const SizedBox(width: 8),
                  Text(_scanSnapshot.isScanning ? 'Scanning...' : 'Scan Again'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScanStatusCard(
    BuildContext context, {
    required int connectedCount,
    required int discoveredCount,
  }) {
    final statusText = _scanSnapshot.isScanning
        ? 'Scanning for nearby devices'
        : 'Ready to scan';
    final helperText = _scanSnapshot.lastScanStartedAt == null
        ? 'Use Scan to discover nearby wearables.'
        : 'Last scan: ${_formatScanTime(_scanSnapshot.lastScanStartedAt!)}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _scanSnapshot.isScanning
                      ? Icons.radar
                      : Icons.bluetooth_searching,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    statusText,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(helperText, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatusPill(label: '$connectedCount connected'),
                _StatusPill(label: '$discoveredCount available'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required String title,
    required int count,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 8),
          _StatusPill(label: '$count'),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: trailing,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyCard(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.info_outline),
        title: Text(title),
        subtitle: Text(subtitle),
      ),
    );
  }

  Widget _buildOpenEarableFilterToggle(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Device name filter',
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: _editDeviceNameFilterText,
          child: Container(
            constraints: const BoxConstraints(minWidth: 78, maxWidth: 128),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.9),
              ),
            ),
            child: Text(
              _deviceNameFilterText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        Transform.scale(
          scale: 0.75,
          child: AppSwitch(
            semanticLabel: 'Show only OpenEarable devices',
            value: _showOnlyOpenEarableDevices,
            onChanged: (value) {
              setState(() {
                _showOnlyOpenEarableDevices = value;
              });
            },
          ),
        ),
      ],
    );
  }

  Future<void> _editDeviceNameFilterText() async {
    var editedText = _deviceNameFilterText;
    final nextText = await showAdaptiveDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog.adaptive(
        title: const Text('Device name filter'),
        content: AppTextFormField(
          initialValue: editedText,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name contains'),
          textInputAction: TextInputAction.done,
          onChanged: (value) => editedText = value,
          onFieldSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(editedText),
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    final trimmedText = nextText?.trim();
    if (trimmedText == null || trimmedText.isEmpty || !mounted) {
      return;
    }

    setState(() {
      _deviceNameFilterText = trimmedText;
    });
  }

  Widget _buildTrailingWidget(
    DiscoveredDevice device, {
    required VoidCallback onConnect,
  }) {
    return SizedBox(
      width: 90,
      child: Align(
        alignment: Alignment.centerRight,
        child: _connectingDevices[device.id] == true
            ? const Padding(
                padding: EdgeInsets.only(right: 16),
                child: SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                ),
              )
            : TextButton(
                onPressed: onConnect,
                child: const Text('Connect'),
              ),
      ),
    );
  }

  String _deviceName(DiscoveredDevice device, {required bool isThisDevice}) {
    final name = device.name.trim();
    final displayName =
        name.isEmpty ? 'Unnamed device' : formatWearableDisplayName(name);

    if (isThisDevice) {
      return '$displayName (this device)';
    }

    return displayName;
  }

  String _formatScanTime(DateTime startedAt) {
    final elapsed = DateTime.now().difference(startedAt);
    if (elapsed.inSeconds < 10) return 'just now';
    if (elapsed.inMinutes < 1) return '${elapsed.inSeconds}s ago';
    if (elapsed.inHours < 1) return '${elapsed.inMinutes}m ago';
    return '${elapsed.inHours}h ago';
  }

  String _emptyAvailableDevicesMessage() {
    if (_showOnlyOpenEarableDevices) {
      return 'No devices match "$_deviceNameFilterText".';
    }
    return _scanSnapshot.isScanning
        ? 'Make sure your wearable is turned on and nearby.'
        : 'Press scan again or pull to refresh.';
  }

  Future<void> _addThisDeviceToDiscovered() async {
    if (_thisDeviceEntry != null) return;
    final profile = await DeviceProfile.fetch();
    if (!mounted) return;

    final thisDevice = DiscoveredDevice(
      id: profile.deviceId,
      name: profile.displayName,
      manufacturerData: Uint8List(0),
      rssi: 0,
      serviceUuids: const [],
    );

    setState(() {
      _thisDeviceEntry = thisDevice;
    });
  }

  Future<void> _connectToThisDevice(BuildContext context) async {
    final device = _thisDeviceEntry;
    if (device == null) return;
    if (_connectingDevices[device.id] == true) return;

    setState(() {
      _connectingDevices[device.id] = true;
    });

    try {
      final wearable = await ThisDeviceWearable.create(
        disconnectNotifier: WearableDisconnectNotifier(),
      );
      if (!context.mounted) return;
      context.read<WearablesProvider>().addWearable(wearable);
      context.read<SensorRecorderProvider>().addWearable(wearable);
    } finally {
      if (context.mounted) {
        setState(() {
          _connectingDevices.remove(device.id);
        });
      }
    }
  }

  Future<void> _connectToDevice(
    DiscoveredDevice device,
    BuildContext context,
  ) async {
    if (_connectingDevices[device.id] == true) return;

    setState(() {
      _connectingDevices[device.id] = true;
    });
    final connector = context.read<WearableConnector>();

    try {
      if (_scanSnapshot.isScanning) {
        await ConnectDevicesScanSession.stopScanning();
      }
      await connector.connect(device);
      ConnectDevicesScanSession.removeDiscoveredDevice(device.id);
    } catch (e, stackTrace) {
      if (_isAlreadyConnectedError(e, device)) {
        logger.i(
          'Device ${device.id} already connected. Attempting stale-connection recovery.',
        );
        final recovered = await _recoverFromStaleConnectionState(
          device: device,
          connector: connector,
        );
        if (recovered) {
          ConnectDevicesScanSession.removeDiscoveredDevice(device.id);
          return;
        }

        logger.i(
          'Stale-connection recovery failed for ${device.id}. Refreshing connected system devices.',
        );
        await _pullConnectedSystemDevices();
        ConnectDevicesScanSession.removeDiscoveredDevice(device.id);
        return;
      }

      final message = WearableManager().deviceErrorMessage(e, device.name);
      logger.e(
        'Failed to connect to device: ${device.name}, error: $message\n$stackTrace',
      );
      if (context.mounted) {
        showAdaptiveDialog(
          context: context,
          barrierDismissible: true,
          builder: (dialogContext) => AlertDialog.adaptive(
            title: const Text('Connection Error'),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _connectingDevices.remove(device.id);
        });
      }
    }
  }

  bool _isAlreadyConnectedError(Object error, DiscoveredDevice device) {
    try {
      final message = WearableManager().deviceErrorMessage(error, device.name);
      return message.toLowerCase().contains('already connected');
    } catch (_) {
      return error.toString().toLowerCase().contains('already connected');
    }
  }

  Future<void> _pullConnectedSystemDevices() async {
    if (!mounted) {
      return;
    }
    try {
      await context.read<WearableConnector>().connectToSystemDevices();
    } catch (error, stackTrace) {
      logger.w('Failed to pull connected system devices: $error\n$stackTrace');
    }
  }

  Future<bool> _recoverFromStaleConnectionState({
    required DiscoveredDevice device,
    required WearableConnector connector,
  }) async {
    // Skip stale connection recovery on web platform
    if (kIsWeb) {
      return false;
    }

    try {
      await UniversalBle.disconnect(device.id);
    } catch (error, stackTrace) {
      logger.d(
        'Low-level disconnect attempt for ${device.id} failed during stale recovery: $error\n$stackTrace',
      );
    }

    if (await _retryConnectorConnect(device: device, connector: connector)) {
      return true;
    }

    try {
      await UniversalBle.connect(device.id);
      await UniversalBle.connectionStream(
        device.id,
      ).firstWhere((isConnected) => isConnected).timeout(Duration(seconds: 2));
    } catch (error, stackTrace) {
      logger.d(
        'Low-level connect probe for ${device.id} did not complete during stale recovery: $error\n$stackTrace',
      );
    } finally {
      try {
        await UniversalBle.disconnect(device.id);
      } catch (error, stackTrace) {
        logger.d(
          'Low-level disconnect probe for ${device.id} failed during stale recovery: $error\n$stackTrace',
        );
      }
    }

    await Future<void>.delayed(Duration(milliseconds: 250));
    return _retryConnectorConnect(device: device, connector: connector);
  }

  Future<bool> _retryConnectorConnect({
    required DiscoveredDevice device,
    required WearableConnector connector,
  }) async {
    try {
      await connector.connect(device);
      return true;
    } catch (error, stackTrace) {
      logger.d(
        'Connector retry for ${device.id} failed during stale recovery: $error\n$stackTrace',
      );
      return false;
    }
  }

  @override
  void dispose() {
    ConnectDevicesScanSession.notifier.removeListener(_scanSnapshotListener);
    super.dispose();
  }
}

class _StatusPill extends StatelessWidget {
  final String label;

  const _StatusPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.primaryContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}
