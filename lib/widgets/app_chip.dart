import 'package:flutter/material.dart';

import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

enum _Kind { label, choice, filter, action, input }

/// Every chip the app draws (ADR-0158): a word on a thing ([AppChip]), one of a few ([AppChip.choice]), on or off
/// ([AppChip.filter]), a small action ([AppChip.action]) and a filter that can be taken off ([AppChip.input]). Their
/// shape and colours are the theme's; anything one needs beyond them is a parameter here.
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    this.controlKey,
    required this.label,
    this.avatar,
    this.compact = false,
    this.padding,
    this.backgroundColor,
  }) : _kind = _Kind.label,
       selected = false,
       onSelected = null,
       onPressed = null,
       onDeleted = null,
       deleteTooltip = null,
       showCheckmark = null,
       tooltip = null,
       shape = null;

  const AppChip.choice({
    super.key,
    this.controlKey,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.avatar,
    this.compact = false,
    this.showCheckmark,
    this.tooltip,
  }) : _kind = _Kind.choice,
       padding = null,
       backgroundColor = null,
       onPressed = null,
       onDeleted = null,
       deleteTooltip = null,
       shape = null;

  const AppChip.filter({
    super.key,
    this.controlKey,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.avatar,
    this.showCheckmark,
    this.tooltip,
  }) : _kind = _Kind.filter,
       compact = false,
       padding = null,
       backgroundColor = null,
       onPressed = null,
       onDeleted = null,
       deleteTooltip = null,
       shape = null;

  const AppChip.action({
    super.key,
    this.controlKey,
    required this.label,
    required this.onPressed,
    this.avatar,
    this.compact = false,
    this.tooltip,
    this.shape,
  }) : _kind = _Kind.action,
       selected = false,
       onSelected = null,
       onDeleted = null,
       deleteTooltip = null,
       showCheckmark = null,
       padding = null,
       backgroundColor = null;

  const AppChip.input({
    super.key,
    this.controlKey,
    required this.label,
    this.selected = false,
    this.onPressed,
    this.onDeleted,
    this.deleteTooltip,
  }) : _kind = _Kind.input,
       onSelected = null,
       avatar = null,
       compact = false,
       showCheckmark = null,
       tooltip = null,
       shape = null,
       padding = null,
       backgroundColor = null;

  final _Kind _kind;

  /// The key of the chip itself.
  final Key? controlKey;
  final Widget label;
  final Widget? avatar;
  final bool compact, selected;
  final bool? showCheckmark;
  final ValueChanged<bool>? onSelected;
  final VoidCallback? onPressed, onDeleted;
  final String? tooltip, deleteTooltip;
  final OutlinedBorder? shape;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;

  VisualDensity? get _density => compact ? VisualDensity.compact : null;

  @override
  Widget build(BuildContext context) => switch (_kind) {
    _Kind.label => Chip(
      key: controlKey,
      label: label,
      avatar: avatar,
      visualDensity: _density,
      padding: padding,
      backgroundColor: backgroundColor,
    ),
    _Kind.choice => ChoiceChip(
      key: controlKey,
      label: label,
      selected: selected,
      onSelected: onSelected,
      avatar: avatar,
      visualDensity: _density,
      showCheckmark: showCheckmark,
      tooltip: tooltip,
    ),
    _Kind.filter => FilterChip(
      key: controlKey,
      label: label,
      selected: selected,
      onSelected: onSelected,
      avatar: avatar,
      showCheckmark: showCheckmark,
      tooltip: tooltip,
    ),
    _Kind.action => ActionChip(
      key: controlKey,
      label: label,
      onPressed: onPressed,
      avatar: avatar,
      visualDensity: _density,
      tooltip: tooltip,
      shape: shape,
    ),
    _Kind.input => InputChip(
      key: controlKey,
      label: label,
      selected: selected,
      onPressed: onPressed,
      onDeleted: onDeleted,
      deleteIcon: const Icon(Ti.x, size: IconSizes.inline),
      deleteButtonTooltipMessage: deleteTooltip,
    ),
  };
}
