import 'dart:collection';

/// One fixed-length slice of a run timeline. Only time with sensor data is
/// covered, so pauses and disconnects do not stretch a run.
///
/// Heart rate was removed: the ear PPG gave no usable value while running.
/// Older sessions may still contain `hr`/`hx` keys, which are ignored.
class RunBin {
  RunBin({
    required this.offsetSeconds,
    this.seconds = 0,
    this.missingSeconds = 0,
    this.steps = 0,
    this.flightSteps = 0,
    this.runningSeconds = 0,
    int? stepsWhileRunning,
    this.flightSeconds = 0,
    this.contactSeconds = 0,
    this.gaitSteps = 0,
  }) : stepsWhileRunning = stepsWhileRunning ?? flightSteps;

  /// Seconds of covered sensor time before this bin, relative to the run.
  double offsetSeconds;

  /// Covered sensor time in this bin.
  double seconds;

  /// Time without data because of connection issues next to this bin. Not
  /// covered, so not part of [seconds].
  double missingSeconds;

  /// All steps in this bin.
  int steps;

  /// Steps with a flight phase of their own (see [RunTracker.flightThreshold]).
  int flightSteps;

  /// Steps taken while the classifier reported running. Used for the
  /// running/walking breakdown: single steps without a visible flight phase
  /// inside a running stretch still count as running. Older sessions without
  /// this value fall back to [flightSteps].
  int stepsWhileRunning;

  /// Covered time during which the run classifier reported running.
  double runningSeconds;

  /// Sums of estimated flight and ground contact time over [gaitSteps]
  /// running steps with a usable step interval (see [RunTracker]).
  double flightSeconds, contactSeconds;
  int gaitSteps;

  /// Whether this bin contains running: running time and at least one step
  /// with a flight phase. Time alone is not enough, because the classifier
  /// keeps reporting running for up to ~1 s after switching to walking.
  bool get isRunning => runningSeconds > 0 && flightSteps > 0;

  RunBin copy() => RunBin(
        offsetSeconds: offsetSeconds,
        seconds: seconds,
        missingSeconds: missingSeconds,
        steps: steps,
        flightSteps: flightSteps,
        runningSeconds: runningSeconds,
        stepsWhileRunning: stepsWhileRunning,
        flightSeconds: flightSeconds,
        contactSeconds: contactSeconds,
        gaitSteps: gaitSteps,
      );

  /// Steps outside running time.
  int get walkingSteps => steps - stepsWhileRunning;

  Map<String, dynamic> toJson() => {
        'o': offsetSeconds,
        'd': seconds,
        'm': missingSeconds,
        's': steps,
        'rs': flightSteps,
        'r': runningSeconds,
        'sr': stepsWhileRunning,
        'fl': flightSeconds,
        'ct': contactSeconds,
        'gs': gaitSteps,
      };

  factory RunBin.fromJson(Map<String, dynamic> j) => RunBin(
        offsetSeconds: (j['o'] as num).toDouble(),
        seconds: (j['d'] as num).toDouble(),
        missingSeconds: (j['m'] as num?)?.toDouble() ?? 0,
        steps: j['s'] as int,
        flightSteps: j['rs'] as int,
        runningSeconds: (j['r'] as num).toDouble(),
        stepsWhileRunning: j['sr'] as int?,
        flightSeconds: (j['fl'] as num?)?.toDouble() ?? 0,
        contactSeconds: (j['ct'] as num?)?.toDouble() ?? 0,
        gaitSteps: j['gs'] as int? ?? 0,
      );
}

/// Classifies steps as running and records the timeline of a manual run.
///
/// Running is recognised per step: while running both feet leave the ground,
/// so the head is briefly close to free fall and the total acceleration drops
/// far below 1 g once per stride. Walking always keeps one foot on the ground.
/// The lowest walking step in ear-worn recordings (one person) was 4.6 m/s².
///
/// Whether the person is running is decided over the recent steps, with a
/// hysteresis: starting needs [runningShare], staying needs [leaveShare].
/// Both changes are therefore recognised a few steps late. The recorded
/// timeline is corrected each time, see [runningSince] and [walkingSince].
///
/// Runs are only started and stopped by the user (see `docs/algorithmen/
/// laufen.md` for why automatic start/stop was removed).
///
/// Pure Dart and causal; inputs use sensor seconds and m/s².
class RunTracker {
  RunTracker({this.binSeconds = 5});

