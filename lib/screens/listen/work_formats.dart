import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/floating_button.dart';

import '../../l10n/l10n.dart';
import '../../library/book_files.dart';
import '../../library/work_rating.dart' show FileFormat;
import '../../library/models.dart';
import '../../listen/listen_kit.dart';
import '../../listen/listen_scope.dart';
import '../../listen/mirror/edition_store.dart';
import '../../listen/player/download_state.dart';
import '../../theme/elevation.dart';
import '../../theme/tabler.dart';
import 'abs_book_screen.dart';
import 'play_item.dart';
import '../../theme/icon_sizes.dart';
import '../../koreader/open_in_koreader.dart';
import '../../tools/koreader_service.dart';
import '../../api/server_standing.dart';

/// A downloaded file opens in KOReader when it reads the format and the phone has it (ADR-0100), and in whatever else is on
/// the phone when not.
void _openFile(
  BuildContext context,
  Work work,
  String format,
  String path,
  BookFiles files,
) {
  final opener = KoreaderScope.openerOf(context);
  if (opener != null && opener.supported && koreaderReads(format)) {
    openInKoreader(context, opener, path);
  } else {
    files.open(path);
  }
}

/// One form of a work as a tile: what it is, whether it is on this phone, and how many (for the quotes).
class _Format {
  const _Format(
    this.icon,
    this.name,
    this.status,
    this.offline, {
    this.count = 0,
    this.busy = false,
    this.failed = false,
    this.onTap,
    this.label,
  });

  final IconData icon;

  /// Words drawn in place of the icon: a file type's name (EPUB, PDF).
  final String? label;

  /// What the tile says when it is pressed and held: "Audiobook", "Quotes only".
  final String name;
  final String status;

  /// True when it is on this phone (a tick in the corner); otherwise a cloud.
  final bool offline;

  /// A number shown beside the icon; 0 shows none.
  final int count;

  /// True while it is being downloaded.
  final bool busy;

  /// The last download of this file failed: the badge says so, and a press tries again.
  final bool failed;
  final VoidCallback? onTap;
}

