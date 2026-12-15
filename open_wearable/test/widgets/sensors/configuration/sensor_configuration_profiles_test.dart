import 'dart:io' show Platform;

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoSlidingSegmentedControl;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/app_store_preview.dart';
import 'package:open_wearable/view_models/sensor_configuration_provider.dart';
import 'package:open_wearable/widgets/sensors/configuration/sensor_configuration_device_row.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'tapping Profiles opens it in the Mac sensor card',
    (tester) async {
      final device = AppStorePreviewWearable();
      final provider = SensorConfigurationProvider(
        sensorConfigurationManager:
            device.requireCapability<SensorConfigurationManager>(),
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.macOS),
          home: Scaffold(
            body: ChangeNotifierProvider.value(
              value: provider,
              child: ListView(
                children: [
                  SensorConfigurationDeviceRow(
                    device: device,
                    storageScope: 'profile-test',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final selector = find.byType(CupertinoSlidingSegmentedControl<int>);
      await tester.tap(find.text('Profiles'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        tester.widget<CupertinoSlidingSegmentedControl<int>>(selector).groupValue,
        1,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 8));
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
    skip: !Platform.isMacOS,
  );
}
