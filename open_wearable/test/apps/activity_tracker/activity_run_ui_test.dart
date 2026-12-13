import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:open_wearable/apps/activity_tracker/view_models/activity_tracker_controller.dart';
import 'package:open_wearable/apps/activity_tracker/widgets/activity_tracker_page.dart';
import 'package:open_wearable/apps/activity_tracker/widgets/activity_widgets.dart';
import 'package:open_wearable/theme/app_theme.dart';
import 'activity_test_support.dart';

void main() {
  testWidgets('the hold button works with assistive technology',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var held = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ActivityHoldButton(label: 'Hold', onHeld: () => held++),
        ),
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('Hold'));
    node.owner!.performAction(node.id, SemanticsAction.longPress);
    expect(held, 1);
    semantics.dispose();
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('run flow: start, live stats, summary, distance edit at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 760);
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
            theme: AppTheme.lightTheme(),
            home: ActivityTrackerPage(wearable: TestActivityWearable()),
          ),
        ),
      );
      await tester.pump();
      source.still();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      // Runs are part of a Steps session.
      await tester.tap(find.text('Steps'));
      await tester.pumpAndSettle();

      final runCard = find.text('Running');
      await tester.scrollUntilVisible(
        runCard,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Centre it, so the bottom buttons do not cover it.
      await Scrollable.ensureVisible(
        tester.element(runCard),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(runCard);
      await tester.pumpAndSettle();
      // Opening the page does not start a run.
      expect(c.activeRun, isNull);
      expect(find.text('•  Ready'), findsOneWidget);
      source.run(10);
      await tester.pumpAndSettle();
      expect(c.activeRun, isNull);
      expect(find.text('00:00'), findsOneWidget);
      final startButton = tester.getRect(find.byType(ElevatedButton));
      await tester.tap(find.text('Start run'));
      await tester.pumpAndSettle();
      expect(c.activeRun, isNotNull);
      // Ending takes the place of starting. Running or walking is not shown.
      final endButton = find.byKey(const ValueKey('end-run'));
      // The wide test font may wrap the longer label, so only the height differs.
      final end = tester.getRect(endButton);
      expect((end.left, end.right), (startButton.left, startButton.right));
      expect(end.bottom, startButton.bottom);
      expect(find.text('•  Recording'), findsOneWidget);
      expect(find.textContaining('Waiting'), findsNothing);

      source.walk(30); // 15 s walking, trimmed at the end
      for (var i = 0; i < 40; i++) {
        source.run(1);
      }
      await tester.pumpAndSettle();
      expect(find.text('•  Recording'), findsOneWidget);
      expect(find.text('•  Running'), findsNothing);
      expect(find.text('Heart rate'), findsNothing);
      expect(find.text('Cadence'), findsOneWidget);

      // A tap, a short hold and a slipping finger do not end the run.
      await tester.tap(endButton);
      await tester.pumpAndSettle();
      expect(c.activeRun, isNotNull);
      var touch = await tester.startGesture(tester.getCenter(endButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2900));
      await touch.up();
      await tester.pumpAndSettle();
      expect(c.activeRun, isNotNull);
      touch = await tester.startGesture(tester.getCenter(endButton));
      await tester.pump();
      await touch.moveBy(const Offset(0, -60));
      await tester.pump(const Duration(seconds: 4));
      await touch.up();
      await tester.pumpAndSettle();
      expect(c.activeRun, isNotNull);

      // Holding does, also with a slightly moving finger.
      touch = await tester.startGesture(tester.getCenter(endButton));
      await tester.pump();
      await touch.moveBy(const Offset(15, 10));
      await tester.pump(const Duration(milliseconds: 3100));
      await tester.pumpAndSettle();
      await touch.up();
      await tester.pumpAndSettle();
      expect(c.activeRun, isNull);
      expect(c.current!.runs, hasLength(1));
      expect(find.text('Run summary'), findsOneWidget);
      expect(find.text('•  Run recovered'), findsNothing);
      expect(find.textContaining('tap to correct'), findsOneWidget);
      expect(find.text('Total pace'), findsOneWidget);
      expect(find.text('Running pace'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('Not counted:'), 200);
      expect(find.text('Share of time'), findsOneWidget);
      final correct = find.textContaining('tap to correct');
      await tester.scrollUntilVisible(correct, -200);
      await Scrollable.ensureVisible(tester.element(correct), alignment: 0.5);
      await tester.pumpAndSettle();

      await tester.tap(correct);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '5,5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('5.50 km'), findsWidgets);
      expect(find.textContaining('Corrected by you'), findsOneWidget);
      expect(c.current!.runs.single.editedDistanceM, 5500);

      await tester.scrollUntilVisible(find.text('Cadence').last, 300);
      expect(find.text('Heart rate'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
      await tester.pump();
    });
  }
}
