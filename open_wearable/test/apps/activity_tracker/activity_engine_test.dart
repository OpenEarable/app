import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_wearable/apps/activity_tracker/models/activity_engine.dart';
import 'package:open_wearable/apps/activity_tracker/models/activity_models.dart';

/// Flight time the engine reports for a raw [measured] flight.
double _reported(double measured) => measured - ActivityEngine.jumpFlightOffset;

/// Height in cm for a reported flight time.
double _height(double flight) =>
    ActivityEngine.gravity * flight * flight / 8 * 100;

class _Replay {
  final engine = ActivityEngine();
  double time = 0;
  int steps = 0, reps = 0;
  final jumps = <JumpAttempt>[];
  void sample(
    double z, {
    double dt = 0.01,
    MotionVector? acceleration,
    MotionVector gyro = MotionVector.zero,
  }) {
    time += dt;
    final e = engine.add(
      MotionSample(
        time,
        acceleration ?? MotionVector(0, 0, z),
        gyroscope: gyro,
      ),
    );
    steps += e.steps;
    reps += e.repetitions;
    if (e.jump != null) jumps.add(e.jump!);
  }

  void still([double seconds = 2]) {
    for (var i = 0; i < seconds * 100; i++) {
      sample(ActivityEngine.gravity);
    }
  }

  void walk(int count, double hz) {
    for (var i = 0; i < count / hz * 100; i++) {
      sample(
        ActivityEngine.gravity + 2.8 * math.sin(2 * math.pi * hz * i / 100),
      );
    }
    still(0.4);
  }

  void repeat(ActivityKind kind, int count) {
    engine.select(kind);
    still(1);
    final depth = kind == ActivityKind.squats ? 0.35 : 0.16;
    final period = kind == ActivityKind.squats ? 2.4 : 1.8;
    final omega = 2 * math.pi / period;
    for (var i = 0; i < count * period * 100; i++) {
      sample(
        ActivityEngine.gravity -
            depth / 2 * omega * omega * math.cos(omega * i / 100),
      );
    }
    still(0.8);
  }

  void jump({double flight = 0.4, double landing = 17, double dt = 0.01}) {
    still(1);
    for (var i = 0; i < 10; i++) {
      sample(15);
    }
    for (var i = 0; i < flight / dt; i++) {
      sample(0.2, dt: dt);
    }
    for (var i = 0; i < 6; i++) {
      sample(landing, dt: dt);
    }
    still(1);
  }

  /// Countermovement jump: 0.25 s dip at -4 m/s², 0.3 s push at [push]
  /// m/s², [flightSamples] free-fall samples, landing. Take-off speed at the
  /// free-fall crossing is about -1 + 0.3 * [push] m/s.
  void countermovement({
    int flightSamples = 53,
    double push = 12,
    bool quietStart = true,
  }) {
    if (quietStart) still(1);
    for (var i = 0; i < 25; i++) {
      sample(ActivityEngine.gravity - 4);
    }
    for (var i = 0; i < 30; i++) {
      sample(ActivityEngine.gravity + push);
    }
    for (var i = 0; i < flightSamples; i++) {
      sample(0.2);
    }
    for (var i = 0; i < 6; i++) {
      sample(17);
    }
    still(1);
  }
}

