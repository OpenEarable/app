import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_wearable/widgets/common/app_navigation_bar.dart';
import 'package:open_wearable/widgets/common/app_toolbar_button.dart';
import 'package:open_wearable/widgets/common/app_window_title_bar.dart';

void main() {
  testWidgets(
    'the window title bar is installed only on macOS',
    (tester) async {
      const channel = MethodChannel('cn_toolbar');
      const appearance = MethodChannel('open_wearable/window_appearance');
      const background = Color(0xFFF4F7FB);
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      final appearanceCalls = <MethodCall>[];
      messenger.setMockMethodCallHandler(appearance, (call) async {
        appearanceCalls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(appearance, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(scaffoldBackgroundColor: background),
          builder: (context, child) => AppWindowTitleBar.root(child: child!),
          home: const Scaffold(body: Text('Page content')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Page content'), findsOneWidget);

      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final install = calls.singleWhere((call) => call.method == 'setToolbar');
        expect(install.arguments, containsPair('title', 'OpenWearables'));
        expect(install.arguments, containsPair('style', 'unifiedCompact'));
        expect(appearanceCalls.single.method, 'setBackground');
        expect(appearanceCalls.single.arguments, background.toARGB32());
        await tester.pumpWidget(const SizedBox.shrink());
        expect(calls.last.method, 'removeToolbar');
      } else {
        expect(calls, isEmpty);
        expect(appearanceCalls, isEmpty);
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'the macOS toolbar invokes the visible page command and restores it on back',
    (tester) async {
      const channel = MethodChannel('cn_toolbar');
      const codec = StandardMethodCodec();
      final messenger = tester.binding.defaultBinaryMessenger;
      final installations = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'setToolbar') {
          installations.add(call.arguments as Map<Object?, Object?>);
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final navigator = GlobalKey<NavigatorState>();
      var presses = 0;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          builder: (context, child) => AppWindowTitleBar(child: child!),
          home: Scaffold(
            appBar: AppNavigationBar(
              title: const Text('Log files'),
              actions: [
                AppToolbarButton(
                  label: 'Clear all logs',
                  icon: Icons.delete,
                  symbol: 'trash',
                  onPressed: () => presses++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final activeToolbar = installations.last;
      expect(activeToolbar, containsPair('title', 'Log files'));
      final item = (activeToolbar['items'] as List<Object?>).single as Map;
      expect(item, containsPair('label', 'Clear all logs'));
      expect(find.byTooltip('Clear all logs'), findsNothing);

      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          MethodCall('onButtonPressed', {
            'token': activeToolbar['token'],
            'id': item['id'],
          }),
        ),
        (_) {},
      );
      expect(presses, 1);

      navigator.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(
            appBar: AppNavigationBar(title: Text('Details')),
            body: Text('Details content'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final detailToolbar = installations.last;
      expect(detailToolbar, containsPair('title', 'Details'));
      final back = (detailToolbar['items'] as List<Object?>).single as Map;
      expect(back, containsPair('label', 'Back'));
      expect(back, containsPair('navigational', true));

      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          MethodCall('onButtonPressed', {
            'token': detailToolbar['token'],
            'id': back['id'],
          }),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.text('Details content'), findsNothing);
      expect(installations.last, containsPair('title', 'Log files'));

      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );
}
