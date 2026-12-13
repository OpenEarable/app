import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../models/activity_models.dart';

/// Disk-backed snapshots and streaming raw traces, kept out of widget state.
/// A serial write queue prevents older checkpoints replacing newer snapshots.
class ActivityStorage {
  Directory? _directory;
  IOSink? _trace;
  Object? _traceError;
  Future<void> _writes = Future.value();
  Future<Directory> get directory async => _directory ??= await Directory(
        '${(await getApplicationSupportDirectory()).path}/activity_tracker',
      ).create(recursive: true);
  Future<Map<String, dynamic>?> load() async {
    final f = File('${(await directory).path}/sessions.json');
    if (!await f.exists()) return null;
    return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
  }

  Future<void> save(Map<String, dynamic> snapshot) {
    final encoded = jsonEncode(snapshot);
    final next = _writes.then((_) async {
      final dir = await directory;
      final temp = File('${dir.path}/sessions.tmp');
      await temp.writeAsString(encoded, flush: true);
      await temp.rename('${dir.path}/sessions.json');
    });
    // Keep subsequent saves usable after a single I/O failure.
    _writes = next.catchError((Object _) {});
    return next;
  }

  Future<void> startTrace(String id) async {
    await closeTrace();
    _trace = File('${(await directory).path}/$id.csv')
        .openWrite(mode: FileMode.append);
    _traceError = null;
    _trace!.done.catchError((Object e) {
      _traceError = e;
    });
    _trace!.writeln(
      'sensor_seconds,ax_m_s2,ay_m_s2,az_m_s2,gx_rad_s,gy_rad_s,gz_rad_s,mode,paused,calibrated,step_delta,rep_delta,jump_height_cm',
    );
  }

  void append(
    MotionSample s,
    ActivityKind kind,
    bool paused,
    bool calibrated,
    int steps,
    int reps,
    double? height,
  ) {
    _trace?.writeln(
      '${s.seconds},${s.acceleration.x},${s.acceleration.y},${s.acceleration.z},${s.gyroscope?.x ?? ''},${s.gyroscope?.y ?? ''},${s.gyroscope?.z ?? ''},${kind.name},$paused,$calibrated,$steps,$reps,${height ?? ''}',
    );
  }

  Future<void> flushTrace() async {
    if (_traceError != null) {
      throw FileSystemException('Raw trace write failed: $_traceError');
    }
    await _trace?.flush();
  }

  Future<void> closeTrace() async {
    final sink = _trace;
    _trace = null;
    await sink?.flush();
    await sink?.close();
  }

  /// Deletes the raw trace and any exports written for session [id].
  Future<void> deleteFiles(String id) async {
    final root = (await directory).path;
    for (final name in ['$id.csv', '$id.json', '${id}_trials.csv']) {
      final file = File('$root/$name');
      if (await file.exists()) await file.delete();
    }
  }

  /// Explicit export includes session metadata, reference trials and raw IMU.
  Future<List<String>> export(ActivitySession session) async {
    await flushTrace();
    final root = (await directory).path;
    final json = File('$root/${session.id}.json');
    await json.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'schemaVersion': 1,
        'algorithmVersion': 'heuristic-4',
        'heightModel':
            'g * flight_seconds^2 / 8; equal take-off and landing posture assumed',
        'runModel':
            'running step = flight phase (|a| < 3.5 m/s²) since the previous step; '
                'distance = running steps × runStepLengthM + walking steps × '
                'walkStepLengthM unless editedDistanceM is set',
        'takeoffModel':
            'takeoffSpeed^2 / 2g; speed integrated from the last quiet stance to toe-off; needs ±8 g IMU range',
        'session': session.toJson(),
      }),
    );
    final trials = File('$root/${session.id}_trials.csv');
    String cell(Object? value) =>
        '"${(value ?? '').toString().replaceAll('"', '""')}"';
    await trials.writeAsString(
      [
        'participant,movement_pattern,reference_source,result,captured_at,activity,detected,reference,count_error,absolute_percentage_error,estimated_height_cm,reference_height_cm,height_error_cm',
        ...session.trials.map(
          (t) => [
            t.participant,
            t.pattern,
            t.referenceSource,
            t.resultLabel,
            t.capturedAt?.toIso8601String(),
            t.kind.name,
            t.detected,
            t.reference,
            t.countError,
            t.absolutePercentageError,
            t.estimatedHeightCm,
            t.referenceHeightCm,
            t.heightErrorCm,
          ].map(cell).join(','),
        ),
      ].join('\n'),
    );
    final runs = File('$root/${session.id}_runs.csv');
    await runs.writeAsString(runTimelineCsv(session));
    final raw = File('$root/${session.id}.csv');
    return [
      json.path,
      if (await raw.exists()) raw.path,
      if (session.runs.isNotEmpty) runs.path,
      trials.path,
    ];
  }

  /// One row per 5 s timeline bin of every run, with derived values.
  static String runTimelineCsv(ActivitySession session) {
    final rows = [
      'run_id,run_started_at,end_reason,offset_s,duration_s,steps,running_steps,flight_steps,running_s,cadence_spm,distance_m,pace_s_per_km,flight_ms,contact_ms,gait_steps,missing_s',
    ];
    String n(double? v) => v == null ? '' : v.toStringAsFixed(2);
    for (final run in session.runs) {
      final stats = run.stats;
      for (var i = 0; i < run.bins.length; i++) {
        final b = run.bins[i];
        final point = stats.points[i];
        rows.add(
          [
            run.id,
            run.startedAt.toIso8601String(),
            run.endReason ?? '',
            n(b.offsetSeconds),
            n(b.seconds),
            b.steps,
            b.stepsWhileRunning,
            b.flightSteps,
            n(b.runningSeconds),
            n(point.cadenceSpm),
            n(point.distanceM),
            n(point.paceSecondsPerKm),
            n(b.gaitSteps > 0 ? b.flightSeconds / b.gaitSteps * 1000 : null),
            n(b.gaitSteps > 0 ? b.contactSeconds / b.gaitSteps * 1000 : null),
            b.gaitSteps,
            n(b.missingSeconds),
          ].join(','),
        );
      }
    }
    return rows.join('\n');
  }
}
