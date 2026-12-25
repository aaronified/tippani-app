import 'package:flutter/material.dart';

import '../dictionary/quote_lookup.dart';
import '../theme/app_theme.dart' show quoteStyle;
import '../theme/danger.dart';

import 'package:flutter/services.dart';

import '../anthologies/anthologies.dart';
import '../harness/harness.dart' show BackupPicker;
import '../library/cover_cache.dart' show WorkCover;
import '../library/library_store.dart';
import '../library/kind_fields.dart';
import '../library/models.dart';
import '../library/quote_text.dart' show placeWords;
import '../library/share_format.dart';
import '../listen/listen_scope.dart';
import '../listen/player/play_from_here.dart';
import 'listen/player_screen.dart' show openPlayer;
import '../speech/speaker.dart';
import '../sync/fingerprint.dart' show realmOfQuote;
import 'anthologies_screen.dart' show addToAnthologyDialog;
import 'quote_chips_row.dart';
import 'quote_context_section.dart';
import 'quote_form_screen.dart' show quoteColour, quoteColourName;
import 'quote_menu.dart' show deleteQuoteWithUndo;
import '../share/share_subject.dart';
import 'share_screen.dart';
import 'library_widgets.dart' show MonogramCover;
import 'work_screen.dart';
import '../l10n/l10n.dart';
import '../text/human_date.dart';
import '../text/language_names.dart';
import '../theme/icon_sizes.dart';
import '../translate/translate_service.dart';
import '../detail/detail_frame.dart';
import '../detail/inline_edit.dart';
import '../detail/pickers.dart';
import '../library/bulk_ops.dart' show QuoteAsDraft;
import '../library/quote_chips.dart';
import '../people/people_directory.dart';
import 'quote_chips_row.dart' show PersonChip, pressChip;

import 'package:flutter/foundation.dart' show listEquals;