  /// Length of one timeline bin.
  final double binSeconds;

  /// Total acceleration below this value marks a flight phase (m/s²). Was 3.0;
  /// on a 10.6 km run the minimum per step drifted towards it, so running was
  /// reported as walking (see `docs/algorithmen/laufen.md`).
  static const flightThreshold = 3.5;

  /// Dips below [flightThreshold] closer together than this are one flight
  /// phase (s). Real ones are a step apart, at least ~0.3 s.
  static const dipMergeSeconds = 0.15;

  /// Recent steps considered for the running decision.
  static const windowSeconds = 6.0;

  /// At least this many steps in the window …
  static const minimumSteps = 4;

  /// … and at least this share of them with a flight phase start running …
  static const runningShare = 0.6;

  /// … which then lasts until the share falls below this value. One threshold
  /// for both directions made single steps switch between both states.
  static const leaveShare = 0.4;

  /// Running ends when no step followed for this long (slowest running
  /// cadence ~2.3 steps/s, so ~3 missed steps).
  static const maxStepPause = 1.5;

  /// Larger sensor-time jumps are gaps (pause, disconnect, clock restart).
  /// Their time is never covered. Gaps up to [maxStepPause] keep the recent
  /// steps and the running state, longer ones and clock restarts reset both.
  static const maxSampleGap = 0.12;

  /// A sensor time this far backwards is a clock restart and counts as a gap.
  /// Smaller backward steps are reordered packets and are skipped.
  static const maxClockJump = 0.5;

  /// Total acceleration below this value counts as airborne for the flight
  /// time estimate (m/s²). Ground contact = step interval − flight time.
  /// Chosen on the outdoor 6 km run of 19.11.2026: the median ground contact
  /// then matched a Garmin running sensor (206 ms). One person, one run; the
  /// estimate did not follow minute-to-minute changes of the reference.
  static const airborneThreshold = 8.0;

  /// Step intervals outside this range (s) are not used for flight/contact,
  /// e.g. bridged or first steps of a bout.
  static const gaitIntervalMin = 0.25, gaitIntervalMax = 0.6;

  final _recentSteps = <(double, bool)>[];

  /// Start times of the flight phases in the window, and of those since the
  /// last step.
  final _dips = <double>[];
  final _dipsSinceStep = <double>[];
  double? _lastBelow;

  /// Time and steps of the window that were recorded as walking, for the
  /// correction in [_update].
  final _walkingLog =
      Queue<({double time, double dt, int steps, RunBin bin})>();

  /// The same for running, since the last flight phase only. The steps are
  /// those without a flight phase.
  final _runningLog = <({double time, double dt, int steps, RunBin bin})>[];
  double _airborneSinceStep = 0;
  double? _lastStepTime;
  double? _lastTime;

  bool _running = false;
  double? _runningSince;
  double? _walkingSince;

  /// End of the last flight phase.
  double? _lastFlight;

  /// Set when running ends, until the next flight phase.
  bool _awaitFlight = false;

  /// Closed bins of the active run.
  final _bins = <RunBin>[];
  RunBin? _bin;
  double _covered = 0;

  bool _active = false;

  /// Whether the classifier currently reports running.
  bool get running => _running;

  /// Sensor time from which the current running was recorded, null while not
  /// running. Usually before the moment [running] became true: the flight
  /// phases leading up to it are recorded as running afterwards.
  double? get runningSince => _runningSince;

  /// Sensor time from which walking was recorded after running, null while
  /// running and before the first running. This is the end of the last flight
  /// phase, so before the moment [running] became false: the steps without a
  /// flight phase leading up to it are recorded as walking afterwards.
  double? get walkingSince => _walkingSince;

  /// Whether a run is being recorded.
  bool get active => _active;

  /// Bins of the active run so far, including leading/trailing walking.
  /// Offsets start at 0 with the run.
  List<RunBin> get activeBins =>
      _active ? [..._bins, if (_bin != null) _bin!] : [];

