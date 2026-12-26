import '../text/rich_description.dart';

import 'package:flutter/material.dart';

import '../api/server_call.dart';
import '../detail/detail_frame.dart';
import '../detail/inline_edit.dart';
import '../theme/icon_sizes.dart';
import '../library/models.dart';
import '../library/quote_chips.dart';
import '../lookup/lookups.dart';
import '../lookup/notes.dart';
import '../people/people_directory.dart';
import '../people/people_service.dart';
import '../people/picture.dart';
import '../tools/work_edit_service.dart';
import '../widgets/text_prompt.dart';
import 'person_screen.dart';
import '../l10n/l10n.dart';
import '../widgets/outcome.dart';
import '../theme/tabler.dart';
import '../theme/elevation.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/dialogs.dart';

/// What the server knows about a work, laid out under its title: description, genres, the small facts (publisher,
/// pages, ISBN, series) and the cast or characters. Draws nothing for a work with nothing to show.
class WorkDetailsSection extends StatefulWidget {
  const WorkDetailsSection({
    super.key,
    required this.work,
    this.onFilter,
    this.onChanged,
    this.showOverview = true,
    this.chips = false,
  });

  final Work work;

  /// Draws the description, genres and small facts. A page that edits them in rows of its own turns this off and
  /// leaves the cast here.
  final bool showOverview;

  /// Draws the cast as the popup does: a captioned section of wrapped face chips, with no menu beside it. A press opens
  /// the person's page; a long press opens the row's own menu, and what adds rows sits at the end of the chips.
  final bool chips;

  /// Called after a cast change was written to the server, so the page can fetch the work again and redraw; null
  /// (or no server to write to) leaves the cast read-only.
  final Future<void> Function()? onChanged;

  /// Called when a person's page asks for the library filtered by a name; null makes a cast row do nothing.
  final ValueChanged<ChipFilter>? onFilter;

  @override
  State<WorkDetailsSection> createState() => _WorkDetailsSectionState();
}

/// How many cast members show before "Show all".
const castShown = 8;

class _WorkDetailsSectionState extends State<WorkDetailsSection> {
  bool _moreText = false;
  bool _allCast = false;

  /// The cast's edit mode: chips open their row to edit and wear a cross to remove, and what adds or fetches rows shows.
  bool _editCast = false;

  bool get _editable =>
      widget.onChanged != null &&
      widget.work.serverId != null &&
      WorkEditScope.of(context)?.available == true;

  bool get _isBook =>
      widget.work.kind == WorkKind.book || widget.work.kind == WorkKind.other;

  /// Whether a film's, show's or game's cast can still be fetched with no server to write to: this phone reads it
  /// (ADR-0157). A book's cast has no source.
  bool get _phoneFetches =>
      !_isBook &&
      !_editable &&
      widget.onChanged != null &&
      (WorkEditScope.of(context) as Object?) is PhoneLooks;

