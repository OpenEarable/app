import 'dart:io' show Platform;

import 'package:cupertino_native_better/cupertino_native_better.dart'
    show CNSwitch;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/settings/connectors_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'the Mac connector switch handles Flutter taps and native events',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      const toolbar = MethodChannel('cn_toolbar');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(toolbar, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(toolbar, null));

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: TargetPlatform.macOS),
            home: const ConnectorsPage(),
          ),
        );
      });

      final toggle = find.byType(CNSwitch);
      await tester.runAsync(() async {
        for (var attempt = 0;
            attempt < 50 && toggle.evaluate().isEmpty;
            attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(tester.widget<CNSwitch>(toggle).value, isFalse);

      expect(tester.widget<CNSwitch>(toggle).enabled, isTrue);

      await tester.tapAt(tester.getCenter(toggle));
      await tester.pumpAndSettle();
      expect(tester.widget<CNSwitch>(toggle).value, isTrue);
      final apply = find.widgetWithText(ElevatedButton, 'Save & Apply');
      expect(tester.widget<ElevatedButton>(apply).onPressed, isNotNull);

      // Widget tests cannot click an NSView. Send the AppKit plugin's event
      // through the actual Dart channel handler instead.
      final nativeView = tester.widget<AppKitView>(find.byType(AppKitView));
      const viewId = 900;
      const channel = MethodChannel('CupertinoNativeSwitch_900');
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      nativeView.onPlatformViewCreated!(viewId);
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('valueChanged', {'value': false}),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();

      expect(tester.widget<CNSwitch>(toggle).value, isFalse);
      expect(tester.widget<ElevatedButton>(apply).onPressed, isNull);
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
    skip: !Platform.isMacOS,
  );
}
