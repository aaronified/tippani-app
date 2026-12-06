import 'listen/work_formats.dart';

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../detail/detail_frame.dart';
import '../detail/inline_edit.dart';
import '../detail/link_chips.dart';
import '../detail/pickers.dart';
import '../library/bulk_ops.dart' show WorkAsDraft;

import 'package:flutter/foundation.dart' show listEquals;

import 'admin_widgets.dart' show confirmDialog;

import '../theme/danger.dart';

import '../account/account_service.dart';
import '../capture/photo_source.dart';
import '../l10n/l10n.dart';
import 'group_header.dart';
import '../api/server_call.dart';
import '../metadata/metadata_service.dart';
import '../sync/auto_sync.dart';
import '../sync/fingerprint.dart' show Realm, realmOfKind;
import '../library/cover_cache.dart';
import '../tools/work_details_source.dart';
import '../tools/work_edit_service.dart';
import 'work_source_screen.dart';
import '../widgets/check_item.dart';
import '../widgets/text_prompt.dart';
import 'work_details_section.dart';

import '../harness/harness.dart' show BackupPicker;
import '../library/library_store.dart';
import '../anthologies/anthologies.dart';
import '../library/models.dart';
import '../library/quote_chips.dart';
import '../tools/work_lookup.dart';
import '../library/work_order.dart';
import 'bulk_bar.dart';
import 'library_widgets.dart';
import 'quote_menu.dart';
import 'quote_chips_row.dart';
import 'quote_form_screen.dart';
import 'prefs_screens.dart' show showWorkContextRule;
import 'cover_search_screen.dart';
import 'quote_screen.dart';
import 'metadata_tools_screen.dart' show ReverifyReviewScreen;
import '../tools/cover_search.dart';
import 'rating_stars.dart';
import 'shelf_card.dart';
import 'work_form_screen.dart';
import 'work_read_screen.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';

/// One work: its details, the quotes taken from it, and what can be done with it (edit, export, delete).
class WorkScreen extends StatefulWidget {
  const WorkScreen({
    super.key,
    required this.store,
    required this.workId,
    required this.picker,
    this.anthologies,
    this.lookup,
    this.photos,
    this.readBytes,
  });

  /// Where a chosen cover picture comes from (the gallery); null uses the phone's own.
  final PhotoSource? photos;

  /// Reads a chosen picture's bytes; null reads the file. A function so a test needs no real file.
  final Future<Uint8List> Function(String path)? readBytes;

  final LibraryStore store;
  final int workId;
  final BackupPicker picker;
  final AnthologyService? anthologies;
  final WorkLookup? lookup;

  @override
  State<WorkScreen> createState() => _WorkScreenState();
}

class _WorkScreenState extends State<WorkScreen> {
  Work? _work;
  List<Quote> _quotes = const [];
  bool _loaded = false;
  bool _onlyFavourites = false;
  // Position (the order in the work) or Saved (the date taken), and which way. The arrow flips it.
  bool _byPosition = true;
  bool _reverse = false;
  QuoteGroup _group = QuoteGroup.chapter;

  /// The quote groups folded shut, by heading key; cleared when the grouping changes.
  final _folded = <String>{};

  /// The quotes selected (by id); empty: not selecting.
  final _picked = <int>{};
  bool get _selecting => _picked.isNotEmpty;

  void _toggle(int id) => setState(() {
    if (!_picked.add(id)) _picked.remove(id);
  });

  void _bulkDone() {
    if (!mounted) return;
    setState(_picked.clear);
    _load();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final w = await widget.store.work(widget.workId);
    final qs = await widget.store.quotes(workId: widget.workId);
    if (!mounted) return;
    setState(() {
      _work = w;
      _quotes = qs;
      _loaded = true;
    });
    unawaited(_refreshDetails());
    unawaited(_readRecord());
  }

  bool _askedDetails = false;

  /// Asks the server for the work's description, genres and cast when the page opens, if they were never
  /// fetched or are over a day old. One try per visit; offline, what was kept earlier stays on show.
  Future<void> _refreshDetails() async {
    if (_askedDetails) return;
    final w = _work;
    final source = context
        .getInheritedWidgetOfExactType<DetailsScope>()
        ?.source;
    if (w == null || source == null || w.serverId == null) return;
    // the shelf can change on the web at any time, so a visit always asks (one try per visit)
    _askedDetails = true;
    final d = await source.fetch(w);
    if (d == null || !mounted) return;
    await widget.store.setWorkDetails(w.id, d);
    if (mounted) await _load();
  }

