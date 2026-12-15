import 'package:material_ui/material_ui.dart';

/// Shared gutters and spacing for scrollable pages.
class SensorPageSpacing {
  static const double sectionGap = 8;
  static const double gridGap = 10;

  static const EdgeInsets pagePadding = EdgeInsets.all(10);

  /// Adds side and bottom safe insets while leaving the header in charge of the top.
  static EdgeInsets pagePaddingWithBottomInset(BuildContext context) {
    final safeArea = MediaQuery.paddingOf(context);
    return pagePadding.copyWith(
      left: pagePadding.left + safeArea.left,
      right: pagePadding.right + safeArea.right,
      bottom: pagePadding.bottom + safeArea.bottom,
    );
  }

  static const EdgeInsets pageHeaderPadding =
      EdgeInsets.fromLTRB(10, 10, 10, 0);

  static const EdgeInsets pageListPadding =
      EdgeInsets.fromLTRB(10, sectionGap, 10, 10);
}