/// What the work has, read from the editions and the downloads, in the order the tiles go.
List<_Format> _formatsOf(
  BuildContext context,
  Work work,
  int quotes,
  List<Edition> editions,
  ListenKit? kit,
  BookFiles? files,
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
          // the cached answer can be stale (read before the capabilities arrived, or a failed first
          // read), so a press asks again before sending the reader away to settings
          onTap: kit.abs.available
              ? () => _openBook(context, kit, audio)
              : () async {
                  final scope = ListenScope.of(context);
                  await kit.abs.gatewayChanged();
                  if (!context.mounted) return;
                  if (kit.abs.available) {
                    _openBook(context, kit, audio);
                  } else if (scope?.openAbsSettings != null) {
                    scope!.openAbsSettings!(context);
                  }
                },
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
  // The book's own files (Grimmory's), one tile for each type, that the server names: a tile is how a file is
  // downloaded, and once it is on the phone how it is opened (ADR-0968). Without the server's route it is a pill only.
  final seen = <String>{};
  for (final f in work.details.formats ?? const <FileFormat>[]) {
    if (f.isAudio || !seen.add(f.name)) continue;
    final sid = work.serverId;
    final st = files?.stateOf(work.id, f.name) ?? BookFileState.none;
    final ready = files != null && sid != null;
    final status = switch (st.stage) {
      BookFileStage.done => context.tr('app.work.fmt_offline'),
      BookFileStage.downloading => context.tr('app.work.fmt_downloading', {
        'n': (st.fraction * 100).round(),
      }),
      BookFileStage.failed => context.tr('app.work.fmt_failed'),
      BookFileStage.none =>
        ready
            ? context.tr('app.work.fmt_download')
            : context.tr('app.work.fmt_on_server'),
    };
    out.add(
      _Format(
        Ti.book,
        f.name,
        status,
        st.stage == BookFileStage.done,
        label: f.name,
        busy: st.stage == BookFileStage.downloading,
        failed: st.stage == BookFileStage.failed,
        onTap: !ready || st.stage == BookFileStage.downloading
            ? null
            : st.stage == BookFileStage.done
            ? () => _openFile(context, work, f.name, st.path!, files)
            : () => files.download(
                workId: work.id,
                serverId: sid,
                format: f.name,
              ),
      ),
    );
  }
  // the quotes are kept on this phone, so they are there offline. None yet is no tile: a quote mark with a tick and no
  // number said "on this phone" about nothing, beside the page's own Add a quote (F-055).
  if (quotes == 0) return out;
  final quotesOnly = work.kind != WorkKind.book && video == null;
  out.add(
    _Format(
      Ti.quote,
      quotesOnly
          ? context.tr('app.library.form_quotes_only_n', {'n': quotes})
          : context.tr('app.library.form_quotes_n', {'n': quotes}),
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
    final files = scope?.bookFiles;
    Widget withFiles(List<Edition> editions) {
      final listen = [
        if (kit != null) ...[kit.abs, kit.player],
        ?files,
      ];
      if (listen.isEmpty) return builder(context, editions, kit);
      return ListenableBuilder(
        listenable: Listenable.merge(listen),
        builder: (context, _) => builder(context, editions, kit),
      );
    }

    if (store == null) return withFiles(const []);
    return FutureBuilder<List<Edition>>(
      future: store.editionsOf(work.id),
      builder: (context, snap) => withFiles(snap.data ?? const <Edition>[]),
    );
  }
}

/// On a work's page, beside the shelf button: every form of the work the reader has, one small tile each, icon
/// only. The corner says where it is: a tick when it is on this phone, a cloud when it needs the server. Pressing
/// and holding a tile says its name and state in words. Quotes are always on the phone, and drawn once there is one.
/// An audiobook tile opens the book.
class WorkFormats extends StatefulWidget {
  const WorkFormats({super.key, required this.work, required this.quotes});

  final Work work;
  final int quotes;

  @override
  State<WorkFormats> createState() => _WorkFormatsState();
}

class _WorkFormatsState extends State<WorkFormats> {
  Work get work => widget.work;
  int get quotes => widget.quotes;
  StreamSubscription<BookFileEvent>? _events;
  BookFiles? _watching;

  /// Says in words how a download ended: a file that came is announced, and one that did not says why, with a way to try again.
  void _ended(BookFileEvent e) {
    if (e.workId != work.id || !mounted) return;
    final m = ScaffoldMessenger.maybeOf(context);
    final files = _watching;
    final sid = work.serverId;
    if (m == null || files == null) return;
    m.hideCurrentSnackBar();
    if (e.stage == BookFileStage.done) {
      m.showSnackBar(
        SnackBar(
          content: Text(context.tr('app.work.dl_saved', {'format': e.format})),
        ),
      );
      return;
    }
    final why = e.error == null || e.error!.isEmpty
        ? context.tr('app.work.dl_no_ticket', {
            'version': ServerFeature.grimmoryFiles.since,
          })
        : context.tr('app.work.dl_failed_why', {'why': _plain(e.error!)});
    m.showSnackBar(
      SnackBar(
        content: Text(why),
        duration: const Duration(seconds: 8),
        action: sid == null
            ? null
            : SnackBarAction(
                label: context.tr('app.work.dl_retry'),
                onPressed: () => files.download(
                  workId: work.id,
                  serverId: sid,
                  format: e.format,
                ),
              ),
      ),
    );
  }

  /// An exception's own words with the type's name taken off ("Exception: x" is "x").
  static String _plain(String e) =>
      e.replaceFirst(RegExp(r'^[A-Za-z]*(Exception|Error):\s*'), '');

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final f = ListenScope.of(context)?.bookFiles;
    if (!identical(f, _watching)) {
      _events?.cancel();
      _watching = f;
      _events = f?.events.listen(_ended);
    }
    // which of the book's files are already on the phone
    ListenScope.of(context)?.bookFiles?.refresh(work.id, [
      for (final f in work.details.formats ?? const <FileFormat>[])
        if (!f.isAudio) f.name,
    ]);
  }

  @override
  Widget build(BuildContext context) => _WithEditions(
    work: work,
    builder: (context, editions, kit) {
      final formats = _formatsOf(
        context,
        work,
        quotes,
        editions,
        kit,
        ListenScope.of(context)?.bookFiles,
      );
      // the badge stands centred on its tile's corner, so half of it is clear of the tile: the gap between tiles,
      // and after the last one, holds that half
      final half = _badgeSize(context) / 2;
      return Padding(
        padding: EdgeInsetsDirectional.only(end: formats.isEmpty ? 0 : half),
        child: Wrap(
          spacing: half + 2,
          runSpacing: half + 2,
          children: [for (final f in formats) _Tile(f)],
        ),
      );
    },
  );
}

/// The corner badge's width: its glyph, which grows with the reader's text (ADR-0127), and the ring round it.
double _badgeSize(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(IconSizes.inline) + 6;

class _Tile extends StatelessWidget {
  const _Tile(this.f);

  final _Format f;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final badge = f.busy
        ? Ti.download
        : f.failed
        ? Ti.alertTriangle
        : f.offline
        ? Ti.check
        : Ti.cloud;
    final side = _badgeSize(context);
    return Tooltip(
      message: '${f.name} · ${f.status}',
      // a tile with nothing to do says what it and its corner mean on a tap; one that acts keeps that to a long press
      triggerMode: f.onTap == null ? TooltipTriggerMode.tap : null,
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
                // as tall as its words or glyph at the reader's text size
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: scheme.outlineVariant),
                  boxShadow: Elevation.boxShadowsOf(context),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (f.label != null)
                      Text(
                        f.label!,
                        style: Theme.of(context).textTheme.labelLarge,
                      )
                    else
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
                right: -side / 2,
                bottom: -side / 2,
                child: Container(
                  width: side,
                  height: side,
                  decoration: BoxDecoration(
                    color: f.failed
                        ? scheme.error
                        : f.offline
                        ? scheme.tertiary
                        : scheme.outline,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                  child: Icon(
                    badge,
                    size: IconSizes.inline,
                    color: f.failed
                        ? scheme.onError
                        : f.offline
                        ? scheme.onTertiary
                        : scheme.surface,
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
          return FloatingButton.worded(
            key: const ValueKey('work-play'),
            heroTag: 'work-play',
            onPressed: () => playItem(context, kit, e.remoteId),
            icon: const Icon(Ti.headphones),
            words: Text(context.tr('app.listen.edition_listen')),
          );
        }
      }
      return const SizedBox.shrink();
    },
  );
}
