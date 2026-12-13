import 'dart:math' as math;
import 'run_tracker.dart';

/// Engine modes selected by the user. Running is not a mode: steps keep
/// counting during a run, and [RunTracker] classifies them on top.
enum ActivityKind {
  steps('Steps'),
  squats('Squats'),
  pushUps('Push-ups'),
  jumps('Jump test');

  const ActivityKind(this.label);
  final String label;
}

/// IMU vector in sensor coordinates, using SI units.
class MotionVector {
  const MotionVector(this.x, this.y, this.z);
  static const zero = MotionVector(0, 0, 0);
  final double x, y, z;
  MotionVector operator +(MotionVector b) =>
      MotionVector(x + b.x, y + b.y, z + b.z);
  MotionVector operator -(MotionVector b) =>
      MotionVector(x - b.x, y - b.y, z - b.z);
  MotionVector operator *(double s) => MotionVector(x * s, y * s, z * s);
  double dot(MotionVector b) => x * b.x + y * b.y + z * b.z;
  MotionVector cross(MotionVector b) =>
      MotionVector(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x);
  double get length => math.sqrt(dot(this));
  MotionVector get unit => length > 0 ? this * (1 / length) : zero;
  bool get isFinite => x.isFinite && y.isFinite && z.isFinite;
}

/// One accelerometer sample plus a recent gyroscope sample (rad/s).
/// [seconds] uses the sensor clock, converted using its timestamp exponent.
class MotionSample {
  const MotionSample(
    this.seconds,
    this.acceleration, {
    this.gyroscope,
    this.filled = false,
  });
  final double seconds;
  final MotionVector acceleration;
  final MotionVector? gyroscope;

  /// Not measured but interpolated over a data gap (see `RunGapFiller`).
  final bool filled;
}

/// Flight-time estimate. A null height explicitly marks an unusable attempt.
///
/// [takeoffSpeed] is a second, independent estimate from the push-off. The
/// flight-time height stays the reported value because only it has been
/// checked against video; the take-off height cross-checks the technique.
class JumpAttempt {
  const JumpAttempt({
    required this.at,
    required this.flightSeconds,
    this.heightCm,
    this.takeoffSpeed,
    this.reason,
  });
  final double at, flightSeconds;
  final double? heightCm;

  /// Vertical take-off speed in m/s, matched to the reported flight time so
  /// that a clean jump gives the same height both ways; null if not measured.
  final double? takeoffSpeed;
  final String? reason;

  /// Allowed gap between both heights: [toleranceCm] or [toleranceShare] of
  /// the take-off height, whichever is larger. Placeholders until the first
  /// ±8 g video session; tucked legs added 10–15 cm in the ±2 g sessions.
  static const toleranceCm = 5.0, toleranceShare = 0.3;

  /// Height from the take-off speed, h = v² / 2g.
  double? get takeoffHeightCm {
    final v = takeoffSpeed;
    return v == null || v <= 0 ? null : v * v / (2 * 9.80665) * 100;
  }

  /// Flight-time height minus take-off height. Positive: the flight lasted
  /// longer than the push-off allows, e.g. tucked legs or bent-knee landing.
  double? get heightGapCm => heightCm == null || takeoffHeightCm == null
      ? null
      : heightCm! - takeoffHeightCm!;

  /// Whether both estimates agree; null when one of them is missing.
  bool? get consistent {
    final gap = heightGapCm;
    if (gap == null) return null;
    return gap.abs() <=
        math.max(toleranceCm, takeoffHeightCm! * toleranceShare);
  }

  /// Short plain-language result of the cross-check for the UI.
  String get crossCheck {
    final gap = heightGapCm;
    if (gap == null) return 'Take-off not measured';
    final value = '${gap.abs().toStringAsFixed(0)} cm';
    return consistent!
        ? 'Take-off agrees · ${takeoffHeightCm!.toStringAsFixed(1)} cm'
        : gap > 0
            ? 'Flight $value too long · legs tucked?'
            : 'Flight $value too short · early landing?';
  }

