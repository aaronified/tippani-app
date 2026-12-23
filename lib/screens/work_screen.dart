import 'imports_waiting_card.dart';
import 'listen/work_formats.dart';

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../detail/detail_frame.dart';
import '../detail/inline_edit.dart';
import '../detail/image_viewer.dart';
import '../detail/link_chips.dart';
import '../people/people_service.dart' show parseLinks;
import '../detail/pickers.dart';
import '../library/bulk_ops.dart' show WorkAsDraft;

import 'package:flutter/foundation.dart' show listEquals;

import 'admin_widgets.dart' show confirmDialog;

import '../theme/danger.dart';

import '../account/account_service.dart';
import '../capture/photo_source.dart';
import '../l10n/l10n.dart';
import '../text/language_names.dart';
import '../text/text_direction.dart' show listComma;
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
import '../detail/year_dialog.dart';
import '../library/models.dart';
import '../library/work_stacks.dart' show seriesNameOf, seriesNumberOf;
import '../library/quote_chips.dart';
import '../tools/work_lookup.dart';
import '../tools/koreader_service.dart';
import '../koreader/open_in_koreader.dart';
import 'koreader_shelf.dart';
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
import 'rating_marks.dart';
import 'rating_stars.dart';
import '../library/work_rating.dart' show FileFormat, ShownRating, providerLine;
import '../listen/listen_scope.dart';
import 'listen/work_bookmarks.dart';
import 'shelf_card.dart';
import 'work_form_screen.dart';
import 'work_read_screen.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../theme/elevation.dart';

/// The name a work page's route carries, so the player can tell that the page under it is already this work.
String workRouteName(int workId) => 'work/$workId';

/// Opens [workId]'s page as a popup, on a route named for it ([workRouteName]).
Future<T?> showWorkSheet<T>(
  BuildContext context, {
  required LibraryStore store,
  required int workId,
  required BackupPicker picker,
  AnthologyService? anthologies,
  WorkLookup? lookup,
}) => showDetailSheet<T>(
  context,
  (_) => WorkScreen(
    store: store,
    workId: workId,
    picker: picker,
    anthologies: anthologies,
    lookup: lookup,
  ),
  routeName: workRouteName(workId),
);

