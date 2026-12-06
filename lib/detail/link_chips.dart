import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../people/people_service.dart' show PageLink, parseLinks;
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';

/// A provider's own mark, bundled with the app and drawn in the surrounding ink (never its brand colour, never
/// fetched: an address the reader pasted must not make the app phone the site to draw it). [slug] is the mark's
/// name; an empty or unknown one draws the plain "opens elsewhere" glyph.
class LinkMark extends StatelessWidget {
  const LinkMark(this.slug, {super.key});

  final String slug;

  /// The marks that ship in `assets/provider_marks/`.
  static const known = {
    'amazon',
    'fandom',
    'google',
    'igdb',
    'imdb',
    'letterboxd',
    'openlibrary',
    'tmdb',
    'tvdb',
    'wikidata',
    'wikimedia',
    'wikipedia',
  };

  @override
  Widget build(BuildContext context) {
    final ink =
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurfaceVariant;
    if (!known.contains(slug)) {
      return Icon(Ti.externalLink, size: IconSizes.inline, color: ink);
    }
    return SvgPicture.asset(
      'assets/provider_marks/$slug.svg',
      width: IconSizes.inline,
      height: IconSizes.inline,
      colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}

/// A links field as chips: each wears its provider's mark and opens the address outside the app.
class LinkChips extends StatelessWidget {
  const LinkChips(this.text, {super.key});

  /// The stored field: an address per line, an optional ` | name` after it.
  final String text;

  @override
  Widget build(BuildContext context) {
    final links = parseLinks(text);
    if (links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [for (final l in links) _chip(l)],
      ),
    );
  }

  Widget _chip(PageLink l) => ActionChip(
    avatar: LinkMark(l.mark),
    label: Text(l.label),
    tooltip: l.url,
    onPressed: () =>
        launchUrl(Uri.parse(l.url), mode: LaunchMode.externalApplication),
  );
}
