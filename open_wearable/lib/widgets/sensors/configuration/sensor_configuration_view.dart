import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/common/app_switch.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart' hide logger;
import 'package:open_wearable/app_store_preview.dart';
import 'package:open_wearable/models/wearable_display_group.dart';
import 'package:open_wearable/view_models/sensor_configuration_provider.dart';
import 'package:open_wearable/view_models/sensor_recorder_provider_facade.dart';
import 'package:open_wearable/view_models/wearables_provider.dart';
import 'package:open_wearable/widgets/app_toast.dart';
import 'package:open_wearable/widgets/sensors/sensor_page_spacing.dart';
import 'package:open_wearable/widgets/sensors/configuration/microphone_configuration_card.dart';
import 'package:open_wearable/widgets/sensors/configuration/sensor_configuration_device_row.dart';
import 'package:provider/provider.dart';

import '../../../models/logger.dart';

const bool _isAppStorePreview = bool.fromEnvironment('APP_STORE_PREVIEW');

/// A view that displays the sensor configurations of all connected wearables.
///
/// The specific sensor configurations should be made available via the [SensorConfigurationProvider].
class SensorConfigurationView extends StatelessWidget {
  final VoidCallback? onSetConfigPressed;

  const SensorConfigurationView({super.key, this.onSetConfigPressed});

  @override
  Widget build(BuildContext context) {
    return Consumer<WearablesProvider>(
      builder: (context, wearablesProvider, child) {
        return _buildSmallScreenLayout(context, wearablesProvider);
      },
    );
  }

  Widget _buildSmallScreenLayout(
    BuildContext context,
    WearablesProvider wearablesProvider,
  ) {
    if (wearablesProvider.wearables.isEmpty) {
      return ListView(
        padding: SensorPageSpacing.pagePaddingWithBottomInset(context),
        children: [
          const Center(child: Text('No devices connected')),
          const SizedBox(height: 12),
          if (MicrophoneConfigurationCard.isSupported) ...[
            const MicrophoneConfigurationCard(),
            const SizedBox(height: 12),
          ],
          _buildApplyConfigButton(
            context,
            targets: const <_ConfigApplyTarget>[],
          ),
        ],
      );
    }

    return FutureBuilder<List<WearableDisplayGroup>>(
      future: buildWearableDisplayGroups(
        wearablesProvider.wearables,
        shouldCombinePair: (left, right) =>
            wearablesProvider.isStereoPairCombined(
          first: left,
          second: right,
        ),
      ),
      builder: (context, snapshot) {
        final groups = orderWearableGroupsByNameAndSide(
          snapshot.data ??
              wearablesProvider.wearables
                  .map(
                    (wearable) =>
                        WearableDisplayGroup.single(wearable: wearable),
                  )
                  .toList(),
        );
        final applyTargets = _buildApplyTargets(
          groups: groups,
          wearablesProvider: wearablesProvider,
        );
        final sections = <Widget>[
          ...groups.map(
            (group) => _buildGroupConfigurationRow(
              group: group,
              wearablesProvider: wearablesProvider,
            ),
          ),
          if (MicrophoneConfigurationCard.isSupported)
            const MicrophoneConfigurationCard(),
          if (_isAppStorePreview) _buildPreviewPostureImuModeCard(context),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _buildApplyConfigButton(
              context,
              targets: applyTargets,
            ),
          ),
          _buildThroughputWarningBanner(context),
        ];

        return ListView(
          padding: SensorPageSpacing.pagePaddingWithBottomInset(context),
          children: sections,
        );
      },
    );
  }

  Widget _buildGroupConfigurationRow({
    required WearableDisplayGroup group,
    required WearablesProvider wearablesProvider,
  }) {
    final primary = _resolvePrimaryForConfiguration(group);
    final secondary = _resolveMirroredDevice(group, primary);
    final pairedProvider = secondary != null &&
            secondary.hasCapability<SensorConfigurationManager>()
        ? _tryGetSensorConfigurationProvider(
            wearablesProvider: wearablesProvider,
            wearable: secondary,
          )
        : null;
    final rowKey = ValueKey(
      _configurationRowIdentity(
        group: group,
        primary: primary,
        secondary: secondary,
      ),
    );
    final supportsConfig = primary.hasCapability<SensorConfigurationManager>();

    if (!supportsConfig) {
      return SensorConfigurationDeviceRow(
        key: rowKey,
        device: primary,
        pairedDevice: secondary,
        pairedProvider: pairedProvider,
        displayName: group.displayName,
      );
    }

    final primaryProvider = _tryGetSensorConfigurationProvider(
      wearablesProvider: wearablesProvider,
      wearable: primary,
    );
    if (primaryProvider == null) {
      return const SizedBox.shrink();
    }

    return ChangeNotifierProvider<SensorConfigurationProvider>.value(
      value: primaryProvider,
      child: SensorConfigurationDeviceRow(
        key: rowKey,
        device: primary,
        pairedDevice: secondary,
        pairedProvider: pairedProvider,
        displayName: group.displayName,
      ),
    );
  }

  String _configurationRowIdentity({
    required WearableDisplayGroup group,
    required Wearable primary,
    required Wearable? secondary,
  }) {
    if (!group.isCombined) {
      return 'single:${primary.deviceId}';
    }

    final pairKey = group.stereoPairKey ??
        WearableDisplayGroup.stereoPairKeyForIds(
          primary.deviceId,
          secondary?.deviceId ?? '',
        );
    return 'pair:$pairKey:primary:${primary.deviceId}:secondary:${secondary?.deviceId ?? 'none'}';
  }

  List<_ConfigApplyTarget> _buildApplyTargets({
    required List<WearableDisplayGroup> groups,
    required WearablesProvider wearablesProvider,
  }) {
    final targets = <_ConfigApplyTarget>[];
    for (final group in groups) {
      final primary = _resolvePrimaryForConfiguration(group);
      if (!primary.hasCapability<SensorConfigurationManager>()) {
        continue;
      }

      final partner = _resolveMirroredDevice(group, primary);
      final mirrorTarget =
          partner != null && partner.hasCapability<SensorConfigurationManager>()
              ? partner
              : null;
      final mirrorProvider = mirrorTarget == null
          ? null
          : _tryGetSensorConfigurationProvider(
              wearablesProvider: wearablesProvider,
              wearable: mirrorTarget,
            );

      final primaryProvider = _tryGetSensorConfigurationProvider(
        wearablesProvider: wearablesProvider,
        wearable: primary,
      );
      if (primaryProvider == null) {
        continue;
      }

      targets.add(
        _ConfigApplyTarget(
          primaryDevice: primary,
          mirroredDevice: mirrorTarget,
          mirroredProvider: mirrorProvider,
          provider: primaryProvider,
        ),
      );
    }
    return targets;
  }

  SensorConfigurationProvider? _tryGetSensorConfigurationProvider({
    required WearablesProvider wearablesProvider,
    required Wearable wearable,
  }) {
    try {
      return wearablesProvider.getSensorConfigurationProvider(wearable);
    } catch (_) {
      return null;
    }
  }

  Wearable _resolvePrimaryForConfiguration(WearableDisplayGroup group) {
    if (group.isCombined) {
      for (final member in group.members) {
        if (member.hasCapability<SensorConfigurationManager>()) {
          return member;
        }
      }
    }
    return group.representative;
  }

  Wearable? _resolveMirroredDevice(
    WearableDisplayGroup group,
    Wearable primary,
  ) {
    if (!group.isCombined) {
      return null;
    }
    for (final member in group.members) {
      if (member.deviceId != primary.deviceId) {
        return member;
      }
    }
    return null;
  }

  Widget _buildApplyConfigButton(
    BuildContext context, {
    required List<_ConfigApplyTarget> targets,
  }) {
    return ElevatedButton(
      onPressed: () => _applyConfigurations(context, targets: targets),
      child: Text('Apply Profiles'),
    );
  }

  Widget _buildPreviewPostureImuModeCard(
    BuildContext context,
  ) {
    return ChangeNotifierProvider<ValueNotifier<bool>>.value(
      value: AppStorePreviewWearable.postureImuFixedModeNotifier,
      child: Builder(
        builder: (context) {
          final modeNotifier = context.watch<ValueNotifier<bool>>();
          final isFixed = modeNotifier.value;
          final colorScheme = Theme.of(context).colorScheme;

          return Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Posture Preview IMU',
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isFixed
                              ? previewPostureImuModeFixedLabel
                              : previewPostureImuModeRandomLabel,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                        ),
                      ],
                    ),
                  ),
                  AppSwitch(
                    semanticLabel: 'Fixed posture IMU mode',
                    value: isFixed,
                    onChanged:
                        AppStorePreviewWearable.setPostureImuFixedModeEnabled,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _applyConfigurations(
    BuildContext context, {
    required List<_ConfigApplyTarget> targets,
  }) async {
    final recorderProvider = context.read<SensorRecorderProvider>();
    final audioApplied = await recorderProvider.applySelectedAudioInputSource();
    int actionableCount = 0;

    bool didApplyMicrophoneConfiguration = false;

    for (final target in targets) {
      final primaryEntriesToApply = _entriesToApplyForProvider(target.provider);
      final mirroredEntriesToApply = _entriesToApplyForMirroredTarget(target);
      if (primaryEntriesToApply.isEmpty && mirroredEntriesToApply.isEmpty) {
        continue;
      }

      actionableCount +=
          primaryEntriesToApply.length + mirroredEntriesToApply.length;
      for (final entry in primaryEntriesToApply) {
        final SensorConfiguration config = entry.$1;
        final SensorConfigurationValue value = entry.$2;
        if (config.name.toLowerCase().contains('microphone')) {
          didApplyMicrophoneConfiguration = true;
        }
        // Always push the selected canonical value to the primary device on
        // apply. This also heals primary-side drift/unknown states.
        target.provider.applyConfiguration(config, value);
      }

      for (final entry in mirroredEntriesToApply) {
        final SensorConfiguration config = entry.$1;
        final SensorConfigurationValue value = entry.$2;
        if (config.name.toLowerCase().contains('microphone')) {
          didApplyMicrophoneConfiguration = true;
        }
        target.mirroredProvider!.applyConfiguration(config, value);
      }

      logger.d(
        "Applied ${primaryEntriesToApply.length} primary and ${mirroredEntriesToApply.length} mirrored sensor settings for ${target.primaryDevice.name}",
      );
    }

    if (didApplyMicrophoneConfiguration) {
      recorderProvider.notifyMicrophoneConfigurationChanged();
    }

    if (!context.mounted) {
      return;
    }

    if (actionableCount == 0 && !audioApplied) {
      AppToast.show(
        context,
        message: 'No pending sensor settings to apply.',
        type: AppToastType.info,
        icon: Icons.info_outline_rounded,
      );
      return;
    }

    AppToast.show(
      context,
      message: actionConfigMessage(
        appliedSensorSettings: actionableCount,
        appliedAudioInput: audioApplied,
      ),
      type: AppToastType.success,
      icon: Icons.check_circle_outline_rounded,
    );

    (onSetConfigPressed ?? () {})();
  }

  String actionConfigMessage({
    required int appliedSensorSettings,
    required bool appliedAudioInput,
  }) {
    if (appliedSensorSettings == 0 && appliedAudioInput) {
      return 'Microphone setting applied.';
    }
    return 'Sensor settings sent.';
  }

  Widget _buildThroughputWarningBanner(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.insights_outlined,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sampling & bandwidth guidance',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'High sensor counts and aggressive sampling rates can exceed bandwidth and cause dropped samples.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            _buildGuidanceItem(
              context,
              'Enable only the sensors needed for this session.',
            ),
            _buildGuidanceItem(
              context,
              'Lower sampling rates for non-critical signals.',
            ),
            _buildGuidanceItem(
              context,
              'For high-rate recordings, recording to the on-board memory of the device is preferred (if available).',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuidanceItem(BuildContext context, String text) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.check_circle_outline,
              size: 16,
              color: colorScheme.primary.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  List<(SensorConfiguration, SensorConfigurationValue)>
      _entriesToApplyForMirroredTarget(
    _ConfigApplyTarget target,
  ) {
    final mirroredDevice = target.mirroredDevice;
    final mirroredProvider = target.mirroredProvider;
    if (mirroredDevice == null || mirroredProvider == null) {
      return const <(SensorConfiguration, SensorConfigurationValue)>[];
    }
    if (!mirroredDevice.hasCapability<SensorConfigurationManager>()) {
      return const <(SensorConfiguration, SensorConfigurationValue)>[];
    }
    return _entriesToApplyForProvider(mirroredProvider);
  }

  List<(SensorConfiguration, SensorConfigurationValue)>
      _entriesToApplyForProvider(
    SensorConfigurationProvider provider,
  ) {
    return _mergeConfigurationEntries(
      provider.getSelectedConfigurations(pendingOnly: true),
      provider.getConfigurationsMissingFromLastReport(),
    );
  }

  List<(SensorConfiguration, SensorConfigurationValue)>
      _mergeConfigurationEntries(
    List<(SensorConfiguration, SensorConfigurationValue)> first,
    List<(SensorConfiguration, SensorConfigurationValue)> second,
  ) {
    final merged = <(SensorConfiguration, SensorConfigurationValue)>[];
    final seen = <String>{};

    for (final entry in first) {
      if (seen.add(_configurationIdentityKey(entry.$1))) {
        merged.add(entry);
      }
    }
    for (final entry in second) {
      if (seen.add(_configurationIdentityKey(entry.$1))) {
        merged.add(entry);
      }
    }
    return merged;
  }

  String _configurationIdentityKey(SensorConfiguration configuration) {
    final dynamic configDynamic = configuration;
    try {
      final sensorId = configDynamic.sensorId;
      if (sensorId is int) {
        return 'sensor:$sensorId';
      }
    } catch (_) {
      // Fall through to structural key.
    }

    final valuesKey = configuration.values
        .map((value) => value.key)
        .toList(growable: false)
      ..sort();
    return '${configuration.runtimeType}:${configuration.name}:${valuesKey.join('|')}';
  }

  // ignore: unused_element
  Widget _buildLargeScreenLayout(
    BuildContext context,
    WearablesProvider wearablesProvider,
  ) {
    final List<Wearable> devices = wearablesProvider.wearables;
    List<StaggeredGridTile> tiles =
        _generateTiles(devices, wearablesProvider.sensorConfigurationProviders);
    if (tiles.isNotEmpty) {
      tiles.addAll(
        [
          StaggeredGridTile.extent(
            crossAxisCellCount: 1,
            mainAxisExtent: 100.0,
            child: _buildApplyConfigButton(
              context,
              targets: devices
                  .where(
                    (device) =>
                        device.hasCapability<SensorConfigurationManager>(),
                  )
                  .map(
                    (device) => _ConfigApplyTarget(
                      primaryDevice: device,
                      mirroredDevice: null,
                      mirroredProvider: null,
                      provider: wearablesProvider
                          .getSensorConfigurationProvider(device),
                    ),
                  )
                  .toList(),
            ),
          ),
          StaggeredGridTile.extent(
            crossAxisCellCount: 1,
            mainAxisExtent: 230.0,
            child: _buildThroughputWarningBanner(context),
          ),
        ],
      );
    }

    return StaggeredGrid.count(
      crossAxisCount: (MediaQuery.of(context).size.width / 250)
          .floor()
          .clamp(1, 4), // Adaptive grid
      mainAxisSpacing: SensorPageSpacing.gridGap,
      crossAxisSpacing: SensorPageSpacing.gridGap,
      children: tiles.isNotEmpty
          ? tiles
          : [
              StaggeredGridTile.extent(
                crossAxisCellCount: 1,
                mainAxisExtent: 100.0,
                child: Card(
                  shape: RoundedRectangleBorder(
                    side: BorderSide(
                      color: Colors.grey,
                      width: 1,
                      style: BorderStyle.solid,
                      strokeAlign: -1,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(
                      "No devices connected",
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
              ),
            ],
    );
  }

  /// Generates a dynamic quilted grid layout based on the device properties
  List<StaggeredGridTile> _generateTiles(
    List<Wearable> devices,
    Map<Wearable, SensorConfigurationProvider> notifiers,
  ) {
    // Sort devices by size dynamically for a balanced layout
    devices.sort(
      (a, b) => _getGridSpanForDevice(b) - _getGridSpanForDevice(a),
    );

    return devices.map((device) {
      int span = _getGridSpanForDevice(device);

      return StaggeredGridTile.extent(
        crossAxisCellCount: 1, // Dynamic width
        mainAxisExtent: span * 100.0, // Dynamic height based on content
        child: ChangeNotifierProvider<SensorConfigurationProvider>.value(
          value: notifiers[device]!,
          child: SensorConfigurationDeviceRow(device: device),
        ),
      );
    }).toList();
  }

  /// Determines how many columns a device should span
  int _getGridSpanForDevice(Wearable device) {
    if (!device.hasCapability<SensorConfigurationManager>()) {
      return 1; // Default size
    }

    int sensorConfigCount = device
        .requireCapability<SensorConfigurationManager>()
        .sensorConfigurations
        .length;

    return sensorConfigCount.clamp(1, 4);
  }
}

class _ConfigApplyTarget {
  final Wearable primaryDevice;
  final Wearable? mirroredDevice;
  final SensorConfigurationProvider? mirroredProvider;
  final SensorConfigurationProvider provider;

  const _ConfigApplyTarget({
    required this.primaryDevice,
    required this.mirroredDevice,
    required this.mirroredProvider,
    required this.provider,
  });
}