import '../theme/tabler.dart';
import '../theme/elevation.dart';
import '../text/text_direction.dart';
import '../widgets/chip_wrap.dart';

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
  Quote? _quote;
  Work? _work;
  bool _loaded = false;
  bool _speaking = false;
  bool _more = false;

  bool _canAnthology(Quote q) =>
      widget.anthologies?.available == true && q.serverId != null;

  /// What does not fit the four tiles: shown under More, so the row stays the same width on every quote.
  bool get _hasMore {
    final q = _quote;
    return q != null && (_canAnthology(q) || canPlayFromHere(q.audio));
  }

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
      if (!ok && mounted) {
        _say(
          context.tr('app.quote.no_voice_for', {
            'language': languageName(language),
          }),
        );
      }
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

  Future<void> _openWork() async {
    final w = _work;
    if (w == null) return;
    await showWorkSheet<bool>(
      context,
      store: widget.store,
      workId: w.id,
      picker: widget.picker,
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

  /// Saves one field and reloads. Every edit on this page is one field at a time, so a quote is never half saved.
  Future<void> _save(QuoteDraft Function(Quote q) change) async {
    final q = _quote;
    if (q == null) return;
    await widget.store.updateQuote(q.id, change(q));
    await _load();
  }

  Future<void> _saveKind(KindFields Function(KindFields f) change) =>
      _save((q) => q.toDraft(kindFields: change(q.kindFields)));

  /// A standalone quote's kind and the fields that kind shows. Every quote holds all of them: the kind only decides
  /// which are drawn, so a kind changed by mistake and changed back has lost nothing.
  List<Widget> _kindRows(BuildContext context, Quote q) {
    final f = q.kindFields;
    Widget text(
      String key,
      String label,
      String value,
      Future<void> Function(String v) onSave, {
      TextCapitalization caps = TextCapitalization.sentences,
    }) => InlineText(
      key: ValueKey(key),
      label: label,
      value: value,
      caps: caps,
      onSave: onSave,
    );
    return [
      InlineDraft<String>(
        key: const ValueKey('quote-kind'),
        label: context.tr('app.detail.kind'),
        saved: f.kind,
        view: (ctx, v, editing) => v.isEmpty
            ? const NotSaid(textAlign: TextAlign.end)
            : Text(ctx.tr(quoteKindToken(v))),
        open: (anchor, draft, set) async {
          final labels = {
            for (final k in quoteKinds) context.tr(quoteKindToken(k)): k,
          };
          final c = await pickOne(
            anchor,
            title: context.tr('app.detail.kind'),
            options: labels.keys.toList(),
            current: context.tr(quoteKindToken(draft)),
          );
          if (c == null) return;
          set(labels[c] ?? '');
        },
        onSave: (v) => _saveKind((f) => f.copyWith(kind: v)),
      ),
      for (final field in fieldsOfKind(f.kind))
        switch (field) {
          // who said it is drawn with the quote's header
          KindField.speaker => const SizedBox.shrink(),
          KindField.occasion => text(
            'quote-occasion',
            context.tr('common.field.occasion.label'),
            q.chapter,
            (v) => _save((q) => q.toDraft(chapter: v)),
          ),
          KindField.place => text(
            'quote-place',
            context.tr('common.field.place.label'),
            q.location,
            (v) => _save((q) => q.toDraft(location: v)),
          ),
          KindField.region => text(
            'quote-region',
            context.tr('common.field.region.label'),
            f.region,
            (v) => _saveKind((f) => f.copyWith(region: v)),
          ),
          KindField.recipient => text(
            'quote-recipient',
            context.tr('common.field.recipient.label'),
            f.recipient,
            (v) => _saveKind((f) => f.copyWith(recipient: v)),
            caps: TextCapitalization.words,
          ),
          KindField.workTitle => text(
            'quote-work-title',
            context.tr('common.field.work-title.label'),
            f.workTitle,
            (v) => _saveKind((f) => f.copyWith(workTitle: v)),
            caps: TextCapitalization.words,
          ),
          KindField.locator => text(
            'quote-locator',
            context.tr('common.field.locator.label'),
            f.locator,
            (v) => _saveKind((f) => f.copyWith(locator: v)),
            caps: TextCapitalization.none,
          ),
          KindField.sourceAuthor => text(
            'quote-source-author',
            context.tr('common.field.source-author.label'),
            f.sourceAuthor,
            (v) => _saveKind((f) => f.copyWith(sourceAuthor: v)),
            caps: TextCapitalization.words,
          ),
          KindField.when => _WhenRow(
            date: f.occasionDate,
            circa: f.occasionCirca,
            onDate: (v) => _saveKind((f) => f.copyWith(occasionDate: v)),
            onCirca: (v) => _saveKind((f) => f.copyWith(occasionCirca: v)),
          ),
        },
    ];
  }

  /// The names offered for "who said it": the work's cast and what other quotes in it already name, or, for a quote of
  /// its own, the people the library knows.
  Future<List<String>> _speakerHints() async {
    final seen = <String>{};
    final out = <String>[];
    void add(String s) {
      final n = s.trim();
      if (n.isNotEmpty && seen.add(n.toLowerCase())) out.add(n);
    }

    final w = _work;
    for (final c in w?.details.cast ?? const <CastMember>[]) {
      add(c.character);
    }
    if (w == null) {
      for (final n
          in PeopleDirectoryScope.of(context)?.names('speaker') ??
              const <String>[]) {
        add(n);
      }
    }
    // every name said in the work (in the library, for a quote with none), most recently noted first: read as the
    // distinct "who said it" fields, not as every quote
    for (final said in await widget.store.speakers(workId: w?.id)) {
      for (final n in said.split(_nameSplit)) {
        add(n);
      }
    }
    return out;
  }

  static final _nameSplit = RegExp(r'\s*[,;&]\s*');

  static List<String> _names(String s) => [
    for (final n in s.split(_nameSplit))
      if (n.trim().isNotEmpty) n.trim(),
  ];

  @override
  Widget build(BuildContext context) {
    final q = _quote;
    final theme = Theme.of(context);
    if (!_loaded || q == null) {
      return DetailFrame(
        title: context.tr('common.field.quote.label'),
        children: [
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: _loaded
                  ? Text(context.tr('app.quote.this_quote_is_not_here_any'))
                  : const CircularProgressIndicator(),
            ),
          ),
        ],
      );
    }
    final scheme = theme.colorScheme;
    final inWork = _work != null;
    // one name for the field here and on the form, whoever said it: a character or a real person
    final who = context.tr('common.field.speaker.label');
    final names = _names(q.speaker);
    return DetailFrame(
      title: context.tr('common.field.quote.label'),
      subtitle: _work?.title,
      actions: [
        IconButton(
          tooltip: q.favorite
              ? context.tr('common.action.favourite.off.label')
              : context.tr('common.field.favourite.label'),
          icon: Icon(q.favorite ? Ti.heartFilled : Ti.heart),
          onPressed: _favourite,
        ),
      ],
      children: [
        // the block reads the way its words do, so the bar stands where an Arabic or Hebrew quote starts and the
        // pencil where it ends
        OwnDirection(
          direction: textDirectionOf(q.text, language: q.language),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 16),
            // the bar runs the whole height of the quote, pinned behind it: a folded quote measures itself, so the
            // bar cannot ask for its height first
            child: Stack(
              children: [
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  bottom: 0,
                  width: 4,
                  child: DecoratedBox(
                    key: const ValueKey('quote-bar'),
                    decoration: BoxDecoration(
                      color: quoteColour(q.color),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: InlineText(
                    key: const ValueKey('quote-words'),
                    label: context.tr('app.quote_form.the_words'),
                    value: q.text,
                    multiline: true,
                    showLabel: false,
                    quoted: true,
                    language: q.language,
                    // lighter and smaller than a heading: a long quote has to fit more of itself on the first screen
                    style: quoteStyle(
                      context,
                      size: 19,
                      height: 1.4,
                      weight: FontWeight.w500,
                      language: q.language,
                    ),
                    onSave: (v) =>
                        _save((q) => q.toDraft(text: v.isEmpty ? q.text : v)),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // nobody said a proverb, so the kind hides the speaker (what was typed is kept)
              if (!(q.workId == null && q.kindFields.kind == 'proverb'))
                _Labelled(
                  label: who,
                  child: InlineDraft<List<String>>(
                    key: const ValueKey('quote-who'),
                    label: who,
                    showLabel: false,
                    saved: names,
                    same: listEquals,
                    view: (ctx, v, editing) => v.isEmpty
                        ? const NotSaid()
                        : Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final n in v)
                                PersonChip(
                                  whole: true,
                                  what: who,
                                  chip: QuoteChip(
                                    inWork
                                        ? ChipKind.character
                                        : ChipKind.speaker,
                                    n,
                                  ),
                                  onTap: () => pressChip(
                                    ctx,
                                    QuoteChip(
                                      inWork
                                          ? ChipKind.character
                                          : ChipKind.speaker,
                                      n,
                                    ),
                                    (f) => Navigator.of(context).pop(f),
                                  ),
                                ),
                            ],
                          ),
                    open: (anchor, draft, set) async {
                      final options = await _speakerHints();
                      if (!anchor.mounted) return;
                      await pickMany(
                        anchor,
                        title: who,
                        options: options,
                        chosen: draft,
                        onChanged: set,
                      );
                    },
                    onSave: (v) =>
                        _save((q) => q.toDraft(speaker: v.join(', '))),
                  ),
                ),
              if (inWork && _work!.creator.isNotEmpty)
                _Labelled(
                  label: context.tr('app.detail.author'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    // one chip per person credited, as the work's own page draws them; the pencil stands beside them
                    // however many rows they take, as it does beside the speakers above, and the chips stand as far
                    // under their caption as the speakers' do under theirs
                    child: Row(
                      children: [
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final name in creditNames(_work!.creator))
                                  PersonChip(
                                    whole: true,
                                    chip: QuoteChip(ChipKind.author, name),
                                    onTap: () => pressChip(
                                      context,
                                      QuoteChip(ChipKind.author, name),
                                      (f) => Navigator.of(context).pop(f),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        PencilKey(
                          label: context.tr('app.detail.author'),
                          onPressed: () {},
                          whyNot: context.tr('app.detail.author_from_work'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _ActionTile(
                icon: Ti.copy,
                label: context.tr('common.action.copy.label'),
                onTap: _copy,
              ),
              const SizedBox(width: 8),
              _ActionTile(
                icon: Ti.share2,
                label: context.tr('common.action.share.label'),
                onTap: _share,
              ),
              const SizedBox(width: 8),
              _ActionTile(
                icon: _speaking ? Ti.playerStopFilled : Ti.volume,
                label: _speaking
                    ? context.tr('settings.jobs.current.stop.label')
                    : context.tr('speech.play.aria'),
                onTap: _speak,
              ),
              if (canLookUp()) ...[
                const SizedBox(width: 8),
                _ActionTile(
                  icon: Ti.book,
                  label: context.tr('app.quote.look_up'),
                  onTap: () => showQuoteLookup(
                    context,
                    text: q.text,
                    language: q.language.isNotEmpty
                        ? q.language
                        : (_work?.language ?? ''),
                    workId: q.workId,
                    workTitle: _work?.title ?? '',
                  ),
                ),
              ],
              if (_hasMore) ...[
                const SizedBox(width: 8),
                _ActionTile(
                  icon: _more ? Ti.chevronUp : Ti.chevronDown,
                  label: context.tr('app.quote.more'),
                  on: _more,
                  onTap: () => setState(() => _more = !_more),
                ),
              ],
            ],
          ),
        ),
        if (_hasMore && _more)
          DetailCard(
            child: Column(
              children: [
                if (_canAnthology(q))
                  ListTile(
                    leading: const Icon(Ti.books),
                    title: Text(context.tr('common.action.anthology.label')),
                    onTap: () => addToAnthologyDialog(
                      context,
                      widget.anthologies!,
                      kind: entryKindOf(realmOfQuote(_work)),
                      itemId: q.serverId!,
                    ),
                  ),
                if (canPlayFromHere(q.audio))
                  ListTile(
                    leading: const Icon(Ti.playerPlayFilled),
                    title: Text(context.tr('app.quote.play_from_here')),
                    onTap: _playFromHere,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        DetailCard(
          child: InlineText(
            key: const ValueKey('quote-note'),
            label: context.tr('common.field.note.label'),
            value: q.note,
            multiline: true,
            stacked: true,
            onSave: (v) => _save((q) => q.toDraft(note: v)),
          ),
        ),
        QuoteContextSection(
          quote: q,
          work: _work,
          // the library opens on the character chosen in the viewer
          onFilter: (f) => Navigator.of(context).pop(f),
        ),
        if (_work != null) ...[
          DetailLabel(context.tr('app.quote.from')),
          DetailCard(
            child: ListTile(
              leading: WorkCover(
                work: _work!,
                width: 36,
                height: 52,
                fallback: MonogramCover(work: _work!, width: 36, height: 52),
              ),
              title: LibraryText(_work!.title),
              subtitle: LibraryText(_work!.creator),
              trailing: const Icon(Ti.chevronRight),
              onTap: _openWork,
            ),
          ),
        ],
        DetailLabel(context.tr('app.detail.about_quote')),
        DetailCard(
          child: Column(
            children: [
              InlineText(
                key: const ValueKey('quote-translation'),
                label: context.tr('common.field.translation.label'),
                value: q.translation,
                multiline: true,
                stacked: true,
                onSave: (v) => _save((q) => q.toDraft(translation: v)),
              ),
              if (q.translation.trim().isEmpty)
                _TranslateButton(
                  text: q.text,
                  language: q.language,
                  onTranslated: (t) => _save((q) => q.toDraft(translation: t)),
                ),
              if (q.workId == null)
                ..._kindRows(context, q)
              else
                InlineDraft<List<String>>(
                  key: const ValueKey('quote-position'),
                  label: context.tr('app.detail.position'),
                  saved: [q.chapter, q.location],
                  same: listEquals,
                  words: _position,
                  view: (ctx, v, editing) {
                    final t = _position(v);
                    return t.isEmpty ? const NotSaid() : Text(t);
                  },
                  open: (anchor, draft, set) => editParts(
                    anchor,
                    title: context.tr('app.detail.position'),
                    parts: [
                      (
                        label: context.tr('app.detail.chapter'),
                        hint: context.tr('app.detail.chapter_hint'),
                        value: draft[0],
                      ),
                      (
                        label: context.tr('common.field.locator.label'),
                        hint: context.tr('app.detail.location_hint'),
                        value: draft[1],
                      ),
                    ],
                    onChanged: set,
                  ),
                  onSave: (v) =>
                      _save((q) => q.toDraft(chapter: v[0], location: v[1])),
                ),
              InlineDraft<List<String>>(
                key: const ValueKey('quote-tags'),
                label: context.tr('common.field.tags.label'),
                stacked: true,
                saved: q.tags,
                same: listEquals,
                view: (ctx, v, editing) =>
                    v.isEmpty ? const NotSaid() : _TagChips(v),
                open: (anchor, draft, set) async {
                  final title = context.tr('common.field.tags.label');
                  final options = await widget.store.tags();
                  if (!anchor.mounted) return;
                  await pickMany(
                    anchor,
                    title: title,
                    options: options,
                    chosen: draft,
                    onChanged: set,
                  );
                },
                onSave: (v) => _save((q) => q.toDraft(tags: v)),
              ),
              InlineDraft<String>(
                key: const ValueKey('quote-colour'),
                label: context.tr('common.field.colour.label'),
                saved: q.color,
                view: (ctx, v, editing) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(radius: 8, backgroundColor: quoteColour(v)),
                    const SizedBox(width: 8),
                    Text(quoteColourName(v)),
                  ],
                ),
                open: (anchor, draft, set) async {
                  final c = await pickColour(anchor, draft);
                  if (c != null) set(c);
                },
                onSave: (v) => _save((q) => q.toDraft(color: v)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              style: dangerOutlinedStyle(context),
              onPressed: _delete,
              icon: const Icon(Ti.trash),
              label: Text(context.tr('app.quote.delete_this')),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Center(
            child: Text(
              context.tr('app.quote.noted_x', {'x': _date(q.notedAt)}),
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// A quote's chapter and place in it, as the Position row reads them.
  String _position(List<String> v) => [
    v[0],
    placeWords(v[1], book: _work?.kind == WorkKind.book),
  ].where((s) => s.trim().isNotEmpty).join(' · ');

  static String _date(DateTime t) {
    return humanDay(t.toLocal());
  }
}

/// A quote's date as the server keeps it (a year, a year and month, or a full day) with the pill that says it is
/// only about right.
class _WhenRow extends StatelessWidget {
  const _WhenRow({
    required this.date,
    required this.circa,
    required this.onDate,
    required this.onCirca,
  });

  final String date;
  final bool circa;
  final Future<void> Function(String v) onDate;
  final Future<void> Function(bool v) onCirca;

  static final _shape = RegExp(r'^\d{4}(-\d{2}(-\d{2})?)?$');

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InlineText(
          key: const ValueKey('quote-when'),
          label: context.tr('app.detail.date'),
          value: date,
          shown: humanPartialDate,
          hint: context.tr('app.detail.date_hint'),
          caps: TextCapitalization.none,
          keyboard: TextInputType.datetime,
          onSave: (v) async {
            if (v.isNotEmpty && !_shape.hasMatch(v)) {
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(
                  SnackBar(content: Text(context.tr('app.detail.date_shape'))),
                );
              throw const KeepOpen();
            }
            await onDate(v);
          },
        ),
        if (date.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: FilterChip(
              key: const ValueKey('quote-circa'),
              label: Text(context.tr('app.detail.circa')),
              selected: circa,
              onSelected: onCirca,
            ),
          ),
      ],
    );
  }
}

/// The small caption over a field that stands apart from the rows (who said it, who wrote it).
/// One of the four equal tiles under the quote: a glyph over its word.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.on = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Material(
        elevation: Elevation.of(context),
        shadowColor: Elevation.shadowOf(context),
        color: on ? scheme.primaryContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                Icon(icon),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 4),
          child: Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 0.8,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Asks the server to translate the quote, only when a reader presses it and only where the server offers it. The
/// answer becomes the quote's own translation, so it is kept, synced and editable like one typed by hand.
class _TranslateButton extends StatefulWidget {
  const _TranslateButton({
    required this.text,
    required this.language,
    required this.onTranslated,
  });

  final String text;
  final String language;
  final Future<void> Function(String translation) onTranslated;

  @override
  State<_TranslateButton> createState() => _TranslateButtonState();
}

class _TranslateButtonState extends State<_TranslateButton> {
  bool _running = false;

  Future<void> _press(TranslateService service, String from, String to) async {
    final messenger = ScaffoldMessenger.of(context);
    final tr = context.tr;
    setState(() => _running = true);
    String? problem;
    try {
      final out = await service.translate(widget.text, from, to);
      await widget.onTranslated(out);
    } on TranslateException catch (e) {
      problem = tr(switch (e.failure) {
        TranslateFailure.busy => 'app.detail.translate_busy',
        TranslateFailure.pairUnavailable => 'app.detail.translate_pair',
        _ => 'app.detail.translate_failed',
      });
    }
    if (mounted) setState(() => _running = false);
    if (problem != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = TranslateScope.of(context);
    final from = languageCode(widget.language);
    if (service == null || !service.offered() || from == null) {
      return const SizedBox.shrink();
    }
    final to = targetLanguage(from, L10nScope.of(context)?.code ?? 'en');
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: TextButton.icon(
          key: const ValueKey('quote-translate'),
          onPressed: _running ? null : () => _press(service, from, to),
          icon: const Icon(Ti.language, size: IconSizes.inline),
          label: Text(
            context.tr(
              _running ? 'app.detail.translating' : 'app.detail.translate',
            ),
          ),
        ),
      ),
    );
  }
}

/// A quote's tags across the card's width; past [_shown] of them the rest fold behind Show more, so forty tags do not
/// push the colour and the rest of the card out of reach.
class _TagChips extends StatefulWidget {
  const _TagChips(this.tags);

  final List<String> tags;

  @override
  State<_TagChips> createState() => _TagChipsState();
}

class _TagChipsState extends State<_TagChips> {
  static const _shown = 12;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final folds = widget.tags.length > _shown;
    final tags = folds && !_all ? widget.tags.take(_shown) : widget.tags;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChipWrap(children: [for (final t in tags) Chip(label: Text('#$t'))]),
        if (folds)
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(
              _all
                  ? context.tr('common.action.show-less.label')
                  : context.tr('context.more'),
            ),
          ),
      ],
    );
  }
}
