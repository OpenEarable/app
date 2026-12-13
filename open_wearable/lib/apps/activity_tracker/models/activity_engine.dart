import 'dart:math' as math;
import 'activity_models.dart';
import 'push_up_detector.dart';
import 'run_tracker.dart';

/// Events from one sample. Counts are deltas, so UI throttling loses no events.
class ActivityUpdate {
  const ActivityUpdate({this.steps = 0, this.repetitions = 0, this.jump});
  final int steps, repetitions;
  final JumpAttempt? jump;
}

/// Causal, replayable first implementation of the core tracking algorithms.
///
/// Requires still calibration, SI units and strictly increasing sensor time.
/// Gaps reset partial movements, never confirmed counts. These heuristics need
/// ear-worn, participant-independent evaluation before accuracy claims.
class ActivityEngine {
  static const gravity = 9.80665;

  /// Subtracted from every measured jump flight time, in seconds.
  ///
  /// At the ear, the free-fall crossing comes about 40 ms before toe-off seen
  /// on 240 fps video, so raw flights are too long. Fitted as the median error
  /// over 30 video-referenced jumps (1 person, 13.11. and 21.11.2026); fitting
  /// on two sessions and testing on the third gave 38–45 ms and cut the
  /// flight-time MAE from 44 to 26 ms. Refit once several people are measured.
  static const jumpFlightOffset = 0.040;

  /// Accelerometer range per axis. The group's OE2 firmware runs the BMI160
  /// at ±8 g since 01.12.2026 (previously ±2 g).
  static const accelRange = 8 * gravity;

  /// Per-axis level that steps and repetitions treat as a hard impact. It was
  /// the clipping level of the old ±2 g firmware, and those detectors were
  /// tuned with it, so it stays until they are re-checked with ±8 g data.
  static const hardImpact = 19.4;
  ActivityKind kind = ActivityKind.steps;
  bool calibrated = false;
  double calibrationProgress = 0;
  String phase = 'Stand still briefly';
  double movement = 0;
  String quality = 'Waiting for motion data';
  double? _lastTime;
  MotionVector _up = const MotionVector(0, 0, 1);
  MotionVector _calibrationSum = MotionVector.zero;
  double _calibrationSeconds = 0;
  int _calibrationSamples = 0;
  double _gravityMagnitude = gravity;
  double _smooth = 0;
  MotionVector? _lastPushUpAcceleration;
  double _pushUpClippingSeconds = 0;
  final _steps = _StepDetector();
  final _reps = _RepetitionDetector();
  final _pushUps = PushUpDetector();
  final _jumps = _JumpDetector();

  /// Progress of the current stillness check on the live activity screen.
  double? get holdProgress {
    if (!calibrated) return calibrationProgress;
    return kind == ActivityKind.pushUps ? _pushUps.setupProgress : null;
  }

  /// Validated calibration snapshot for reproducing a session offline.
  Map<String, double> get calibration =>
      {'x': _up.x, 'y': _up.y, 'z': _up.z, 'gravity': _gravityMagnitude};
  void restoreCalibration(Map<String, double> value) {
    final up = MotionVector(value['x'] ?? 0, value['y'] ?? 0, value['z'] ?? 0);
    final g = value['gravity'] ?? 0;
    if (!up.isFinite ||
        (up.length - 1).abs() > 0.05 ||
        !g.isFinite ||
        (g - gravity).abs() > 0.6) {
      throw ArgumentError('Invalid initial IMU calibration');
    }
    recalibrate();
    _up = up.unit;
    _gravityMagnitude = g;
    calibrated = true;
    calibrationProgress = 1;
  }

  /// Clears transient state on pause/reconnect, requiring a fresh still window.
  void recalibrate() {
    calibrated = false;
    calibrationProgress = 0;
    _lastTime = null;
    _calibrationSum = MotionVector.zero;
    _calibrationSeconds = 0;
    _calibrationSamples = 0;
    _resetMotion();
    phase = 'Stand still briefly';
  }

  /// Discards partial movements of all detectors, keeping the calibration.
  void _resetMotion() {
    _smooth = 0;
    movement = 0;
    _steps.reset();
    _reps.reset();
    _pushUps.reset();
    _lastPushUpAcceleration = null;
    _pushUpClippingSeconds = 0;
    _jumps.reset();
  }

