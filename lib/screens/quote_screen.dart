import 'package:flutter/material.dart';

import '../theme/danger.dart';

import 'package:flutter/services.dart';

import '../anthologies/anthologies.dart';
import '../harness/harness.dart' show BackupPicker;
import '../library/library_store.dart';
import '../library/models.dart';
import '../library/share_format.dart';
import '../listen/listen_scope.dart';
import '../listen/player/play_from_here.dart';
import 'listen/player_screen.dart' show openPlayer;
import '../speech/speaker.dart';
import '../sync/fingerprint.dart' show realmOfQuote;
import 'anthologies_screen.dart' show addToAnthologyDialog;
import 'quote_card.dart';
import 'quote_chips_row.dart';
import 'quote_context_section.dart';
import 'quote_form_screen.dart';
import 'quote_menu.dart' show deleteQuoteWithUndo;
import '../share/share_subject.dart';
import 'share_screen.dart';
import 'work_screen.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';

/// One quote, read in full: drawn as a card, with its note, tags and place, and what can be done with it:
/// favourite, edit, delete, share it as text or as a picture, or save the picture to a file. It reads only the
/// local [LibraryStore], so it works with no server.
class QuoteScreen extends StatefulWidget {
  const QuoteScreen({
    super.key,
    required this.store,
    required this.quoteId,
    required this.picker,
    this.speaker,
    this.anthologies,
  });

  final LibraryStore store;
  final int quoteId;
  final BackupPicker picker;
  final Speaker? speaker;

  /// The server's anthologies; null (or not available) hides Add to anthology.
  final AnthologyService? anthologies;

  @override
  State<QuoteScreen> createState() => _QuoteScreenState();
}

class _QuoteScreenState extends State<QuoteScreen> {
  final _cardKey = GlobalKey();
  Quote? _quote;
  Work? _work;
  bool _loaded = false;
  bool _speaking = false;
  late final Speaker _speaker = widget.speaker ?? PlatformSpeaker();

  @override
  void dispose() {
    _speaker.stop();
    super.dispose();
  }

  Future<void> _speak() async {
    final q = _quote;
    if (q == null) return;
    if (_speaking) {
      await _speaker.stop();
      return;
    }
    final language = q.language.isNotEmpty
        ? q.language
        : (_work?.language ?? '');
    setState(() => _speaking = true);
    try {
      final ok = await _speaker.speak(q.text, language);
      if (!ok && mounted) _say('This phone has no voice for "$language".');
    } on Object {
      if (mounted) _say(context.tr('app.quote.the_quote_could_not_be_read'));
    } finally {
      if (mounted) setState(() => _speaking = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final q = await widget.store.quote(widget.quoteId);
    final w = q?.workId == null ? null : await widget.store.work(q!.workId!);
    if (!mounted) return;
    if (q == null && _loaded) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _quote = q;
      _work = w;
      _loaded = true;
    });
  }

  /// Starts the audiobook where the quote was said (ADR-0057). When the book cannot be played it says why, in words,
  /// and starts nothing.
  Future<void> _playFromHere() async {
    final q = _quote;
    final audio = q?.audio;
    final kit = ListenScope.of(context)?.kit;
    if (q == null || !canPlayFromHere(audio)) return;
    if (kit == null) {
      _say(context.tr('app.quote.play_not_connected'));
      return;
    }
    final result = await playFromHere(
      kit,
      audio!,
      title: _work?.title ?? '',
      author: _work?.creator ?? '',
    );
    if (!mounted) return;
    switch (result) {
      case PlayFromHereResult.started:
        await openPlayer(context, kit);
      case PlayFromHereResult.notConnected:
        _say(context.tr('app.quote.play_not_connected'));
      case PlayFromHereResult.gone:
        _say(context.tr('app.quote.play_gone'));
      case PlayFromHereResult.unreachable:
        _say(context.tr('app.quote.play_unreachable'));
    }
  }

  void _say(String message) {
    final messenger = ScaffoldMessenger.of(context);
    // The newest word first: an older message must not hold up this one.
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _favourite() async {
    final q = _quote;
    if (q == null) return;
    await widget.store.setFavorite(q.id, !q.favorite);
    await _load();
  }

  Future<void> _edit() async {
    final q = _quote;
    if (q == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => QuoteFormScreen(store: widget.store, quote: q),
      ),
    );
    await _load();
  }