  /// Asks the server's sources what they now say about this work and lets the reader take what they like, field by
  /// field: the same review the Metadata tools open for many works, started from the one in hand. What is taken is
  /// written on the server and pulled back at once, so the web and the phone agree.
  Future<void> _fetchMetadata() async {
    final w = _work;
    final service = MetadataScope.of(context);
    if (w == null || service == null || w.serverId == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final tr = context.tr;
    void say(String m) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(m)));
    List<ReverifyItem> items;
    try {
      items = await service.check([
        GapWork(
          kind: realmOfKind(w.kind) == Realm.screen ? 'movie' : 'book',
          id: w.serverId!,
          title: w.title,
        ),
      ], offers: true);
    } on ServerException catch (e) {
      say(e.message);
      return;
    }
    if (!mounted) return;
    final it = items.isEmpty ? null : items.first;
    if (it == null || it.status == 'unpinned') {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(tr('app.work.no_source_linked')),
            action: WorkEditScope.of(context)?.available != true
                ? null
                : SnackBarAction(
                    label: tr('app.work.find_it_online'),
                    onPressed: _findOnline,
                  ),
          ),
        );
      return;
    }
    if (!it.checked) {
      say(it.error.isEmpty ? tr('app.work.sources_unreachable') : it.error);
      return;
    }
    if (it.diffs.isEmpty) {
      say(tr('app.metadata_tools.the_web_had_nothing_new'));
      return;
    }
    final applied = await nav.push<int>(
      MaterialPageRoute(
        builder: (_) => ReverifyReviewScreen(service: service, items: [it]),
      ),
    );
    if (applied == null || applied < 1 || !mounted) return;
    await AutoSyncScope.of(context)?.syncNow();
    _askedDetails = false;
    await _load();
  }

  /// Fetches the work's record and cast again after something was written on the server, and redraws.
  Future<void> _refetchDetails() async {
    final w = _work;
    final source = DetailsScope.of(context);
    if (w == null || source == null) return;
    final d = await source.fetch(w);
    if (d == null || !mounted) return;
    await widget.store.setWorkDetails(w.id, d);
    if (mounted) await _load();
  }

  /// Lists what the server's catalogues say this work might be and links the one the reader picks, so the work has a
  /// source to fetch metadata from. What linking changes on the server is pulled in at once.
  Future<void> _findOnline() async {
    final w = _work;
    final service = WorkEditScope.of(context);
    if (w == null || service == null) return;
    final linked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkSourceScreen(work: w, service: service),
      ),
    );
    if (linked != true || !mounted) return;
    await _refetchDetails();
    if (!mounted) return;
    await AutoSyncScope.of(context)?.syncNow();
    if (mounted) await _load();
  }

  /// The server's whole record for this work, read once the page is open and the server can be asked. A detail is
  /// saved by sending this record back with that one field changed, since the server reads a write without a field
  /// as the field emptied.
  Map<String, Object?>? _record;
  bool _askedRecord = false;

  bool get _canWrite =>
      _work?.serverId != null && WorkEditScope.of(context)?.available == true;

  Future<void> _readRecord() async {
    final w = _work;
    final service = WorkEditScope.of(context);
    if (_askedRecord || w == null || w.serverId == null) return;
    if (service == null || !service.available) return;
    _askedRecord = true;
    try {
      final r = await service.record(w);
      if (mounted) setState(() => _record = r);
    } on ServerException {
      // the rows stay as the phone kept them; saving says why when it is tried
    }
  }

  /// Saves what the phone itself holds about the work (title, creator, kind, year, language), one field at a time.
  Future<void> _saveLocal(WorkDraft Function(Work w) change) async {
    final w = _work;
    if (w == null) return;
    await widget.store.updateWork(w.id, change(w));
    await _load();
  }

  /// Saves one detail the server holds. The rest of the record goes back as it was read.
  Future<void> _saveDetail({
    String? description,
    List<String>? genres,
    String? series,
    String? links,
    String? publisher,
    String? subtitle,
    int? pages,
    String? isbn,
  }) async {
    final w = _work;
    final service = WorkEditScope.of(context);
    if (w == null || service == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = _record ?? await service.record(w);
      String text(String k) => r[k] is String ? (r[k] as String).trim() : '';
      final g = r['genres'];
      final no = r['series_index'];
      final isBook = w.kind == WorkKind.book || w.kind == WorkKind.other;
      final edit = WorkDetailsEdit(
        description: description ?? text('description'),
        genres:
            genres ?? (g is List ? g.whereType<String>().toList() : const []),
        series: series ?? text('series'),
        seriesIndex: no is num ? no.toDouble() : 0,
        links: links ?? text('links'),
        publisher: (isBook || w.kind == WorkKind.game)
            ? (publisher ?? text('publisher'))
            : null,
        subtitle: isBook ? (subtitle ?? text('subtitle')) : null,
        pages: isBook
            ? (pages ?? (r['pages'] is int ? r['pages'] as int : 0))
            : null,
        isbn: isBook ? (isbn ?? text('isbn')) : null,
      );
      await service.saveDetails(w, edit);
      _record = await service.record(w);
    } on ServerException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      throw const KeepOpen();
    }
    if (!mounted) return;
    await _refetchDetails();
    if (!mounted) return;
    await AutoSyncScope.of(context)?.syncNow();
    if (mounted) await _load();
  }

  /// The "Details" card: every field of the work, each with its own pencil. What the phone holds saves on the phone;
  /// what the server holds is written to the server, and its pencil is greyed (saying why) when there is no server
  /// to write to.
  List<Widget> _detailRows(BuildContext context, Work w) {
    final d = w.details;
    final isBook = w.kind == WorkKind.book || w.kind == WorkKind.other;
    final lock = _canWrite ? null : context.tr('app.work.server_keeps_this');
    final text = _record == null
        ? (String k, String shown) => shown
        : (String k, String shown) =>
              _record![k] is String ? (_record![k] as String) : shown;
    return [
      InlineText(
        key: const ValueKey('work-description'),
        label: context.tr('common.field.description.label'),
        value: d.description,
        multiline: true,
        stacked: true,
        lockedReason: lock,
        onSave: (v) => _saveDetail(description: v),
      ),
      InlineText(
        key: const ValueKey('work-creator'),
        label: creatorLabel(w.kind),
        value: w.creator,
        caps: TextCapitalization.words,
        onSave: (v) => _saveLocal((w) => w.toDraft(creator: v)),
      ),
      InlineDraft<WorkKind>(
        key: const ValueKey('work-kind'),
        label: context.tr('common.field.media-type.label'),
        saved: w.kind,
        view: (ctx, v, editing) => Text(workKindLabel(v)),
        open: (anchor, draft, set) async {
          final c = await pickOne(
            anchor,
            title: context.tr('common.field.media-type.label'),
            options: [for (final k in WorkKind.values) workKindLabel(k)],
            current: workKindLabel(draft),
          );
          if (c == null || c.isEmpty) return;
          set(WorkKind.values.firstWhere((k) => workKindLabel(k) == c));
        },
        onSave: (v) => _saveLocal((w) => w.toDraft(kind: v)),
      ),
      InlineText(
        key: const ValueKey('work-year'),
        label: context.tr('common.field.year.label'),
        value: w.year == null ? '' : '${w.year}',
        keyboard: TextInputType.number,
        caps: TextCapitalization.none,
        onSave: (v) async {
          final y = int.tryParse(v);
          if (v.isNotEmpty && y == null) {
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(
                  content: Text(context.tr('app.work.details_number_needed')),
                ),
              );
            throw const KeepOpen();
          }
          await _saveLocal((w) => w.toDraft(year: y, clearYear: y == null));
        },
      ),
      InlineText(
        key: const ValueKey('work-language'),
        label: context.tr('app.detail.language'),
        value: w.language,
        onSave: (v) => _saveLocal((w) => w.toDraft(language: v)),
      ),
      if (isBook)
        InlineText(
          key: const ValueKey('work-subtitle'),
          label: context.tr('common.field.subtitle.label'),
          value: d.subtitle,
          lockedReason: lock,
          onSave: (v) => _saveDetail(subtitle: v),
        ),
      InlineText(
        key: const ValueKey('work-series'),
        label: context.tr('common.field.series.label'),
        value: d.series,
        lockedReason: lock,
        onSave: (v) => _saveDetail(series: v),
      ),
      if (isBook || w.kind == WorkKind.game)
        InlineText(
          key: const ValueKey('work-publisher'),
          label: context.tr('common.field.publisher.label'),
          value: d.publisher,
          lockedReason: lock,
          onSave: (v) => _saveDetail(publisher: v),
        ),
      if (isBook) ...[
        InlineText(
          key: const ValueKey('work-pages'),
          label: context.tr('common.field.pages.label'),
          value: d.pages > 0 ? '${d.pages}' : '',
          keyboard: TextInputType.number,
          caps: TextCapitalization.none,
          lockedReason: lock,
          onSave: (v) async {
            final n = v.isEmpty ? 0 : int.tryParse(v);
            if (n == null) {
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(
                  SnackBar(
                    content: Text(context.tr('app.work.details_number_needed')),
                  ),
                );
              throw const KeepOpen();
            }
            await _saveDetail(pages: n);
          },
        ),
        InlineText(
          key: const ValueKey('work-isbn'),
          label: context.tr('common.field.isbn.label'),
          value: d.isbn,
          caps: TextCapitalization.none,
          lockedReason: lock,
          onSave: (v) => _saveDetail(isbn: v),
        ),
      ],
      InlineDraft<List<String>>(
        key: const ValueKey('work-genres'),
        label: context.tr('common.field.genres.label'),
        saved: d.genres,
        same: listEquals,
        view: (ctx, v, editing) => v.isEmpty
            ? Text(
                ctx.tr('app.detail.not_said'),
                style: TextStyle(
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              )
            : Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [for (final g in v) Chip(label: Text(g))],
              ),
        open: (anchor, draft, set) async {
          if (!_canWrite) {
            ScaffoldMessenger.of(anchor)
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(
                  content: Text(context.tr('app.work.server_keeps_this')),
                ),
              );
            return;
          }
          await pickMany(
            anchor,
            title: context.tr('common.field.genres.label'),
            options: d.genres,
            chosen: draft,
            onChanged: set,
          );
        },
        onSave: (v) => _saveDetail(genres: v),
      ),
      InlineText(
        key: const ValueKey('work-links'),
        label: context.tr('common.field.links.label'),
        value: text('links', ''),
        multiline: true,
        stacked: true,
        caps: TextCapitalization.none,
        lockedReason: lock,
        onSave: (v) => _saveDetail(links: v),
      ),
    ];
  }

  Future<void> _addQuote() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            QuoteFormScreen(store: widget.store, workId: widget.workId),
      ),
    );
    await _load();
  }

  Future<void> _chooseCover() async {
    final source = CoverScope.of(context);
    final tr = context.tr;
    final w = _work;
    if (w == null || w.serverId == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final search = CoverSearchScope.of(context);
    final edit = WorkEditScope.of(context);
    final canSearch = search != null && search.available;
    if (source == null && edit == null) return;
    Uint8List bytes;
    String fileName;
    var online = false;
    if (canSearch || edit != null) {
      final from = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (source != null)
                ListTile(
                  leading: const Icon(Ti.photo),
                  title: Text(context.tr('app.work.from_my_photos')),
                  onTap: () => Navigator.pop(context, 'photos'),
                ),
              if (canSearch)
                ListTile(
                  leading: const Icon(Ti.worldSearch),
                  title: Text(context.tr('app.work.find_one_online')),
                  subtitle: Text(
                    context.tr('app.work.search_by_title_author_or_isbn'),
                  ),
                  onTap: () => Navigator.pop(context, 'online'),
                ),
              if (edit != null)
                ListTile(
                  leading: const Icon(Ti.externalLink),
                  title: Text(context.tr('app.work.cover_from_a_link')),
                  onTap: () => Navigator.pop(context, 'link'),
                ),
              if (edit != null && w.cover.isNotEmpty)
                ListTile(
                  leading: Icon(Ti.trash, color: dangerColor(context)),
                  title: Text(context.tr('app.work.remove_cover')),
                  onTap: () => Navigator.pop(context, 'remove'),
                ),
            ],
          ),
        ),
      );
      if (from == null || !mounted) return;
      if (from == 'link' || from == 'remove') {
        String? url;
        if (from == 'link') {
          url = await askText(
            context,
            title: tr('app.work.cover_from_a_link'),
            label: tr('app.work.cover_link_label'),
            action: tr('common.action.save.label'),
            keyboard: TextInputType.url,
          );
          if (url == null || !mounted) return;
        }
        if (from == 'remove' &&
            !await confirmDialog(
              context,
              title: tr('app.work.remove_cover'),
              body: tr('app.work.remove_cover_body'),
              yes: tr('common.action.remove.label'),
              danger: true,
            )) {
          return;
        }
        var name = '';
        try {
          if (url == null) {
            await edit!.clearCover(w);
          } else {
            name = await edit!.setCoverFromLink(w, url);
          }
        } on ServerException catch (e) {
          messenger
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(e.message)));
          return;
        }
        await widget.store.setWorkCover(w.id, name);
        if (mounted) await _load();
        return;
      }
      online = from == 'online';
    }
    if (online) {
      final picked = await Navigator.of(context)
          .push<({Uint8List bytes, String name})>(
            MaterialPageRoute(
              builder: (_) => CoverSearchScreen(search: search!, work: w),
            ),
          );
      if (picked == null) return;
      bytes = picked.bytes;
      fileName = picked.name;
    } else {
      final String? path;
      try {
        path = await (widget.photos ?? DevicePhotos()).choose();
      } on Object {
        messenger.showSnackBar(
          SnackBar(
            content: Text(tr('app.work.the_picture_could_not_be_opened')),
          ),
        );
        return;
      }
      if (path == null) return;
      bytes = await (widget.readBytes ?? (p) => File(p).readAsBytes())(path);
      fileName = path.split(RegExp(r'[\\/]')).last;
    }
    final name = await source!.upload(w, bytes, fileName);
    messenger.clearSnackBars();
    if (name == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('app.work.the_server_did_not_take_that'))),
      );
      return;
    }
    await widget.store.setWorkCover(w.id, name);
    await _load();
  }

  Future<void> _open(Quote q) async {
    final result = await showDetailSheet<Object?>(
      context,
      (_) => QuoteScreen(
        store: widget.store,
        quoteId: q.id,
        picker: widget.picker,
        anthologies: widget.anthologies,
      ),
    );
    // a person pressed on a quote: this page closes and the library shows that name
    if (result is ChipFilter && mounted) {
      Navigator.of(context).pop(result);
      return;
    }
    await _load();
  }

  /// Hearts the work, or takes the heart off, on the server (which owns it). The heart changes at once and goes
  /// back, with the server's words, if the server refuses.
  Future<void> _toggleFavourite() async {
    final w = _work;
    final svc = WorkEditScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (w == null || svc == null || !svc.available || w.serverId == null) {
      return;
    }
    final on = !w.details.favorite;
    await widget.store.setWorkDetails(w.id, w.details.copyWith(favorite: on));
    await _load();
    try {
      await svc.setFavorite(w, on);
    } on ServerException catch (e) {
      await widget.store.setWorkDetails(
        w.id,
        w.details.copyWith(favorite: !on),
      );
      await _load();
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _rate(int halves) async {
    final w = _work;
    if (w == null) return;
    await widget.store.setWorkRating(w.id, halves);
    await _load();
  }

  void _read() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            WorkReadScreen(work: _work!, quotes: readingOrder(_quotes)),
      ),
    );
  }

  Widget _tile(Quote q) => QuoteTile(
    quote: q,
    work: null,
    chipWork: _work,
    omitAuthor: true,
    // the library opens on this name
    onChip: (f) => Navigator.of(context).pop(f),
    selected: _picked.contains(q.id),
    onLongPress: () => _toggle(q.id),
    onTap: () => _selecting ? _toggle(q.id) : _open(q),
    onFavourite: () async {
      await widget.store.setFavorite(q.id, !q.favorite);
      await _load();
    },
    menu: QuoteMenu(
      store: widget.store,
      quote: q,
      work: null,
      chipWork: _work,
      picker: widget.picker,
      anthologies: widget.anthologies,
      onChanged: _load,
      // the library opens on this name
      onFilter: (f) => Navigator.of(context).pop(f),
    ),
  );

  Future<void> _delete() async {
    final n = _quotes.length;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          context.tr('quotes.board.delete.confirm.title', {
            'name': _work!.title,
          }),
        ),
        content: Text(
          n == 0
              ? context.tr('app.work.it_is_removed_from_this_phone')
              : trn('app.work.quotes_deleted_with_it', n),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('app.anthologies.keep_it')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('common.action.delete.label')),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await widget.store.deleteWork(widget.workId);
    if (mounted) Navigator.of(context).pop(true);
  }

  /// What a section is called: a chapter by its name, a colour by the reader's name for it, and the "none" of the
  /// rest in words. An unnamed chapter has no heading.
  String _heading(String key) {
    switch (_group) {
      case QuoteGroup.chapter || QuoteGroup.none:
        return key;
      case QuoteGroup.colour:
        return quoteColourName(key);
      case QuoteGroup.tag:
        return key.isEmpty ? context.tr('app.work.no_tag') : '#$key';
      case QuoteGroup.speaker:
        return key.isEmpty ? context.tr('app.board.nobody_named') : key;
      case QuoteGroup.month:
        return MaterialLocalizations.of(context).formatMonthYear(
          DateTime(int.parse(key.substring(0, 4)), int.parse(key.substring(5))),
        );
    }
  }

  Widget _menuChip<T extends Enum>({
    required Key key,
    required String title,
    required List<T> values,
    required T value,
    required String Function(T) label,
    required ValueChanged<T> onPicked,
  }) => PopupMenuButton<T>(
    key: key,
    tooltip: title,
    onSelected: onPicked,
    itemBuilder: (_) => [
      for (final v in values)
        CheckItem<T>(value: v, checked: v == value, child: Text(label(v))),
    ],
    child: Chip(
      label: Text(label(value)),
      visualDensity: VisualDensity.compact,
    ),
  );

  /// The sort: its word (Position or Saved, a menu) and an arrow that flips the direction. No icon: the word and
  /// the arrow say it.
  Widget _sortPill(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      shape: StadiumBorder(side: BorderSide(color: scheme.outlineVariant)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<bool>(
            key: const ValueKey('work-order'),
            tooltip: context.tr('app.work.order'),
            onSelected: (v) => setState(() {
              _byPosition = v;
              _reverse = false;
            }),
            itemBuilder: (_) => [
              CheckItem(
                value: true,
                checked: _byPosition,
                child: Text(context.tr('app.work.sort_position')),
              ),
              CheckItem(
                value: false,
                checked: !_byPosition,
                child: Text(context.tr('app.work.sort_saved')),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.only(left: 14, right: 6),
              child: Text(
                _byPosition
                    ? context.tr('app.work.sort_position')
                    : context.tr('app.work.sort_saved'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('work-reverse'),
            tooltip: context.tr('app.work.reverse_order'),
            visualDensity: VisualDensity.compact,
            iconSize: IconSizes.dense,
            onPressed: () => setState(() => _reverse = !_reverse),
            icon: Icon(_reverse ? Ti.arrowUp : Ti.arrowDown),
          ),
        ],
      ),
    );
  }

  /// The work's heart: filled when it is a favourite. It is the server's, so it works when the work is on the
  /// server and the phone is paired; otherwise it shows and does nothing.
  Widget _heart(BuildContext context, Work w) {
    final scheme = Theme.of(context).colorScheme;
    final svc = WorkEditScope.of(context);
    final can = svc != null && svc.available && w.serverId != null;
    final on = w.details.favorite;
    return IconButton.filledTonal(
      key: const ValueKey('work-heart'),
      tooltip: context.tr('app.work.favourite'),
      onPressed: can ? _toggleFavourite : null,
      style: IconButton.styleFrom(foregroundColor: scheme.onSurface),
      icon: Icon(
        on ? Ti.heartFilled : Ti.heart,
        color: on ? scheme.primary : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_picked.clear);
      },
      child: _page(context),
    );
  }

  Widget _page(BuildContext context) {
    final w = _work;
    if (_loaded && w == null) {
      return Scaffold(
        appBar: ShellAppBar(),
        body: Center(
          child: Text(context.tr('app.work.this_work_is_no_longer_in')),
        ),
      );
    }
    final text = Theme.of(context).textTheme;
    final favourites = _quotes.where((q) => q.favorite).length;
    final chapters = {
      for (final q in _quotes)
        if (q.chapter.trim().isNotEmpty) q.chapter.trim(),
    }.length;
    final shown = _onlyFavourites
        ? _quotes.where((q) => q.favorite).toList()
        : _quotes;
    final ordered = _byPosition
        ? (_reverse
              ? orderQuotes(shown, QuoteOrder.reading).reversed.toList()
              : orderQuotes(shown, QuoteOrder.reading))
        : orderQuotes(shown, _reverse ? QuoteOrder.oldest : QuoteOrder.newest);
    final sections = sectionQuotes(ordered, _group);
    final chosen = [
      for (final q in _quotes)
        if (_picked.contains(q.id)) q,
    ];
    return DetailFrame(
      title: w?.title ?? '',
      subtitle: w == null
          ? null
          : [
              workKindLabel(w.kind),
              if (w.year != null) '${w.year}',
            ].join(' · '),
      bar: _selecting
          ? bulkAppBar(
              context,
              count: chosen.length,
              total: _quotes.length,
              onClose: () => setState(_picked.clear),
              onAll: () =>
                  setState(() => _picked.addAll(_quotes.map((q) => q.id))),
              actions: QuoteBulkActions(
                store: widget.store,
                anthologies: widget.anthologies,
                quotes: chosen,
                picker: widget.picker,
                done: _bulkDone,
              ).bar(context),
            )
          : null,
      actions: [
        if (w != null)
          PopupMenuButton<String>(
            icon: const Icon(Ti.dotsVertical),
            onSelected: (v) {
              switch (v) {
                case 'share':
                  shareLibrary(
                    context,
                    store: widget.store,
                    picker: widget.picker,
                    work: w,
                  );
                case 'fetch':
                  _fetchMetadata();
                case 'online':
                  _findOnline();
                case 'cover':
                  _chooseCover();
                case 'context':
                  final rules = ContextRulesScope.of(context);
                  if (rules != null) {
                    showWorkContextRule(context, rules, w);
                  }
                case 'delete':
                  _delete();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'share',
                child: Text(context.tr('common.action.share.label')),
              ),
              if (w.serverId != null &&
                  WorkEditScope.of(context)?.available == true)
                PopupMenuItem(
                  value: 'online',
                  child: Text(context.tr('app.work.find_it_online')),
                ),
              if (w.serverId != null &&
                  MetadataScope.of(context)?.available == true)
                PopupMenuItem(
                  value: 'fetch',
                  child: Text(context.tr('app.work.fetch_metadata')),
                ),
              if (w.serverId != null &&
                  (CoverScope.of(context) != null ||
                      WorkEditScope.of(context)?.available == true))
                PopupMenuItem(
                  value: 'cover',
                  child: Text(context.tr('app.work.choose_a_cover')),
                ),
              if (w.serverId != null &&
                  ContextRulesScope.of(context)?.available == true)
                PopupMenuItem(
                  value: 'context',
                  child: Text(context.tr('app.work.context_around_its_quotes')),
                ),
              PopupMenuItem(
                value: 'delete',
                child: Text(context.tr('app.work.delete_work')),
              ),
            ],
          ),
      ],
      children: !_loaded
          ? const [
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ]
          : [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (w!.cover.isNotEmpty) ...[
                          WorkCover(
                            work: w,
                            width: 96,
                            height: 144,
                            fallback: const SizedBox.shrink(),
                          ),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              InlineText(
                                key: const ValueKey('work-title'),
                                label: context.tr('common.field.title.label'),
                                value: w.title,
                                showLabel: false,
                                style: text.titleLarge,
                                onSave: (v) => _saveLocal(
                                  (w) =>
                                      w.toDraft(title: v.isEmpty ? w.title : v),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  workKindLabel(w.kind),
                                  if (w.year != null) '${w.year}',
                                  if (w.language.isNotEmpty) w.language,
                                ].join(' · '),
                                style: text.bodyMedium,
                              ),
                              if (w.creator.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                CreatorPills(
                                  names: creditNames(w.creator),
                                  onTap: (f) => Navigator.of(context).pop(f),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  RatingStars(
                                    halves: w.details.rating,
                                    onChanged: _rate,
                                  ),
                                  const Spacer(),
                                  _heart(context, w),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Flexible(
                          child: ShelfButton(
                            work: w,
                            store: widget.store,
                            onChanged: _load,
                          ),
                        ),
                        const SizedBox(width: 8),
                        WorkFormats(work: w, quotes: _quotes.length),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    WorkPlayButton(work: w),
                    FilledButton.tonalIcon(
                      key: const ValueKey('work-add-quote'),
                      onPressed: _addQuote,
                      icon: const Icon(Ti.plus),
                      label: Text(context.tr('app.work.add_a_quote')),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  context.tr('app.work.details').toUpperCase(),
                  style: text.labelSmall?.copyWith(letterSpacing: 0.8),
                ),
              ),
              SurfaceCard(child: Column(children: _detailRows(context, w))),
              if ((_record?['links'] as String?)?.trim().isNotEmpty ?? false)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: LinkChips(_record!['links'] as String),
                ),
              WorkDetailsSection(
                showOverview: false,
                work: w,
                onFilter: (f) => Navigator.of(context).pop(f),
                onChanged: _refetchDetails,
              ),
              if (_quotes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          countWords('quote', _quotes.length),
                          if (chapters > 0) countWords('chapter', chapters),
                          countWords('favourite', favourites),
                        ].join(' · '),
                        style: text.titleSmall,
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
                ),
              if (_quotes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (r) => const LinearGradient(
                      colors: [
                        Color(0x00FFFFFF),
                        Color(0xFFFFFFFF),
                        Color(0xFFFFFFFF),
                        Color(0x00FFFFFF),
                      ],
                      stops: [0, 0.05, 0.93, 1],
                    ).createShader(r),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          ActionChip(
                            key: const ValueKey('work-read-quotes'),
                            avatar: const Icon(
                              Ti.notes,
                              size: IconSizes.inline,
                            ),
                            label: Text(context.tr('app.work.read_quotes')),
                            visualDensity: VisualDensity.compact,
                            onPressed: _read,
                          ),
                          const SizedBox(width: 8),
                          FilterChip(
                            avatar: const Icon(
                              Ti.heart,
                              size: IconSizes.inline,
                            ),
                            label: Text('$favourites'),
                            tooltip: context.tr(
                              'stats.overview.favourites.label',
                            ),
                            visualDensity: VisualDensity.compact,
                            selected: _onlyFavourites,
                            onSelected: (v) =>
                                setState(() => _onlyFavourites = v),
                          ),
                          const SizedBox(width: 8),
                          _sortPill(context),
                          const SizedBox(width: 8),
                          _menuChip<QuoteGroup>(
                            key: const ValueKey('work-group'),
                            title: context.tr('app.board.group'),
                            values: QuoteGroup.values,
                            value: _group,
                            label: (v) => context.tr(v.label),
                            onPicked: (v) => setState(() {
                              _group = v;
                              _folded.clear();
                            }),
                          ),
                          const SizedBox(width: 16),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_quotes.isEmpty)
                Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    context.tr('app.work.no_quotes_saved'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (_quotes.isNotEmpty && ordered.isEmpty)
                Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    context.tr('app.work.no_favourites_in_this_work_yet'),
                  ),
                ),
              for (final s in sections) ...[
                if (_heading(s.key).isNotEmpty)
                  GroupHeader(
                    key: ValueKey('quote-group-${s.key}'),
                    title: _heading(s.key),
                    count: _group == QuoteGroup.chapter
                        ? null
                        : s.quotes.length,
                    collapsed: _folded.contains(s.key),
                    onToggle: () => setState(() {
                      if (!_folded.remove(s.key)) _folded.add(s.key);
                    }),
                    leading: _group == QuoteGroup.colour
                        ? CircleAvatar(
                            radius: 6,
                            backgroundColor: quoteColour(s.key),
                          )
                        : null,
                  ),
                if (!(_heading(s.key).isNotEmpty && _folded.contains(s.key)))
                  for (final q in s.quotes) _tile(q),
              ],
            ],
    );
  }
}
