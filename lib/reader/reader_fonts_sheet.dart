import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import 'font_library.dart';
import 'reader_controller.dart';
import 'reader_style.dart';

/// The typefaces a book can be read in, each name printed in its own face: the book's own (named, when the page has said
/// which it is), three the phone has everywhere, the three that come with the app, and the reader's own, which are the same
/// on the server and on every phone.
class ReaderFontSheet extends StatefulWidget {
  const ReaderFontSheet({super.key, required this.c, this.onManage});

  final ReaderController c;

  /// Opens where fonts are added and removed.
  final VoidCallback? onManage;

  @override
  State<ReaderFontSheet> createState() => _ReaderFontSheetState();
}

class _ReaderFontSheetState extends State<ReaderFontSheet> {
  @override
  void initState() {
    super.initState();
    FontLibrary.instance.addListener(_changed);
    FontLibrary.instance.refresh();
  }

  @override
  void dispose() {
    FontLibrary.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _pick(String key) {
    widget.c.setStyle(
      widget.c.style.copyWith(font: key, overrideFont: key != 'book'),
    );
    setState(() {});
  }

  Widget _row(String key, String name, {String? face, String? note}) {
    final on = widget.c.style.font == key;
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey('font-$key'),
      title: Text(name, style: TextStyle(fontFamily: face, fontSize: 18)),
      subtitle: note == null ? null : Text(note),
      trailing: on ? Icon(Ti.check, color: scheme.primary) : null,
      onTap: () => _pick(key),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final book = widget.c.bookFont;
    final mine = FontLibrary.instance.families;
    return ListView(
      children: [
        _row(
          'book',
          book.isEmpty
              ? context.tr('app.reader.font_book')
              : "${context.tr('app.reader.font_book')} · $book",
        ),
        _row('serif', context.tr('app.reader.font_serif'), face: 'serif'),
        _row('sans', context.tr('app.reader.font_sans'), face: 'sans-serif'),
        _row('mono', context.tr('app.reader.font_mono'), face: 'monospace'),
        _heading(context.tr('app.reader.fonts_built_in')),
        for (final e in readerBuiltInFonts.entries)
          _row(e.key, e.value, face: e.value),
        _heading(context.tr('app.reader.fonts_yours')),
        if (mine.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              context.tr('app.reader.fonts_none'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        for (final f in mine) _row(userFontKey(f), f, face: 'user:$f'),
        if (widget.onManage != null)
          ListTile(
            key: const ValueKey('manage-fonts'),
            leading: const Icon(Ti.settings),
            title: Text(context.tr('app.reader.fonts_manage')),
            onTap: widget.onManage,
          ),
      ],
    );
  }
}