  Map<String, dynamic> toJson() => {
        'at': at,
        'flightSeconds': flightSeconds,
        'heightCm': heightCm,
        'takeoffSpeed': takeoffSpeed,
        'takeoffHeightCm': takeoffHeightCm,
        'consistent': consistent,
        'reason': reason,
      };
  factory JumpAttempt.fromJson(Map<String, dynamic> j) => JumpAttempt(
        at: (j['at'] as num).toDouble(),
        flightSeconds: (j['flightSeconds'] as num).toDouble(),
        heightCm: (j['heightCm'] as num?)?.toDouble(),
        takeoffSpeed: (j['takeoffSpeed'] as num?)?.toDouble(),
        reason: j['reason'] as String?,
      );
}

/// A completed manually selected exercise set.
class ExerciseSet {
  const ExerciseSet({
    required this.kind,
    required this.repetitions,
    required this.seconds,
  });
  final ActivityKind kind;
  final int repetitions, seconds;
  Map<String, dynamic> toJson() =>
      {'kind': kind.name, 'repetitions': repetitions, 'seconds': seconds};
  factory ExerciseSet.fromJson(Map<String, dynamic> j) => ExerciseSet(
        kind: ActivityKind.values.byName(j['kind']),
        repetitions: j['repetitions'],
        seconds: j['seconds'],
      );
}

/// Independent ground truth for a single trial; no inferred labels are used.
class ValidationTrial {
  const ValidationTrial({
    required this.participant,
    required this.pattern,
    required this.referenceSource,
    required this.kind,
    required this.detected,
    required this.reference,
    this.estimatedHeightCm,
    this.referenceHeightCm,
    this.resultLabel = '',
    this.capturedAt,
  });
  final String participant, pattern, referenceSource;
  final String resultLabel;
  final DateTime? capturedAt;
  final ActivityKind kind;
  final int detected, reference;
  final double? estimatedHeightCm, referenceHeightCm;
  int get countError => detected - reference;
  double? get absolutePercentageError =>
      reference > 0 ? countError.abs() / reference * 100 : null;
  double? get heightErrorCm =>
      estimatedHeightCm != null && referenceHeightCm != null
          ? estimatedHeightCm! - referenceHeightCm!
          : null;
  Map<String, dynamic> toJson() => {
        'participant': participant,
        'pattern': pattern,
        'referenceSource': referenceSource,
        'resultLabel': resultLabel,
        'capturedAt': capturedAt?.toIso8601String(),
        'kind': kind.name,
        'detected': detected,
        'reference': reference,
        'estimatedHeightCm': estimatedHeightCm,
        'referenceHeightCm': referenceHeightCm,
      };
  factory ValidationTrial.fromJson(Map<String, dynamic> j) => ValidationTrial(
        participant: j['participant'],
        pattern: j['pattern'],
        referenceSource: j['referenceSource'],
        resultLabel: j['resultLabel'] ?? '',
        capturedAt: DateTime.tryParse(j['capturedAt'] ?? ''),
        kind: ActivityKind.values.byName(j['kind']),
        detected: j['detected'],
        reference: j['reference'],
        estimatedHeightCm: (j['estimatedHeightCm'] as num?)?.toDouble(),
        referenceHeightCm: (j['referenceHeightCm'] as num?)?.toDouble(),
      );
}

/// A recorded run. Distance is estimated from steps × step length because
/// the earable has no position sensor; the user can correct it.
class RunRecord {
  RunRecord({
    required this.id,
    required this.startedAt,
    this.endedAt,
    this.endReason,
    this.runStepLengthM = defaultRunStepLengthM,
    this.walkStepLengthM = defaultWalkStepLengthM,
    this.editedDistanceM,
    this.interrupted = false,
    this.trimmedStartSeconds = 0,
    this.trimmedEndSeconds = 0,
    List<RunBin>? bins,
  }) : bins = bins ?? [];

  /// Typical recreational running step at ~10 km/h and ~165 steps/min.
  static const defaultRunStepLengthM = 1.0;

  /// Typical walking step of an adult.
  static const defaultWalkStepLengthM = 0.7;

  final String id;

  /// Wall-clock time of the first kept bin (after trimming).
  DateTime startedAt;
  DateTime? endedAt;

  /// `manual` or `session` (session ended). Runs recorded before automatic
  /// stopping was removed may contain `auto`. Their `automatic` flag is
  /// ignored when read.
  String? endReason;

  /// Step lengths used for the distance estimate of this run.
  final double runStepLengthM, walkStepLengthM;