  /// Switching modes discards incomplete cycles and provisional steps.
  void select(ActivityKind next) {
    kind = next;
    _steps.reset();
    _reps.reset();
    _pushUps.reset();
    _lastPushUpAcceleration = null;
    _pushUpClippingSeconds = 0;
    _jumps.reset();
    _smooth = 0;
    phase = next == ActivityKind.steps
        ? 'Tracking steps'
        : 'Hold the start position';
  }

  ActivityUpdate add(MotionSample s) {
    if (!s.seconds.isFinite ||
        !s.acceleration.isFinite ||
        (s.gyroscope != null && !s.gyroscope!.isFinite)) {
      recalibrate();
      quality = 'Invalid sample · stand still';
      return const ActivityUpdate();
    }
    final previousTime = _lastTime;
    final dt = previousTime == null ? 0.01 : s.seconds - previousTime;
    // Duplicate/out-of-order packets must not advance any detector.
    if (dt <= 0 && dt >= -0.5) return const ActivityUpdate();
    if (previousTime != null && (dt < -0.5 || dt > 0.12)) {
      // Gap or clock restart: drop partial movements but keep the gravity
      // calibration. Requiring a new still window here stopped all counting
      // during a run after a single 0.2 s BLE gap; the complementary filter
      // below re-aligns the gravity direction while moving.
      _resetMotion();
      _lastTime = s.seconds;
      quality = dt < 0 ? 'Sensor clock restarted' : 'Data gap';
      return const ActivityUpdate();
    }
    _lastTime = s.seconds;
    final magnitude = s.acceleration.length;
    final angularSpeed = s.gyroscope?.length ?? 0;
    final peak = [s.acceleration.x, s.acceleration.y, s.acceleration.z]
        .map((v) => v.abs())
        .reduce(math.max);
    final clipped = peak >= hardImpact;
    final saturated = peak >= accelRange * 0.98;
    if (!calibrated) {
      final still = (magnitude - gravity).abs() < 0.55 && angularSpeed < 0.18;
      if (!still || dt > 0.12) {
        _calibrationSum = MotionVector.zero;
        _calibrationSamples = 0;
        _calibrationSeconds = 0;
      } else {
        _calibrationSeconds += dt;
        _calibrationSum = _calibrationSum + s.acceleration;
        _calibrationSamples++;
      }
      calibrationProgress = (_calibrationSeconds / 1.5).clamp(0, 1);
      if (_calibrationSeconds >= 1.5 && _calibrationSamples >= 50) {
        final mean = _calibrationSum * (1 / _calibrationSamples);
        _up = mean.unit;
        _gravityMagnitude = mean.length;
        calibrated = true;
      }
      // A still device reading 4 g or 0.25 g means app and firmware disagree
      // on the ±2/±8 g range; it would otherwise never calibrate silently.
      final ratio = magnitude / gravity;
      quality = calibrated
          ? 'Signal ready'
          : angularSpeed < 0.18 &&
                  ((ratio - 4).abs() < 0.3 || (ratio - 0.25).abs() < 0.03)
              ? 'IMU range mismatch · check firmware'
              : 'Stand still briefly';
      return const ActivityUpdate();
    }
    // Complementary gravity direction: gyro propagation plus slow correction
    // only near 1 g. This avoids interpreting a head turn as vertical motion.
    if (s.gyroscope != null) {
      _up = (_up - s.gyroscope!.cross(_up) * dt).unit;
    }
    if ((magnitude - _gravityMagnitude).abs() < 1.2) {
      final a = dt / (2.5 + dt);
      _up = (_up * (1 - a) + s.acceleration.unit * a).unit;
    }
    // Only tilting (nodding, leaning) distorts the projected vertical signal.
    // Yaw around the gravity axis, e.g. shaking the head while walking, does
    // not, so it must not suppress step peaks.
    final gyro = s.gyroscope;
    final yawRate = gyro == null ? 0.0 : gyro.dot(_up);
    final tiltRate = gyro == null ? 0.0 : (gyro - _up * yawRate).length;
    final vertical = s.acceleration.dot(_up) - _gravityMagnitude;
    if (kind != ActivityKind.pushUps || !clipped) {
      _smooth += dt / (0.055 + dt) * (vertical - _smooth);
    }
    movement = _smooth;
    quality = saturated
        ? 'Sensor range exceeded'
        : clipped
            ? 'Hard impact'
            : dt > 0.035
                ? 'Low sample rate'
                : 'Steady signal';
    JumpAttempt? jump;
    if (s.filled) {
      // Interpolated samples are for steps only. A gap discards a jump, as it
      // does without filling; an invented still phase or flight must not
      // create one.
      _jumps.reset();
    } else if (kind == ActivityKind.steps || kind == ActivityKind.jumps) {
      jump = _jumps.add(
        s.seconds,
        magnitude,
        angularSpeed,
        dt,
        gravity: _gravityMagnitude,
        vertical: vertical,
        saturated: saturated,
        // In jump mode the user announced jumps; only step tracking needs
        // a still stance first to keep running from looking like jumps.
        armed: kind == ActivityKind.jumps,
      );
    }
    if (kind == ActivityKind.steps) {
      phase = 'Tracking steps';
      var count = 0;
      if (_jumps.inMotion) {
        _steps.reset();
      } else {
        count = _steps.add(
          s.seconds,
          _smooth,
          tiltRate,
          dt,
          // Interpolation must not invent a flight phase.
          flight: !s.filled && magnitude < RunTracker.flightThreshold,
        );
      }
      return ActivityUpdate(steps: count, jump: jump);
    }
    if (kind == ActivityKind.jumps) {
      phase = _jumps.inMotion ? 'Jump in progress' : 'Ready for next jump';
      return ActivityUpdate(jump: jump);
    }
    if (kind == ActivityKind.pushUps) {
      final previousAcceleration = _lastPushUpAcceleration;
      _lastPushUpAcceleration = s.acceleration;
      _pushUpClippingSeconds = clipped ? _pushUpClippingSeconds + dt : 0;
      if (clipped) {
        // Ignore a brief, smooth arrival at the sensor limit in an ongoing
        // cycle. A sudden impact or a longer gap still invalidates the cycle.
        final canBridge = _pushUpClippingSeconds <= 0.04 &&
            previousAcceleration != null &&
            (s.acceleration - previousAcceleration).length < 2 &&
            _pushUps.canBridgeClipping(angularSpeed);
        if (!canBridge) {
          _pushUps.discardMovement();
          _smooth = movement = 0;
        }
      }
      final count =
          clipped ? 0 : _pushUps.add(s.seconds, _smooth, dt, angularSpeed);
      phase = _pushUps.phase;
      return ActivityUpdate(repetitions: count);
    }
    final count = clipped ? 0 : _reps.add(s.seconds, _smooth, dt, 0.065);
    if (clipped) _reps.reset();
    phase = _reps.phase;
    return ActivityUpdate(repetitions: count);
  }
}

