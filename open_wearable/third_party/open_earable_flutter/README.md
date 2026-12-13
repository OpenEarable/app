# open_earable_flutter 2.5.0 (patched)

Copy of [open_earable_flutter 2.5.0](https://pub.dev/packages/open_earable_flutter/versions/2.5.0) (MIT, see `LICENSE`), included via `dependency_overrides` in `open_wearable/pubspec.yaml`.

**One change:** `lib/src/utils/sensor_value_parser/v2_sensor_value_parser.dart` decodes the compact IMU format with the ±8 g accelerometer scale (`8 * 9.80665 / 32768`) instead of ±2 g. Our group's OpenEarables run a firmware with `BMI160_ACCEL_RANGE_8G` since 01.12.2026. Earables with the stock ±2 g firmware report four times too large accelerations with this app; the activity tracker then shows "IMU range mismatch".

Only `lib/`, `assets/`, `pubspec.yaml` and `LICENSE` are copied; upstream tests and the example are left out. Checked: the parser file was byte-identical to the `v2.5.0` tag on GitHub before patching. Test: `open_wearable/test/models/compact_imu_8g_test.dart`.

**Updating:** copy the new version from the pub cache, re-apply the change (search for `PATCHED`), run the test. Drop the override once upstream reads the range from the device.