  /// User-corrected distance; overrides the estimate when set.
  double? editedDistanceM;
  bool interrupted;

  /// Timeline from the first to the last running bin once the run ended.
  List<RunBin> bins;

  /// Recorded time removed before the first and after the last running bin
  /// (walking, standing, starting and stopping the recording).
  double trimmedStartSeconds, trimmedEndSeconds;

  RunStats get stats => RunStats.of(
        bins,
        runStepLengthM: runStepLengthM,
        walkStepLengthM: walkStepLengthM,
        editedDistanceM: editedDistanceM,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt?.toIso8601String(),
        'endReason': endReason,
        'runStepLengthM': runStepLengthM,
        'walkStepLengthM': walkStepLengthM,
        'editedDistanceM': editedDistanceM,
        'interrupted': interrupted,
        'trimmedStartSeconds': trimmedStartSeconds,
        'trimmedEndSeconds': trimmedEndSeconds,
        'bins': bins.map((b) => b.toJson()).toList(),
      };

  factory RunRecord.fromJson(Map<String, dynamic> j) => RunRecord(
        id: j['id'],
        startedAt: DateTime.parse(j['startedAt']),
        endedAt: j['endedAt'] == null ? null : DateTime.parse(j['endedAt']),
        endReason: j['endReason'],
        runStepLengthM:
            (j['runStepLengthM'] as num?)?.toDouble() ?? defaultRunStepLengthM,
        walkStepLengthM: (j['walkStepLengthM'] as num?)?.toDouble() ??
            defaultWalkStepLengthM,
        editedDistanceM: (j['editedDistanceM'] as num?)?.toDouble(),
        interrupted: j['interrupted'] ?? false,
        trimmedStartSeconds:
            (j['trimmedStartSeconds'] as num?)?.toDouble() ?? 0,
        trimmedEndSeconds: (j['trimmedEndSeconds'] as num?)?.toDouble() ?? 0,
        bins: (j['bins'] as List? ?? [])
            .map((e) => RunBin.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// One point of the run charts, per timeline bin.
class RunPoint {
  const RunPoint({
    required this.offsetSeconds,
    required this.running,
    required this.distanceM,
    this.cadenceSpm,
    this.paceSecondsPerKm,
  });
  final double offsetSeconds;
  final bool running;

  /// Estimated distance of this bin, after any distance correction.
  final double distanceM;
  final double? cadenceSpm, paceSecondsPerKm;
}

/// Averages, running/walking breakdown and chart series of a run.
///
/// Running and walking are split per timeline bin: time the classifier
/// reported running, steps with a flight phase. Walking time is the rest of
/// the covered time, so it also contains standing between running stretches.
/// A corrected distance rescales both parts by the same factor.
class RunStats {
  const RunStats({
    required this.seconds,
    required this.runningSeconds,
    required this.steps,
    required this.runningSteps,
    required this.estimatedDistanceM,
    required this.distanceM,
    required this.runningDistanceM,
    required this.points,
    this.missingSeconds = 0,
    this.splits = const [],
    this.walkBreaks = 0,
    this.walkBreakSeconds = 0,
    this.longestWalkBreakSeconds = 0,
    this.longestRunningStretchSeconds = 0,
    this.firstHalf,
    this.secondHalf,
    this.cadenceVariation,
    this.flightSeconds,
    this.contactSeconds,
  });

  factory RunStats.of(
    List<RunBin> bins, {
    required double runStepLengthM,
    required double walkStepLengthM,
    double? editedDistanceM,
  }) {
    double binDistance(RunBin b) =>
        b.stepsWhileRunning * runStepLengthM + b.walkingSteps * walkStepLengthM;
    final seconds = bins.fold<double>(0, (n, b) => n + b.seconds);
    final runningSeconds = bins.fold<double>(0, (n, b) => n + b.runningSeconds);
    final steps = bins.fold<int>(0, (n, b) => n + b.steps);
    final runningSteps = bins.fold<int>(0, (n, b) => n + b.stepsWhileRunning);
    final estimated = bins.fold<double>(0, (n, b) => n + binDistance(b));
    final distance = editedDistanceM ?? estimated;
    // A corrected distance rescales every bin, so charts stay consistent.
    final scale = estimated > 0 ? distance / estimated : 1.0;
    final gaitSteps = bins.fold<int>(0, (n, b) => n + b.gaitSteps);
    final breaks = _stretches(bins, running: false);
    // Halves by covered time, at bin resolution.
    final firstHalf = <RunBin>[];
    final secondHalf = <RunBin>[];
    for (final b in bins) {
      (b.offsetSeconds + b.seconds / 2 < seconds / 2 ? firstHalf : secondHalf)
          .add(b);
    }
    RunHalf? half(List<RunBin> part) {
      final steps = part.fold<int>(0, (n, b) => n + b.stepsWhileRunning);
      final time = part.fold<double>(0, (n, b) => n + b.runningSeconds);
      if (steps == 0 || time <= 0) return null;
      return RunHalf(
        runningSeconds: time,
        runningSteps: steps,
        runningDistanceM: steps * runStepLengthM * scale,
      );
    }

    // Variation of cadence over bins that were (almost) fully running.
    final cadences = [
      for (final b in bins)
        if (b.seconds >= 4 && b.runningSeconds >= 0.8 * b.seconds)
          b.steps / b.seconds * 60,
    ];
    double? variation;
    if (cadences.length >= 3) {
      final mean = cadences.reduce((a, b) => a + b) / cadences.length;
      final variance =
          cadences.map((c) => (c - mean) * (c - mean)).reduce((a, b) => a + b) /
              cadences.length;
      variation = mean > 0 ? math.sqrt(variance) / mean : null;
    }
    return RunStats(
      seconds: seconds,
      runningSeconds: runningSeconds,
      steps: steps,
      runningSteps: runningSteps,
      estimatedDistanceM: estimated,
      distanceM: distance,
      runningDistanceM: runningSteps * runStepLengthM * scale,
      missingSeconds: bins.fold<double>(0, (n, b) => n + b.missingSeconds),
      splits: _splits(bins, (b) => binDistance(b) * scale),
      walkBreaks: breaks.length,
      walkBreakSeconds: breaks.fold<double>(0, (n, s) => n + s),
      longestWalkBreakSeconds: breaks.fold<double>(0, math.max),
      longestRunningStretchSeconds:
          _stretches(bins, running: true).fold<double>(0, math.max),
      firstHalf: half(firstHalf),
      secondHalf: half(secondHalf),
      cadenceVariation: variation,
      flightSeconds: gaitSteps > 0
          ? bins.fold<double>(0, (n, b) => n + b.flightSeconds) / gaitSteps
          : null,
      contactSeconds: gaitSteps > 0
          ? bins.fold<double>(0, (n, b) => n + b.contactSeconds) / gaitSteps
          : null,
      points: [
        for (final b in bins)
          RunPoint(
            offsetSeconds: b.offsetSeconds,
            running: b.isRunning,
            distanceM: binDistance(b) * scale,
            cadenceSpm: b.seconds > 0 ? b.steps / b.seconds * 60 : null,
            paceSecondsPerKm: _pace(b.seconds, binDistance(b) * scale),
          ),
      ],
    );
  }

  /// Covered time of the (trimmed) run.
  final double seconds;

  /// Time without data because of connection issues, not part of [seconds].
  final double missingSeconds;

  /// Time classified as running.
  final double runningSeconds;
  final int steps, runningSteps;
  final double estimatedDistanceM, distanceM, runningDistanceM;
  final List<RunPoint> points;

  /// Time per full kilometre; the last entry may be a shorter rest.
  final List<RunSplit> splits;

  /// Walking stretches between running stretches (5 s resolution).
  final int walkBreaks;
  final double walkBreakSeconds, longestWalkBreakSeconds;
  final double longestRunningStretchSeconds;

  /// Running figures of the first and second half of the covered time.
  final RunHalf? firstHalf, secondHalf;

  /// Standard deviation / mean of the cadence of fully running bins.
  final double? cadenceVariation;

  /// Average estimated flight and ground contact time per running step (s).
  /// Estimated from head motion; see `RunTracker.airborneThreshold`.
  final double? flightSeconds, contactSeconds;

  double? get runningStepLengthM =>
      runningSteps > 0 ? runningDistanceM / runningSteps : null;
  double? get walkingStepLengthM =>
      walkingSteps > 0 ? walkingDistanceM / walkingSteps : null;

  /// Covered seconds of each maximal stretch of running (or non-running)
  /// bins. Non-running stretches at either end are not breaks.
  static List<double> _stretches(List<RunBin> bins, {required bool running}) {
    final first = bins.indexWhere((b) => b.isRunning);
    final last = bins.lastIndexWhere((b) => b.isRunning);
    if (first < 0) return const [];
    final result = <double>[];
    double? current;
    for (final b in bins.sublist(first, last + 1)) {
      if (b.isRunning == running) {
        current = (current ?? 0) + b.seconds;
      } else if (current != null) {
        result.add(current);
        current = null;
      }
    }
    if (current != null) result.add(current);
    return result;
  }

  static List<RunSplit> _splits(
    List<RunBin> bins,
    double Function(RunBin) distanceOf,
  ) {
    final splits = <RunSplit>[];
    var time = 0.0, splitStart = 0.0, splitDistance = 0.0;
    for (final b in bins) {
      final d = distanceOf(b);
      var used = 0.0;
      // A bin can complete a kilometre part-way; interpolate within it.
      while (d > 0 && splitDistance + (d - used) >= 1000) {
        final need = 1000 - splitDistance;
        final at = time + b.seconds * (used + need) / d;
        splits.add(RunSplit(distanceM: 1000, seconds: at - splitStart));
        splitStart = at;
        used += need;
        splitDistance = 0;
      }
      splitDistance += d - used;
      time += b.seconds;
    }
    if (splitDistance >= 50) {
      splits.add(
        RunSplit(distanceM: splitDistance, seconds: time - splitStart),
      );
    }
    return splits;
  }

  /// Rest of [seconds]: walking, and standing between running stretches.
  double get walkingSeconds => math.max(0, seconds - runningSeconds);
  int get walkingSteps => steps - runningSteps;
  double get walkingDistanceM => math.max(0, distanceM - runningDistanceM);

  /// Share of [seconds] spent running, 0–1.
  double get runningShare => seconds > 0 ? runningSeconds / seconds : 0;

  /// Share of [steps] taken running, 0–1.
  double get runningStepShare => steps > 0 ? runningSteps / steps : 0;

  /// All steps per minute of [seconds].
  double? get cadenceSpm => _perMinute(steps, seconds);
  double? get runningCadenceSpm => _perMinute(runningSteps, runningSeconds);
  double? get walkingCadenceSpm => _perMinute(walkingSteps, walkingSeconds);

  /// Average pace over the whole run, walking included.
  double? get paceSecondsPerKm => _pace(seconds, distanceM);

  /// Pace of the running parts only.
  double? get runningPaceSecondsPerKm =>
      _pace(runningSeconds, runningDistanceM);
  double? get walkingPaceSecondsPerKm =>
      _pace(walkingSeconds, walkingDistanceM);

  /// Average step length after any distance correction.
  double? get stepLengthM => steps > 0 ? distanceM / steps : null;

  static double? _perMinute(int steps, double seconds) =>
      seconds > 0 && steps > 0 ? steps / seconds * 60 : null;
  static double? _pace(double seconds, double meters) =>
      meters > 0 && seconds > 0 ? seconds / (meters / 1000) : null;
}

/// Time for one kilometre (or the shorter rest at the end).
class RunSplit {
  const RunSplit({required this.distanceM, required this.seconds});
  final double distanceM, seconds;
  double get paceSecondsPerKm => seconds / (distanceM / 1000);
}

/// Running figures of one half of a run.
class RunHalf {
  const RunHalf({
    required this.runningSeconds,
    required this.runningSteps,
    required this.runningDistanceM,
  });
  final double runningSeconds, runningDistanceM;
  final int runningSteps;
  double get cadenceSpm => runningSteps / runningSeconds * 60;
  double? get paceSecondsPerKm =>
      runningDistanceM > 0 ? runningSeconds / (runningDistanceM / 1000) : null;
}

/// A run compared with earlier runs that contain running.
class RunComparison {
  const RunComparison({
    required this.previousRuns,
    this.averageDistanceM,
    this.averageRunningPaceSecondsPerKm,
    this.averageRunningCadenceSpm,
    this.longestDistance = false,
    this.fastestRunningPace = false,
  });

  /// Compares [run] with the runs in [all] that started before it.
  factory RunComparison.of(RunRecord run, Iterable<RunRecord> all) {
    final seen = <String>{run.id};
    final previous = [
      for (final r in all)
        if (r.startedAt.isBefore(run.startedAt) &&
            seen.add(r.id) &&
            r.stats.runningSteps > 0)
          r.stats,
    ];
    if (previous.isEmpty) return const RunComparison(previousRuns: 0);
    double? average(Iterable<double?> values) {
      final known = values.whereType<double>().toList();
      return known.isEmpty
          ? null
          : known.reduce((a, b) => a + b) / known.length;
    }

    final stats = run.stats;
    final paces = previous.map((s) => s.runningPaceSecondsPerKm);
    final fastest = paces.whereType<double>().fold<double?>(
          null,
          (best, p) => best == null || p < best ? p : best,
        );
    final pace = stats.runningPaceSecondsPerKm;
    return RunComparison(
      previousRuns: previous.length,
      averageDistanceM: average(previous.map((s) => s.distanceM)),
      averageRunningPaceSecondsPerKm: average(paces),
      averageRunningCadenceSpm:
          average(previous.map((s) => s.runningCadenceSpm)),
      longestDistance: previous.every((s) => stats.distanceM > s.distanceM),
      fastestRunningPace: pace != null && (fastest == null || pace < fastest),
    );
  }

  final int previousRuns;
  final double? averageDistanceM, averageRunningPaceSecondsPerKm;
  final double? averageRunningCadenceSpm;
  final bool longestDistance, fastestRunningPace;
}

/// Persisted session, including interrupted sessions recovered after restart.
class ActivitySession {
  ActivitySession({
    required this.id,
    required this.startedAt,
    required this.deviceName,
    this.endedAt,
    this.kind,
    this.steps = 0,
    this.interrupted = false,
    this.calibration = const {},
    List<ExerciseSet>? sets,
    List<JumpAttempt>? jumps,
    List<ValidationTrial>? trials,
    List<RunRecord>? runs,
  })  : sets = sets ?? [],
        jumps = jumps ?? [],
        trials = trials ?? [],
        runs = runs ?? [];
  final String id, deviceName;
  final Map<String, double> calibration;
  final DateTime startedAt;

  /// The one activity this session records; null for sessions saved before
  /// sessions were tied to a single activity.
  final ActivityKind? kind;
  DateTime? endedAt;
  int steps;
  bool interrupted;
  final List<ExerciseSet> sets;
  final List<JumpAttempt> jumps;
  final List<ValidationTrial> trials;
  final List<RunRecord> runs;
  int get repetitions => sets.fold(0, (n, s) => n + s.repetitions);
  double? get bestHeightCm => jumps
      .map((j) => j.heightCm)
      .whereType<double>()
      .fold<double?>(null, (best, h) => best == null || h > best ? h : best);
  Map<String, dynamic> toJson() => {
        'id': id,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt?.toIso8601String(),
        'deviceName': deviceName,
        'kind': kind?.name,
        'steps': steps,
        'interrupted': interrupted,
        'calibration': calibration,
        'sets': sets.map((s) => s.toJson()).toList(),
        'jumps': jumps.map((s) => s.toJson()).toList(),
        'trials': trials.map((s) => s.toJson()).toList(),
        'runs': runs.map((r) => r.toJson()).toList(),
      };
  factory ActivitySession.fromJson(Map<String, dynamic> j) => ActivitySession(
        id: j['id'],
        startedAt: DateTime.parse(j['startedAt']),
        endedAt: j['endedAt'] == null ? null : DateTime.parse(j['endedAt']),
        deviceName: j['deviceName'],
        kind: j['kind'] == null ? null : ActivityKind.values.byName(j['kind']),
        steps: j['steps'] ?? 0,
        interrupted: j['interrupted'] ?? false,
        calibration: (j['calibration'] as Map<String, dynamic>? ?? {})
            .map((key, value) => MapEntry(key, (value as num).toDouble())),
        sets: (j['sets'] as List).map((e) => ExerciseSet.fromJson(e)).toList(),
        jumps:
            (j['jumps'] as List).map((e) => JumpAttempt.fromJson(e)).toList(),
        trials: (j['trials'] as List? ?? [])
            .map((e) => ValidationTrial.fromJson(e))
            .toList(),
        runs: (j['runs'] as List? ?? [])
            .map((e) => RunRecord.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