class _StepDetector {
  /// High-pass time constant: 1 / (2π · 0.5 Hz). Together with the 55 ms
  /// low-pass in the engine this forms a 0.5–2.9 Hz band-pass that removes
  /// slow nodding, posture changes and residual gravity error.
  static const _highPassTau = 0.32;

  /// Shortest interval between two steps.
  static const _minInterval = 0.28;

  /// Number of recent single-step intervals that form the cadence estimate.
  static const _cadenceWindow = 4;

  /// High-pass time constant (~0.1 Hz) for measuring dip length only. The
  /// 0.5 Hz step band would split a ~1 s dip, while no high-pass at all lets
  /// gravity error from a tilted head pass as a long dip.
  static const _dipHighPassTau = 1.6;

  /// Longest dip before a step peak, relative to the cadence. In ear-worn
  /// recordings steps dipped for at most 0.70 cadences, sitting down after
  /// walking for 1.39 (lowering the whole body takes ~0.8 s).
  static const _maxDipPerCadence = 1.0;

  /// Absolute dip limit while no cadence is known yet. Covers a symmetric
  /// step at 0.8 Hz (0.63 s dip); sitting down dipped for 0.82 s.
  static const _maxDipWithoutCadence = 0.75;

  /// Start value of the adaptive peak amplitude (m/s²).
  static const _initialAmplitude = 2.0;

  /// Without an accepted peak for this long, the adaptive amplitude relaxes
  /// towards [_initialAmplitude] with time constant [_amplitudeDecayTau]. It
  /// is only updated by accepted peaks, so after running (large peaks) the
  /// threshold otherwise stayed above every walking peak.
  static const _amplitudeHold = 1.0;
  static const _amplitudeDecayTau = 2.0;

  double _baseline = 0, _previous = 0, _slope = 0, _trough = 0;
  double _amplitude = _initialAmplitude;
  double _lastPeak = -100;
  double _dipBaseline = 0, _dipStart = 0, _dipLength = 0;
  bool _inDip = false;
  final _intervals = <double>[];
  int _pending = 0;
  bool _confirmedBout = false, _outlierSeen = false;

  /// Whether there was a flight phase since the last peak, accepted or
  /// skipped as irregular.
  bool _flightSincePeak = false;

  /// The skipped irregular peak, and whether a flight phase preceded it.
  double _skippedPeak = -100;
  bool _flightBeforeSkipped = false;
  void reset() {
    _baseline = _previous = _slope = _trough = 0;
    _amplitude = _initialAmplitude;
    _lastPeak = -100;
    _dipBaseline = _dipStart = _dipLength = 0;
    _inDip = false;
    _intervals.clear();
    _pending = 0;
    _confirmedBout = _outlierSeen = false;
    _flightSincePeak = _flightBeforeSkipped = false;
    _skippedPeak = -100;
  }

  /// Tracks how long the signal stayed below its slow baseline before the
  /// current peak. Sitting down is a long lowering phase followed by a brake
  /// peak; a step dips only briefly.
  double _updateDip(double time, double value, double dt) {
    _dipBaseline += dt / (_dipHighPassTau + dt) * (value - _dipBaseline);
    final below = value < _dipBaseline;
    if (below && !_inDip) {
      _inDip = true;
      _dipStart = time;
    } else if (!below && _inDip) {
      _inDip = false;
      _dipLength = time - _dipStart;
    }
    return _inDip ? time - _dipStart : _dipLength;
  }

  double get _maxDip =>
      _cadence == 0 ? _maxDipWithoutCadence : _cadence * _maxDipPerCadence;

  /// Median of the recent single-step intervals, 0 before the first one.
  /// Unlike the last interval alone, one odd step does not shift it.
  double get _cadence {
    if (_intervals.isEmpty) return 0;
    final sorted = [..._intervals]..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[mid]
        : (sorted[mid - 1] + sorted[mid]) / 2;
  }

  /// Steps this interval represents if it fits the cadence, otherwise 0.
  ///
  /// Inside a confirmed bout an interval close to 2× or 3× the cadence counts
  /// the missed steps in between (e.g. peaks suppressed by tilting). The
  /// tolerance is tighter than for single steps to keep random peaks out.
  int _stepsIn(double interval) {
    final cadence = _cadence;
    if (cadence == 0) return interval <= 1.5 ? 1 : 0;
    final multiple = (interval / cadence).round();
    if (multiple <= 1) {
      return interval <= 1.5 && (interval - cadence).abs() < cadence * 0.4
          ? 1
          : 0;
    }
    if (_confirmedBout &&
        multiple <= 3 &&
        (interval - multiple * cadence).abs() < cadence * 0.25) {
      return multiple;
    }
    return 0;
  }

  /// Whether the skipped irregular peak was a running step. Flight phases only
  /// occur between running steps, so it was one if it lies between two of them.
  ///
  /// Starting to run after walking, every second step fits the walking cadence
  /// and the steps in between do not. The detector then stayed at half the
  /// step rate, because each accepted double interval confirmed it.
  bool _skippedIsStep(double time) =>
      _outlierSeen &&
      _flightBeforeSkipped &&
      _flightSincePeak &&
      time - _skippedPeak >= _minInterval;

