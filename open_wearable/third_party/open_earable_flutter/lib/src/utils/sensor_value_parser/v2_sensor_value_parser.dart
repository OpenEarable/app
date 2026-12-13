import 'dart:typed_data';

import 'package:open_earable_protocols/open_earable_protocols.dart';
import 'package:pub_semver/pub_semver.dart';

import '../sensor_scheme_parser/sensor_scheme_reader.dart';
import 'sensor_value_parser.dart';

const int _boneAccelSensorId = 0x07;

class V2SensorValueParser extends SensorValueParser {
  /// Defaults to the legacy layout, which all SD/.oe files still use.
  V2SensorValueParser({this.compactPpg = false, this.compactImu = false});

  /// Select once per BLE connection; never infer encoding from packet length.
  factory V2SensorValueParser.forFirmware(String firmwareVersion) {
    final version = Version.parse(firmwareVersion.trim());
    return V2SensorValueParser(
      compactPpg: version.major == 2 && version.minor >= 3,
      compactImu: version.major == 2 && version.minor >= 3,
    );
  }

  final bool compactPpg;
  final bool compactImu;

  @override
  List<Map<String, dynamic>> parse(
    ByteData data,
    List<SensorScheme> sensorSchemes,
  ) {
    int i = 0;

    // Header
    _requireBytes(data, i, 1, 'sensorId');
    final sensorId = data.getUint8(i);
    i += 1;

    // treat one extra byte as reserved/flags for V2 (safe no-op if unused).
    _requireBytes(data, i, 1, 'reserved/flags');
    i += 1;

    final scheme = sensorSchemes.firstWhere(
      (s) => s.sensorId == sensorId,
      orElse: () => throw FormatException('Unknown sensorId: $sensorId'),
    );

    _requireBytes(data, i, 8, 'timestamp');
    final baseTimestamp = _readUint64(data, i);
    i += 8;

    if (compactPpg && sensorId == 4) {
      return _parseCompactPpg(data, scheme, baseTimestamp);
    }
    if (compactImu && sensorId == 0) {
      return _parseCompactImu(data, scheme, baseTimestamp);
    }

    // Precompute size of one component payload for efficiency.
    final compSizes = scheme.components.map((c) => c.type.size()).toList();
    final payloadSizePerSample = compSizes.fold<int>(0, (a, b) => a + b);
    const timestampSize = 8; // size of absolute timestamp
    const offsetSize = 2; // size of relative timestamp offset
    const headerSize = 2;

    if (data.lengthInBytes - headerSize - payloadSizePerSample < 0) {
      throw FormatException(
          'Truncated frame: need at least ${timestampSize + offsetSize} bytes '
          'for first sample, have ${data.lengthInBytes - headerSize}.');
    }
    if ((data.lengthInBytes - headerSize - timestampSize) !=
            payloadSizePerSample &&
        (data.lengthInBytes - headerSize - timestampSize - offsetSize) %
                payloadSizePerSample !=
            0) {
      if (sensorId == _boneAccelSensorId) {
        final fixedBytes = Uint8List(data.lengthInBytes + 2);
        // Bulk-copy existing bytes
        fixedBytes.setRange(
          0,
          data.lengthInBytes,
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        // Get a ByteData view and append the little-endian uint16(1)
        final fixedData = fixedBytes.buffer.asByteData();
        fixedData.setUint16(data.lengthInBytes, 1, Endian.little);

        data = fixedData;
      }
      if ((data.lengthInBytes - headerSize - timestampSize) !=
              payloadSizePerSample &&
          (data.lengthInBytes - headerSize - timestampSize - offsetSize) %
                  payloadSizePerSample !=
              0) {
        throw FormatException(
            'Truncated frame: have ${data.lengthInBytes - headerSize} bytes, '
            'which is not consistent with sample size $payloadSizePerSample, timestamp and offset sizes.');
      }
    }

    int dataCount;
    if (data.lengthInBytes - headerSize - timestampSize ==
        payloadSizePerSample) {
      dataCount = 1;
    } else {
      dataCount =
          (data.lengthInBytes - headerSize - timestampSize - offsetSize) ~/
              payloadSizePerSample;
    }

    if (dataCount < 1) {
      throw FormatException('Invalid data count: $dataCount');
    }

    final int timeDiff = dataCount > 1 ? _getTimeDiff(data) : 0;

    final List<Map<String, dynamic>> results = <Map<String, dynamic>>[];

    // Parse additional samples (if any)
    for (int sampleIdx = 0; sampleIdx < dataCount; sampleIdx++) {
      int timeOffset = sampleIdx * timeDiff;
      final sample = _parseSample(
        data: data,
        startIndex: i,
        scheme: scheme,
        timestamp: baseTimestamp + timeOffset,
        compSizes: compSizes,
      );
      results.add(sample.map);
      i = sample.nextIndex;
    }

    return results;
  }

  List<Map<String, dynamic>> _parseCompactImu(
    ByteData data,
    SensorScheme scheme,
    int timestamp,
  ) {
    final payloadSize = data.lengthInBytes - 10;
    if (data.getUint8(1) != payloadSize ||
        (payloadSize != 24 &&
            (payloadSize < 50 || (payloadSize - 2) % 24 != 0))) {
      throw const FormatException('Invalid compact IMU payload length');
    }
    if (scheme.components.length != 9 ||
        scheme.components.any((c) => c.type != ParseType.float)) {
      throw const FormatException('Compact IMU requires nine float components');
    }
    final count = payloadSize == 24 ? 1 : (payloadSize - 2) ~/ 24;
    final period = count == 1 ? 0 : _getTimeDiff(data);
    if (count > 1 && period == 0) {
      throw const FormatException('Invalid compact IMU sample period');
    }
    final expanded = ByteData(36);
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < count; i++) {
      final sample = ImuCompactSample.fromBytes(
        data.buffer.asUint8List(data.offsetInBytes + 10 + i * 24, 24),
      );
      final raw = [
        sample.accel_x,
        sample.accel_y,
        sample.accel_z,
        sample.gyro_x,
        sample.gyro_y,
        sample.gyro_z,
      ];
      for (var axis = 0; axis < 6; axis++) {
        // Exact firmware float32 scales; round the product back to float32.
        // PATCHED (Earable Fitness Tracking, group 4): the group's firmware
        // runs the accelerometer at ±8 g, so 8 * 9.80665 / 32768 instead of
        // the upstream ±2 g scale 0.0005985504249110818.
        final scale = axis < 3 ? 0.002394201699644327 : 0.06103515625;
        expanded.setFloat32(axis * 4, raw[axis] * scale, Endian.little);
      }
      expanded.setFloat32(24, sample.mag_x, Endian.little);
      expanded.setFloat32(28, sample.mag_y, Endian.little);
      expanded.setFloat32(32, sample.mag_z, Endian.little);
      result.add(
        _parseSample(
          data: expanded,
          startIndex: 0,
          scheme: scheme,
          timestamp: timestamp + i * period,
          compSizes: const [4, 4, 4, 4, 4, 4, 4, 4, 4],
        ).map,
      );
    }
    return result;
  }

