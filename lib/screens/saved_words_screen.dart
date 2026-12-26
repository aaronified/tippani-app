import 'package:flutter/material.dart';

import '../dictionary/saved_words.dart';
import '../l10n/l10n.dart';
import '../text/language_names.dart';
import '../theme/tabler.dart';
import 'admin_widgets.dart' show confirmDialog;
import 'prefs_widgets.dart';
import '../widgets/app_field.dart';

/// The words the reader kept, by language, newest first: the word, its first meaning, a note of their own and the book it
/// came from. The meaning is stored with the word, so the list reads with no network and no dictionary (Tippani ADR-0094).
class SavedWordsScreen extends StatefulWidget {
  const SavedWordsScreen({super.key, this.saved, this.onOpen});

  final SavedWords? saved;

  /// Opens the full entry for a word.
  final void Function(SavedWord w)? onOpen;

  @override
  State<SavedWordsScreen> createState() => _SavedWordsScreenState();
}

class _SavedWordsScreenState extends State<SavedWordsScreen> {
  SavedWords get saved => widget.saved ?? SavedWords.instance!;

  @override
  void initState() {
    super.initState();
    saved.addListener(_changed);
    saved.load().then((_) => saved.sync());
  }

  @override
  void dispose() {
    saved.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _note(SavedWord w) async {
    final c = TextEditingController(text: w.note);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(w.word),
        content: AppTextField(
          controlKey: const ValueKey('word-note'),
          controller: c,
          autofocus: true,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          hint: ctx.tr('app.saved_words.note'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tr('app.reader.cancel')),
          ),
          FilledButton(
            key: const ValueKey('word-note-save'),
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(ctx.tr('app.reader.save')),
          ),
        ],
      ),
    );
    if (v != null && v != w.note) await saved.setNote(w, v);
  }

  Future<void> _remove(SavedWord w) async {
    final ok = await confirmDialog(
      context,
      title: context.tr('app.saved_words.remove_title', {'word': w.word}),
      body: context.tr('app.saved_words.remove_body'),
      yes: context.tr('app.saved_words.remove'),
      danger: true,
    );
    if (ok) await saved.remove(w);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final byLang = <String, List<SavedWord>>{};
    for (final w in saved.words) {
      // a word in another script than its stated language's is listed with its own (পথ is not an English word)
      byLang.putIfAbsent(wordLanguage(w.word, w.language), () => []).add(w);
    }
    return PrefPage(
      title: context.tr('app.saved_words.title'),
      children: [
        if (saved.words.isEmpty)
          PrefGroup(
            title: '',
            footer: context.tr('app.saved_words.empty'),
            children: const [],
          ),
        for (final e in byLang.entries)
          PrefGroup(
            title: '${languageName(e.key)} · ${e.value.length}',
            children: [
              for (final w in e.value)
                ListTile(
                  key: ValueKey('saved-${w.key}'),
                  title: Text(w.word),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (w.firstMeaning.isNotEmpty || w.note.isNotEmpty)
                        Text(
                          [
                            if (w.firstMeaning.isNotEmpty) w.firstMeaning,
                            if (w.note.isNotEmpty) w.note,
                          ].join('\n'),
                        ),
                      // where the word was met is a reference, not what this list is read for: one line of it
                      if (w.workTitle.isNotEmpty)
                        Text(
                          w.workTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                  isThreeLine: w.note.isNotEmpty || w.workTitle.isNotEmpty,
                  onTap: widget.onOpen == null ? null : () => widget.onOpen!(w),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: context.tr('app.saved_words.note'),
                        icon: Icon(
                          Ti.pencil,
                          color: w.note.isEmpty ? null : scheme.primary,
                        ),
                        onPressed: () => _note(w),
                      ),
                      IconButton(
                        tooltip: context.tr('app.saved_words.remove'),
                        icon: const Icon(Ti.trash),
                        onPressed: () => _remove(w),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
