// The patched package is vendored in third_party/; its parser is internal.
// ignore_for_file: implementation_imports
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_earable_flutter/src/utils/sensor_scheme_parser/sensor_scheme_reader.dart';
import 'package:open_earable_flutter/src/utils/sensor_value_parser/v2_sensor_value_parser.dart';

/// Checks the vendored open_earable_flutter decodes compact IMU packets with
/// the ±8 g scale of the group's firmware (01.12.2026).
void main() {
  const groups = ['ACCELEROMETER', 'GYROSCOPE', 'MAGNETOMETER'];
  const axes = ['X', 'Y', 'Z'];
  final scheme = SensorScheme(0, '9-Axis IMU', 9, null)
    ..components = [
      for (final group in groups)
        for (final axis in axes) Component(ParseType.float, group, axis, ''),
    ];

  /// One compact sample: six int16 counts, then three float32 magnetometer.
  ByteData packet(List<int> counts) {
    final data = ByteData(34)
      ..setUint8(0, 0)
      ..setUint8(1, 24);
    for (var i = 0; i < 6; i++) {
      data.setInt16(10 + 2 * i, counts[i], Endian.little);
    }
    return data;
  }

  test('accelerometer counts use the ±8 g scale, gyro is unchanged', () {
    final sample = V2SensorValueParser.forFirmware('2.3.0')
        .parse(packet([4096, -16384, 32767, 16384, 0, 0]), [scheme]).single;
    final acc = sample['ACCELEROMETER'] as Map;
    expect(acc['X'], closeTo(9.80665, 1e-5)); // 1 g
    expect(acc['Y'], closeTo(-4 * 9.80665, 1e-4)); // -4 g
    expect(acc['Z'], closeTo(8 * 9.80665, 3e-3)); // full scale
    expect((sample['GYROSCOPE'] as Map)['X'], closeTo(1000, 1e-3));
  });
}
