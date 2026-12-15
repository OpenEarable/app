import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';
import 'package:open_wearable/widgets/devices/device_detail/device_detail_page.dart';

/// Presents device details within the window's safe area and outer margins.
Future<void> showDeviceDetailDialog(
  BuildContext context, {
  required Wearable device,
}) {
  return showGeneralDialog<void>(
    context: context,
    pageBuilder: (context, _, __) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: LayoutBuilder(
          builder: (context, constraints) => Center(
            child: SizedBox(
              width: math.min(980, constraints.maxWidth),
              height: math.min(
                MediaQuery.sizeOf(context).height * 0.9,
                constraints.maxHeight,
              ),
              child: DeviceDetailPage(device: device),
            ),
          ),
        ),
      ),
    ),
  );
}
