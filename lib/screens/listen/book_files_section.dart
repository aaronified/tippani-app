import 'package:flutter/material.dart';

import '../../koreader/open_in_koreader.dart';
import '../../l10n/l10n.dart';
import '../../library/book_files.dart';
import '../../library/cover_cache.dart' show WorkCover;
import '../../listen/listen_scope.dart';
import '../../tools/koreader_service.dart';
import '../../theme/danger.dart';
import '../../theme/icon_sizes.dart';
import '../../theme/tabler.dart';
import '../../widgets/row_card.dart';
import '../admin_widgets.dart' show confirmDialog;
import 'listen_format.dart';

typedef InFlightBookFile = (int workId, String format, BookFileState state);

/// Reads the book files on the phone, and again whenever a download starts, ends or fails, and hands them to [builder].
/// Shared by the Downloads tab and the Downloads screen so a file shows in both (a book file once showed in one only).
class BookFilesBuilder extends StatefulWidget {
  const BookFilesBuilder({super.key, required this.builder});

  final Widget Function(
    BuildContext context,
    List<BookFileEntry> files,
    List<InFlightBookFile> flying,
  )
  builder;

  @override
  State<BookFilesBuilder> createState() => _BookFilesBuilderState();
}

class _BookFilesBuilderState extends State<BookFilesBuilder> {
  List<BookFileEntry> _files = const [];
  BookFiles? _bookFiles;

  Future<void> _read() async {
    final f = _bookFiles;
    if (f == null) return;
    final l = await f.listAll();
    if (mounted) setState(() => _files = l);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final f = ListenScope.of(context)?.bookFiles;
    if (!identical(f, _bookFiles)) {
      _bookFiles?.removeListener(_read);
      _bookFiles = f;
      f?.addListener(_read);
      _read();
    }
  }

  @override
  void dispose() {
    _bookFiles?.removeListener(_read);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    _files,
    _bookFiles?.inFlight ?? const <InFlightBookFile>[],
  );
}

/// The "Book files" heading, the downloads coming or failed, and each file on the phone with its size: open one to read
/// it, delete one with a confirm. Empty when there is nothing to show.
List<Widget> bookFileRows(
  BuildContext context,
  List<BookFileEntry> files,
  List<InFlightBookFile> flying,
) {
  if (files.isEmpty && flying.isEmpty) return const [];
  final scope = ListenScope.of(context);
  final store = scope?.bookFiles;

  Future<void> open(BookFileEntry e) async {
    final opener = KoreaderScope.openerOf(context);
    if (opener != null && opener.supported && koreaderReads(e.format)) {
      await openInKoreader(context, opener, e.path);
    } else {
      await store?.open(e.path);
    }
  }

  Future<void> remove(BookFileEntry e) async {
    final ok = await confirmDialog(
      context,
      title: context.tr('app.listen.delete_download'),
      body: e.work?.title ?? e.format,
      yes: context.tr('app.listen.delete_download'),
      danger: true,
    );
    if (ok) await store?.remove(e.workId, e.format);
  }

  return [
    RowGroupHeading(context.tr('app.listen.book_files')),
    for (final (id, format, st) in flying)
      RowCard(
        child: ListTile(
          leading: const Icon(Ti.book2),
          title: Text('$format · #$id'),
          subtitle: Text(
            st.stage == BookFileStage.failed
                ? (st.error == null || st.error!.isEmpty
                      ? context.tr('app.work.dl_no_ticket', {
                          // a download is only listed where there is a store of them
                          'version': store!.versionNeeded,
                        })
                      : context.tr('app.work.dl_failed_why', {
                          'why': st.error!,
                        }))
                : context.tr('app.listen.dl_progress', {
                    'percent': (st.fraction * 100).round(),
                  }),
          ),
        ),
      ),
    for (final e in files)
      RowCard(
        buttonAtEnd: true,
        child: ListTile(
          key: ValueKey('bookfile-${e.workId}-${e.format}'),
          // the book's own cover, as the audiobooks above have theirs; the plain glyph only while it has none
          leading: SizedBox(
            width: 48,
            height: 72,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: e.work == null
                  ? const Center(child: Icon(Ti.book2))
                  : WorkCover(
                      work: e.work!,
                      width: 48,
                      height: 72,
                      fallback: const Center(child: Icon(Ti.book2)),
                    ),
            ),
          ),
          // said whole: the reader picks what to open by it (ADR-0148)
          title: Text(e.work?.title ?? '#${e.workId}'),
          // the author on its own line, as an audiobook's credit is, then what the file is
          subtitle: Text(
            [
              if ((e.work?.creator ?? '').trim().isNotEmpty)
                e.work!.creator.trim(),
              '${e.format} · ${bytesLabel(e.bytes)}',
            ].join('\n'),
          ),
          onTap: () => open(e),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (koreaderReads(e.format)) OpenInKoreaderIcon(path: e.path),
              IconButton(
                tooltip: context.tr('app.listen.delete_download'),
                icon: Icon(
                  Ti.trash,
                  size: IconSizes.dense,
                  color: dangerColor(context),
                ),
                onPressed: () => remove(e),
              ),
            ],
          ),
        ),
      ),
  ];
}
