import 'package:material_ui/material_ui.dart';

/// Shared spacing scale for the Sensors page tabs.
class SensorPageSpacing {
  static const double sectionGap = 8;
  static const double gridGap = 10;

  static const EdgeInsets pagePadding = EdgeInsets.all(10);
  static EdgeInsets pagePaddingWithBottomInset(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return EdgeInsets.fromLTRB(10, 10, 10, 10 + bottomInset);
  }

  static const EdgeInsets pageHeaderPadding =
      EdgeInsets.fromLTRB(10, 10, 10, 0);

  static const EdgeInsets pageListPadding =
      EdgeInsets.fromLTRB(10, sectionGap, 10, 10);
}