  /// [value] is the low-passed vertical acceleration in m/s², [tiltRate] the
  /// gyro rate perpendicular to gravity in rad/s, [flight] whether the total
  /// acceleration is as low as only in a flight phase.
  int add(
    double time,
    double value,
    double tiltRate,
    double dt, {
    bool flight = false,
  }) {
    if (flight) _flightSincePeak = true;
    _baseline += dt / (_highPassTau + dt) * (value - _baseline);
    final signal = value - _baseline;
    final dip = _updateDip(time, value, dt);
    if (time - _lastPeak > _amplitudeHold && _amplitude > _initialAmplitude) {
      _amplitude +=
          dt / (_amplitudeDecayTau + dt) * (_initialAmplitude - _amplitude);
    }
    _trough = math.min(_trough, signal);
    final slope = signal - _previous;
    var count = 0;
    // A rejected long-dip peak is ignored entirely: it neither counts nor
    // moves the last peak, so it cannot be bridged or break a bout.
    if (_slope > 0 &&
        slope <= 0 &&
        _previous > math.max(0.65, _amplitude * 0.28) &&
        _previous - _trough > 1.1 &&
        tiltRate < 1.6 &&
        dip <= _maxDip) {
      final interval = time - _lastPeak;
      if (interval >= _minInterval) {
        var steps = _stepsIn(interval);
        if (steps > 0) {
          final freed = steps == 1 && _skippedIsStep(time);
          if (freed) steps = 2;
          _outlierSeen = false;
          _pending += steps;
          if (_confirmedBout) {
            count = steps;
          } else if (_pending >= 3) {
            count = _pending; // Confirm the first steps retroactively.
            _confirmedBout = true;
          }
          _intervals.add(interval / steps);
          if (freed) _intervals.add(interval / steps);
          while (_intervals.length > _cadenceWindow) {
            _intervals.removeAt(0);
          }
          _acceptPeak(time);
        } else if (_confirmedBout && !_outlierSeen && interval <= 1.5) {
          // Tolerate one irregular peak in a running bout: ignore it, so the
          // next interval is measured from the last accepted step. A spurious
          // extra peak is then skipped, a missed step is bridged above.
          _outlierSeen = true;
          _skippedPeak = time;
          _flightBeforeSkipped = _flightSincePeak;
          _flightSincePeak = false;
        } else {
          _pending = 1;
          _confirmedBout = _outlierSeen = false;
          _intervals.clear();
          _acceptPeak(time);
        }
      }
    }
    _slope = slope;
    _previous = signal;
    return count;
  }

  void _acceptPeak(double time) {
    _lastPeak = time;
    _amplitude = 0.8 * _amplitude + 0.2 * (_previous - _trough);
    _trough = 0;
    _flightSincePeak = false;
  }
}

class _RepetitionDetector {
  double _velocity = 0, _position = 0, _minimum = 0, _began = 0, _settle = 0;
  int _state = 0;
  String phase = 'Hold the start position';
  void reset() {
    _velocity = _position = _minimum = _began = _settle = 0;
    _state = 0;
    phase = 'Hold the start position';
  }

  int add(double t, double a, double dt, double minDepth) {
    // Bounded integration is a movement proxy, not a measurement of depth.
    // Rebase each complete cycle to prevent unbounded displacement drift.
    if (_settle < 0.7) {
      _settle = a.abs() < 0.5 ? _settle + dt : 0;
      return 0;
    }
    _velocity = _velocity * math.exp(-dt / 1.5) + a * dt;
    _position = _position * math.exp(-dt / 4) + _velocity * dt;
    _minimum = math.min(_minimum, _position);
    if (_state == 0) {
      phase = 'Ready · lower your body';
      if (_position < -minDepth * 0.4 && _velocity < -0.035) {
        _state = 1;
        _began = t;
        phase = 'Lowering';
      } else if (a.abs() < 0.15 && _velocity.abs() < 0.025) {
        _position = _minimum = 0;
      }
    } else if (t - _began > 8) {
      reset();
    } else if (_state == 1 && _minimum <= -minDepth && _velocity > 0.025) {
      _state = 2;
      phase = 'Returning to start';
    } else if (_state == 2 &&
        _velocity <= 0 &&
        _position >= _minimum * 0.2 &&
        _position - _minimum >= minDepth * 0.8 &&
        t - _began >= 0.65) {
      _state = 0;
      _velocity = _position = _minimum = 0;
      phase = 'Repetition complete';
      return 1;
    }
    return 0;
  }
}

