import 'package:flutter_test/flutter_test.dart';
import 'package:open_wearable/apps/activity_tracker/models/activity_models.dart';
import 'package:open_wearable/apps/activity_tracker/models/run_tracker.dart';
import 'package:open_wearable/apps/activity_tracker/view_models/activity_tracker_controller.dart';
import 'activity_test_support.dart';

Future<(ActivityTrackerController, ReplayActivitySource, MemoryActivityStorage)>
    _tracking({RunTracker? runTracker}) async {
  final source = ReplayActivitySource();
  final storage = MemoryActivityStorage();
  final c = ActivityTrackerController(
    source: source,
    storage: storage,
    runTracker: runTracker,
    observeLifecycle: false,
  );
  await c.prepare('ear');
  source.still();
  await c.startActivity(ActivityKind.steps);
  return (c, source, storage);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('running steps also count as steps and are classified as running',
      () async {
    final (c, source, _) = await _tracking();
    source.run(20);
    expect(c.current!.steps, inInclusiveRange(52, 57));
    expect(c.runTracker.running, isTrue);
    source.walk(20);
    expect(c.runTracker.running, isFalse);
    c.dispose();
  });

  test('running and walking neither start nor stop a run on their own',
      () async {
    final (c, source, _) = await _tracking();
    source.run(150);
    expect(c.activeRun, isNull);
    c.startRun();
    source.run(30);
    source.walk(300);
    expect(c.activeRun, isNotNull);
    c.stopRun();
    final run = c.current!.runs.single;
    expect(run.endReason, 'manual');
    // Walking after the last running steps is trimmed.
    expect(run.stats.seconds, closeTo(30, 6));
    // walk(300) takes 300 steps at 2 steps/s, i.e. 150 s.
    expect(run.trimmedEndSeconds, closeTo(150, 6));
    c.dispose();
  });

  test('live stats include everything; a walk-only recording is kept',
      () async {
    final (c, source, _) = await _tracking();
    c.startRun();
    source.walk(80); // 40 s
    // Nothing is trimmed while recording.
    expect(c.liveRunStats!.seconds, closeTo(40, 1));
    expect(c.liveRunStats!.steps, greaterThan(60));
    c.stopRun();
    final run = c.current!.runs.single;
    expect(run.stats.seconds, closeTo(40, 1));
    expect(run.stats.runningSteps, 0);
    expect(c.runNotice, contains('No running'));
    c.dispose();
  });

  test('manual run trims walking and keeps steps', () async {
    final (c, source, storage) = await _tracking();
    c.startRun();
    source.walk(30);
    source.run(60);
    source.walk(30);
    final steps = c.current!.steps;
    c.stopRun();
    final run = c.current!.runs.single;
    final stats = run.stats;
    // Trimming works on 5 s bins: each end may keep up to one bin of walking.
    expect(stats.seconds, inInclusiveRange(58, 72));
    expect(stats.runningCadenceSpm, closeTo(168, 10));
    // walk(30) is 15 s on each side.
    expect(run.trimmedStartSeconds, closeTo(15, 6));
    expect(run.trimmedEndSeconds, closeTo(15, 6));
    // Every step stays in the step counter, walking or running.
    expect(c.current!.steps, steps);
    expect(steps, greaterThan(stats.steps));
    c.dispose();
    expect(storage.rawSamples, greaterThan(9000));
  });

  /// Steps, run seconds and missing seconds of 60 s running with a gap of
  /// [gap] seconds in every tenth second.
  Future<(int, double, double)> runWithGaps(double gap) async {
    final (c, source, _) = await _tracking();
    c.startRun();
    source.run(10);
    for (var i = 0; i < 50; i += 10) {
      source
        ..gap(gap)
        ..run(10 - gap);
    }
    c.stopRun();
    final stats = c.current!.runs.single.stats;
    c.dispose();
    return (stats.steps, stats.seconds, stats.missingSeconds);
  }

  test('short gaps of a run are filled, long ones shown as missing', () async {
    final (cleanSteps, cleanSeconds, cleanMissing) = await runWithGaps(0);
    expect(cleanMissing, 0);
    final (steps, seconds, missing) = await runWithGaps(0.5);
    expect(steps, closeTo(cleanSteps, 5));
    expect(seconds, closeTo(cleanSeconds, 0.2));
    expect(missing, 0);
    final (_, longSeconds, longMissing) = await runWithGaps(0.7);
    expect(longMissing, closeTo(3.5, 0.1));
    expect(longSeconds, closeTo(cleanSeconds - 3.5, 0.3));
  });

  test('gaps are not filled without a run and pauses are not missing',
      () async {
    final (c, source, _) = await _tracking();
    source
      ..run(20)
      ..gap(0.5);
    final before = c.current!.steps;
    source.emit(9.81);
    expect(c.current!.steps, before);
    c.startRun();
    source.run(20);
    c.pause();
    source
      ..gap(3)
      ..still();
    c.resume();
    source
      ..still()
      ..run(20);
    c.stopRun();
    expect(c.current!.runs.single.stats.missingSeconds, 0);
    expect(c.current!.jumps, isEmpty);
    c.dispose();
  });

  test('runs belong to step sessions; ending the session ends the run',
      () async {
    final (c, source, _) = await _tracking();
    c.startRun();
    source.run(30);
    // Another activity cannot start while the session (and run) is active.
    await c.startActivity(ActivityKind.squats);
    expect(c.mode, ActivityKind.steps);
    final session = await c.finish();
    expect(session!.runs.single.endReason, 'session');
    c.dispose();
  });

  test('editing the distance calibrates the step length of later runs',
      () async {
    final (c, source, _) = await _tracking();
    c.startRun();
    source.run(60);
    c.stopRun();
    final first = c.current!.runs.single;
    final estimate = first.stats.estimatedDistanceM;
    c.editRunDistance(first, estimate * 1.2);
    expect(first.stats.distanceM, closeTo(estimate * 1.2, 1e-6));
    expect(c.runStepScale, closeTo(1.2, 1e-6));
    c.startRun();
    source.run(60);
    c.stopRun();
    final second = c.current!.runs.last;
    expect(second.runStepLengthM, closeTo(1.2, 1e-6));
    c.dispose();
  });

  test('an active run is checkpointed and restored as interrupted', () async {
    final (c, source, storage) = await _tracking();
    c.startRun();
    source.run(60);
    await c.checkpoint();
    c.dispose();
    await Future<void>.delayed(Duration.zero);
    final restored = ActivityTrackerController(
      source: ReplayActivitySource(),
      storage: storage,
      observeLifecycle: false,
    );
    await restored.ready;
    final run = restored.sessions.single.runs.single;
    expect(run.interrupted, isTrue);
    expect(run.stats.seconds, closeTo(60, 8));
    restored.dispose();
  });
}
