import 'package:material_ui/material_ui.dart';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:open_earable_flutter/open_earable_flutter.dart';

class RgbControlView extends StatefulWidget {
  final RgbLed rgbLed;
  final Color initialColor;

  const RgbControlView({
    super.key,
    required this.rgbLed,
    this.initialColor = Colors.black,
  });

  @override
  State<RgbControlView> createState() => _RgbControlViewState();
}

class _RgbControlViewState extends State<RgbControlView> {
  late Color _currentColor = widget.initialColor;

  @override
  void didUpdateWidget(covariant RgbControlView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialColor != widget.initialColor) {
      _currentColor = widget.initialColor;
    }
  }

  void _showColorPickerDialog() {
    showAdaptiveDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return AlertDialog.adaptive(
          title: Text('Pick a color for the RGB LED'),
          content: SingleChildScrollView(
            // The picker contains Material input and ink widgets.
            child: Material(
              type: MaterialType.transparency,
              child: ColorPicker(
                color: _currentColor,
                onColorChanged: (color) {
                  setState(() {
                    _currentColor = color;
                  });
                },
                pickersEnabled: const {
                  ColorPickerType.primary: false,
                  ColorPickerType.accent: false,
                  ColorPickerType.wheel: true,
                },
                showColorCode: true,
                colorCodeHasColor: true,
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: Text('Done'),
              onPressed: () {
                widget.rgbLed.writeLedColor(
                  r: (255 * _currentColor.r).round(),
                  g: (255 * _currentColor.g).round(),
                  b: (255 * _currentColor.b).round(),
                );
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return OutlinedButton.icon(
      onPressed: _showColorPickerDialog,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.65),
        ),
        foregroundColor: colorScheme.onSurface,
      ),
      icon: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: _currentColor,
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.black.withValues(alpha: 0.18),
          ),
        ),
      ),
      label: Text(
        'Color',
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
