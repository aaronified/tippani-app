import 'package:flutter/material.dart';

import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../widgets/large_text.dart';

/// The row of a shelf, a work's or a pile's: its cover, the words beside it, and the chevron that says a tap opens it.
///
/// Where large text would leave the words a narrow column beside the cover (a title broken inside a word, a chip's
/// words on two lines), they go under the cover and take the card's width.
class ShelfRow extends StatelessWidget {
  const ShelfRow({super.key, required this.cover, required this.words});

  /// The cover's column, [coverWidth] wide.
  final Widget cover;

  /// The words, built inside the card: what they read of the text size builds them again, not the card's surface.
  final List<Widget> Function(BuildContext) words;

  static const double coverWidth = 56;

  /// The room between the cover and the words.
  static const double _gap = 16;

  /// The narrowest column the words stand in beside the cover, at normal text; it grows with the text.
  static const double _narrowest = 112;

  @override
  Widget build(BuildContext context) {
    final chevron = Icon(
      Ti.chevronRight,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final column = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: words(context),
        );
        // the chevron grows with the text, as every icon does (ADR-0127)
        final beside =
            box.maxWidth - coverWidth - _gap - scaler.scale(IconSizes.standard);
        if (isLargeText(context) && beside < scaler.scale(_narrowest)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [cover, const Spacer(), chevron]),
              const SizedBox(height: 12),
              column,
            ],
          );
        }
        return Row(
          children: [
            cover,
            const SizedBox(width: _gap),
            Expanded(child: column),
            chevron,
          ],
        );
      },
    );
  }
}
