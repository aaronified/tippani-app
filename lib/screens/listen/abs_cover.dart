import 'dart:io';

import 'package:flutter/material.dart';

import '../../theme/icon_sizes.dart';
import '../../theme/tabler.dart';

/// A cover image from [url]: a file on the phone (a downloaded or kept poster) is read from disk, because the
/// network loader cannot open a `file:` address; anything else is fetched.
Widget coverImage(
  String url, {
  BoxFit fit = BoxFit.cover,
  int? cacheWidth,
  ImageErrorWidgetBuilder? errorBuilder,
  ImageLoadingBuilder? loadingBuilder,
}) {
  final uri = Uri.tryParse(url);
  if (uri != null && uri.scheme == 'file') {
    return Image.file(
      File(uri.toFilePath()),
      fit: fit,
      cacheWidth: cacheWidth,
      errorBuilder: errorBuilder,
    );
  }
  return Image.network(
    url,
    fit: fit,
    cacheWidth: cacheWidth,
    errorBuilder: errorBuilder,
    loadingBuilder: loadingBuilder,
  );
}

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
      child: Icon(
        Ti.book2,
        // the big cover is placeholder art; a small one is a list icon, on the scale
        size: size >= 120 ? size / 2.5 : IconSizes.standard,
        color: scheme.onSurfaceVariant,
      ),
    );
    return ClipRRect(
      borderRadius: r,
      child: SizedBox.square(
        dimension: size,
        child: uri == null
            ? placeholder
            : coverImage(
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
