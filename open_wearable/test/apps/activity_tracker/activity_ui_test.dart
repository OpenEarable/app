import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:open_wearable/apps/activity_tracker/models/activity_models.dart';
import 'package:open_wearable/apps/activity_tracker/view_models/activity_tracker_controller.dart';
import 'package:open_wearable/apps/activity_tracker/widgets/activity_session_pages.dart';
import 'package:open_wearable/apps/activity_tracker/widgets/activity_tracker_page.dart';
import 'package:open_wearable/theme/app_theme.dart';
import 'activity_test_support.dart';

void main() {
  testWidgets('saved sessions remain accessible without a connected device',
      (tester) async {
    final c = ActivityTrackerController(
      source: ReplayActivitySource(),
      storage: MemoryActivityStorage(),
      observeLifecycle: false,
    );
    await c.ready;
    c.sessions.add(
      ActivitySession(
        id: 'offline',
        startedAt: DateTime(2026),
        endedAt: DateTime(2026, 1, 1, 0, 1),
        deviceName: 'ear',
        steps: 42,
      ),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: c,
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: const ActivityTrackerPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('View sessions'));
    await tester.pumpAndSettle();
    expect(find.textContaining('42 steps'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
    await tester.pump();
  });
  Future<void> preview(WidgetTester tester, String name, GlobalKey key) async {
    final output = Platform.environment['ACTIVITY_PREVIEW_DIRECTORY'];
    if (output == null) return;
    await tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()
              as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$output/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('readiness, workout and session navigation at $width px',
        (tester) async {
      tester.view.physicalSize = Size(width, width == 320 ? 568 : 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final font = Platform.environment['ACTIVITY_PREVIEW_FONT'];
      if (font != null) {
        await tester.runAsync(() async {
          final loader = FontLoader('Roboto')
            ..addFont(File(font).readAsBytes().then(ByteData.sublistView));
          await loader.load();
          final icons = Platform.environment['ACTIVITY_PREVIEW_MATERIAL_ICONS'];
          if (icons != null) {
            await (FontLoader('MaterialIcons')
                  ..addFont(
                    File(icons).readAsBytes().then(ByteData.sublistView),
                  ))
                .load();
          }
        });
      }
      final hostTheme = AppTheme.lightTheme();
      final theme = font == null
          ? hostTheme
          : hostTheme.copyWith(
              textTheme: hostTheme.textTheme.apply(fontFamily: 'Roboto'),
              elevatedButtonTheme: ElevatedButtonThemeData(
                style: hostTheme.elevatedButtonTheme.style!.copyWith(
                  textStyle: WidgetStatePropertyAll(
                    hostTheme.elevatedButtonTheme.style!.textStyle!
                        .resolve({})!.copyWith(fontFamily: 'Roboto'),
                  ),
                ),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: hostTheme.outlinedButtonTheme.style!.copyWith(
                  textStyle: WidgetStatePropertyAll(
                    hostTheme.outlinedButtonTheme.style!.textStyle!
                        .resolve({})!.copyWith(fontFamily: 'Roboto'),
                  ),
                ),
              ),
            );
      final source = ReplayActivitySource();
      final c = ActivityTrackerController(
        source: source,
        storage: MemoryActivityStorage(),
        observeLifecycle: false,
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: c,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme,
              home: ActivityTrackerPage(wearable: TestActivityWearable()),
            ),
          ),
        ),
      );
      await tester.pump();
      source.still();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('Ready to move?'), findsOneWidget);
      // The activity choice is its own step after the readiness check.
      expect(find.text('Squats'), findsNothing);
      expect(c.sessions, isEmpty);
      await preview(tester, 'ready-$width', key);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Squats'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await preview(tester, 'activities-$width', key);
      await tester.tap(find.text('Squats'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Counting repetitions'), findsOneWidget);
      expect(c.current!.kind, ActivityKind.squats);
      await preview(tester, 'squats-$width', key);
      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      expect(find.text('Take your time'), findsOneWidget);
      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End session'));
      await tester.pumpAndSettle();
      expect(c.isTracking, isFalse);
      expect(c.sessions.single.sets.single.kind, ActivityKind.squats);
      await tester.tap(find.text('View sessions'));
      await tester.pumpAndSettle();
      expect(find.text('Sessions'), findsOneWidget);
      expect(find.textContaining('Squats ·'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete session'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(c.sessions, isEmpty);
      expect(find.text('No sessions yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
      await tester.pump();
    });
  }
  testWidgets('sessions start per activity and end when it is left',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = ReplayActivitySource();
    final c = ActivityTrackerController(
      source: source,
      storage: MemoryActivityStorage(),
      observeLifecycle: false,
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: c,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ActivityTrackerPage(wearable: TestActivityWearable()),
                ),
              ),
              child: const Text('Open tracker'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open tracker'));
    // The connecting spinner never settles; pump past the route transition.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    source.still();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    // The overview itself never starts a session.
    expect(c.isTracking, isFalse);
    expect(c.sessions, isEmpty);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    Future<void> open(String tile) async {
      await tester.scrollUntilVisible(
        find.text(tile),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(tile));
      await tester.pumpAndSettle();
    }

    // Back from an activity asks, then ends exactly that session.
    await open('Jump test');
    expect(c.current!.kind, ActivityKind.jumps);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('End jump test session?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('End session'),
      ),
    );
    await tester.pumpAndSettle();
    expect(c.isTracking, isFalse);
    expect(c.sessions.single.endedAt, isNotNull);
    expect(source.closed, isFalse);
    expect(find.text('Choose an activity'), findsOneWidget);

    // Cancel keeps the session; End session closes it.
    await open('Steps');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(c.isTracking, isTrue);
    await tester.tap(find.text('End session'));
    await tester.pumpAndSettle();
    expect(c.isTracking, isFalse);
    expect(c.sessions.map((s) => s.kind), [
      ActivityKind.steps,
      ActivityKind.jumps,
    ]);
    expect(c.sessions.every((s) => s.endedAt != null), isTrue);

    // The hold indicator follows the sensor and disappears when ready.
    await open('Push-ups');
    final holdIndicator = find.byType(CircularProgressIndicator);
    double? holdValue() =>
        tester.widget<CircularProgressIndicator>(holdIndicator).value;
    expect(find.text('Hold the start position'), findsOneWidget);
    expect(holdValue(), 0);
    source.still(20);
    await tester.pump(const Duration(seconds: 1));
    expect(holdValue(), closeTo(0.4, 0.01));
    source.emit(9.80665, gyro: const MotionVector(0, 0, 0.4));
    await tester.pump(const Duration(seconds: 1));
    expect(holdValue(), 0);
    source.still(60);
    await tester.pump(const Duration(seconds: 1));
    expect(holdIndicator, findsNothing);
    expect(find.text('Ready · lower your body'), findsOneWidget);
    await tester.tap(find.text('End session'));
    await tester.pumpAndSettle();

    // Leaving the tracker releases the wearable without a dialog.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Ready to move?'), findsOneWidget);
    expect(source.closed, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open tracker'), findsOneWidget);
    expect(source.closed, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
    await tester.pump();
  });
  testWidgets(
      'English study inputs save an actual comparison and render in dark mode',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = ActivityTrackerController(
      source: ReplayActivitySource(),
      storage: MemoryActivityStorage(),
      observeLifecycle: false,
    );
    await c.ready;
    final session = ActivitySession(
      id: 'test',
      startedAt: DateTime(2026),
      deviceName: 'ear',
      steps: 99,
    );
    c.sessions.add(session);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: c,
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: ActivityStudyPage(session: session),
        ),
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Participant ID'),
      'P01',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Movement pattern / trial'),
      'Slow walking',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Reference count'),
      '100',
    );
    await tester.scrollUntilVisible(
      find.text('Save reference trial'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save reference trial'));
    await tester.pumpAndSettle();
    expect(session.trials.single.countError, -1);
    expect(session.trials.single.participant, 'P01');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
    await tester.pump();
  });
}
