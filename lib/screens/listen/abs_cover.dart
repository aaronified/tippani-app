import 'package:flutter/material.dart';

import '../../theme/tabler.dart';

/// A book's cover from its address, or a plain tile with a book on it while there is none or it will not load.
/// ABS serves covers with no credential, so the image needs no header.
class AbsCover extends StatelessWidget {
  const AbsCover({super.key, required this.uri, this.size = 56, this.radius});

  final Uri? uri;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = BorderRadius.circular(radius ?? size / 12);
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(Ti.book2, size: size / 2.5, color: scheme.onSurfaceVariant),
    );
    return ClipRRect(
      borderRadius: r,
      child: SizedBox.square(
        dimension: size,
        child: uri == null
            ? placeholder
            : Image.network(
                uri.toString(),
                fit: BoxFit.cover,
                cacheWidth: (size * 3).round(),
                errorBuilder: (_, _, _) => placeholder,
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : placeholder,
              ),
      ),
    );
  }
}