/// Flight-time jump detector: h = g * t² / 8.
///
/// Take-off is the first free-fall crossing after the last push sample; the
/// flight ends at the last free-fall up-crossing before the landing impact.
/// Right after toe-off the head still oscillates around the threshold for up
/// to 0.2 s, and in-air leg movement can lift it briefly, so neither may end
/// the flight. A sample above the impact level within [_minFlight] of take-off
/// means the feet are still pushing and restarts the take-off search.
///
/// Only threshold crossing times enter the height, so saturated take-off or
/// landing peaks do not affect it. Crossings are interpolated between samples.
/// Compared with 240 fps video (1 person, 17 jumps, 15.11.2026) this halved
/// the flight-time error versus the previous last-crossing take-off. The
/// remaining systematic error is removed by [ActivityEngine.jumpFlightOffset].
///
/// Independently, the take-off speed is the vertical acceleration integrated
/// from the last quiet stance (speed zero) to the free-fall crossing. From
/// there the head is taken as ballistic, so the speed predicts a raw flight
/// of 2v/g. Both estimates get the same [ActivityEngine.jumpFlightOffset]:
/// the reported speed is g * (2v/g - offset) / 2, i.e. g * offset / 2 less.
/// It needs the push-off unsaturated, so only the ±8 g firmware works.
class _JumpDetector {
  static const _freeFall = 3.5, _impact = 12.3;
  static const _armWindow = 2.0, _minFlight = 0.08, _landingWait = 0.12;

  /// Quiet stance: |vertical| below [_quietLimit] m/s² and gyro below
  /// [_quietGyro] rad/s for [_quietFor] s. Replaying ±2 g recordings
  /// (1 person), this found a quiet stance before 10 of 15 jumps with a
  /// pause and 5 of 13 in a fast series without pauses.
  /// Integration starting earlier than [_maxIntegration] s before take-off
  /// is dropped because offsets drift.
  static const _quietLimit = 0.5, _quietGyro = 0.5, _quietFor = 0.2;
  static const _maxIntegration = 2.5;
  double _quietRun = 0, _quietSum = 0, _bias = 0, _anchor = 0;
  int _quietCount = 0;
  bool _anchored = false;

  /// (time, bias-free vertical acceleration, saturated) since [_anchor].
  final _trace = <(double, double, bool)>[];

  double _still = 0,
      _armedAt = -100,
      _push = -100,
      _takeoff = -100,
      _endFlight = -100,
      _cooldown = -100,
      _previousTime = -100,
      _previousMagnitude = ActivityEngine.gravity;
  bool _airborne = false, _slow = false;
  bool get inMotion => _airborne;
  void reset() {
    _still = 0;
    _armedAt = _push = _takeoff = _endFlight = _cooldown = -100;
    _airborne = _slow = false;
    _quietRun = _quietSum = 0;
    _quietCount = 0;
    _anchored = false;
    _trace.clear();
  }

  /// Keeps the integration window for the take-off speed up to date.
  void _track(double t, double vertical, double gyro, double dt, bool sat) {
    if (vertical.abs() < _quietLimit && gyro < _quietGyro) {
      _quietRun += dt;
      _quietSum += vertical;
      _quietCount++;
      if (_quietRun >= _quietFor) {
        // Standing still: speed is zero here, and the mean is the offset.
        _bias = _quietSum / _quietCount;
        _anchor = t;
        _anchored = true;
        _trace.clear();
        return;
      }
    } else {
      _quietRun = _quietSum = 0;
      _quietCount = 0;
    }
    if (!_anchored) return;
    if (!_airborne && t - _anchor > _maxIntegration) {
      _anchored = false;
      _trace.clear();
      return;
    }
    _trace.add((t, vertical - _bias, sat));
  }