/// The one row of the page's lazy tail that is neither a heading nor a quote.
enum _PageEnd { delete }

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
  // the empty rows of Details: whether they are unfolded, and which rows are never folded again on this page
  bool _showEmptyDetails = false;
  final _detailsKept = <Key>{};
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

  static String _numberText(double? n) => n == null
      ? ''
      : n == n.truncateToDouble()
      ? '${n.toInt()}'
      : '$n';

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
    double? seriesNo,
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
    final auto = AutoSyncScope.of(context);
    // The phone's copy changes first and the page redraws from it, so the reader sees what they saved at once. The
    // server is told afterwards, in the background, and a refusal puts the server's value back.
    await widget.store.setWorkDetails(
      w.id,
      w.details.copyWith(
        description: description,
        genres: genres,
        series: series == null && seriesNo == null
            ? null
            : joinSeries(
                series ?? seriesNameOf(w),
                seriesNo ?? seriesNumberOf(w),
              ),
        publisher: publisher,
        subtitle: subtitle,
        pages: pages,
        isbn: isbn,
      ),
    );
    if (mounted) await _load();
    unawaited(() async {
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
          seriesIndex: seriesNo ?? (no is num ? no.toDouble() : 0),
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
        await _refetchDetails();
        await auto?.syncNow();
        if (mounted) await _load();
      } on ServerException catch (e) {
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(e.message)));
        if (mounted) await _refetchDetails();
      }
    }());
  }

  /// The "Details" card: the fields of the work, each with its own pencil, in the mockup's order. What the phone
  /// holds saves on the phone; what the server holds is written to the server, and its pencil is greyed (saying
  /// why) when there is no server to write to. The creator is the chip under the title, and the description and the
  /// links have sections of their own.
  List<Widget> _detailRows(BuildContext context, Work w) {
    final d = w.details;
    final isBook = w.kind == WorkKind.book || w.kind == WorkKind.other;
    final lock = _canWrite ? null : context.tr('app.work.server_keeps_this');
    final rows = <Widget>[
      InlineText(
        key: const ValueKey('work-title'),
        limitedWhy: w.details.limitedWhy('title'),
        label: context.tr('common.field.title.label'),
        value: w.title,
        onSave: (v) =>
            _saveLocal((w) => w.toDraft(title: v.isEmpty ? w.title : v)),
      ),
      if (isBook)
        InlineText(
          key: const ValueKey('work-subtitle'),
          limitedWhy: w.details.limitedWhy('subtitle'),
          label: context.tr('common.field.subtitle.label'),
          value: d.subtitle,
          lockedReason: lock,
          onSave: (v) => _saveDetail(subtitle: v),
        ),
      InlineDraft<({int? year, bool circa})>(
        key: const ValueKey('work-year'),
        limitedWhy: w.details.limitedWhy('published_year'),
        label: context.tr('common.field.year.label'),
        saved: (year: w.year, circa: w.yearCirca),
        view: (ctx, v, editing) => v.year == null
            ? const NotSaid(textAlign: TextAlign.end)
            : Text(
                workYearText(ctx, v.year!, circa: v.circa),
                textAlign: TextAlign.end,
              ),
        // digits and CE / BCE: a date picker stops at 1000, and a BCE year is a negative number on the server
        open: (anchor, draft, set) async {
          final got = await askYear(anchor, draft.year, circa: draft.circa);
          if (got != null) set((year: got.year, circa: got.circa));
        },
        // the year and its flag are one edit: one tick, one write
        onSave: (y) => _saveLocal(
          (w) => w.toDraft(
            year: y.year,
            yearCirca: y.circa,
            clearYear: y.year == null,
          ),
        ),
      ),
      InlineText(
        key: const ValueKey('work-language'),
        label: context.tr('app.detail.language'),
        value: w.language,
        shown: languageName,
        onSave: (v) => _saveLocal((w) => w.toDraft(language: v)),
      ),
      InlineText(
        key: const ValueKey('work-series'),
        limitedWhy: w.details.limitedWhy('series'),
        label: context.tr('common.field.series.label'),
        value: seriesNameOf(w),
        lockedReason: lock,
        onSave: (v) => _saveDetail(series: v),
      ),
      InlineText(
        key: const ValueKey('work-series-no'),
        limitedWhy: w.details.limitedWhy('series_index'),
        label: context.tr('app.series.number'),
        value: _numberText(seriesNumberOf(w)),
        keyboard: TextInputType.number,
        caps: TextCapitalization.none,
        lockedReason: lock,
        onSave: (v) async {
          final n = v.isEmpty ? 0.0 : double.tryParse(v);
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
          await _saveDetail(seriesNo: n);
        },
      ),
      if (isBook || w.kind == WorkKind.game)
        InlineText(
          key: const ValueKey('work-publisher'),
          limitedWhy: w.details.limitedWhy('publisher'),
          label: context.tr('common.field.publisher.label'),
          value: d.publisher,
          lockedReason: lock,
          onSave: (v) => _saveDetail(publisher: v),
        ),
      if (isBook) ...[
        InlineText(
          key: const ValueKey('work-pages'),
          limitedWhy: w.details.limitedWhy('pages'),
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
          limitedWhy: w.details.limitedWhy('isbn'),
          label: context.tr('common.field.isbn.label'),
          value: d.isbn,
          caps: TextCapitalization.none,
          lockedReason: lock,
          onSave: (v) => _saveDetail(isbn: v),
        ),
      ],
      InlineDraft<List<String>>(
        key: const ValueKey('work-genres'),
        limitedWhy: w.details.limitedWhy('genres'),
        label: context.tr('common.field.genres.label'),
        saved: d.genres,
        same: listEquals,
        lockedReason: _canWrite
            ? null
            : context.tr('app.work.server_keeps_this'),
        words: (v) => v.join(', '),
        view: (ctx, v, editing) => v.isEmpty
            ? const NotSaid(textAlign: TextAlign.end)
            : Text(v.join(', ')),
        open: (anchor, draft, set) async {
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
    ];
    final scheme = Theme.of(context).colorScheme;
    // a row with a reason on it (Grimmory's dot) has something to say, empty or not
    bool blank(Widget row) => switch (row) {
      InlineText(:final value, :final limitedWhy) =>
        value.trim().isEmpty && limitedWhy == null,
      InlineDraft(:final limitedWhy) =>
        limitedWhy == null &&
            (row.key == const ValueKey('work-year')
                ? w.year == null
                : d.genres.isEmpty),
      _ => false,
    };
    // a row that has had a value while the page was open stays: clearing a field does not make it vanish
    _detailsKept.addAll([
      for (final r in rows)
        if (!blank(r)) r.key!,
    ]);
    final empty = [
      for (final r in rows)
        if (!_detailsKept.contains(r.key)) r,
    ];
    // one or two are not worth a press; more are a column of "not said" with nothing in it
    final folds = empty.length > 2;
    final shown = [
      for (final r in rows)
        if (!folds || _showEmptyDetails || !empty.contains(r)) r,
    ];
    final names = [
      for (final r in empty)
        switch (r) {
          InlineText(:final label) => label,
          InlineDraft(:final label) => label,
          _ => '',
        },
    ];
    return [
      for (var i = 0; i < shown.length; i++) ...[
        if (i > 0)
          Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
        shown[i],
      ],
      if (folds) ...[
        Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
        _emptyFieldsRow(context, names),
      ],
    ];
  }

  /// The last row of Details while several fields are empty: it shows them, and names the ones it is holding.
  Widget _emptyFieldsRow(BuildContext context, List<String> names) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      key: const ValueKey('work-empty-fields'),
      onTap: () => setState(() => _showEmptyDetails = !_showEmptyDetails),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(
                      _showEmptyDetails
                          ? 'app.work_page.hide_empty_fields'
                          : 'app.work_page.show_empty_fields',
                    ),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                  if (!_showEmptyDetails)
                    Text(
                      names.join(listComma(names)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            // as wide as a pencil, so the chevron stands in the pencils' column
            SizedBox(
              width: 40,
              child: Icon(
                _showEmptyDetails ? Ti.chevronUp : Ti.chevronDown,
                size: IconSizes.inline,
              ),
            ),
          ],
        ),
      ),
    );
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

  /// Rates the book. The stars change at once on the phone; the server, which keeps the rating and tells Grimmory, is told
  /// without holding the screen: a refusal comes back in its words, a server that cannot be reached is waited for.
  Future<void> _rate(int halves) async {
    final w = _work;
    if (w == null) return;
    await widget.store.setWorkRating(w.id, halves);
    await _load();
    await _sendRating(w, book: halves);
  }

  /// Rates the audiobook, the same way (Audiobookshelf is told).
  Future<void> _rateAudio(int halves) async {
    final w = _work;
    if (w == null) return;
    await widget.store.setWorkAudioRating(w.id, halves);
    await _load();
    await _sendRating(w, audio: halves);
  }

  Future<void> _sendRating(Work w, {int? book, int? audio}) async {
    final svc = WorkEditScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (svc == null || !svc.available) return;
    try {
      await svc.setRatings(w, book: book, audio: audio);
    } on ServerException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Whether the work has an audiobook the reader may rate: one is on a source or listed by the server, or the reader
  /// has listened or rated it.
  bool _hasAudio(Work w) =>
      w.kind == WorkKind.book &&
      (w.details.audioStatus.isNotEmpty ||
          w.details.audioRating > 0 ||
          w.details.audioInherited != null ||
          (w.details.formats?.any((f) => f.isAudio) ?? false));

  /// The stars of one rating, with whose they are in words beside them.
  Widget _ratingRow(
    BuildContext context, {
    required ShownRating? shown,
    required bool audio,
    required ValueChanged<int> onChanged,
  }) {
    final theme = Theme.of(context);
    final label = context.tr(
      audio ? 'app.work.rating_audio_label' : 'app.work.rating_book_label',
    );
    final inherited = shown != null && !shown.own;
    final note = !inherited && !audio
        ? null
        : Text(
            inherited
                ? context.tr('app.work.rating_inherited', {
                    'source': ratingSourceName(context, shown.source),
                    'stars': starsText(shown.halves),
                  })
                : label,
            key: inherited
                ? ValueKey('rating-inherited-${audio ? 'audio' : 'book'}')
                : null,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );
    final scaler = MediaQuery.textScalerOf(context);
    final lead = audio ? scaler.scale(IconSizes.dense) + 8 : 0.0;
    return LayoutBuilder(
      builder: (context, box) {
        // the words sit beside the stars while there is room to read them there, and under them where large text
        // has left a sliver
        final room =
            box.maxWidth - lead - scaler.scale(IconSizes.dense) * 5 - 8;
        final below = note != null && room < scaler.scale(130);
        final row = Row(
          spacing: 8,
          children: [
            if (audio)
              Icon(
                Ti.headphones,
                size: IconSizes.dense,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            // five stars wider than the row are drawn smaller, whole, never over its edge
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth - lead),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: RatingStars(
                  halves: shown?.halves ?? 0,
                  inherited: inherited,
                  semanticLabel: shown == null
                      ? null
                      : '$label: ${ratingTip(context, shown, audio: audio)}',
                  onChanged: onChanged,
                  size: IconSizes.dense,
                ),
              ),
            ),
            if (note != null && !below) Flexible(child: note),
          ],
        );
        if (!below) return row;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [row, note],
        );
      },
    );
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

  /// The sort: what it sorts by (a menu) and an arrow that flips the direction.
  Widget _sortPill(BuildContext context) => _arrangeChip<bool>(
    context,
    key: const ValueKey('work-sort-chip'),
    menuKey: const ValueKey('work-order'),
    tooltip: context.tr('app.work.order'),
    title: context.tr('common.filters.sort.aria'),
    choices: {
      true: context.tr('app.work.sort_position'),
      false: context.tr('app.work.sort_saved'),
    },
    value: _byPosition,
    onPicked: (v) => setState(() {
      _byPosition = v;
      _reverse = false;
    }),
    trailing: IconButton(
      key: const ValueKey('work-reverse'),
      tooltip: context.tr('app.work.reverse_order'),
      visualDensity: VisualDensity.compact,
      iconSize: IconSizes.dense,
      onPressed: () => setState(() => _reverse = !_reverse),
      icon: Icon(_reverse ? Ti.arrowUp : Ti.arrowDown),
    ),
  );

  Widget _groupPill(BuildContext context) => _arrangeChip<QuoteGroup>(
    context,
    key: const ValueKey('work-group-chip'),
    menuKey: const ValueKey('work-group'),
    tooltip: context.tr('app.board.group'),
    title: context.tr('app.board.group'),
    choices: {for (final v in QuoteGroup.values) v: context.tr(v.label)},
    value: _group,
    onPicked: (v) => setState(() {
      _group = v;
      _folded.clear();
    }),
  );

  /// How the list is arranged, one chip for each way: the sort and the group are drawn by this one function, so they
  /// are one height and each says what it is ("Sort: Position", as the Library says it).
  Widget _arrangeChip<T>(
    BuildContext context, {
    required Key key,
    required Key menuKey,
    required String tooltip,
    required String title,
    required Map<T, String> choices,
    required T value,
    required ValueChanged<T> onPicked,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    const height = BoxConstraints(minHeight: 40);
    return Material(
      key: key,
      elevation: Elevation.of(context),
      shadowColor: Elevation.shadowOf(context),
      color: scheme.surfaceContainerHigh,
      shape: StadiumBorder(side: BorderSide(color: scheme.outlineVariant)),
      child: ConstrainedBox(
        constraints: height,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: PopupMenuButton<T>(
                key: menuKey,
                tooltip: tooltip,
                onSelected: onPicked,
                itemBuilder: (_) => [
                  for (final c in choices.entries)
                    CheckItem<T>(
                      value: c.key,
                      checked: c.key == value,
                      child: Text(c.value),
                    ),
                ],
                child: ConstrainedBox(
                  constraints: height,
                  child: Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      14,
                      8,
                      trailing == null ? 14 : 6,
                      8,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text(
                        context.tr('app.works_view.title_x', {
                          'title': title,
                          'x': choices[value],
                        }),
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }

  /// The work's heart: filled when it is a favourite. It is the server's, so it works when the work is on the
  /// server and the phone is paired; otherwise it shows and does nothing. A plain glyph beside the stars, not a
  /// button in a circle of its own.
  Widget _heart(BuildContext context, Work w) {
    final scheme = Theme.of(context).colorScheme;
    final svc = WorkEditScope.of(context);
    final can = svc != null && svc.available && w.serverId != null;
    final on = w.details.favorite;
    return IconButton(
      key: const ValueKey('work-heart'),
      tooltip: context.tr('app.work.favourite'),
      visualDensity: VisualDensity.compact,
      iconSize: IconSizes.dense,
      onPressed: can ? _toggleFavourite : null,
      icon: Icon(
        on ? Ti.heartFilled : Ti.heart,
        color: on ? scheme.primary : scheme.onSurfaceVariant,
      ),
    );
  }

  /// The cover at the hero's left; the work's monogram, as a shelf draws it, where there is none.
  Widget _thumb(BuildContext context, Work w, [double squeeze = 0]) {
    final width = 72 - 32 * squeeze, height = 100 - 44 * squeeze;
    final tile = MonogramCover(work: w, width: width, height: height);
    final canChange =
        w.serverId != null &&
        (CoverScope.of(context) != null ||
            WorkEditScope.of(context)?.available == true);
    final small = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: width,
        height: height,
        child: w.cover.isEmpty
            ? tile
            // the owner's: the work page shows the cover as the server holds it, never a small copy (ADR-0073)
            : WorkCover(
                work: w,
                width: width,
                height: height,
                fallback: tile,
                original: true,
              ),
      ),
    );
    if (w.cover.isEmpty && !canChange) return small;
    return Semantics(
      button: true,
      label: context.tr('app.work.show_the_cover'),
      child: GestureDetector(
        key: const ValueKey('work-cover'),
        onTap: () => w.cover.isEmpty
            ? _chooseCover()
            : showImageViewer(
                context,
                title: w.title,
                image: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: OriginalCover(
                    work: w,
                    fallback: MonogramCover(work: w, width: 240, height: 360),
                  ),
                ),
                actions: [
                  if (canChange)
                    ViewerAction(
                      context.tr('app.work.change_the_cover'),
                      _chooseCover,
                      icon: Ti.photo,
                    ),
                ],
              ),
        child: small,
      ),
    );
  }

  Widget _pill(
    BuildContext context, {
    required String label,
    IconData? icon,
    required VoidCallback onPressed,
  }) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: icon == null ? null : Icon(icon, size: IconSizes.inline),
    label: Text(label),
  );

  /// "Delete this work", the last thing on the page, after the quotes: what cannot be taken back is not in the path
  /// of a reader on the way to them.
  Widget _deleteRow(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        key: const ValueKey('work-delete'),
        onPressed: _delete,
        style: dangerOutlinedStyle(context),
        icon: const Icon(Ti.trash, size: IconSizes.inline),
        label: Text(context.tr('app.work_page.delete_this')),
      ),
    ),
  );

  /// What is done to the work as a whole, as buttons on the page where it used to be a menu.
  /// Links: the pages the record's own ids address, then what was pasted, as chips; the pencil edits the pasted ones and
  /// "Find it online" (to pin a source) sits with them.
  List<Widget> _linksSection(BuildContext context) {
    final pasted = (_record?['links'] as String?) ?? '';
    // a site the reader has already pasted a page for is not offered again from an id
    final hosts = {for (final l in parseLinks(pasted)) Uri.parse(l.url).host};
    final derived = [
      for (final u in derivedWorkLinks(_record))
        if (!hosts.contains(Uri.parse(u).host)) u,
    ];
    final all = [...derived, pasted].join('\n');
    final has = parseLinks(all).isNotEmpty;
    final edit = WorkEditScope.of(context)?.available == true;
    if (!_canWrite && !has) return const [];
    return [
      DetailLabel(context.tr('common.field.links.label')),
      if (has)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: LinkChips(all),
        ),
      DetailCard(
        child: InlineText(
          key: const ValueKey('work-links'),
          label: context.tr('common.field.links.label'),
          value: pasted,
          multiline: true,
          stacked: true,
          caps: TextCapitalization.none,
          lockedReason: _canWrite
              ? null
              : context.tr('app.work.server_keeps_this'),
          onSave: (v) => _saveDetail(links: v),
        ),
      ),
      if (_work?.serverId != null && edit)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            children: [
              _pill(
                context,
                label: context.tr('app.work.find_it_online'),
                onPressed: _findOnline,
              ),
            ],
          ),
        ),
    ];
  }

  /// KOReader shelves are for books, and for a phone that has no server to keep them they are shown and greyed (ADR-0098).
  bool _koreaderOffered(BuildContext context, Work w) {
    final k = KoreaderScope.of(context);
    final isBook = w.kind == WorkKind.book || w.kind == WorkKind.other;
    return k != null && isBook && k.offered;
  }

  /// "KOReader": opens the list of devices to put this book on or take it off. A book the server does not hold yet, or a
  /// phone with no server, gets the page's usual reason instead (the button is greyed, and pressing it says why).
  Widget _koreaderPill(BuildContext context, Work w) {
    final k = KoreaderScope.of(context)!;
    final id = w.serverId;
    final usable = k.shelfAvailable && id != null;
    final grey = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.38);
    return Builder(
      builder: (anchor) => OutlinedButton.icon(
        key: const ValueKey('work-shelf'),
        onPressed: () {
          if (usable) {
            offerKoreaderShelf(anchor, k, bookId: id);
          } else {
            ScaffoldMessenger.of(anchor)
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(
                  content: Text(context.tr('app.work.server_keeps_this')),
                ),
              );
          }
        },
        icon: Icon(Ti.bookmark, size: IconSizes.inline),
        label: Text(context.tr('common.action.shelf.label')),
        style: usable
            ? null
            : OutlinedButton.styleFrom(
                foregroundColor: grey,
                side: BorderSide(color: grey),
              ),
      ),
    );
  }

  Widget _pageActions(BuildContext context, Work w) {
    final onServer = w.serverId != null;
    final rules = ContextRulesScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (onServer && rules?.available == true)
            _pill(
              context,
              label: context.tr('app.work.context_around_its_quotes'),
              onPressed: () => showWorkContextRule(context, rules!, w),
            ),
          if (_koreaderOffered(context, w)) _koreaderPill(context, w),
          _pill(
            context,
            label: context.tr('common.action.share.label'),
            icon: Ti.share2,
            onPressed: () => shareLibrary(
              context,
              store: widget.store,
              picker: widget.picker,
              work: w,
            ),
          ),
          // last, since it draws nothing for most books: in the middle of the row it left a double gap
          OpenInKoreaderPill(
            workId: w.id,
            files: ListenScope.of(context)?.bookFiles,
            formats: [
              for (final f in w.details.formats ?? const <FileFormat>[])
                if (!f.isAudio) f.name,
            ],
          ),
        ],
      ),
    );
  }

  Widget _hero(BuildContext context, Work w) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ratingRow(
                        context,
                        shown: w.details.bookRating,
                        audio: false,
                        onChanged: _rate,
                      ),
                    ),
                    _heart(context, w),
                  ],
                ),
                if (_hasAudio(w))
                  _ratingRow(
                    context,
                    shown: w.details.audioShown,
                    audio: true,
                    onChanged: _rateAudio,
                  ),
                if (w.details.providerRatings?.isNotEmpty ?? false)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      key: const ValueKey('work-sites-rating'),
                      context.tr('app.work.sites_rating', {
                        'list': providerLine(w.details.providerRatings!),
                      }),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ShelfButton(
                      work: w,
                      store: widget.store,
                      onChanged: _load,
                      pill: true,
                    ),
                    WorkFormats(work: w, quotes: _quotes.length),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Read 37 quotes" beside "Add a quote", then the quiet line of favourites, which narrows the list below to them.
  Widget _primary(BuildContext context, Work w, int favourites) {
    final scheme = Theme.of(context).colorScheme;
    final n = _quotes.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (n > 0)
                FilledButton.icon(
                  key: const ValueKey('work-read-quotes'),
                  onPressed: _read,
                  icon: const Icon(Ti.quote, size: IconSizes.inline),
                  label: Text(trn('app.work_page.read_n', n)),
                ),
              OutlinedButton.icon(
                key: const ValueKey('work-add-quote'),
                onPressed: _addQuote,
                icon: const Icon(Ti.plus, size: IconSizes.inline),
                label: Text(context.tr('app.work.add_a_quote')),
              ),
              WorkPlayButton(work: w),
            ],
          ),
        ),
        // a filter that would show nothing is not offered until there is a favourite to show
        if (n > 0 && (favourites > 0 || _onlyFavourites))
          Padding(
            // a text button keeps 12 inside its edge, so its heart lines up with the page's 16
            padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
            child: TextButton.icon(
              key: const ValueKey('work-favourites'),
              onPressed: () =>
                  setState(() => _onlyFavourites = !_onlyFavourites),
              style: TextButton.styleFrom(
                foregroundColor: _onlyFavourites
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
              icon: Icon(
                _onlyFavourites ? Ti.heartFilled : Ti.heart,
                size: IconSizes.inline,
              ),
              label: Text(countWords('favourite', favourites)),
            ),
          ),
      ],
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
    final v = _view();
    final favourites = v.favourites;
    final chapters = v.chapters;
    final ordered = v.ordered;
    final sections = v.sections;
    // the long tail as rows, not widgets: a group (its heading) or a quote; the widgets are made as they are reached
    final rows = <Object>[
      if (_loaded)
        for (final s in sections) ...[
          if (_heading(s.key).isNotEmpty) s,
          if (!(_heading(s.key).isNotEmpty && _folded.contains(s.key)))
            ...s.quotes,
        ],
      if (_loaded && !_selecting) _PageEnd.delete,
    ];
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
              if (w.year != null)
                workYearText(context, w.year!, circa: w.yearCirca),
              if (w.language.isNotEmpty) languageName(w.language),
            ].join(' · '),
      squeezedSubtitle: w == null
          ? null
          : [
              if (w.creator.trim().isNotEmpty) w.creator.trim(),
              if (w.year != null)
                workYearText(context, w.year!, circa: w.yearCirca),
            ].join(' · '),
      leading: w == null || !_loaded
          ? null
          : (context, squeeze) => _thumb(context, w, squeeze),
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
      // the quotes, a group's heading before its own, built only as they scroll into view
      itemCount: rows.length,
      itemBuilder: (context, i) => switch (rows[i]) {
        final QuoteSection s => _groupHeader(s),
        final Quote q => _tile(q),
        _PageEnd.delete => _deleteRow(context),
        _ => const SizedBox.shrink(),
      },
      children: !_loaded
          ? const [
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ]
          : [
              _hero(context, w!),
              // the row keeps its own 16 each side, as every inline field does: no more here, or the chips start
              // further in than the stars and buttons above and below them
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: InlineDraft<String>(
                  key: const ValueKey('work-creator'),
                  label: creatorLabel(w.kind),
                  // with no one named the row says what is missing, as every other empty row on the page does
                  showLabel: w.creator.trim().isEmpty,
                  saved: w.creator,
                  view: (ctx, v, editing) => v.trim().isEmpty
                      ? const NotSaid()
                      : CreatorPills(
                          names: creditNames(v),
                          onTap: (f) => Navigator.of(context).pop(f),
                        ),
                  open: (anchor, draft, set) async {
                    final got = await askText(
                      context,
                      title: creatorLabel(w.kind),
                      label: creatorLabel(w.kind),
                      action: context.tr('common.action.save.label'),
                      initial: draft,
                    );
                    if (got != null) set(got.trim());
                  },
                  onSave: (v) => _saveLocal((w) => w.toDraft(creator: v)),
                ),
              ),
              _primary(context, w, favourites),
              DetailLabel(context.tr('app.person.about')),
              DetailCard(
                child: InlineText(
                  key: const ValueKey('work-description'),
                  limitedWhy: w.details.limitedWhy('description'),
                  rich: true,
                  label: context.tr('common.field.description.label'),
                  value: w.details.description,
                  multiline: true,
                  stacked: true,
                  lockedReason: _canWrite
                      ? null
                      : context.tr('app.work.server_keeps_this'),
                  onSave: (v) => _saveDetail(description: v),
                ),
              ),
              DetailLabel(
                context.tr('app.work.details'),
                trailing:
                    w.serverId != null &&
                        MetadataScope.of(context)?.available == true
                    ? TextButton(
                        key: const ValueKey('work-fetch-metadata'),
                        onPressed: _fetchMetadata,
                        child: Text(context.tr('app.work.fetch_metadata')),
                      )
                    : null,
              ),
              DetailCard(child: Column(children: _detailRows(context, w))),
              WorkDetailsSection(
                showOverview: false,
                chips: true,
                work: w,
                onFilter: (f) => Navigator.of(context).pop(f),
                onChanged: _refetchDetails,
              ),
              ..._linksSection(context),
              _pageActions(context, w),
              ImportsWaiting.forWork(w.serverId),
              WorkBookmarks(workId: w.id, onAdded: _load),
              // how many quotes is on "Read 37 quotes" above, and the favourites on their button: said once each
              if (_quotes.isNotEmpty)
                DetailLabel(
                  context.tr('search.section.quotes.title'),
                  trailing: chapters > 0
                      ? Text(
                          countWords('chapter', chapters),
                          style: text.labelSmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        )
                      : null,
                ),
              // a chip that does not fit beside the other goes under it, so both are read whole at any text size
              if (_quotes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [_sortPill(context), _groupPill(context)],
                  ),
                ),
              // where the list's heading stands, and in a heading's type: in body text straight under the page's
              // actions it read as a note on the buttons above it (F-055)
              if (_quotes.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
                  child: Text(
                    context.tr('app.work.no_quotes_saved'),
                    style: text.titleSmall?.copyWith(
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
            ],
    );
  }

  /// The quotes as the page lays them out: counted, ordered and grouped. Worked out again only when the quotes or the
  /// way they are shown change, not on every redraw: a selection redraws the page at each press, and a work of five
  /// thousand quotes sorted afresh each time made every press wait.
  ({
    int favourites,
    int chapters,
    List<Quote> ordered,
    List<QuoteSection> sections,
  })
  _view() {
    final key = (_quotes, _onlyFavourites, _byPosition, _reverse, _group);
    final kept = _viewKept;
    if (kept != null &&
        identical(kept.key.$1, key.$1) &&
        kept.key.$2 == key.$2 &&
        kept.key.$3 == key.$3 &&
        kept.key.$4 == key.$4 &&
        kept.key.$5 == key.$5) {
      return kept.view;
    }
    final shown = _onlyFavourites
        ? _quotes.where((q) => q.favorite).toList()
        : _quotes;
    final ordered = _byPosition
        ? (_reverse
              ? orderQuotes(shown, QuoteOrder.reading).reversed.toList()
              : orderQuotes(shown, QuoteOrder.reading))
        : orderQuotes(shown, _reverse ? QuoteOrder.oldest : QuoteOrder.newest);
    final view = (
      favourites: _quotes.where((q) => q.favorite).length,
      chapters: {
        for (final q in _quotes)
          if (q.chapter.trim().isNotEmpty) q.chapter.trim(),
      }.length,
      ordered: ordered,
      sections: sectionQuotes(ordered, _group),
    );
    _viewKept = (key: key, view: view);
    return view;
  }

  ({
    (List<Quote>, bool, bool, bool, QuoteGroup) key,
    ({
      int favourites,
      int chapters,
      List<Quote> ordered,
      List<QuoteSection> sections,
    })
    view,
  })?
  _viewKept;

  Widget _groupHeader(QuoteSection s) {
    final key = s.key;
    return GroupHeader(
      key: ValueKey('quote-group-$key'),
      title: _heading(key),
      count: _group == QuoteGroup.chapter ? null : s.quotes.length,
      collapsed: _folded.contains(key),
      onToggle: () => setState(() {
        if (!_folded.remove(key)) _folded.add(key);
      }),
      leading: _group == QuoteGroup.colour
          ? CircleAvatar(radius: 6, backgroundColor: quoteColour(key))
          : null,
    );
  }
}
