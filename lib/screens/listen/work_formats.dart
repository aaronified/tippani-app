import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../library/models.dart';
import '../../listen/listen_kit.dart';
import '../../listen/listen_scope.dart';
import '../../listen/mirror/edition_store.dart';
import '../../listen/player/download_state.dart';
import '../../theme/tabler.dart';
import 'abs_book_screen.dart';
import '../../theme/icon_sizes.dart';

/// One form of a work as a tile: what it is, whether it is on this phone, and how many (for the quotes).
class _Format {
  const _Format(
    this.icon,
    this.name,
    this.status,
    this.offline, {
    this.count = 0,
    this.busy = false,
    this.onTap,
  });

  final IconData icon;

  /// What the tile says when it is pressed and held: "Audiobook", "Quotes only".
  final String name;
  final String status;

  /// True when it is on this phone (a tick in the corner); otherwise a cloud.
  final bool offline;

  /// A number shown beside the icon; 0 shows none.
  final int count;

  /// True while it is being downloaded.
  final bool busy;
  final VoidCallback? onTap;
}

/// What the work has, read from the editions and the downloads, in the order the tiles go.
List<_Format> _formatsOf(
  BuildContext context,
  Work work,
  int quotes,
  List<Edition> editions,
  ListenKit? kit,
) {
  Edition? first(EditionType t) {
    for (final e in editions) {
      if (e.type == t) return e;
    }
    return null;
  }

  final audio = first(EditionType.audio);
  final file = first(EditionType.file);
  final video = first(EditionType.video);
  final out = <_Format>[];

  if (audio != null && kit != null) {
    final name = context.tr('app.library.form_audiobook');
    if (audio.state == EditionState.missing) {
      out.add(
        _Format(Ti.headphones, name, context.tr('app.work.fmt_gone'), false),
      );
    } else {
      final d = kit.player.downloadOf(audio.remoteId);
      final done = d != null && d.isDone;
      final active = d != null && d.isActive;
      final status = done
          ? context.tr('app.work.fmt_offline')
          : active
          ? context.tr('app.work.fmt_downloading', {
              'n': (d.fraction * 100).round(),
            })
          : !kit.abs.available
          ? context.tr('app.work.fmt_sign_in')
          : context.tr('app.work.fmt_stream');
      out.add(
        _Format(
          Ti.headphones,
          name,
          status,
          d != null && d.stage == DownloadStage.done,
          busy: active,
          // not available through the server or a direct sign-in: the tile leads to where it is connected
          onTap: kit.abs.available
              ? () => _openBook(context, kit, audio)
              : ListenScope.of(context)?.openAbsSettings == null
              ? null
              : () => ListenScope.of(context)!.openAbsSettings!(context),
        ),
      );
    }
  }
  if (file != null) {
    out.add(
      _Format(
        Ti.book,
        context.tr('app.library.form_file'),
        context.tr('app.work.fmt_on_server'),
        false,
      ),
    );
  }
  if (video != null) {
    out.add(
      _Format(
        Ti.movie,
        context.tr('app.library.form_video'),
        context.tr('app.work.fmt_on_server'),
        false,
      ),
    );
  }
  // the quotes are kept on this phone, so they are there offline
  final quotesOnly = work.kind != WorkKind.book && video == null;
  out.add(
    _Format(
      Ti.quote,
      quotesOnly
          ? (quotes > 0
                ? context.tr('app.library.form_quotes_only_n', {'n': quotes})
                : context.tr('app.library.form_quotes_only'))
          : (quotes > 0
                ? context.tr('app.library.form_quotes_n', {'n': quotes})
                : context.tr('app.library.form_no_quotes')),
      context.tr('app.work.fmt_offline'),
      true,
      count: quotes,
    ),
  );
  return out;
}

void _openBook(BuildContext context, ListenKit kit, Edition audio) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AbsBookScreen(kit: kit, itemId: audio.remoteId),
      ),
    );

/// Builds [builder] with the work's editions and, where listening is set up, the kit; rebuilt as downloads and
/// the sign-in change.
class _WithEditions extends StatelessWidget {
  const _WithEditions({required this.work, required this.builder});

  final Work work;
  final Widget Function(
    BuildContext context,
    List<Edition> editions,
    ListenKit? kit,
  )
  builder;

  @override
  Widget build(BuildContext context) {
    final scope = ListenScope.of(context);
    final kit = scope?.kit;
    final store = scope?.editions;
    if (store == null) return builder(context, const [], null);
    return FutureBuilder<List<Edition>>(
      future: store.editionsOf(work.id),
      builder: (context, snap) {
        final editions = snap.data ?? const <Edition>[];
        if (kit == null) return builder(context, editions, null);
        return ListenableBuilder(
          listenable: Listenable.merge([kit.abs, kit.player]),
          builder: (context, _) => builder(context, editions, kit),
        );
      },
    );
  }
}

/// On a work's page, beside the shelf button: every form of the work the reader has, one small tile each, icon
/// only. The corner says where it is: a tick when it is on this phone, a cloud when it needs the server. Pressing
/// and holding a tile says its name and state in words. Quotes are always on the phone. An audiobook tile opens
/// the book.
class WorkFormats extends StatelessWidget {
  const WorkFormats({super.key, required this.work, required this.quotes});

  final Work work;
  final int quotes;

  @override
  Widget build(BuildContext context) => _WithEditions(
    work: work,
    builder: (context, editions, kit) {
      final formats = _formatsOf(context, work, quotes, editions, kit);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < formats.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            _Tile(formats[i]),
          ],
        ],
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.f);

  final _Format f;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final badge = f.busy
        ? Ti.download
        : f.offline
        ? Ti.check
        : Ti.cloud;
    return Tooltip(
      message: '${f.name} · ${f.status}',
      child: Semantics(
        button: f.onTap != null,
        label: '${f.name}, ${f.status}',
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: f.onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 36),
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      f.icon,
                      size: IconSizes.dense,
                      color: scheme.onSurface,
                    ),
                    if (f.count > 0) ...[
                      const SizedBox(width: 5),
                      Text(
                        '${f.count}',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                right: -8,
                bottom: -8,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: f.offline ? scheme.tertiary : scheme.outline,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                  child: Icon(
                    badge,
                    size: IconSizes.inline,
                    color: f.offline ? scheme.onTertiary : scheme.surface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The floating button above Add a quote that plays the work in the form it is held in: Listen for an audiobook.
/// Watch (Jellyfin), Read (Grimmory) and Play (a game) come with those sources. Nothing for a work with no form to
/// play, or while Audiobookshelf is not available (neither the server route nor a direct sign-in).
class WorkPlayButton extends StatelessWidget {
  const WorkPlayButton({super.key, required this.work});

  final Work work;

  @override
  Widget build(BuildContext context) => _WithEditions(
    work: work,
    builder: (context, editions, kit) {
      if (kit == null || !kit.abs.available) return const SizedBox.shrink();
      for (final e in editions) {
        if (e.type == EditionType.audio && e.state != EditionState.missing) {
          return FloatingActionButton.extended(
            key: const ValueKey('work-play'),
            heroTag: 'work-play',
            onPressed: () => _openBook(context, kit, e),
            icon: const Icon(Ti.headphones),
            label: Text(context.tr('app.listen.edition_listen')),
          );
        }
      }
      return const SizedBox.shrink();
    },
  );
}