void main() {
  test('requires a still window and rejects invalid/duplicate timestamps', () {
    final r = _Replay()..still(1);
    expect(r.engine.calibrated, isFalse);
    r.still();
    expect(r.engine.calibrated, isTrue);
    expect(
      r.engine.add(MotionSample(r.time, const MotionVector(0, 0, 100))).steps,
      0,
    );
    r.sample(double.nan);
    expect(r.engine.calibrated, isFalse);
  });
  for (final frequency in [0.8, 1.5, 2.2, 3.0]) {
    test('counts periodic steps at $frequency Hz including the initial bout',
        () {
      final r = _Replay()
        ..still()
        ..walk(20, frequency);
      expect(r.steps, 20);
      expect(r.jumps, isEmpty);
    });
  }
  test('isolated peaks and slow unrelated head movements are not steps', () {
    final r = _Replay()..still();
    for (var i = 0; i < 1000; i++) {
      r.sample(
        ActivityEngine.gravity + 2 * math.sin(2 * math.pi * 0.25 * i / 100),
      );
    }
    expect(r.steps, 0);
  });
  test('gyro propagation rejects pure changes in head orientation', () {
    final r = _Replay()..still();
    for (var i = 0; i < 1000; i++) {
      final t = i / 100;
      final angle = 0.35 * math.sin(2 * math.pi * t);
      final omega = 0.35 * 2 * math.pi * math.cos(2 * math.pi * t);
      r.sample(
        0,
        acceleration: MotionVector(
          ActivityEngine.gravity * math.sin(angle),
          0,
          ActivityEngine.gravity * math.cos(angle),
        ),
        gyro: MotionVector(0, -omega, 0),
      );
    }
    expect(r.steps, 0);
  });
  for (final kind in [ActivityKind.squats, ActivityKind.pushUps]) {
    test('${kind.label} counts full cycles without counting steps', () {
      final r = _Replay()
        ..still()
        ..repeat(kind, 6);
      expect(r.reps, 6);
      expect(r.steps, 0);
    });
  }
  test('incomplete lowering does not count a repetition', () {
    final r = _Replay()..still();
    r.engine.select(ActivityKind.squats);
    r.still(1);
    for (var i = 0; i < 40; i++) {
      r.sample(8.8);
    }
    expect(r.reps, 0);
    r.engine.recalibrate();
    r.still(2);
    expect(r.reps, 0);
  });
  test('estimates jump height from flight time and excludes steps', () {
    final r = _Replay()..still();
    r.engine.select(ActivityKind.jumps);
    r.jump();
    expect(r.jumps, hasLength(1));
    expect(r.jumps.single.heightCm, closeTo(_height(_reported(0.4)), 1.1));
    expect(r.steps, 0);
  });
  test('clipped impacts keep the height, slow samples do not', () {
    // Flight time only depends on the free-fall crossings, not on the peak.
    final clipped = _Replay()..still();
    clipped.engine.select(ActivityKind.jumps);
    clipped.jump(landing: 19.6);
    expect(
      clipped.jumps.single.heightCm,
      closeTo(_height(_reported(0.4)), 1.1),
    );
    final slow = _Replay()..still();
    slow.engine.select(ActivityKind.jumps);
    slow.jump(dt: 0.04);
    expect(slow.jumps.single.heightCm, isNull);
  });
  group('take-off speed cross-check', () {
    // Speed at the crossing is 2.6 m/s, so a ballistic head flies
    // 2 * 2.6 / g = 0.53 s: the default 53 flight samples. Both heights then
    // use the same 40 ms offset, which takes g * 0.04 / 2 off the speed.
    const toeOffSpeed = 2.6 - ActivityEngine.gravity * 0.02;
    final toeOffHeight =
        toeOffSpeed * toeOffSpeed / (2 * ActivityEngine.gravity) * 100;

    test('agrees with the flight time for a clean jump', () {
      final r = _Replay()..still();
      r.engine.select(ActivityKind.jumps);
      r.countermovement();
      final j = r.jumps.single;
      expect(j.takeoffSpeed, closeTo(toeOffSpeed, 0.08));
      expect(j.takeoffHeightCm, closeTo(toeOffHeight, 2));
      expect(j.heightCm, closeTo(j.takeoffHeightCm!, 1.5));
      expect(j.consistent, isTrue);
      expect(j.crossCheck, startsWith('Take-off agrees'));
    });

    test('flags a flight longer than the push-off allows', () {
      // Same push-off, 0.12 s more flight: tucked legs or bent-knee landing.
      final r = _Replay()..still();
      r.engine.select(ActivityKind.jumps);
      r.countermovement(flightSamples: 65);
      final j = r.jumps.single;
      expect(j.takeoffHeightCm, closeTo(toeOffHeight, 2));
      expect(j.heightGapCm, greaterThan(10));
      expect(j.consistent, isFalse);
      expect(j.crossCheck, contains('legs tucked'));
      expect(j.heightCm, isNotNull, reason: 'flight height stays reported');
    });

    test('a saturated push-off gives no speed but keeps the height', () {
      final r = _Replay()..still();
      r.engine.select(ActivityKind.jumps);
      r.countermovement(push: 70);
      final j = r.jumps.single;
      expect(j.takeoffSpeed, isNull);
      expect(j.consistent, isNull);
      expect(j.heightCm, isNotNull);
      expect(j.crossCheck, 'Take-off not measured');
    });

    test('needs a quiet stance within 2.5 s before take-off', () {
      final r = _Replay()..still();
      r.engine.select(ActivityKind.jumps);
      r.still(1); // Anchor, then 3 s of fidgeting push it out of range.
      for (var i = 0; i < 300; i++) {
        r.sample(ActivityEngine.gravity + (i.isEven ? 0.5 : -0.5));
      }
      r.countermovement(quietStart: false);
      expect(r.jumps.single.takeoffSpeed, isNull);
      expect(r.jumps.single.heightCm, isNotNull);
    });

    test('survives a JSON round trip', () {
      const j = JumpAttempt(
        at: 1,
        flightSeconds: 0.45,
        heightCm: 24.8,
        takeoffSpeed: 2.2,
      );
      final copy = JumpAttempt.fromJson(j.toJson());
      expect(copy.takeoffSpeed, 2.2);
      expect(copy.consistent, j.consistent);
    });
  });
  test('a still device at 4 g or 0.25 g reports an IMU range mismatch', () {
    for (final factor in [4.0, 0.25]) {
      final r = _Replay();
      for (var i = 0; i < 100; i++) {
        r.sample(ActivityEngine.gravity * factor);
      }
      expect(r.engine.calibrated, isFalse);
      expect(r.engine.quality, 'IMU range mismatch · check firmware');
    }
  });
  test('flight offset corrects the value, not which jumps get a height', () {
    // A flat hop (21.11.2026, ~1 cm on video) measures about 0.15 s at the
    // ear. The minimum flight applies to that raw time, before the offset.
    final r = _Replay()..still();
    r.engine.select(ActivityKind.jumps);
    r.jump(flight: 0.15);
    expect(r.jumps.single.heightCm, isNotNull);
    expect(r.jumps.single.flightSeconds, lessThan(0.12));
  });
  test('real-world take-off: slow dip, push vibration, no still stance', () {
    // Shape of an ear-worn recording (2026-11-13): ~1 s countermovement,
    // single-sample dips below the free-fall threshold while pushing off and
    // a fidgeting head before the jump. The 2.4 dip is followed by another
    // push sample, so take-off is the 7.7 -> 3.2 crossing. The 4.0/3.7 bump
    // right after it is head oscillation and must not end the flight.
    final r = _Replay()..still();
    r.engine.select(ActivityKind.jumps);
    for (var i = 0; i < 100; i++) {
      r.sample(ActivityEngine.gravity + (i.isEven ? 1.2 : -1.2));
    }
    for (var i = 0; i < 40; i++) {
      r.sample(8.5);
    }
    for (var i = 0; i < 30; i++) {
      r.sample(20);
    }
    for (final v in [2.4, 12.4, 10.9, 4.0, 7.7, 3.2, 4.0, 3.7]) {
      r.sample(v);
    }
    for (var i = 0; i < 37; i++) {
      r.sample(1);
    }
    for (var i = 0; i < 10; i++) {
      r.sample(20);
    }
    r.still(1);
    expect(r.jumps, hasLength(1));
    // Take-off 0.67 ms before the 3.2 sample, landing 1.32 ms after the
    // last free-fall sample: 0.39 s + both offsets.
    expect(r.jumps.single.flightSeconds, closeTo(_reported(0.392), 0.001));
    expect(r.jumps.single.heightCm, isNotNull);
  });
  test('in-air bumps without impact neither split nor end the flight', () {
    // Video comparison (2026-11-15): pulling the legs up lifts |a| at the
    // head above the free-fall threshold mid-air. Only an impact lands.
    final r = _Replay()..still();
    r.engine.select(ActivityKind.jumps);
    void flight(List<double> middle) {
      r.still(1);
      for (var i = 0; i < 10; i++) {
        r.sample(15);
      }
      for (var i = 0; i < 20; i++) {
        r.sample(0.5);
      }
      for (final v in middle) {
        r.sample(v);
      }
      for (var i = 0; i < 18; i++) {
        r.sample(0.5);
      }
      for (var i = 0; i < 6; i++) {
        r.sample(18);
      }
      r.still(1);
    }

    flight([6, 7, 6]);
    expect(r.jumps, hasLength(1));
    expect(r.jumps.single.flightSeconds, closeTo(_reported(0.41), 0.01));
    expect(r.jumps.single.heightCm, isNotNull);
    // A long lift without impact is no landing: report it, but no height.
    flight(List.filled(15, 6));
    expect(r.jumps, hasLength(2));
    expect(r.jumps.last.heightCm, isNull);
  });
  test('interpolates take-off and landing between samples', () {
    // Piecewise-linear profile: the 3.5 m/s² crossings fall between samples
    // and move with the sampling phase. Without interpolation the error
    // would reach one sample period (10 ms).
    double profile(double t) {
      double ramp(double t0, double a, double b) =>
          a + (b - a) * ((t - t0) / 0.04).clamp(0.0, 1.0);
      if (t < 0) return ActivityEngine.gravity;
      if (t < 0.1) return 15;
      if (t < 0.6) return ramp(0.1, 15, 0.2);
      if (t < 0.7) return ramp(0.6, 0.2, 17);
      return ActivityEngine.gravity;
    }

    const truth = (0.6 + 0.04 * 3.3 / 16.8) - (0.1 + 0.04 * 11.5 / 14.8);
    for (final phase in [0.0, 0.0025, 0.005, 0.0075]) {
      final r = _Replay()..still();
      r.engine.select(ActivityKind.jumps);
      r.still(1);
      final start = r.time + phase;
      for (var i = 0; i < 150; i++) {
        r.sample(profile(r.time + 0.01 - start));
      }
      r.still(1);
      expect(r.jumps.single.flightSeconds, closeTo(_reported(truth), 0.001));
    }
  });
  test('data gaps discard partial flight and do not invent counts', () {
    final r = _Replay()
      ..still()
      ..walk(10, 2);
    final previous = r.steps;
    r.sample(9.8, dt: 3);
    expect(r.engine.calibrated, isFalse);
    expect(r.steps, previous);
    r.still();
    r.walk(5, 2);
    expect(r.steps, previous + 5);
  });
  test('clock restarts recover and initial calibration can be replayed', () {
    final r = _Replay()..still();
    final saved = r.engine.calibration;
    r.time = 0;
    r.sample(ActivityEngine.gravity);
    expect(r.engine.calibrated, isFalse);
    r.still();
    expect(r.engine.calibrated, isTrue);
    r.engine.restoreCalibration(saved);
    r.walk(5, 2);
    expect(r.steps, 5);
    expect(
      () => r.engine.restoreCalibration({'x': double.nan}),
      throwsArgumentError,
    );
  });
}