  /// Feeds one motion sample. [filled] samples are interpolated over a data
  /// gap: their time is covered, but they must not invent a flight phase
  /// (between two opposite accelerations, interpolation passes near zero).
  void addSample(
    double time,
    double accelerationMagnitude, {
    bool filled = false,
  }) {
    final previous = _lastTime;
    final dt = previous == null ? 0.0 : time - previous;
    // Duplicate or slightly out-of-order packets are skipped, as in the step
    // detector. Treating them as gaps cleared the step history on every
    // duplicate, so live running was never recognised.
    if (previous != null && dt <= 0 && dt >= -maxClockJump) return;
    _lastTime = time;
    if (dt <= 0 || dt > maxSampleGap) {
      // Gap: close the bin, keep the run, drop the partial step.
      _closeBin();
      _dipsSinceStep.clear();
      _lastBelow = null;
      _airborneSinceStep = 0;
      _lastStepTime = null;
      // A short BLE gap says nothing about the movement, so the classification
      // continues. Clearing it here turned 15 s of lost data into 81 s of
      // walking, because the step detector also needs a few steps to resume.
      if (dt <= 0 || dt > maxStepPause) {
        _recentSteps.clear();
        _dips.clear();
        _walkingLog.clear();
        _runningLog.clear();
        _running = false;
        _runningSince = null;
        _walkingSince = null;
        _lastFlight = null;
        _awaitFlight = false;
      }
      return;
    }
    if (!filled && accelerationMagnitude < flightThreshold) {
      final below = _lastBelow;
      if (below == null || time - below > dipMergeSeconds) {
        _dips.add(time);
        _dipsSinceStep.add(time);
      }
      _lastBelow = time;
      _lastFlight = time;
      _awaitFlight = false;
      _runningLog.clear();
    }
    if (filled) {
      _lastStepTime = null; // No gait timing from this step.
    } else if (accelerationMagnitude < airborneThreshold) {
      _airborneSinceStep += dt;
    }
    _recentSteps.removeWhere((s) => s.$1 < time - windowSeconds);
    _dips.removeWhere((t) => t < time - windowSeconds);
    while (_walkingLog.isNotEmpty &&
        _walkingLog.first.time < time - windowSeconds) {
      _walkingLog.removeFirst();
    }
    _update(time);
    final bin = _currentBin();
    bin.seconds += dt;
    _covered += dt;
    if (_running) {
      bin.runningSeconds += dt;
      if (time != _lastFlight) {
        _runningLog.add((time: time, dt: dt, steps: 0, bin: bin));
      }
    } else {
      _walkingLog.add((time: time, dt: dt, steps: 0, bin: bin));
    }
    if (bin.seconds >= binSeconds) _closeBin();
  }

  /// Adds time without data because of connection issues to the active run.
  /// It belongs to the bin before the gap, so it is trimmed together with it.
  void addMissing(double seconds) {
    if (!_active || seconds <= 0) return;
    (_bin ?? _bins.lastOrNull ?? _currentBin()).missingSeconds += seconds;
  }

  /// Feeds confirmed steps from the step detector. It may confirm several at
  /// once; each running step needs a flight phase of its own. Otherwise one
  /// movement before the first three steps made all of them running steps.
  void addSteps(double time, int steps) {
    if (steps <= 0) return;
    final earliest = time - steps * maxStepPause;
    final dips = _dipsSinceStep.where((t) => t >= earliest).length;
    final flights = dips < steps ? dips : steps;
    _dipsSinceStep.clear();
    final interval = _lastStepTime == null ? null : time - _lastStepTime!;
    final airborne = _airborneSinceStep;
    _lastStepTime = time;
    _airborneSinceStep = 0;
    for (var i = 0; i < steps; i++) {
      _recentSteps.add((time, i >= steps - flights));
    }
    _update(time);
    final bin = _currentBin();
    bin.steps += steps;
    bin.flightSteps += flights;
    if (_running) {
      bin.stepsWhileRunning += steps;
      _runningLog.add((time: time, dt: 0, steps: steps - flights, bin: bin));
    } else {
      _walkingLog.add((time: time, dt: 0, steps: steps, bin: bin));
    }
    // Gait timing only from single running steps with a plausible interval.
    if (flights > 0 &&
        steps == 1 &&
        interval != null &&
        interval >= gaitIntervalMin &&
        interval <= gaitIntervalMax &&
        airborne < interval) {
      bin
        ..flightSeconds += airborne
        ..contactSeconds += interval - airborne
        ..gaitSteps += 1;
    }
  }

