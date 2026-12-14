import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/book_files.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../tools/koreader_service.dart';
import 'koreader_opener.dart';

/// The file types KOReader reads, which is a wider list than the app's own reader's. A file of any other kind is not
/// offered to it.
const _koreaderReads = {
  'EPUB',
  'PDF',
  'MOBI',
  'AZW',
  'AZW3',
  'PRC',
  'FB2',
  'CBZ',
  'DJVU',
  'DJV',
  'DOCX',
  'RTF',
  'TXT',
  'HTML',
  'HTM',
  'CHM',
};

bool koreaderReads(String format) =>
    _koreaderReads.contains(format.toUpperCase());

/// Hands the file at [path] to the chosen reader (KOReader or Readest), and when it is not there says so plainly, with a
/// way to get it, instead of failing. Every "Open in" in the app goes through here, so the Downloads row and the book's
/// page answer alike (ADR-0099, ADR-0103).
Future<void> openInKoreader(
  BuildContext context,
  KoreaderOpener opener,
  String path,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final say = context.tr;
  final args = {'reader': opener.reader.value.name};
  final got = await opener.open(path);
  if (got == KoreaderOpen.opened) return;
  final missing = got == KoreaderOpen.notInstalled;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(
          say(
            missing ? 'app.reader.not_installed' : 'app.reader.open_failed',
            args,
          ),
        ),
        action: missing
            ? SnackBarAction(
                label: say('app.reader.get_it', args),
                onPressed: opener.showPage,
              )
            : null,
      ),
    );
}

/// The icon button on a Downloads row. Nothing at all where the phone cannot hand a book to KOReader.
class OpenInKoreaderIcon extends StatelessWidget {
  const OpenInKoreaderIcon({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final opener = KoreaderScope.openerOf(context);
    if (opener == null || !opener.supported) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: opener.reader,
      builder: (context, which, _) => IconButton(
        key: const ValueKey('open-in-koreader'),
        tooltip: context.tr('app.reader.open', {'reader': which.name}),
        icon: const Icon(Ti.externalLink),
        onPressed: () => openInKoreader(context, opener, path),
      ),
    );
  }
}

/// The button on a book's page, drawn only when the phone holds a file KOReader reads. It listens to the book's files, so
/// it appears the moment a download ends and goes when the file is deleted.
class OpenInKoreaderPill extends StatelessWidget {
  const OpenInKoreaderPill({
    super.key,
    required this.workId,
    required this.files,
    required this.formats,
  });

  final int workId;
  final BookFiles? files;

  /// The file types the book lists, in order.
  final List<String> formats;

  @override
  Widget build(BuildContext context) {
    final opener = KoreaderScope.openerOf(context);
    final f = files;
    if (opener == null || !opener.supported || f == null) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: f,
      builder: (context, _) {
        String? path;
        for (final name in formats) {
          final st = f.stateOf(workId, name);
          if (koreaderReads(name) &&
              st.stage == BookFileStage.done &&
              st.path != null) {
            path = st.path;
            break;
          }
        }
        if (path == null) return const SizedBox.shrink();
        final file = path;
        return ValueListenableBuilder(
          valueListenable: opener.reader,
          builder: (context, which, _) => OutlinedButton.icon(
            key: const ValueKey('work-open-in-koreader'),
            onPressed: () => openInKoreader(context, opener, file),
            icon: const Icon(Ti.externalLink, size: IconSizes.inline),
            label: Text(context.tr('app.reader.open', {'reader': which.name})),
          ),
        );
      },
    );
  }
}
