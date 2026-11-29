import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../library/models.dart';
import '../../listen/listen_scope.dart';
import '../../listen/mirror/edition_store.dart';
import '../../listen/player/download_state.dart';
import '../../theme/tabler.dart';
import 'abs_book_screen.dart';

/// One form of a work, as a chip: what it is, and whether it is there without a connection.
class _Format {
  const _Format(this.icon, this.name, this.status, this.offline, {this.onTap});

  final IconData icon;
  final String name;
  final String status;

  /// True when it is on this phone; the chip shows a tick, otherwise a cloud.
  final bool offline;
  final VoidCallback? onTap;
}

/// On a work's page, under its title: every form of the work the reader has, one chip each, each saying in words
/// whether it is available offline. Quotes are always on the phone. An audiobook is offline once downloaded and
/// otherwise streams; pressing it opens the book. A book file or a video on a source says it is on that server. A
/// film, show or game with no video is "Quotes only".
class WorkFormats extends StatelessWidget {
  const WorkFormats({super.key, required this.work, required this.quotes});

  final Work work;
  final int quotes;

  @override
  Widget build(BuildContext context) {
    final scope = ListenScope.of(context);
    final kit = scope?.kit;
    final store = scope?.editions;
    if (store == null) return _chips(context, const [], null);
    return FutureBuilder<List<Edition>>(
      future: store.editionsOf(work.id),
      builder: (context, snap) {
        final editions = snap.data ?? const <Edition>[];
        if (kit == null) return _chips(context, editions, null);
        return ListenableBuilder(
          listenable: Listenable.merge([kit.abs, kit.player]),
          builder: (context, _) => _chips(context, editions, scope),
        );
      },
    );
  }

  Widget _chips(
    BuildContext context,
    List<Edition> editions,
    ListenScope? scope,
  ) {
    final kit = scope?.kit;
    Edition? first(EditionType t) {
      for (final e in editions) {
        if (e.type == t) return e;
      }
      return null;
    }

    final audio = first(EditionType.audio);
    final file = first(EditionType.file);
    final video = first(EditionType.video);
    final formats = <_Format>[];

    if (audio != null && kit != null) {
      final name = context.tr('app.library.form_audiobook');
      if (audio.state == EditionState.missing) {
        formats.add(
          _Format(
            Icons.headphones,
            name,
            context.tr('app.work.fmt_gone'),
            false,
          ),
        );
      } else {
        final d = kit.player.downloadOf(audio.remoteId);
        final String status;
        if (d != null && d.isDone) {
          status = context.tr('app.work.fmt_offline');
        } else if (d != null && d.isActive) {
          status = context.tr('app.work.fmt_downloading', {
            'n': (d.fraction * 100).round(),
          });
        } else if (!kit.abs.signedIn) {
          status = context.tr('app.work.fmt_sign_in');
        } else {
          status = context.tr('app.work.fmt_stream');
        }
        formats.add(
          _Format(
            Icons.headphones,
            name,
            status,
            d != null && d.stage == DownloadStage.done,
            onTap: kit.abs.signedIn
                ? () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          AbsBookScreen(kit: kit, itemId: audio.remoteId),
                    ),
                  )
                : null,
          ),
        );
      }
    }
    if (file != null) {
      formats.add(
        _Format(
          Ti.book2,
          context.tr('app.library.form_file'),
          context.tr('app.work.fmt_on_server'),
          false,
        ),
      );
    }
    if (video != null) {
      formats.add(
        _Format(
          Ti.movie,
          context.tr('app.library.form_video'),
          context.tr('app.work.fmt_on_server'),
          false,
        ),
      );
    }
    // the quotes are kept on this phone, so they are there offline
    final screenOnly = work.kind != WorkKind.book && video == null;
    formats.add(
      _Format(
        Ti.quote,
        screenOnly
            ? (quotes > 0
                  ? context.tr('app.library.form_quotes_only_n', {'n': quotes})
                  : context.tr('app.library.form_quotes_only'))
            : (quotes > 0
                  ? context.tr('app.library.form_quotes_n', {'n': quotes})
                  : context.tr('app.library.form_no_quotes')),
        context.tr('app.work.fmt_offline'),
        true,
      ),
    );

    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final f in formats)
          ActionChip(
            visualDensity: VisualDensity.compact,
            onPressed: f.onTap,
            avatar: Icon(f.icon, size: 18),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(f.name),
                const SizedBox(width: 8),
                Icon(
                  f.offline ? Icons.download_done : Icons.cloud_outlined,
                  size: 14,
                  color: f.offline ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 3),
                Text(
                  f.status,
                  style: text.labelSmall?.copyWith(
                    color: f.offline ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