  /// Starts recording a run. Nothing is decided while recording; walking at
  /// either end is trimmed afterwards with [trimRecording].
  void start() {
    if (_active) return;
    _bin = null; // Time before the start does not belong to the run.
    _bins.clear();
    _walkingLog.clear();
    _runningLog.clear();
    _covered = 0;
    _active = true;
  }

  /// Ends the active run and returns all its bins. Trimming is left to
  /// [trimRecording], so the caller knows what was cut.
  List<RunBin> stop() {
    if (!_active) return const [];
    _closeBin();
    final bins = [..._bins];
    _bins.clear();
    _active = false;
    return bins;
  }

  /// Keeps a recording from the first to the last running bin, offsets
  /// rebased to 0, and reports the covered time removed at each end. Walking
  /// in between stays. A recording without any running is kept whole.
  static ({List<RunBin> bins, double trimmedStart, double trimmedEnd})
      trimRecording(List<RunBin> recording) {
    var first = recording.indexWhere((b) => b.isRunning);
    var last = recording.lastIndexWhere((b) => b.isRunning);
    if (first < 0) (first, last) = (0, recording.length - 1);
    final kept = recording.sublist(first, last + 1);
    final base = kept.isEmpty ? 0.0 : kept.first.offsetSeconds;
    double covered(Iterable<RunBin> bins) =>
        bins.fold(0, (n, b) => n + b.seconds);
    return (
      bins: [for (final b in kept) b.copy()..offsetSeconds -= base],
      trimmedStart: covered(recording.take(first)),
      trimmedEnd: covered(recording.skip(last + 1)),
    );
  }

  /// Updates [running]. When it begins, also after a walking break, the time
  /// and steps since the first flight phase leading up to it are changed from
  /// walking to running. That reaches back to the last step without a flight
  /// phase at most, and not across a pause between flight phases, so standing
  /// is never turned into running.
  ///
  /// When running ends, the time and the steps without a flight phase since
  /// the last flight phase are changed from running to walking. Walking then
  /// lasts at least until the next flight phase: otherwise the old running
  /// steps still in the window made the following walking steps running again.
  void _update(double time) {
    final wasRunning = _running;
    _running = _classify(time);
    if (!_running) {
      if (wasRunning) _correctEndOfRunning(time);
      _runningSince = null;
      return;
    }
    if (wasRunning) return;
    _walkingSince = null;
    final walked = _recentSteps.lastWhere(
      (s) => !s.$2,
      orElse: () => (double.negativeInfinity, false),
    );
    var since = time;
    for (final dip in _dips.reversed) {
      if (dip <= walked.$1 || since - dip > maxStepPause) break;
      since = dip;
    }
    for (final entry in _walkingLog) {
      if (entry.time < since) continue;
      entry.bin
        ..runningSeconds += entry.dt
        ..stepsWhileRunning += entry.steps;
    }
    _walkingLog.clear();
    _runningSince = since;
  }

  void _correctEndOfRunning(double time) {
    for (final entry in _runningLog) {
      final bin = entry.bin;
      bin.runningSeconds -= entry.dt;
      // Rounding must not leave running time behind (see RunBin.isRunning).
      if (bin.runningSeconds < 1e-6) bin.runningSeconds = 0;
      bin.stepsWhileRunning -= entry.steps;
      _walkingLog.add(entry);
    }
    _runningLog.clear();
    _walkingSince = _lastFlight ?? time;
    _awaitFlight = true;
  }

  bool _classify(double time) {
    if (_awaitFlight ||
        _recentSteps.length < minimumSteps ||
        time - _recentSteps.last.$1 > maxStepPause) {
      return false;
    }
    final flights = _recentSteps.where((s) => s.$2).length;
    final share = _running ? leaveShare : runningShare;
    return flights >= _recentSteps.length * share;
  }

  RunBin _currentBin() => _bin ??= RunBin(offsetSeconds: _covered);

  void _closeBin() {
    final bin = _bin;
    if (bin == null) return;
    _bin = null;
    if (_active && (bin.seconds > 0 || bin.steps > 0)) _bins.add(bin);
  }
}
