import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/view_models/wearables_provider.dart';
import 'package:open_wearable/widgets/devices/device_detail/device_detail_page.dart';
import 'package:open_wearable/widgets/devices/devices_page.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
      'wide device layouts respect landscape insets and open the scanner route',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 420);
    tester.view.padding = const FakeViewPadding(
      left: 60,
      top: 40,
      right: 40,
      bottom: 40,
    );
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetPadding);

    final provider = _DeviceList();
    addTearDown(provider.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, __) => const DevicesPage()),
        GoRoute(
          path: '/connect-devices',
          builder: (_, __) => const Scaffold(body: Text('Scanner route')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<WearablesProvider>.value(
        value: provider,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(grid.padding, const EdgeInsets.fromLTRB(70, 10, 50, 50));

    await tester.tap(find.byType(DeviceRow));
    await tester.pumpAndSettle();
    final details = find.byType(DeviceDetailPage);
    final bounds = tester.getRect(details);
    expect(bounds.left, 84);
    expect(bounds.top, 64);
    expect(bounds.right, 736);
    expect(bounds.bottom, 356);

    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect Device'));
    await tester.pumpAndSettle();
    expect(find.text('Scanner route'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
  });
}

/// Supplies a device without starting discovery or background synchronization.
class _DeviceList extends WearablesProvider {
  @override
  final List<Wearable> wearables = [_LayoutDevice()];
}

/// A device with no optional capabilities for checking the details dialog.
class _LayoutDevice extends Wearable {
  _LayoutDevice()
      : super(
          name: 'Layout test device',
          disconnectNotifier: WearableDisconnectNotifier(),
        );

  @override
  String get deviceId => 'layout-test-device';

  @override
  Future<void> disconnect() async {}
}
