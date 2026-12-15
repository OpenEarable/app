import 'dart:io' show Platform;

import 'package:cupertino_native_better/cupertino_native_better.dart'
    show
        CNSegmentedControl,
        CNSidebar,
        CNSwitch,
        CNTabBar,
        CNToolbarSegmentedGroup,
        PlatformVersion;
import 'package:flutter/services.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoAlertDialog,
        CupertinoButton,
        CupertinoNavigationBarBackButton,
        CupertinoSliverNavigationBar,
        CupertinoSlidingSegmentedControl,
        CupertinoTabBar,
        CupertinoTextField;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/router.dart';
import 'package:open_wearable/view_models/label_provider.dart';
import 'package:open_wearable/widgets/settings/general_settings_page.dart';
import 'package:open_wearable/view_models/sensor_recorder_provider.dart';
import 'package:open_wearable/view_models/wearables_provider.dart';
import 'package:open_wearable/widgets/common/app_switch.dart';
import 'package:open_wearable/widgets/common/app_text_field.dart';
import 'package:open_wearable/widgets/common/app_window_title_bar.dart';
import 'package:open_wearable/widgets/home_page.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('Home shell shows top-level navigation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_homeApp(TargetPlatform.android));

    expect(find.text('Overview'), findsWidgets);
    expect(find.text('Devices'), findsWidgets);
    expect(find.text('Sensors'), findsWidgets);
    expect(find.text('Apps'), findsWidgets);
    expect(find.text('Settings'), findsWidgets);

    final navigationBar = find.byType(NavigationBar);
    expect(tester.widget<NavigationBar>(navigationBar).selectedIndex, 0);
    await tester.tap(
      find.descendant(
        of: navigationBar,
        matching: find.text('Devices'),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(navigationBar).selectedIndex, 1);
  });

  testWidgets('iOS uses collapsing Cupertino titles, including Sensors',
      (tester) async {
    PlatformVersion.debugForceFallbacks = true;
    addTearDown(PlatformVersion.reset);
    await tester.binding.setSurfaceSize(const Size(430, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_homeApp(TargetPlatform.iOS));

    final tabs = find.byType(CupertinoTabBar);
    final navigationBar = find.byType(CupertinoSliverNavigationBar);
    expect(tabs, findsOneWidget);
    expect(navigationBar, findsOneWidget);
    final overview = tester.widget<CupertinoSliverNavigationBar>(navigationBar);
    expect((overview.largeTitle as Text).data, 'Overview');
    expect(overview.alwaysShowMiddle, isFalse);
    expect(overview.border, isNull);
    expect(overview.bottom?.preferredSize.height, 6);
    expect(
      overview.backgroundColor,
      Theme.of(tester.element(navigationBar))
          .scaffoldBackgroundColor
          .withValues(alpha: 0.78),
    );

    final outerScroll = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    final expandedPosition = outerScroll.position.pixels;
    await tester.drag(find.byType(ListView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(outerScroll.position.pixels, greaterThan(expandedPosition));

    await tester.tap(find.descendant(of: tabs, matching: find.text('Sensors')));
    await tester.pumpAndSettle();
    expect(tester.widget<CupertinoTabBar>(tabs).currentIndex, 2);
    final sensors = tester.widget<CupertinoSliverNavigationBar>(navigationBar);
    expect((sensors.largeTitle as Text).data, 'Sensors');
    expect(sensors.bottom?.preferredSize.height, 54);
    final selector = find.byType(CNSegmentedControl);
    expect(
      tester.widget<CNSegmentedControl>(selector).selectedIndex,
      0,
    );
    await tester.tap(find.text('Live Data'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CNSegmentedControl>(selector).selectedIndex,
      1,
    );
    expect(find.text('Configure'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('iOS preserves tab history and supports swiping back',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    router.go('/?tab=settings');
    await tester.pumpWidget(_homeApp(TargetPlatform.iOS, useRouter: true));
    await tester.pumpAndSettle();

    final tabs = find.byType(CupertinoTabBar);
    expect(tester.widget<CupertinoTabBar>(tabs).currentIndex, 4);
    await tester.tap(find.text('General settings'));
    await tester.pumpAndSettle();
    expect(find.byType(GeneralSettingsPage), findsOneWidget);
    expect(tabs, findsOneWidget);
    final back = find.byType(CupertinoNavigationBarBackButton);
    expect(back, findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.byType(GeneralSettingsPage), findsNothing);
    await tester.tap(find.text('General settings'));
    await tester.pumpAndSettle();

    await tester
        .tap(find.descendant(of: tabs, matching: find.text('Overview')));
    await tester.pumpAndSettle();
    expect(find.byType(GeneralSettingsPage), findsNothing);
    await tester
        .tap(find.descendant(of: tabs, matching: find.text('Settings')));
    await tester.pumpAndSettle();
    expect(find.byType(GeneralSettingsPage), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(1100, 740));
    await tester.pumpAndSettle();
    expect(find.byType(GeneralSettingsPage), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(430, 740));
    await tester.pumpAndSettle();

    final swipe = await tester.startGesture(const Offset(2, 300));
    await swipe.moveBy(const Offset(110, 0));
    await tester.pump();
    await swipe.moveBy(const Offset(-100, 0));
    await tester.pump(const Duration(milliseconds: 300));
    await swipe.up();
    await tester.pumpAndSettle();
    expect(find.byType(GeneralSettingsPage), findsOneWidget);

    await tester.dragFrom(const Offset(2, 300), const Offset(350, 0));
    await tester.pumpAndSettle();
    expect(find.byType(GeneralSettingsPage), findsNothing);
    expect(find.text('Log files'), findsOneWidget);

    router.push<void>(
      '/view',
      extra: const Scaffold(body: Text('Global page')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Global page'), findsOneWidget);
    expect(tabs, findsNothing);
    router.pop();
    await tester.pumpAndSettle();
    expect(tester.widget<CupertinoTabBar>(tabs).currentIndex, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the Mac window toolbar keeps section selection when resized',
    (tester) async {
      const toolbar = MethodChannel('cn_toolbar');
      final messenger = tester.binding.defaultBinaryMessenger;
      final installations = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(toolbar, (call) async {
        if (call.method == 'setToolbar') {
          installations.add(call.arguments as Map<Object?, Object?>);
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(toolbar, null));

      await tester.binding.setSurfaceSize(const Size(620, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_homeApp(TargetPlatform.macOS));

      final scope = find.byType(AppWindowSectionNavigation);
      CNToolbarSegmentedGroup selector() =>
          tester.widget<AppWindowSectionNavigation>(scope).item
              as CNToolbarSegmentedGroup;
      expect(selector().segments.map((item) => item.label), [
        'Overview',
        'Devices',
        'Sensors',
        'Apps',
        'Settings',
      ]);
      expect(
        selector().segments.map((segment) => segment.customIcon),
        [
          Icons.home,
          Icons.dashboard_outlined,
          Icons.ssid_chart_outlined,
          Icons.apps_outlined,
          Icons.settings_outlined,
        ],
      );
      expect(selector().selectedIndices, {0});
      expect(find.byType(CNTabBar), findsNothing);
      expect(find.byType(CupertinoSliverNavigationBar), findsNothing);

      selector().onSelected!(1);
      await tester.pumpAndSettle();
      expect(selector().selectedIndices, {1});
      expect(selector().segments[1].customIcon, Icons.dashboard);

      await tester.binding.setSurfaceSize(const Size(1100, 750));
      await tester.pumpAndSettle();
      expect(
        selector().segments.every((segment) => segment.customIcon == null),
        isTrue,
      );
      expect(selector().selectedIndices, {1});
      final visibleToolbar = installations.last;
      expect(visibleToolbar, containsPair('title', 'Devices'));
      expect(
        visibleToolbar['items'] as List<Object?>,
        contains(containsPair('id', 'app-sections')),
      );

      expect(find.byType(CNSidebar), findsNothing);
      selector().onSelected!(2);
      await tester.pumpAndSettle();
      final sensorSelector = find.byType(CupertinoSlidingSegmentedControl<int>);
      expect(tester.getCenter(sensorSelector).dx, 550);
      expect(tester.getSize(sensorSelector).width, 384);
      await tester.tap(
        find.descendant(
          of: sensorSelector,
          matching: find.text('Live Data'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<CupertinoSlidingSegmentedControl<int>>(sensorSelector)
            .groupValue,
        1,
      );

      selector().onSelected!(4);
      await tester.pumpAndSettle();
      expect(selector().selectedIndices, {4});

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 600));
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
    skip: !Platform.isMacOS,
  );

  testWidgets('wide macOS windows use a Cupertino sidebar in fallback mode',
      (tester) async {
    PlatformVersion.debugForceFallbacks = true;
    addTearDown(PlatformVersion.reset);
    await tester.binding.setSurfaceSize(const Size(1100, 750));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_homeApp(TargetPlatform.macOS));

    expect(find.byType(NavigationRail), findsNothing);
    final devices = find.widgetWithText(CupertinoButton, 'Devices');
    expect(devices, findsOneWidget);
    await tester.tap(devices);
    await tester.pumpAndSettle();
    expect(
      tester.widget<IndexedStack>(find.byType(IndexedStack).first).index,
      1,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the macOS settings row updates the native switch through its label',
    (tester) async {
      var value = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.macOS),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => AppSwitchListTile(
                value: value,
                title: const Text('Enable example'),
                onChanged: (nextValue) => setState(() => value = nextValue),
              ),
            ),
          ),
        ),
      );

      final nativeSwitch = find.byType(CNSwitch);
      expect(
        tester.widget<CNSwitch>(nativeSwitch).semanticLabel,
        'Enable example',
      );
      expect(tester.widget<CNSwitch>(nativeSwitch).value, isFalse);
      await tester.tap(find.text('Enable example'));
      await tester.pumpAndSettle();
      expect(tester.widget<CNSwitch>(nativeSwitch).value, isTrue);
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
    skip: !Platform.isMacOS,
  );

  testWidgets('Cupertino alerts can edit text without a Material surface',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAdaptiveDialog<void>(
              context: context,
              builder: (_) => AlertDialog.adaptive(
                title: const Text('Edit'),
                content: AppTextField(
                  controller: controller,
                  decoration: const InputDecoration(hintText: 'Prefix'),
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField), 'Prefix');
    expect(controller.text, 'Prefix');
    expect(tester.takeException(), isNull);
  });

  testWidgets('macOS text forms validate through the shared form state',
      (tester) async {
    final formKey = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.macOS),
        home: Scaffold(
          body: Form(
            key: formKey,
            child: AppTextFormField(
              initialValue: '0',
              decoration: const InputDecoration(labelText: 'Frequency'),
              keyboardType: TextInputType.number,
              validator: (value) => value == '0' ? 'Enter a frequency' : null,
            ),
          ),
        ),
      ),
    );

    expect(formKey.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Enter a frequency'), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField), '50');
    expect(formKey.currentState!.validate(), isTrue);
    await tester.pump();
    expect(find.text('Enter a frequency'), findsNothing);
  });
}

/// Builds the shared home screen with the platform under test.
Widget _homeApp(TargetPlatform platform, {bool useRouter = false}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => WearablesProvider()),
      ChangeNotifierProvider(create: (_) => SensorRecorderProvider()),
      ChangeNotifierProvider(create: (_) => LabelProvider(null)),
      ChangeNotifierProvider(create: (_) => FirmwareUpdateRequestProvider()),
    ],
    child: useRouter
        ? MaterialApp.router(
            theme: ThemeData(platform: platform),
            routerConfig: router,
          )
        : MaterialApp(
            theme: ThemeData(platform: platform),
            home: const HomePage(),
          ),
  );
}