  Future<void> _openWork() async {
    final w = _work;
    if (w == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkScreen(
          store: widget.store,
          workId: w.id,
          picker: widget.picker,
        ),
      ),
    );
    await _load();
  }

  Future<void> _delete() async {
    final gone = _quote;
    if (gone == null) return;
    if (await deleteQuoteWithUndo(context, widget.store, gone) && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  /// Puts the quote on the clipboard the way the web's copy button does: its words with the credit line.
  Future<void> _copy() async {
    final q = _quote;
    if (q == null) return;
    final on = shareDefaults(shareFieldsOf(q, _work));
    await Clipboard.setData(
      ClipboardData(text: buildShareText(q, _work, on, ShareFormat.plain)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(context.tr('account.widget.copied'))),
      );
  }

  void _share() {
    final q = _quote;
    if (q == null) return;
    openShare(context, QuoteShare(q, _work), picker: widget.picker);
  }

  @override
  Widget build(BuildContext context) {
    final q = _quote;
    final theme = Theme.of(context);
    if (!_loaded || q == null) {
      return Scaffold(
        appBar: ShellAppBar(),
        body: _loaded
            ? Center(
                child: Text(context.tr('app.quote.this_quote_is_not_here_any')),
              )
            : const Center(child: CircularProgressIndicator()),
      );
    }
    final place = [
      q.chapter,
      q.location,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Scaffold(
      appBar: ShellAppBar(
        title: Text(context.tr('common.field.quote.label')),
        actions: [
          IconButton(
            tooltip: q.favorite
                ? context.tr('common.action.favourite.off.label')
                : context.tr('common.field.favourite.label'),
            icon: Icon(q.favorite ? Ti.starFilled : Ti.star),
            onPressed: _favourite,
          ),
          IconButton(
            tooltip: context.tr('common.action.copy.label'),
            icon: const Icon(Ti.copy),
            onPressed: _copy,
          ),
          IconButton(
            tooltip: context.tr('common.action.edit.label'),
            icon: const Icon(Ti.pencil),
            onPressed: _edit,
          ),
          IconButton(
            tooltip: context.tr('common.action.delete.label'),
            icon: Icon(Ti.trash, color: dangerColor(context)),
            onPressed: _delete,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: RepaintBoundary(
                key: _cardKey,
                child: Container(
                  // A solid ground, so the rounded corners of the picture are not transparent (a chat app
                  // paints transparency black).
                  color: theme.colorScheme.surface,
                  padding: const EdgeInsets.all(16),
                  child: QuoteCard(quote: q, work: _work),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          QuoteChipsRow(
            quote: q,
            work: _work,
            // the library opens on this name
            onTap: (f) => Navigator.of(context).pop(f),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.anthologies?.available == true && q.serverId != null)
                FilledButton.tonalIcon(
                  onPressed: () => addToAnthologyDialog(
                    context,
                    widget.anthologies!,
                    kind: entryKindOf(realmOfQuote(_work)),
                    itemId: q.serverId!,
                  ),
                  icon: const Icon(Ti.books),
                  label: Text(context.tr('common.action.anthology.label')),
                ),
              if (canPlayFromHere(q.audio))
                FilledButton.tonalIcon(
                  onPressed: _playFromHere,
                  icon: const Icon(Ti.playerPlayFilled),
                  label: Text(context.tr('app.quote.play_from_here')),
                ),
              FilledButton.tonalIcon(
                onPressed: _speak,
                icon: Icon(_speaking ? Ti.playerStopFilled : Ti.volume),
                label: Text(
                  _speaking
                      ? context.tr('settings.jobs.current.stop.label')
                      : context.tr('speech.play.aria'),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: _share,
                icon: const Icon(Ti.share2),
                label: Text(context.tr('common.action.share.label')),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (q.note.isNotEmpty) ...[
            Text(
              context.tr('identity.field.note'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(q.note),
            const SizedBox(height: 16),
          ],
          QuoteContextSection(
            quote: q,
            work: _work,
            // the library opens on the character chosen in the viewer
            onFilter: (f) => Navigator.of(context).pop(f),
          ),
          if (_work != null)
            SurfaceCard(
              child: ListTile(
                leading: const Icon(Ti.book2),
                title: Text(_work!.title),
                subtitle: Text(
                  [
                    if (_work!.creator.isNotEmpty) _work!.creator,
                    if (place.isNotEmpty) place,
                  ].join(' · '),
                ),
                trailing: const Icon(Ti.chevronRight),
                onTap: _openWork,
              ),
            )
          else if (place.isNotEmpty)
            Row(
              children: [
                Icon(
                  Ti.mapPin,
                  size: IconSizes.inline,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(place)),
              ],
            ),
          if (q.tags.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [for (final t in q.tags) Chip(label: Text('#$t'))],
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: Text(
              context.tr('app.quote.noted_x', {'x': _date(q.notedAt)}),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _date(DateTime t) {
    final d = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }
}
