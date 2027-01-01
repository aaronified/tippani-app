import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../people/people_service.dart' show PageLink, parseLinks;
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../text/soft_breaks.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/app_chip.dart';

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
      child: ChipWrap(children: [for (final l in links) _chip(l)]),
    );
  }

  Widget _chip(PageLink l) => AppChip.action(
    avatar: LinkMark(l.mark),
    label: BreakableText(l.label),
    tooltip: l.url,
    onPressed: () =>
        launchUrl(Uri.parse(l.url), mode: LaunchMode.externalApplication),
  );
}

/// The pages a work's own record can address: the ids it is pinned to, written as the address each site keeps the
/// title at. The web offers the same list to add by hand; here they are shown, so a work fetched from TMDB or TheTVDB
/// has its page one press away without anyone pasting it. IGDB is absent because its address wants a slug the record
/// does not keep.
List<String> derivedWorkLinks(Map<String, Object?>? r) {
  if (r == null) return const [];
  String t(String k) => '${r[k] ?? ''}'.trim();
  String n(String k) {
    final v = t(k);
    return v == '0' ? '' : v;
  }

  final show = t('media_type') == 'show';
  final ol = t('openlibrary_id');
  final isbn = t('isbn').replaceAll(RegExp(r'[^0-9Xx]'), '');
  return [
    if (t('imdb_id').isNotEmpty) 'https://www.imdb.com/title/${t('imdb_id')}/',
    if (n('tmdb_id').isNotEmpty)
      'https://www.themoviedb.org/${show ? 'tv' : 'movie'}/${n('tmdb_id')}',
    if (n('tvdb_id').isNotEmpty)
      'https://thetvdb.com/dereferrer/${show ? 'series' : 'movie'}/${n('tvdb_id')}',
    if (t('fandom_wiki').isNotEmpty) 'https://${t('fandom_wiki')}.fandom.com',
    if (ol.isNotEmpty)
      ol.startsWith('/')
          ? 'https://openlibrary.org$ol'
          : 'https://openlibrary.org/works/$ol'
    else if (isbn.isNotEmpty)
      'https://openlibrary.org/isbn/$isbn',
    if (t('google_id').isNotEmpty)
      'https://books.google.com/books?id=${Uri.encodeComponent(t('google_id'))}',
  ];
}
