import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'edge_fade_row.dart';

/// A bar's few tabs, each as wide as its own words and the room left over shared between them, so a long label is not
/// cut while a short one stands in empty space (A-142). The labels keep clear of the bar's round corners. Where even
/// that does not fit (a small phone, large text) the row scrolls, under the sideways fade (ADR-0118).
class SharingTabs extends StatelessWidget implements PreferredSizeWidget {
  const SharingTabs({
    super.key,
    required this.labels,
    required this.controller,
  });

  final List<String> labels;
  final TabController controller;

  /// The room at each end, past the bar's round corners.
  static const double inset = 12;

  /// The least room each side of a label.
  static const double least = 8;

  @override
  Size get preferredSize => const Size.fromHeight(kTextTabBarHeight);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style =
          TabBarTheme.of(context).labelStyle ??
          Theme.of(context).textTheme.titleSmall;
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );
      var words = 0.0;
      for (final label in labels) {
        painter.text = TextSpan(text: label, style: style);
        painter.layout();
        words += painter.width;
      }
      painter.dispose();
      final side = math.max(
        least,
        ((box.maxWidth - 2 * inset - words) / (2 * labels.length))
            .floorToDouble(),
      );
      return EdgeFade(
        child: TabBar(
          controller: controller,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.symmetric(horizontal: inset),
          labelPadding: EdgeInsets.symmetric(horizontal: side),
          tabs: [for (final label in labels) Tab(text: label)],
        ),
      );
    },
  );
}