  /// Take-off speed in m/s on the same footing as the reported flight time
  /// (see class docs), or null without a usable window.
  double? _takeoffSpeed() {
    if (!_anchored) return null;
    // Until 11.12.2026 this integrated on to crossing + offset, which
    // subtracted g * offset instead of g * offset / 2 and made the take-off
    // height about 4 cm lower than the flight height for the same jump.
    const correction =
        ActivityEngine.gravity * ActivityEngine.jumpFlightOffset / 2;
    var v = 0.0, previousT = _anchor, previousA = 0.0;
    for (final (t, a, sat) in _trace) {
      if (sat) return null;
      if (t >= _takeoff) {
        final f = (_takeoff - previousT) / (t - previousT);
        final atCrossing = previousA + (a - previousA) * f;
        return v +
            (previousA + atCrossing) / 2 * (_takeoff - previousT) -
            correction;
      }
      v += (previousA + a) / 2 * (t - previousT);
      previousT = t;
      previousA = a;
    }
    return null;
  }

  /// Time between the previous and current sample at which the magnitude
  /// crosses the free-fall threshold.
  double _crossing(double t, double magnitude) {
    final m0 = _previousMagnitude;
    if (m0 == magnitude) return t;
    final f = ((m0 - _freeFall) / (m0 - magnitude)).clamp(0.0, 1.0);
    return _previousTime + (t - _previousTime) * f;
  }

  JumpAttempt? add(
    double t,
    double magnitude,
    double gyro,
    double dt, {
    double gravity = ActivityEngine.gravity,
    bool armed = false,
    double vertical = 0,
    bool saturated = false,
  }) {
    _track(t, vertical, gyro, dt, saturated);
    final result = _add(t, magnitude, gyro, dt, gravity, armed);
    _previousTime = t;
    _previousMagnitude = magnitude;
    return result;
  }

  JumpAttempt? _add(
    double t,
    double magnitude,
    double gyro,
    double dt,
    double gravity,
    bool armed,
  ) {
    if (t < _cooldown) return null;
    // Calibrated gravity: IMU scale errors of a few percent are common.
    _still = (magnitude - gravity).abs() < 0.8 && gyro < 0.3 ? _still + dt : 0;
    if (!_airborne) {
      if (armed || _still >= 0.5) _armedAt = t;
      // A countermovement (dip, then push) takes about 1 s after standing.
      if (t - _armedAt < _armWindow && magnitude > _impact) _push = t;
      if (t - _push < 0.5 && magnitude < _freeFall) {
        _airborne = true;
        _takeoff = _crossing(t, magnitude);
        _endFlight = -100;
        _slow = dt > 0.025;
      }
      return null;
    }
    _slow |= dt > 0.025;
    if (magnitude >= _freeFall && _previousMagnitude < _freeFall) {
      _endFlight = _crossing(t, magnitude);
    }
    if (magnitude > _impact) {
      if (_endFlight - _takeoff < _minFlight) {
        // Still pushing off: the dip was vibration, not flight.
        _airborne = false;
        _push = t;
        return null;
      }
      return _finish(t, landed: true);
    }
    if (magnitude >= _freeFall && t - _endFlight > _landingWait) {
      if (_endFlight - _takeoff < _minFlight) {
        _airborne = false; // Brief dip without a jump; keep the push window.
        return null;
      }
      return _finish(t, landed: false);
    }
    if (t - _takeoff > 0.85 + _landingWait) reset();
    return null;
  }

  JumpAttempt? _finish(double t, {required bool landed}) {
    final measured = _endFlight - _takeoff;
    // Validity uses the raw measurement: the offset calibrates the value and
    // must not change which jumps are detected.
    final valid = measured >= 0.12 && measured <= 0.85 && landed && !_slow;
    final flight = measured - ActivityEngine.jumpFlightOffset;
    final result = JumpAttempt(
      at: t,
      flightSeconds: flight,
      heightCm:
          valid ? ActivityEngine.gravity * flight * flight / 8 * 100 : null,
      takeoffSpeed: _takeoffSpeed(),
      reason: valid
          ? null
          : _slow
              ? 'Sample rate too low'
              : 'Unclear take-off or landing',
    );
    reset();
    _cooldown = t + 0.8;
    return result;
  }
}
