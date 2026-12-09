import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoTextField, CupertinoTextFormFieldRow;
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart';

/// Renders the app's text inputs in the active platform's design system.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.decoration,
    this.autofocus = false,
    this.enabled = true,
    this.keyboardType,
    this.textAlign = TextAlign.start,
    this.onChanged,
    this.onTapOutside,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final bool autofocus;
  final bool enabled;
  final TextInputType? keyboardType;
  final TextAlign textAlign;
  final ValueChanged<String>? onChanged;
  final TapRegionCallback? onTapOutside;

  @override
  Widget build(BuildContext context) {
    if (!_usesCupertino(context)) {
      return TextField(
        controller: controller,
        decoration: decoration,
        autofocus: autofocus,
        enabled: enabled,
        keyboardType: keyboardType,
        textAlign: textAlign,
        onChanged: onChanged,
        onTapOutside: onTapOutside,
      );
    }

    final label = decoration.labelText;
    final suffix = decoration.suffixText;
    final field = CupertinoTextField(
      controller: controller,
      placeholder: decoration.hintText,
      suffix: suffix == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: Text(suffix),
            ),
      autofocus: autofocus,
      enabled: enabled,
      keyboardType: keyboardType,
      textAlign: textAlign,
      onChanged: onChanged,
      onTapOutside: onTapOutside,
    );

    return label == null
        ? field
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              const SizedBox(height: 4),
              Semantics(label: label, child: field),
            ],
          );
  }
}

/// Preserves form validation and submission on both design systems.
class AppTextFormField extends StatelessWidget {
  const AppTextFormField({
    super.key,
    this.controller,
    this.initialValue,
    required this.decoration,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
  });

  final TextEditingController? controller;
  final String? initialValue;
  final InputDecoration decoration;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    if (!_usesCupertino(context)) {
      return TextFormField(
        controller: controller,
        initialValue: initialValue,
        decoration: decoration,
        autofocus: autofocus,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        validator: validator,
        onChanged: onChanged,
        onFieldSubmitted: onFieldSubmitted,
      );
    }

    final label = decoration.labelText;
    final suffix = decoration.suffixText;
    final helper = decoration.helperText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(suffix == null ? label : '$label ($suffix)'),
          const SizedBox(height: 4),
        ],
        Semantics(
          label: label,
          child: CupertinoTextFormFieldRow(
            controller: controller,
            initialValue: initialValue,
            padding: EdgeInsets.zero,
            placeholder: decoration.hintText,
            autofocus: autofocus,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            inputFormatters: inputFormatters,
            validator: validator,
            onChanged: onChanged,
            onFieldSubmitted: onFieldSubmitted,
          ),
        ),
        if (helper != null)
          Text(helper, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Uses the resolved app theme so web keeps the same platform choice as alerts.
bool _usesCupertino(BuildContext context) =>
    switch (Theme.of(context).platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };
