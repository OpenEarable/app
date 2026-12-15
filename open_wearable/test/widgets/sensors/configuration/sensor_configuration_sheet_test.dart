import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/view_models/sensor_configuration_provider.dart';
import 'package:open_wearable/widgets/sensors/configuration/sensor_configuration_value_row.dart';
import 'package:provider/provider.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('sensor configuration sheet respects safe areas on $platform',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(480, 440);
      const safeInsets = FakeViewPadding(top: 80, bottom: 26);
      tester.view.padding = safeInsets;
      tester.view.viewPadding = safeInsets;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);

      final configuration = _TestConfiguration();
      final provider = SensorConfigurationProvider(
        sensorConfigurationManager: _TestConfigurationManager([configuration]),
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: Builder(
            builder: (context) => MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => ChangeNotifierProvider.value(
                    value: provider,
                    child: Scaffold(
                      body: SensorConfigurationValueRow(
                        sensorConfiguration: configuration,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Temperature'));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(sheet, findsOneWidget);
      expect(
        tester.getTopLeft(sheet).dy,
        greaterThanOrEqualTo(80),
      );
      expect(
        tester.getBottomLeft(find.byType(ListView)).dy,
        lessThanOrEqualTo(414),
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });
  }
}

/// Provides one read-only setting for opening the configuration sheet.
class _TestConfiguration extends SensorConfiguration {
  _TestConfiguration()
      : super(
          name: 'Temperature',
          values: [SensorConfigurationValue(key: 'off')],
        );

  @override
  void setConfiguration(SensorConfigurationValue configuration) {}
}

/// Supplies the settings without a connected device.
class _TestConfigurationManager implements SensorConfigurationManager {
  _TestConfigurationManager(this.sensorConfigurations);

  @override
  final List<SensorConfiguration> sensorConfigurations;

  @override
  Stream<Map<SensorConfiguration, SensorConfigurationValue>>
      get sensorConfigurationStream => const Stream.empty();
}
