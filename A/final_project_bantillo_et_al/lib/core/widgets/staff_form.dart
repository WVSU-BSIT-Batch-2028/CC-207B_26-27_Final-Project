// Form controls of the staff Figma design ("ItemEditorModal"), shared by
// the staff forms (item form, record payment, shop settings, checklists):
//
//   * staffFormTheme: white 44 px fields, soft grey border, 8 px corners,
//     maroon border when focused
//   * StaffField: the label ABOVE the control, with a maroon * when required
//   * StaffChoiceGroup: equal-width toggle buttons for 2 to 4 options; the
//     chosen one is pink with a maroon border and a check (not color alone)
//   * StaffSectionHeading: a section title with a short grey line under it
//
// Example:
//   Theme(
//     data: staffFormTheme(Theme.of(context)),
//     child: StaffField(label: 'Item name', required: true,
//                       child: TextFormField(...)),
//   )

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/theme/app_colors.dart';

/// Field border color from the design.
const Color _fieldBorder = Color(0xFFDED7D9);

/// [base] with the design's input look applied.
ThemeData staffFormTheme(ThemeData base) {
  const radius = BorderRadius.all(Radius.circular(8));
  // The outlined border used for every field state, in [color].
  OutlineInputBorder border(Color color, [double width = 0.8]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  return base.copyWith(
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      hintStyle: const TextStyle(color: Color(0x80292126), fontSize: 14),
      border: border(_fieldBorder),
      enabledBorder: border(_fieldBorder),
      focusedBorder: border(AppColors.maroon, 1.5),
      errorBorder: border(AppColors.deepRed),
      focusedErrorBorder: border(AppColors.deepRed, 1.5),
    ),
  );
}

/// A label above [child]; required fields get a maroon *.
class StaffField extends StatelessWidget {
  /// Creates the field.
  const StaffField({
    super.key,
    required this.label,
    required this.child,
    this.required = false,
  });

  /// Text above the control.
  final String label;

  /// The control (text field, dropdown, choice group...).
  final Widget child;

  /// Shows the * after the label.
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            children: [
              if (required)
                const TextSpan(
                  text: ' *',
                  style: TextStyle(color: AppColors.maroon),
                ),
            ],
          ),
          style: const TextStyle(color: AppColors.inkDark, fontSize: 14),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

/// Equal-width toggle buttons; exactly one value is chosen.
class StaffChoiceGroup<T> extends StatelessWidget {
  /// Creates the group.
  const StaffChoiceGroup({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
    this.isEnabled,
  });

  /// The options, in order.
  final List<T> values;

  /// Button text for a value.
  final String Function(T value) labelOf;

  /// The chosen value.
  final T selected;

  /// Called with the tapped value; null disables the group.
  final ValueChanged<T>? onChanged;

  /// Which values can be chosen (all when null).
  final bool Function(T value)? isEnabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _button(values[i])),
        ],
      ],
    );
  }

  /// One option button; [value] is chosen when it equals [selected].
  Widget _button(T value) {
    final chosen = value == selected;
    return Semantics(
      selected: chosen,
      button: true,
      child: OutlinedButton(
        onPressed: onChanged == null || !(isEnabled?.call(value) ?? true)
            ? null
            : () => onChanged!(value),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          backgroundColor: chosen ? const Color(0xFFF4E8EC) : Colors.white,
          foregroundColor: chosen ? AppColors.maroon : AppColors.textOnSoft,
          side: BorderSide(
            color: chosen ? AppColors.maroon : AppColors.outlineSoft,
            width: 0.8,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (chosen) ...[
              const Icon(Icons.check, size: 16),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(labelOf(value), overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}

/// A section title and an optional grey line under it.
class StaffSectionHeading extends StatelessWidget {
  /// Creates the heading.
  const StaffSectionHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  /// Section title.
  final String title;

  /// Grey line under the title.
  final String? subtitle;

  /// Optional text or widget on the right (e.g. "2 / 6 photos").
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(color: AppColors.inkDark, fontSize: 16),
              ),
            ),
            ?trailing,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
          ),
        ],
      ],
    );
  }
}
