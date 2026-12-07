import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_platform_widgets/flutter_platform_widgets.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/apps/widgets/app_compatibility.dart';
import 'package:open_wearable/view_models/sensor_configuration_provider.dart';
import 'package:open_wearable/view_models/wearables_provider.dart';
import 'package:provider/provider.dart';

final List<String> mocitDemoSupportedDevices = [
  'OpenEarable',
];
final List<WearableCapabilityRequirement> mocitDemoRequiredCapabilities = [
  WearableCapabilityRequirement.capability<SensorManager>(
    label: 'Sensor streaming',
  ),
];

/// Shows live accelerometer samples from the OpenEarable selected in Apps.
class MociotDemoPage extends StatefulWidget {
  static const title = 'MoCIoT Demo';

  final Wearable wearable;

  const MociotDemoPage({super.key, required this.wearable});

  @override
  State<MociotDemoPage> createState() => _MociotDemoPageState();
}

/// Enables streaming for the selected sensor for the lifetime of the page.
class _MociotDemoPageState extends State<MociotDemoPage> {
  late final WearablesProvider _wearables;
  (Sensor, Stream<SensorValue>)? _accelerometer;
  (SensorConfiguration, SensorConfigurationValue)? _restore;

  /// Checks the selected connection instance, even after the device reconnects.
  bool _isConnected(WearablesProvider provider) => provider.wearables
      .any((wearable) => identical(wearable, widget.wearable));

  @override
  void initState() {
    super.initState();
    _wearables = context.read<WearablesProvider>();
    if (_isConnected(_wearables)) {
      _startStreaming();
    }
  }

  /// Adds the streaming option while preserving any active recording and rate.
  void _startStreaming() {
    final sensor = widget.wearable
        .getCapability<SensorManager>()
        ?.sensors
        .where(
          (sensor) =>
              sensor.sensorName.trim().toLowerCase() == 'accelerometer' &&
              sensor.axisCount == 3 &&
              sensor.axisUnits.length == 3,
        )
        .firstOrNull;
    if (sensor == null) return;

    final config = sensor.relatedConfigurations
        .whereType<ConfigurableSensorConfiguration>()
        .firstOrNull;
    if (config == null) return;

    final configurations = context.read<SensorConfigurationProvider>();
    final previous = configurations.getLastReportedConfigurationValue(config) ??
        config.offValue;
    if (previous is! ConfigurableSensorConfigurationValue) return;

    const streaming = StreamSensorConfigOption();
    if (!previous.options.contains(streaming)) {
      final options = {...previous.options, streaming};
      final value = config.values.where((value) {
        return setEquals(value.options, options) &&
            (previous.options.isEmpty ||
                value.withoutOptions() == previous.withoutOptions());
      }).firstOrNull;
      if (value == null) return;

      config.setConfiguration(value);
      _restore = (config, previous);
    }

    _accelerometer = (sensor, sensor.sensorStream);
  }

  @override
  void dispose() {
    if (_restore case (final configuration, final previous)
        when _isConnected(_wearables)) {
      configuration.setConfiguration(previous);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connected = context.select<WearablesProvider, bool>(_isConnected);
    final Widget body;
    if (!connected) {
      body = const Center(child: Text('OpenEarable disconnected.'));
    } else if (_accelerometer case (final sensor, final samples)) {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Accelerometer', style: Theme.of(context).textTheme.titleLarge),
          Text(widget.wearable.name),
          const SizedBox(height: 12),
          _readout(sensor, samples),
        ],
      );
    } else {
      body =
          const Center(child: Text('Accelerometer streaming is unavailable.'));
    }
    return PlatformScaffold(
      appBar: PlatformAppBar(title: const Text(MociotDemoPage.title)),
      body: body,
    );
  }

  /// Renders the latest three-axis sample in the sensor's reported units.
  Widget _readout(Sensor sensor, Stream<SensorValue> samples) =>
      StreamBuilder<SensorValue>(
        stream: samples,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Accelerometer stream failed.');
          }
          final sample = snapshot.data;
          if (sample is! SensorDoubleValue || sample.values.length != 3) {
            return const Text('Waiting for accelerometer data…');
          }
          return Column(
            children: [
              for (var axis = 0; axis < 3; axis++)
                ListTile(
                  title: Text(sensor.axisNames[axis]),
                  trailing: Text(
                    '${sample.values[axis].toStringAsFixed(2)} ${sensor.axisUnits[axis]}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
            ],
          );
        },
      );
}
