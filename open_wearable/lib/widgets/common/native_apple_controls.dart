import 'package:cupertino_native_better/cupertino_native_better.dart'
    show PlatformVersion;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

/// Checks that the requested design system and the native host agree.
bool supportsNativeAppleControls(BuildContext context) {
  final platform = Theme.of(context).platform;
  return !kIsWeb &&
      PlatformVersion.shouldUseNativeControls &&
      ((platform == TargetPlatform.iOS && PlatformVersion.isIOS) ||
          (platform == TargetPlatform.macOS && PlatformVersion.isMacOS));
}
