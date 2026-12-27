/// THE APP'S BOXES: every box for words or numbers, every search that narrows a list, and every dropdown, built here
/// and nowhere else (ADR-0158). A screen says what differs with a parameter; how a box looks is changed in this file.
/// Dates have their own, `date_field.dart`. `test/widgets/one_template_test.dart` fails on a raw one anywhere else.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tabler.dart';
import 'large_text.dart';

enum AppFieldLook {
  /// The outlined well of a form, from the theme.
  form,

  /// Only a line under the words, for a box that stands where its words will be read.
  underline,

  /// No box at all: the words are edited where they stand, and whoever draws it draws the line.
  bare,
}

/// A box for words or numbers. [textCapitalization] is asked for, so that no box forgets to say how it capitalises.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controlKey,
    this.controller,
    this.focusNode,
    required this.textCapitalization,
    this.look = AppFieldLook.form,
    this.label,
    this.hint,
    this.hintMaxLines,
    this.helper,
    this.helperMaxLines,
    this.error,
    this.errorMaxLines,
    this.counter,
    this.prefixIcon,
    this.suffixIcon,
    this.suffixText,
    this.dense = false,
    this.floatingLabel,
    this.contentPadding,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.textDirection,
    this.textAlign = TextAlign.start,
    this.style,
    this.strutStyle,
    this.cursorColor,
    this.scrollPadding = const EdgeInsets.all(20),
    this.autofocus = false,
    this.enabled,
    this.readOnly = false,
    this.autocorrect,
    this.enableSuggestions = true,
    this.obscureText = false,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
  });

  /// The key of the box itself.
  final Key? controlKey;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final TextCapitalization textCapitalization;
  final AppFieldLook look;
  final String? label, hint, helper, error, counter, suffixText;
  final int? hintMaxLines, helperMaxLines, errorMaxLines;
  final Widget? prefixIcon, suffixIcon;
  final bool dense;
  final FloatingLabelBehavior? floatingLabel;
  final EdgeInsetsGeometry? contentPadding;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final TextDirection? textDirection;
  final TextAlign textAlign;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final Color? cursorColor;
  final EdgeInsets scrollPadding;
  final bool autofocus, readOnly, enableSuggestions, obscureText;
  final bool? enabled, autocorrect;
  final int? minLines, maxLines, maxLength;
  final ValueChanged<String>? onChanged, onSubmitted;
  final VoidCallback? onTap;

  InputDecoration _decoration(BuildContext context) {
    if (look == AppFieldLook.bare) {
      // the theme's outlined boxes are for forms: in place the words keep only the line their owner draws
      return InputDecoration.collapsed(hintText: hint).copyWith(
        filled: false,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
      );
    }
    final line = look == AppFieldLook.underline
        ? UnderlineInputBorder(
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.primary,
              width: 2,
            ),
          )
        : null;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintMaxLines: hintMaxLines,
      helperText: helper,
      helperMaxLines: helperMaxLines,
      errorText: error,
      errorMaxLines: errorMaxLines,
      counterText: counter,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      suffixText: suffixText,
      floatingLabelBehavior: floatingLabel,
      contentPadding: contentPadding,
      // in a box of several lines the label rests where the first line will be written, not half way down
      alignLabelWithHint: (minLines ?? 1) > 1 ? true : null,
      isDense: dense || line != null ? true : null,
      filled: line != null ? false : null,
      border: line,
      enabledBorder: line,
      focusedBorder: line,
    );
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: controlKey,
    controller: controller,
    focusNode: focusNode,
    textCapitalization: textCapitalization,
    decoration: _decoration(context),
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    inputFormatters: inputFormatters,
    textDirection: textDirection,
    textAlign: textAlign,
    style: style,
    strutStyle: strutStyle,
    cursorColor: cursorColor,
    scrollPadding: scrollPadding,
    autofocus: autofocus,
    enabled: enabled,
    readOnly: readOnly,
    autocorrect: autocorrect,
    enableSuggestions: enableSuggestions,
    obscureText: obscureText,
    minLines: minLines,
    maxLines: maxLines,
    maxLength: maxLength,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    onTap: onTap,
  );
}

/// The box that narrows a list below it: a magnifier and words saying what is searched. The search pill in a page's bar
/// ([BarSearch]) and the token search of Home and a board ([TokenSearchField]) are other things.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    this.controlKey,
    this.controller,
    required this.hint,
    this.onChanged,
    this.autofocus = false,
    this.dense = false,
  });

  final Key? controlKey;
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  /// In a popup or a sheet, where the box sits close to the list.
  final bool dense;

  @override
  Widget build(BuildContext context) => AppTextField(
    controlKey: controlKey,
    controller: controller,
    textCapitalization: TextCapitalization.none,
    textInputAction: TextInputAction.search,
    autofocus: autofocus,
    dense: dense,
    prefixIcon: const Icon(Ti.search),
    hint: hint,
    hintMaxLines: hintLines(context),
    onChanged: onChanged,
  );
}

/// One of a list, chosen from a menu: in a form with its label, or [inline] at the end of a row.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    this.controlKey,
    this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  }) : inline = false;

  const AppDropdown.inline({
    super.key,
    this.controlKey,
    required this.value,
    required this.items,
    required this.onChanged,
  }) : inline = true,
       label = null;

  final Key? controlKey;
  final String? label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final bool inline;

  @override
  Widget build(BuildContext context) => inline
      ? DropdownButton<T>(
          key: controlKey,
          icon: const Icon(Ti.chevronDown),
          underline: const SizedBox.shrink(),
          value: value,
          items: items,
          onChanged: onChanged,
        )
      : DropdownButtonFormField<T>(
          key: controlKey,
          icon: const Icon(Ti.chevronDown),
          // the words take the box, so the chevron stands at its end and a long choice does not overflow it
          isExpanded: true,
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          items: items,
          onChanged: onChanged,
        );
}