  List<Map<String, dynamic>> _parseCompactPpg(
    ByteData data,
    SensorScheme scheme,
    int timestamp,
  ) {
    final payloadSize = data.lengthInBytes - 10;
    if (data.getUint8(1) != payloadSize ||
        (payloadSize != 10 &&
            (payloadSize < 22 || (payloadSize - 2) % 10 != 0))) {
      throw const FormatException('Invalid compact PPG payload length');
    }
    if (scheme.components.length != 4 ||
        scheme.components.any((c) => c.type != ParseType.uint32)) {
      throw const FormatException(
        'Compact PPG requires four uint32 components',
      );
    }
    final count = payloadSize == 10 ? 1 : (payloadSize - 2) ~/ 10;
    final period = count == 1 ? 0 : _getTimeDiff(data);
    if (count > 1 && period == 0) {
      throw const FormatException('Invalid compact PPG sample period');
    }
    final expanded = ByteData(16);
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < count; i++) {
      final sample = PpgCompactSample.fromBytes(
        data.buffer.asUint8List(data.offsetInBytes + 10 + i * 10, 10),
      );
      if (sample.bits_64_79 > 0x0fff) {
        throw const FormatException('Nonzero compact PPG reserved bits');
      }
      expanded.setUint32(0, sample.bits_0_31 & 0x7ffff, Endian.little);
      expanded.setUint32(
        4,
        (sample.bits_0_31 >>> 19) | ((sample.bits_32_63 & 0x3f) << 13),
        Endian.little,
      );
      expanded.setUint32(8, (sample.bits_32_63 >>> 6) & 0x7ffff, Endian.little);
      expanded.setUint32(
        12,
        (sample.bits_32_63 >>> 25) | (sample.bits_64_79 << 7),
        Endian.little,
      );
      result.add(
        _parseSample(
          data: expanded,
          startIndex: 0,
          scheme: scheme,
          timestamp: timestamp + i * period,
          compSizes: const [4, 4, 4, 4],
        ).map,
      );
    }
    return result;
  }
}

