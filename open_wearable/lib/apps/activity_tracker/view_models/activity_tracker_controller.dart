import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:open_wearable/models/app_shutdown_settings.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/activity_engine.dart';
import '../models/activity_models.dart';
import '../models/run_gap_filler.dart';
import '../models/run_tracker.dart';
import '../services/activity_sensor_source.dart';
import '../services/activity_storage.dart';

/// App-wide session owner: navigation never owns the live sensor subscription.
/// Confirmed results are checkpointed; incomplete cycles are never restored.
class ActivityTrackerController extends ChangeNotifier
    with WidgetsBindingObserver {
  ActivityTrackerController({
    required this.source,
    ActivityStorage? storage,
    RunTracker? runTracker,
    bool observeLifecycle = true,
  })  : storage = storage ?? ActivityStorage(),
        runTracker = runTracker ?? RunTracker(),
        _observeLifecycle = observeLifecycle {
    if (observeLifecycle) WidgetsBinding.instance.addObserver(this);
    ready = _load();
    _sampleSubscription = source.samples.listen(
      _onSample,
      onError: (Object e) => _interrupt('Motion stream interrupted: $e'),
    );
    _statusSubscription = source.interruptions.listen((message) {
      if (message != null) _interrupt(message);
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (deviceId == null) return;
      if (_lastArrival != null &&
          DateTime.now().difference(_lastArrival!).inSeconds >= 2 &&
          interruption == null) {
        _interrupt('Motion data interrupted');
      }
      if (isTracking && ++_ticks % 5 == 0) unawaited(checkpoint());
      _notify();
    });
  }
  final ActivitySensorSource source;
  final ActivityStorage storage;

  /// Running classification and the timeline of the active run.
  final RunTracker runTracker;
  final _gapFiller = RunGapFiller();
  final bool _observeLifecycle;
  final engine = ActivityEngine();
  late final Future<void> ready;
  late final StreamSubscription<MotionSample> _sampleSubscription;
  late final StreamSubscription<String?> _statusSubscription;

  /// The run being recorded, if any.
  RunRecord? activeRun;

  /// One-off message about a discarded run.
  String? runNotice;

  /// Personal step-length factor, learnt from distances the user corrected.
  double runStepScale = 1;
  late final Timer _timer;
  final List<ActivitySession> sessions = [];
  final Map<String, int> _dailySteps = {};
  final Queue<double> _signal = Queue();
  final Queue<MotionSample> _preRoll = Queue();
  List<double> get signal => List.unmodifiable(_signal);
  ActivitySession? current;
  String? deviceId, interruption, storageError;
  bool preparing = false, paused = false, backgrounded = false;
  bool _disposed = false;
  int _ticks = 0, repetitions = 0;
  DateTime? _lastArrival, _lastUiUpdate;
  final Stopwatch _setClock = Stopwatch();
  bool get isTracking => current != null;
  bool get connected =>
      deviceId != null &&
      interruption == null &&
      _lastArrival != null &&
      DateTime.now().difference(_lastArrival!) < const Duration(seconds: 2);
  bool get canCount =>
      isTracking && connected && !paused && !backgrounded && engine.calibrated;
  String get deviceName => isTracking ? current!.deviceName : source.deviceName;
  ActivityKind get mode => engine.kind;
  int get setSeconds => _setClock.elapsed.inSeconds;
  String get _day => DateTime.now().toIso8601String().substring(0, 10);
  int get todaySteps => _dailySteps[_day] ?? 0;
  int get currentSetNumber =>
      1 + (current?.sets.where((s) => s.kind == mode).length ?? 0);

  Future<void> _load() async {
    try {
      final data = await storage.load();
      if (data == null) return;
      _dailySteps.addAll(Map<String, int>.from(data['dailySteps'] ?? {}));
      runStepScale = (data['runStepScale'] as num?)?.toDouble() ?? 1;
      sessions.addAll(
        (data['sessions'] as List? ?? [])
            .map((s) => ActivitySession.fromJson(s)),
      );
      for (final session in sessions.where((s) => s.endedAt == null)) {
        session.interrupted = true;
        session.endedAt =
            DateTime.tryParse(data['checkpointAt'] ?? '') ?? session.startedAt;
        for (final run in session.runs.where((r) => r.endedAt == null)) {
          run
            ..interrupted = true
            ..endedAt = session.endedAt;
        }
      }
    } catch (e) {
      storageError = 'Saved sessions could not be read. $e';
    }
    _notify();
  }

  /// Opens a selected wearable; an existing session keeps its current device.
  Future<void> prepare(String id) async {
    await ready;
    if (isTracking) return;
    preparing = true;
    deviceId = id;
    interruption = 'Waiting for motion data';
    _lastArrival = null;
    _preRoll.clear();
    engine.recalibrate();
    _notify();
    try {
      await source.open(id);
    } catch (e) {
      interruption = 'Unable to start IMU streaming: $e';
    }
    preparing = false;
    _notify();
  }

  Future<void> reconnect() async {
    if (deviceId == null) return;
    engine.recalibrate();
    try {
      await source.open(deviceId!);
    } catch (e) {
      _interrupt('Unable to reconnect: $e');
    }
  }

  /// Leaving the tracker ends a running session and stops IMU streaming, so
  /// no session is left open in the background.
  Future<void> leave() async {
    await finish();
    deviceId = null;
    await source.close();
  }

  /// Starts a session for exactly one activity. The overview itself records
  /// nothing; only selecting an activity creates a session.
  Future<void> startActivity(ActivityKind kind) async {
    await ready;
    if (isTracking || !connected || !engine.calibrated) return;
    final now = DateTime.now();
    final session = ActivitySession(
      id: now.microsecondsSinceEpoch.toString(),
      startedAt: now,
      deviceName: source.deviceName,
      kind: kind,
      calibration: engine.calibration,
    );
    try {
      await storage.startTrace(session.id);
      for (final sample in _preRoll) {
        storage.append(sample, kind, false, false, 0, 0, null);
      }
      _preRoll.clear();
    } catch (e) {
      storageError = 'Raw motion data could not be recorded. $e';
      _notify();
      return;
    }
    current = session;
    sessions.insert(0, session);
    paused = false;
    _keepScreenOn(true);
    repetitions = 0;
    _setClock.reset();
    if (kind != ActivityKind.steps) _setClock.start();
    engine.select(kind);
    _signal.clear();
    await checkpoint();
    _notify();
  }

  void pause() {
    if (!isTracking) return;
    paused = true;
    _setClock.stop();
    engine.recalibrate();
    unawaited(checkpoint());
    _notify();
  }

  void resume() {
    if (!isTracking) return;
    paused = false;
    engine.recalibrate();
    if (mode != ActivityKind.steps) _setClock.start();
    _notify();
  }

  /// Ends the activity's session. The wearable keeps streaming, so the next
  /// activity starts without reconnecting; [leave] releases it.
  Future<ActivitySession?> finish() async {
    if (current == null) return null;
    stopRun(reason: 'session');
    runNotice = null;
    final result = current!;
    if (mode == ActivityKind.squats || mode == ActivityKind.pushUps) {
      result.sets.add(
        ExerciseSet(kind: mode, repetitions: repetitions, seconds: setSeconds),
      );
    }
    repetitions = 0;
    _setClock
      ..stop()
      ..reset();
    paused = false;
    engine.select(ActivityKind.steps);
    result.endedAt = DateTime.now();
    current = null;
    await checkpoint();
    try {
      await storage.closeTrace();
    } catch (e) {
      storageError = 'Motion trace could not be saved. $e';
    }
    _keepScreenOn(false);
    _notify();
    return result;
  }

  /// Whether a run can be started manually now.
  bool get canStartRun =>
      canCount && mode == ActivityKind.steps && activeRun == null;

  /// Live statistics of the active run: everything since the start. Running
  /// and walking only matter once the run ends (see [stopRun]).
  RunStats? get liveRunStats {
    final run = activeRun;
    if (run == null) return null;
    return RunStats.of(
      runTracker.activeBins,
      runStepLengthM: run.runStepLengthM,
      walkStepLengthM: run.walkStepLengthM,
    );
  }

  /// Time without data in the active run because of connection issues, the
  /// current interruption included. Not part of the run duration.
  double get runMissingSeconds =>
      (liveRunStats?.missingSeconds ?? 0) + _ongoingMissingSeconds;

  /// Seconds since the last sample if the connection is currently lost.
  double get _ongoingMissingSeconds {
    final last = _lastArrival;
    if (activeRun == null || paused || backgrounded || last == null) return 0;
    final seconds = DateTime.now().difference(last).inMilliseconds / 1000;
    return seconds >= 2 ? seconds : 0; // Same limit as [connected].
  }

  /// Starts recording a run immediately. Walking before the first running
  /// stretch and after the last one is trimmed when the run ends.
  void startRun() {
    if (!canStartRun) return;
    runTracker.start();
    _gapFiller.reset();
    activeRun = RunRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      startedAt: DateTime.now(),
      runStepLengthM: RunRecord.defaultRunStepLengthM * runStepScale,
      walkStepLengthM: RunRecord.defaultWalkStepLengthM * runStepScale,
    );
    runNotice = null;
    unawaited(checkpoint());
    _notify();
  }

  /// Ends the active run. [reason] is `manual` or `session`. Returns the
  /// saved run, or null if nothing was recorded and the run was discarded.
  RunRecord? stopRun({String reason = 'manual'}) {
    final run = activeRun;
    if (run == null) return null;
    final now = DateTime.now();
    runTracker.addMissing(_ongoingMissingSeconds);
    final recording = runTracker.stop();
    activeRun = null;
    final saved = recording.any((b) => b.seconds > 0);
    if (!saved) {
      runNotice = 'Nothing was recorded, so the run was not saved.';
    } else {
      // Covered sensor time approximates wall time; pauses are not covered.
      Duration time(double seconds) =>
          Duration(milliseconds: (seconds * 1000).round());
      final trimmed = RunTracker.trimRecording(recording);
      run
        ..bins = trimmed.bins
        ..trimmedStartSeconds = trimmed.trimmedStart
        ..trimmedEndSeconds = trimmed.trimmedEnd
        ..endReason = reason
        ..startedAt = run.startedAt.add(time(trimmed.trimmedStart))
        ..endedAt = now.subtract(time(trimmed.trimmedEnd));
      current?.runs.add(run);
      runNotice = trimmed.bins.any((b) => b.isRunning)
          ? null
          : 'No running was detected; the whole recording was saved.';
    }
    unawaited(checkpoint());
    _notify();
    return saved ? run : null;
  }

  /// Corrects a run's distance. The ratio to the step-based estimate also
  /// updates the personal step length used for future runs.
  void editRunDistance(RunRecord run, double? meters) {
    final estimate = run.stats.estimatedDistanceM;
    run.editedDistanceM = meters;
    if (meters != null && meters > 0 && estimate > 0) {
      final runScale = run.runStepLengthM / RunRecord.defaultRunStepLengthM;
      runStepScale = (runScale * meters / estimate).clamp(0.5, 2.0);
    }
    unawaited(checkpoint());
    _notify();
  }

  void dismissRunNotice() {
    runNotice = null;
    _notify();
  }

  void _keepScreenOn(bool on) {
    // Tracking pauses in the background, so keep the screen awake during a
    // session. Respect the global "keep app in foreground" setting.
    try {
      unawaited(
        WakelockPlus.toggle(
          enable: on || AppShutdownSettings.keepAppInForeground,
        ).catchError((Object _) {}),
      );
    } catch (_) {
      // Unsupported platform or test environment.
    }
  }

  /// Removes a finished session with its exports and raw trace. Its steps
  /// leave the daily total of the day it started. The running session
  /// cannot be deleted; end it first.
  Future<void> deleteSession(ActivitySession session) async {
    if (identical(session, current) || !sessions.remove(session)) return;
    final day = session.startedAt.toIso8601String().substring(0, 10);
    final left = (_dailySteps[day] ?? 0) - session.steps;
    if (left > 0) {
      _dailySteps[day] = left;
    } else {
      _dailySteps.remove(day);
    }
    _notify();
    await checkpoint();
    try {
      await storage.deleteFiles(session.id);
    } catch (e) {
      storageError = 'Session files could not be deleted. $e';
      _notify();
    }
  }

  void addTrial(ActivitySession session, ValidationTrial trial) {
    session.trials.add(trial);
    unawaited(checkpoint());
    _notify();
  }

  void _onSample(MotionSample sample) {
    if (!isTracking) {
      _preRoll.add(sample);
      if (_preRoll.length > 250) _preRoll.removeFirst();
    }
    final wasInterrupted = interruption != null;
    interruption = null;
    final previousArrival = _lastArrival;
    _lastArrival = DateTime.now();
    if (wasInterrupted) engine.recalibrate();
    final filledSteps = _bridgeRunGap(sample, previousArrival);
    final measured =
        paused || backgrounded ? const ActivityUpdate() : engine.add(sample);
    // Filled steps are saved with the first sample after the gap.
    final update = ActivityUpdate(
      steps: filledSteps + measured.steps,
      repetitions: measured.repetitions,
      jump: measured.jump,
    );
    if (mode != ActivityKind.steps) {
      if (canCount) {
        _setClock.start();
      } else {
        _setClock.stop();
      }
    }
    if (isTracking && canCount && mode == ActivityKind.steps) {
      runTracker
        ..addSample(sample.seconds, sample.acceleration.length)
        ..addSteps(sample.seconds, measured.steps);
    }
    if (isTracking) {
      if (update.steps > 0) {
        current!.steps += update.steps;
        _dailySteps[_day] = todaySteps + update.steps;
      }
      repetitions += update.repetitions;
      // The step detector also watches for jumps to suppress steps; only the
      // jump test's own session records them.
      final jump = mode == ActivityKind.jumps ? update.jump : null;
      if (jump != null) current!.jumps.add(jump);
      storage.append(
        sample,
        mode,
        paused || backgrounded,
        engine.calibrated,
        update.steps,
        update.repetitions,
        jump?.heightCm,
      );
      if (update.steps > 0 || update.repetitions > 0 || jump != null) {
        unawaited(checkpoint());
      }
    }
    _signal.add(engine.movement);
    if (_signal.length > 160) _signal.removeFirst();
    // Algorithms consume every sample; widgets redraw at most 10 times/s.
    if (_lastUiUpdate == null ||
        _lastArrival!.difference(_lastUiUpdate!).inMilliseconds >= 100) {
      _lastUiUpdate = _lastArrival;
      _notify();
    }
  }

  /// Feeds interpolated samples for a short gap before [sample] and reports a
  /// long one as missing. Only during a run; returns the steps in the gap.
  int _bridgeRunGap(MotionSample sample, DateTime? previousArrival) {
    if (activeRun == null || paused || backgrounded) {
      _gapFiller.reset();
      return 0;
    }
    final gap = _gapFiller.add(
      sample,
      elapsedSeconds: previousArrival == null
          ? null
          : _lastArrival!.difference(previousArrival).inMilliseconds / 1000,
    );
    runTracker.addMissing(gap.missingSeconds);
    var steps = 0;
    // Interpolated samples look still and must not finish a calibration.
    if (engine.calibrated) {
      for (final filled in gap.filled) {
        final update = engine.add(filled);
        runTracker
          ..addSample(filled.seconds, filled.acceleration.length, filled: true)
          ..addSteps(filled.seconds, update.steps);
        steps += update.steps;
      }
    }
    return steps;
  }

  void _interrupt(String message) {
    if (interruption == message) return;
    interruption = message;
    _setClock.stop();
    engine.recalibrate();
    _notify();
  }

  /// Checkpoints counts and current partial set without resuming it on restart.
  Future<void> checkpoint() async {
    if (storageError?.startsWith('Saved sessions could not be read') ?? false) {
      return;
    }
    final recentDays = _dailySteps.keys.toList()..sort();
    for (final day in recentDays.take(math.max(0, recentDays.length - 90))) {
      _dailySteps.remove(day);
    }
    final run = activeRun;
    final snapshot = <String, dynamic>{
      'schemaVersion': 1,
      'checkpointAt': DateTime.now().toIso8601String(),
      'dailySteps': _dailySteps,
      'runStepScale': runStepScale,
      'sessions': sessions.take(200).map((s) {
        final json = s.toJson();
        if (identical(s, current) && run != null) {
          // The active run is saved as far as it got; restored as interrupted.
          final partial = RunRecord.fromJson(run.toJson())
            ..bins = RunTracker.trimRecording(runTracker.activeBins).bins;
          json['runs'] = [...s.runs.map((r) => r.toJson()), partial.toJson()];
        }
        if (identical(s, current) &&
            mode != ActivityKind.steps &&
            mode != ActivityKind.jumps) {
          json['sets'] = [
            ...s.sets.map((e) => e.toJson()),
            ExerciseSet(
              kind: mode,
              repetitions: repetitions,
              seconds: setSeconds,
            ).toJson(),
          ];
        }
        return json;
      }).toList(),
    };
    try {
      await storage.save(snapshot);
      await storage.flushTrace();
    } catch (e) {
      storageError = 'Session could not be saved. $e';
      _notify();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      backgrounded = true;
      _gapFiller.reset();
      _setClock.stop();
      engine.recalibrate();
      unawaited(checkpoint());
    } else if (state == AppLifecycleState.resumed && backgrounded) {
      backgrounded = false;
      engine.recalibrate();
      if (!paused && mode != ActivityKind.steps) _setClock.start();
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_observeLifecycle) WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    unawaited(_sampleSubscription.cancel());
    unawaited(_statusSubscription.cancel());
    if (current != null) _keepScreenOn(false);
    unawaited(checkpoint().whenComplete(storage.closeTrace));
    source.dispose();
    super.dispose();
  }
}
