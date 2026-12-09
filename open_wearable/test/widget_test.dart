import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoAlertDialog,
        CupertinoButton,
        CupertinoNavigationBar,
        CupertinoTabBar,
        CupertinoTextField;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/view_models/label_provider.dart';
import 'package:open_wearable/view_models/sensor_recorder_provider.dart';
import 'package:open_wearable/view_models/wearables_provider.dart';
import 'package:open_wearable/widgets/common/app_text_field.dart';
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

  testWidgets('iOS uses Cupertino tabs and page navigation', (tester) async {
    await tester.pumpWidget(_homeApp(TargetPlatform.iOS));

    final tabs = find.byType(CupertinoTabBar);
    expect(tabs, findsOneWidget);
    expect(find.byType(CupertinoNavigationBar), findsOneWidget);
    await tester.tap(find.descendant(of: tabs, matching: find.text('Devices')));
    await tester.pumpAndSettle();
    expect(tester.widget<CupertinoTabBar>(tabs).currentIndex, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide macOS windows use a Cupertino sidebar', (tester) async {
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
Widget _homeApp(TargetPlatform platform) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => WearablesProvider()),
      ChangeNotifierProvider(create: (_) => SensorRecorderProvider()),
      ChangeNotifierProvider(create: (_) => LabelProvider(null)),
      ChangeNotifierProvider(create: (_) => FirmwareUpdateRequestProvider()),
    ],
    child: MaterialApp(
      theme: ThemeData(platform: platform),
      home: const HomePage(),
    ),
  );
}