/// Helpers

dynamic _readValue(ByteData data, int index, ParseType t) {
  switch (t) {
    case ParseType.int8:
      return data.getInt8(index);
    case ParseType.uint8:
      return data.getUint8(index);
    case ParseType.int16:
      return data.getInt16(index, Endian.little);
    case ParseType.uint16:
      return data.getUint16(index, Endian.little);
    case ParseType.int32:
      return data.getInt32(index, Endian.little);
    case ParseType.uint32:
      return data.getUint32(index, Endian.little);
    case ParseType.float:
      return data.getFloat32(index, Endian.little);
    case ParseType.double:
      return data.getFloat64(index, Endian.little);
  }
}

void _requireBytes(ByteData data, int index, int needed, String ctx) {
  if (index + needed > data.lengthInBytes) {
    throw FormatException('Truncated frame while reading $ctx '
        '(need $needed bytes at $index, len=${data.lengthInBytes}).');
  }
}

class _ParsedSample {
  final Map<String, dynamic> map;
  final int nextIndex;
  _ParsedSample(this.map, this.nextIndex);
}

/// Gets the time difference in milliseconds from the given [data] ByteData.
/// The time diffenrence is stored as a 16-bit unsigned integer at the end of the [data].
int _getTimeDiff(ByteData data) {
  return data.getUint16(data.lengthInBytes - 2, Endian.little);
}

int _readUint64(ByteData data, int index) {
  final low = data.getUint32(index, Endian.little);
  final high = data.getUint32(index + 4, Endian.little);
  return high * 0x100000000 + low;
}

_ParsedSample _parseSample({
  required ByteData data,
  required int startIndex,
  required SensorScheme scheme,
  required int timestamp,
  required List<int> compSizes,
}) {
  int i = startIndex;

  // Prepare output structure
  final out = <String, dynamic>{
    'sensorId': scheme.sensorId,
    'sensorName': scheme.sensorName,
    'timestamp': timestamp,
  };

  // Ensure group maps + units exist
  Map<String, Map<String, dynamic>> groupMapCache = {};
  Map<String, String> ensureUnitsMap(String group) {
    final grp = groupMapCache[group] ??= <String, dynamic>{};
    if (grp['units'] == null) grp['units'] = <String, String>{};
    out[group] ??= grp;
    return (grp['units'] as Map<String, String>);
  }

  // Read components in scheme order
  for (final comp in scheme.components) {
    final parseType = comp.type;
    final sz = parseType.size();
    _requireBytes(data, i, sz, 'component ${comp.componentName}');
    final val = _readValue(data, i, parseType);
    i += sz;

    // install group and component
    out.putIfAbsent(
      comp.groupName,
      () => <String, dynamic>{'units': <String, String>{}},
    );
    (out[comp.groupName] as Map<String, dynamic>)[comp.componentName] = val;

    // units
    final units = ensureUnitsMap(comp.groupName);
    units[comp.componentName] = comp.unitName;
  }

  return _ParsedSample(out, i);
}