  /// Runs one write on the server and, when it took, has the page fetch the work again. A refusal is said in the
  /// server's own words and nothing is redrawn. [lookup] is a fetch, which this phone may have made and says so.
  Future<void> _write(
    Future<void> Function(WorkEditService s) op, {
    bool lookup = false,
  }) async {
    final service = WorkEditScope.of(context);
    if (service == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final keys = keysAction(context);
    final phone = context.tr('app.lookup.by_phone');
    final before = widget.work.details.cast;
    try {
      await op(service);
    } on ServerException catch (e) {
      _refused(messenger, e, keys, fetching: lookup);
      return;
    }
    if (!mounted) return;
    await widget.onChanged!();
    if (lookup) await _saidFetched(messenger, service, before, phone);
  }

  void _refused(
    ScaffoldMessengerState messenger,
    ServerException e,
    SnackBarAction? keys, {
    bool fetching = false,
  }) => sayOutcome(
    messenger,
    fetching ? notFetchedWords(e) : e.message,
    action: e is LookupProblem && e.needsKey ? keys : null,
  );

  /// Says whether the fetched cast added anything to [before], and where this phone did the looking, that too.
  Future<void> _saidFetched(
    ScaffoldMessengerState messenger,
    WorkEditService service,
    List<CastMember> before,
    String phone,
  ) async {
    // the page hands the work it read again down with its next frame
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final Object s = service;
    final byPhone = s is PhoneLooks && s.foundByPhone;
    sayOutcome(
      messenger,
      fetchedWords([
        if (castGrew(before, widget.work.details.cast))
          context.tr('app.metadata_tools.field_cast'),
      ]),
      notes: [if (byPhone) phone, if (byPhone) s.warning],
    );
  }

  Future<void> _editRow([CastMember? row]) async {
    final got = await showDialog<({String character, String actor})>(
      context: context,
      builder: (_) => _CastRowDialog(row: row, withActor: !_isBook),
    );
    if (got == null || !mounted) return;
    if (row == null) {
      await _write(
        (s) =>
            s.addCast(widget.work, character: got.character, actor: got.actor),
      );
    } else {
      await _write(
        (s) => s.editCast(row.id, character: got.character, actor: got.actor),
      );
    }
  }

  /// Asks TheTVDB for the cast. A title with no TheTVDB id of its own is asked for one (its number in the address on
  /// thetvdb.com), and the same call is made again with it.
  Future<void> _fromTvdb() async {
    final service = WorkEditScope.of(context);
    if (service == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final keys = keysAction(context);
    final tr = context.tr;
    final before = widget.work.details.cast;
    try {
      try {
        await service.fetchCastFromTvdb(widget.work);
      } on NeedsTvdbId {
        if (!mounted) return;
        final raw = await askText(
          context,
          title: tr('app.cast.tvdb_id_title'),
          label: tr('app.cast.tvdb_id_label'),
          action: tr('app.cast.fetch'),
          keyboard: TextInputType.number,
        );
        if (raw == null) return;
        final id = int.tryParse(raw);
        if (id == null || id <= 0) {
          messenger
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(content: Text(tr('app.cast.tvdb_id_not_a_number'))),
            );
          return;
        }
        await service.fetchCastFromTvdb(widget.work, tvdbId: id);
      }
    } on ServerException catch (e) {
      _refused(messenger, e, keys, fetching: true);
      return;
    }
    if (!mounted) return;
    await widget.onChanged!();
    await _saidFetched(messenger, service, before, tr('app.lookup.by_phone'));
  }

  Future<void> _fromImdb() async {
    final link = await showDialog<String>(
      context: context,
      builder: (_) => const _ImdbDialog(),
    );
    if (link == null || !mounted) return;
    await _write((s) => s.fetchCastFromImdb(widget.work, link), lookup: true);
  }

  Widget _castMenu(BuildContext context) => PopupMenuButton<String>(
    icon: const Icon(Ti.dotsVertical),
    tooltip: context.tr('app.cast.menu'),
    onSelected: (v) {
      switch (v) {
        case 'add':
          _editRow();
        case 'tvdb':
          _fromTvdb();
        case 'imdb':
          _fromImdb();
      }
    },
    itemBuilder: (_) => [
      PopupMenuItem(
        value: 'add',
        child: Text(
          context.tr(_isBook ? 'app.cast.add_character' : 'app.cast.add_cast'),
        ),
      ),
      if (!_isBook) ...[
        PopupMenuItem(
          value: 'tvdb',
          child: Text(context.tr('app.cast.fetch_tvdb')),
        ),
        PopupMenuItem(
          value: 'imdb',
          child: Text(context.tr('app.cast.fetch_imdb')),
        ),
      ],
    ],
  );

  Widget _rowMenu(BuildContext context, CastMember c) =>
      PopupMenuButton<String>(
        icon: const Icon(Ti.dotsVertical),
        tooltip: context.tr('app.cast.row_menu'),
        onSelected: (v) {
          switch (v) {
            case 'edit':
              _editRow(c);
            case 'remove':
              _write((s) => s.removeCast(c.id));
            case 'performer':
              _write((s) => s.removeCastActor(c.id));
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'edit',
            child: Text(context.tr('common.action.edit.label')),
          ),
          if (!_isBook && c.actor.isNotEmpty)
            PopupMenuItem(
              value: 'performer',
              child: Text(context.tr('app.cast.remove_performer')),
            ),
          PopupMenuItem(
            value: 'remove',
            child: Text(context.tr('common.action.remove.label')),
          ),
        ],
      );

  /// A face's stand-in while the directory has none: the picture this phone found for the row, else [initial].
  Widget _standIn(CastMember c, double radius, Widget initial) {
    final name = c.characterImageUrl.isNotEmpty && c.characterImage.isNotEmpty
        ? c.characterImage
        : c.actorImageUrl.isNotEmpty
        ? c.actorImage
        : '';
    return name.isEmpty
        ? initial
        : StoredPicture(
            name: name,
            width: radius * 2,
            height: radius * 2,
            circle: true,
            fallback: initial,
          );
  }

  /// One cast row: the character's picture (or the actor's), then "Actor as Character". A press opens the page of
  /// the character, or of the actor where the part has no character.
  Widget _castRow(BuildContext context, CastMember c) {
    final scheme = Theme.of(context).colorScheme;
    final label = c.actor.isEmpty
        ? c.character
        : c.character.isEmpty
        ? c.actor
        : '${c.actor} as ${c.character}';
    final chip = c.character.isEmpty
        ? QuoteChip(ChipKind.speaker, c.actor)
        : QuoteChip(ChipKind.character, c.character, c.actor);
    final initial = (c.character.isEmpty ? c.actor : c.character).trim();
    final opens =
        widget.onFilter != null && PeopleServiceScope.of(context) != null;
    return InkWell(
      onTap: opens
          ? () =>
                openPersonPage(context, chip: chip, onFilter: widget.onFilter!)
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            PersonFace(
              chip: chip,
              radius: 16,
              fallback: _standIn(
                c,
                16,
                CircleAvatar(
                  radius: 16,
                  backgroundColor: scheme.tertiaryContainer,
                  child: Text(
                    initial.isEmpty
                        ? '?'
                        : initial.characters.first.toUpperCase(),
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: scheme.onTertiaryContainer),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
            if (_editable && c.id > 0) _rowMenu(context, c),
          ],
        ),
      ),
    );
  }

  /// The row's menu, floated where the chip is.
  Future<void> _rowMenuAt(BuildContext chipContext, CastMember c) async {
    final box = chipContext.findRenderObject() as RenderBox;
    final overlay =
        Overlay.of(chipContext).context.findRenderObject() as RenderBox;
    final at = RelativeRect.fromRect(
      box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
      Offset.zero & overlay.size,
    );
    final v = await showMenu<String>(
      context: chipContext,
      position: at,
      items: [
        PopupMenuItem(
          value: 'edit',
          child: Text(context.tr('common.action.edit.label')),
        ),
        if (!_isBook && c.actor.isNotEmpty)
          PopupMenuItem(
            value: 'performer',
            child: Text(context.tr('app.cast.remove_performer')),
          ),
        PopupMenuItem(
          value: 'remove',
          child: Text(context.tr('common.action.remove.label')),
        ),
      ],
    );
    switch (v) {
      case 'edit':
        await _editRow(c);
      case 'remove':
        await _write((s) => s.removeCast(c.id));
      case 'performer':
        await _write((s) => s.removeCastActor(c.id));
    }
  }

  /// One cast member as a chip: their face, then "Actor as Character" (the character alone for a book).
  Widget _castChip(BuildContext context, CastMember c) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = c.actor.isEmpty
        ? c.character
        : c.character.isEmpty
        ? c.actor
        : '${c.actor} as ${c.character}';
    final chip = c.character.isEmpty
        ? QuoteChip(ChipKind.speaker, c.actor)
        : QuoteChip(ChipKind.character, c.character, c.actor);
    final initial = (c.character.isEmpty ? c.actor : c.character).trim();
    final opens =
        widget.onFilter != null && PeopleServiceScope.of(context) != null;
    return Builder(
      builder: (chipContext) => Material(
        elevation: Elevation.of(context),
        shadowColor: Elevation.shadowOf(context),
        color: scheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: _editCast && c.id > 0
              ? () => _editRow(c)
              : opens
              ? () => openPersonPage(
                  context,
                  chip: chip,
                  onFilter: widget.onFilter!,
                )
              : null,
          onLongPress: _editable && c.id > 0
              ? () => _rowMenuAt(chipContext, c)
              : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PersonFace(
                  chip: chip,
                  radius: 14,
                  fallback: _standIn(
                    c,
                    14,
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: scheme.tertiaryContainer,
                      child: Text(
                        initial.isEmpty
                            ? '?'
                            : initial.characters.first.toUpperCase(),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(label, style: theme.textTheme.labelLarge)),
                if (_editCast && c.id > 0) ...[
                  const SizedBox(width: 4),
                  InkResponse(
                    onTap: () => _write((s) => s.removeCast(c.id)),
                    radius: 14,
                    child: Tooltip(
                      message:
                          '${context.tr('common.action.remove.label')} $label',
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Ti.x,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A fetch chip whose words wrap at large text. A chip measures its label's height at a width of its own, so the
  /// label is held to a width short of the screen's for the two to agree.
  Widget _fetchChip(
    BuildContext context,
    String label,
    VoidCallback onPressed,
  ) => ActionChip(
    label: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width - 88,
      ),
      child: Text(
        context.tr(label),
        softWrap: true,
        maxLines: 3,
        overflow: TextOverflow.visible,
      ),
    ),
    onPressed: onPressed,
  );

  Widget _chipsView(BuildContext context) {
    final d = widget.work.details;
    final editable = _editable || _phoneFetches;
    if (d.cast.isEmpty && !editable) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cast = _allCast ? d.cast : d.cast.take(castShown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailLabel(
          _isBook
              ? context.tr('stats.breakdown.characters.label')
              : context.tr('common.field.cast.label'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (d.cast.isNotEmpty)
                Text(
                  context.tr('app.work_page.n_named', {'n': d.cast.length}),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (editable)
                _editCast
                    ? IconButton(
                        key: const ValueKey('cast-edit'),
                        visualDensity: VisualDensity.compact,
                        tooltip: context.tr('common.action.done.label'),
                        icon: const Icon(Ti.check, size: IconSizes.inline),
                        onPressed: () => setState(() => _editCast = false),
                      )
                    : PencilKey(
                        key: const ValueKey('cast-edit'),
                        label: _isBook
                            ? context.tr('stats.breakdown.characters.label')
                            : context.tr('common.field.cast.label'),
                        onPressed: () => setState(() => _editCast = true),
                      ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ChipWrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final c in cast) BarePill(child: _castChip(context, c)),
              if (d.cast.length > castShown)
                ActionChip(
                  label: Text(
                    _allCast
                        ? context.tr('app.dashboard.show_fewer')
                        : context.tr('app.work_details.show_all_n', {
                            'n': d.cast.length,
                          }),
                  ),
                  onPressed: () => setState(() => _allCast = !_allCast),
                ),
              if (editable && _editCast) ...[
                // a row typed by hand is the server's to keep
                if (_editable)
                  ActionChip(
                    avatar: const Icon(Ti.plus, size: 16),
                    label: Text(
                      context.tr(
                        _isBook
                            ? 'app.cast.add_character'
                            : 'app.cast.add_cast',
                      ),
                    ),
                    onPressed: _editRow,
                  ),
                if (!_isBook) ...[
                  _fetchChip(context, 'app.cast.fetch_tvdb', _fromTvdb),
                  _fetchChip(context, 'app.cast.fetch_imdb', _fromImdb),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.work.details;
    if (widget.chips) return _chipsView(context);
    if (d.isEmpty && !_editable) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final isBook =
        widget.work.kind == WorkKind.book || widget.work.kind == WorkKind.other;
    final facts = <(String, String)>[
      if (d.subtitle.isNotEmpty)
        (context.tr('common.field.subtitle.label'), d.subtitle),
      if (d.series.isNotEmpty)
        (context.tr('common.field.series.label'), d.series),
      if (d.publisher.isNotEmpty)
        (context.tr('common.field.publisher.label'), d.publisher),
      if (d.pages > 0) (context.tr('common.field.pages.label'), '${d.pages}'),
      if (d.isbn.isNotEmpty) ('ISBN', d.isbn),
    ];
    final cast = _allCast ? d.cast : d.cast.take(castShown).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showOverview && d.description.isNotEmpty) ...[
            RichDescription(
              d.description,
              maxLines: _moreText ? null : 6,
              overflow: _moreText ? null : TextOverflow.ellipsis,
            ),
            if (plainText(d.description).length > 280)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _moreText = !_moreText),
                  child: Text(
                    _moreText
                        ? context.tr('common.action.show-less.label')
                        : context.tr('context.more'),
                  ),
                ),
              ),
          ],
          if (widget.showOverview && d.genres.isNotEmpty) ...[
            const SizedBox(height: 8),
            ChipWrap(
              children: [for (final g in d.genres) Chip(label: Text(g))],
            ),
          ],
          if (widget.showOverview && facts.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final f in facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 92,
                      child: Text(f.$1, style: theme.textTheme.labelLarge),
                    ),
                    Expanded(child: Text(f.$2)),
                  ],
                ),
              ),
          ],
          if (d.cast.isNotEmpty || _editable) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isBook
                        ? context.tr('stats.breakdown.characters.label')
                        : context.tr('common.field.cast.label'),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (_editable) _castMenu(context),
              ],
            ),
            const SizedBox(height: 4),
            for (final c in cast) _castRow(context, c),
            if (d.cast.length > castShown)
              TextButton(
                onPressed: () => setState(() => _allCast = !_allCast),
                child: Text(
                  _allCast
                      ? context.tr('app.dashboard.show_fewer')
                      : context.tr('app.work_details.show_all_n', {
                          'n': d.cast.length,
                        }),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Asks for one cast row: the character and, for a film or show, who played them.
class _CastRowDialog extends StatefulWidget {
  const _CastRowDialog({required this.row, required this.withActor});

  final CastMember? row;
  final bool withActor;

  @override
  State<_CastRowDialog> createState() => _CastRowDialogState();
}

class _CastRowDialogState extends State<_CastRowDialog> {
  late final _character = TextEditingController(text: widget.row?.character);
  late final _actor = TextEditingController(text: widget.row?.actor);

  @override
  void dispose() {
    _character.dispose();
    _actor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        context.tr(
          widget.row == null ? 'app.cast.add_title' : 'app.cast.edit_title',
        ),
      ),
      content: DialogFields(
        children: [
          TextField(
            controller: _character,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: context.tr('common.field.character.label'),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (widget.withActor)
            TextField(
              controller: _actor,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: context.tr('common.field.actor.label'),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          // the server refuses a row with no character
          onPressed: _character.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop((
                  character: _character.text.trim(),
                  actor: _actor.text.trim(),
                )),
          child: Text(context.tr('common.action.save.label')),
        ),
      ],
    );
  }
}

/// Asks for the IMDb title the cast is to come from.
class _ImdbDialog extends StatefulWidget {
  const _ImdbDialog();

  @override
  State<_ImdbDialog> createState() => _ImdbDialogState();
}

class _ImdbDialogState extends State<_ImdbDialog> {
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('app.cast.fetch_imdb')),
      content: TextField(
        controller: _link,
        autofocus: true,
        keyboardType: TextInputType.url,
        textCapitalization: TextCapitalization.none,
        decoration: InputDecoration(
          labelText: context.tr('app.cast.imdb_link'),
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          onPressed: _link.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_link.text.trim()),
          child: Text(context.tr('app.cast.fetch')),
        ),
      ],
    );
  }
}
