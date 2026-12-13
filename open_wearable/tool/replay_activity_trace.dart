import 'dart:convert';
import 'dart:io';
import 'package:open_wearable/apps/activity_tracker/models/activity_engine.dart';
import 'package:open_wearable/apps/activity_tracker/models/activity_models.dart';
import 'package:open_wearable/apps/activity_tracker/models/run_gap_filler.dart';
import 'package:open_wearable/apps/activity_tracker/models/run_tracker.dart';

/// Replays exported numeric IMU CSV files through the exact live algorithms.
/// Run: dart run tool/replay_activity_trace.dart path/to/session.csv [...]
///
/// With `--steps-csv <dir>` the sensor time of every replayed step is written
/// to `<dir>/<trace name>_steps.csv` (columns `sensor_seconds,steps`), e.g.
/// for plotting the step rate against a reference.
///
/// With `--samples-csv <dir>` every replayed sample of steps mode is written
/// to `<dir>/<trace name>_samples.csv` (columns
/// `sensor_seconds,magnitude,vertical,gyro,running,steps,filled`; vertical is
/// the low-passed input of the step detector, filled marks interpolated
/// samples), e.g. for plotting where the run classifier reported running.
/// `running` is what is recorded, so including the later correction of the
/// start and the end of running.
///
/// The trace is replayed as a run, so short data gaps in steps mode are filled
/// as in the app. `--no-gap-fill` turns this off.
Future<void> main(List<String> arguments) async {
  arguments = [...arguments];
  String? takeOption(String name) {
    final flag = arguments.indexOf(name);
    if (flag < 0 || flag + 1 >= arguments.length) return null;
    final value = arguments[flag + 1];
    arguments.removeRange(flag, flag + 2);
    return value;
  }

  final fillGaps = !arguments.remove('--no-gap-fill');
  final stepsDir = takeOption('--steps-csv');
  final samplesDir = takeOption('--samples-csv');
  if (arguments.isEmpty) {
    stderr.writeln(
      'Usage: dart run tool/replay_activity_trace.dart '
      '[--steps-csv <dir>] [--samples-csv <dir>] [--no-gap-fill] '
      '<IMU.csv> [...]',
    );
    exitCode = 64;
    return;
  }
  final results = <Map<String, dynamic>>[];
  for (final path in arguments) {
    final stepTimes = StringBuffer('sensor_seconds,steps\n');
    final sampleRows =
        <({double time, String before, bool running, String after})>[];
    final engine = ActivityEngine();
    final gapFiller = RunGapFiller();
    Map<String, double>? initialCalibration;
    final metadata = File(path.replaceFirst(RegExp(r'\.csv$'), '.json'));
    if (await metadata.exists()) {
      final json =
          jsonDecode(await metadata.readAsString()) as Map<String, dynamic>;
      final calibration = (json['session']
          as Map<String, dynamic>?)?['calibration'] as Map<String, dynamic>?;
      if (calibration != null && calibration.isNotEmpty) {
        initialCalibration =
            calibration.map((k, v) => MapEntry(k, (v as num).toDouble()));
      }
    }
    final counts = <String, int>{};
    // The whole trace is replayed as one manual run.
    final runTracker = RunTracker()..start();
    final runs = <Map<String, dynamic>>[];
    void endRun(String reason) {
      final recording = runTracker.stop();
      if (recording.isEmpty) return;
      final trimmed = RunTracker.trimRecording(recording);
      final stats = RunRecord(
        id: '${runs.length + 1}',
        startedAt: DateTime(0),
        bins: trimmed.bins,
      ).stats;
      runs.add({
        'endReason': reason,
        'trimmedStartSeconds': trimmed.trimmedStart,
        'trimmedEndSeconds': trimmed.trimmedEnd,
        'seconds': stats.seconds,
        'runningSeconds': stats.runningSeconds,
        'walkingSeconds': stats.walkingSeconds,
        'missingSeconds': stats.missingSeconds,
        'steps': stats.steps,
        'runningSteps': stats.runningSteps,
        'walkingSteps': stats.walkingSteps,
        'runningCadenceSpm': stats.runningCadenceSpm,
        'walkingCadenceSpm': stats.walkingCadenceSpm,
        'estimatedDistanceM': stats.estimatedDistanceM,
        'paceSecondsPerKm': stats.paceSecondsPerKm,
        'runningPaceSecondsPerKm': stats.runningPaceSecondsPerKm,
        'flightMs': (stats.flightSeconds ?? 0) * 1000,
        'contactMs': (stats.contactSeconds ?? 0) * 1000,
        'walkBreaks': stats.walkBreaks,
        'longestRunningStretchSeconds': stats.longestRunningStretchSeconds,
        'cadenceVariation': stats.cadenceVariation,
        'firstHalfCadenceSpm': stats.firstHalf?.cadenceSpm,
        'secondHalfCadenceSpm': stats.secondHalf?.cadenceSpm,
        'splitsSeconds': [for (final s in stats.splits) s.seconds],
      });
    }

    final jumps = <Map<String, dynamic>>[];
    var steps = 0, samples = 0, filledSamples = 0;
    var wasPaused = false;
    var sessionStarted = false;
    try {
      final rows = File(path)
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      List<String>? header;
      await for (final row in rows) {
        if (header == null) {
          header = row.split(',');
          if (!header.contains('sensor_seconds')) {
            throw const FormatException('Not an Activity Tracker IMU trace');
          }
          continue;
        }
        final cells = row.split(',');
        final values = Map.fromIterables(header, cells);
        double number(String key) => double.parse(values[key]!);
        final paused = values['paused'] == 'true';
        if (paused) {
          gapFiller.reset();
          if (!wasPaused) engine.recalibrate();
          wasPaused = true;
          continue;
        }
        wasPaused = false;
        final kind = ActivityKind.values.byName(values['mode']!);
        if (!sessionStarted && values['calibrated'] == 'true') {
          if (initialCalibration != null) {
            engine.restoreCalibration(initialCalibration);
          }
          engine.select(kind);
          sessionStarted = true;
        }
        if (engine.kind != kind) engine.select(kind);
        final measured = MotionSample(
          number('sensor_seconds'),
          MotionVector(
            number('ax_m_s2'),
            number('ay_m_s2'),
            number('az_m_s2'),
          ),
          gyroscope: values['gx_rad_s'] == ''
              ? null
              : MotionVector(
                  number('gx_rad_s'),
                  number('gy_rad_s'),
                  number('gz_rad_s'),
                ),
        );
        samples++;
        var filled = const <MotionSample>[];
        if (sessionStarted && kind == ActivityKind.steps) {
          final gap = gapFiller.add(measured);
          runTracker.addMissing(gap.missingSeconds);
          if (fillGaps && engine.calibrated) filled = gap.filled;
        } else {
          gapFiller.reset();
        }
        filledSamples += filled.length;
        for (final sample in [...filled, measured]) {
          final update = engine.add(sample);
          // Pre-roll calibrates the replay but is outside the recorded session.
          // Later rows count even where the live engine was uncalibrated, so a
          // changed algorithm is not bounded by the recorded calibration state.
          if (!sessionStarted) continue;
          steps += update.steps;
          final time = sample.filled
              ? sample.seconds.toStringAsFixed(6)
              : values['sensor_seconds'];
          if (update.steps > 0) stepTimes.writeln('$time,${update.steps}');
          if (kind == ActivityKind.steps) {
            runTracker
              ..addSample(
                sample.seconds,
                sample.acceleration.length,
                filled: sample.filled,
              )
              ..addSteps(sample.seconds, update.steps);
            if (samplesDir != null) {
              final since = runTracker.runningSince;
              for (var i = sampleRows.length - 1;
                  since != null &&
                      i >= 0 &&
                      !sampleRows[i].running &&
                      sampleRows[i].time >= since;
                  i--) {
                final row = sampleRows[i];
                sampleRows[i] = (
                  time: row.time,
                  before: row.before,
                  running: true,
                  after: row.after,
                );
              }
              final walkingSince = runTracker.walkingSince;
              for (var i = sampleRows.length - 1;
                  walkingSince != null &&
                      i >= 0 &&
                      sampleRows[i].running &&
                      sampleRows[i].time > walkingSince;
                  i--) {
                final row = sampleRows[i];
                sampleRows[i] = (
                  time: row.time,
                  before: row.before,
                  running: false,
                  after: row.after,
                );
              }
              sampleRows.add(
                (
                  time: sample.seconds,
                  before: '$time,'
                      '${sample.acceleration.length.toStringAsFixed(3)},'
                      '${engine.movement.toStringAsFixed(3)},'
                      '${sample.gyroscope?.length.toStringAsFixed(3) ?? ''}',
                  running: runTracker.running,
                  after: '${update.steps},${sample.filled ? 1 : 0}',
                ),
              );
            }
          }
          counts.update(
            kind.name,
            (n) => n + update.repetitions,
            ifAbsent: () => update.repetitions,
          );
          if (update.jump != null) jumps.add(update.jump!.toJson());
        }
      }
      endRun('end of trace');
      final name = File(path).uri.pathSegments.last.replaceFirst(
            RegExp(r'\.csv$'),
            '',
          );
      if (stepsDir != null) {
        await File('$stepsDir/${name}_steps.csv')
            .writeAsString(stepTimes.toString());
      }
      if (samplesDir != null) {
        await File('$samplesDir/${name}_samples.csv').writeAsString(
          [
            'sensor_seconds,magnitude,vertical,gyro,running,steps,filled',
            for (final row in sampleRows)
              '${row.before},${row.running ? 1 : 0},${row.after}',
            '',
          ].join('\n'),
        );
      }
      results.add({
        'file': path,
        'algorithmVersion': 'heuristic-4',
        'initialCalibrationRestored': initialCalibration != null,
        'calibratedAtEnd': engine.calibrated,
        'samples': samples,
        'filledSamples': filledSamples,
        'steps': steps,
        'runs': runs,
        'repetitionsByMode': counts,
        'jumps': jumps,
      });
    } catch (e) {
      stderr.writeln('$path: $e');
      exitCode = 1;
    }
  }
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(results));
}
