import 'package:flutter/material.dart';

import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../lookup/lookups.dart' show LookupProblem;
import '../lookup/notes.dart';
import '../library/models.dart';
import '../theme/icon_sizes.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import '../tools/cover_search.dart' show coverSourceName;
import '../tools/work_edit_service.dart';
import '../text/partial_date.dart';
import '../widgets/date_field.dart';
import '../widgets/large_text.dart';
import '../widgets/lookup_form.dart';
import '../widgets/page_foot.dart';
import '../widgets/row_card.dart';
import 'library_widgets.dart' show EmptyState;

/// Lists what the server's catalogues say a work might be, and links the one the reader picks. Pops true once the
/// server has taken the link. Where nothing is found, the words searched by are there to be changed and searched
/// again; they are only searched by, never saved to the work.
class WorkSourceScreen extends StatefulWidget {
  const WorkSourceScreen({
    super.key,
    required this.work,
    required this.service,
  });

  final Work work;
  final WorkEditService service;

  @override
  State<WorkSourceScreen> createState() => _WorkSourceScreenState();
}

class _WorkSourceScreenState extends State<WorkSourceScreen> {
  List<SourceCandidate>? _found;
  String? _error;

  /// Whether a key typed on the keys screen would help with [_error].
  bool _needsKey = false;
  bool _linking = false;
  bool _busy = false;

  /// Set once a search has come back with nothing, and kept: the fields stay while the reader tries other words.
  bool _form = false;

  bool get _isBook =>
      widget.work.kind == WorkKind.book || widget.work.kind == WorkKind.other;

  late final _title = TextEditingController(text: widget.work.title);
  late final _creator = TextEditingController(text: widget.work.creator);
  late final _isbn = TextEditingController(text: widget.work.details.isbn);
  late final _year = DateController(
    DateSpec.searchYear,
    date: (widget.work.year ?? 0) > 0 ? '${widget.work.year}' : '',
  );

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _title.dispose();
    _creator.dispose();
    _isbn.dispose();
    _year.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_form && !_isBook && !_year.check()) return;
    setState(() {
      _busy = true;
      _error = null;
      _found = null;
    });
    final asked = !_form
        ? widget.work
        : widget.work.askingAs(
            title: _title.text.trim(),
            creator: _isBook ? _creator.text.trim() : widget.work.creator,
            isbn: _isBook ? _isbn.text.trim() : widget.work.details.isbn,
            year: _isBook
                ? widget.work.year
                : PartialDate.read(_year.date)?.year,
          );
    try {
      final found = await widget.service.findSources(asked);
      if (mounted) {
        setState(() {
          _busy = false;
          _found = found;
          _form = _form || found.isEmpty;
        });
      }
    } on ServerException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _form = true;
          _needsKey = e is LookupProblem && e.needsKey;
          _error = e.message;
        });
      }
    }
  }

  /// Whether this phone, not the server, would pull the record: it brings no cast.
  bool get _phoneLinks =>
      widget.work.serverId == null || !widget.service.available;

  Future<void> _pick(SourceCandidate c) async {
    final source = coverSourceName(c.source);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(c.title),
        content: Text(
          context.tr(
            _isBook
                ? 'app.work.source_confirm'
                : (_phoneLinks
                      ? 'app.lookup.source_confirm_screen'
                      : 'app.work.source_confirm_screen'),
            {'source': source},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('app.work.source_link')),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _linking = true;
      _error = null;
    });
    try {
      await widget.service.linkSource(widget.work, c);
      if (mounted) Navigator.of(context).pop(true);
    } on ServerException catch (e) {
      if (mounted) {
        setState(() {
          _linking = false;
          _needsKey = e is LookupProblem && e.needsKey;
          _error = e.message;
        });
      }
    }
  }

  /// The result's cover, or in its place a mark of what kind of work it is, so every row has one.
  Widget _thumb(SourceCandidate c) {
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(_isBook ? Ti.book2 : Ti.movie, size: IconSizes.dense),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 40,
        height: 60,
        child: c.cover.isEmpty
            ? placeholder
            : Image.network(
                c.cover,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        // a question only where there are answers under it to choose from
        title: Text(
          context.tr(
            found == null || found.isEmpty
                ? 'app.work.find_it_online'
                : 'app.work.source_title',
          ),
        ),
      ),
      body: UnderTheBar(
        builder: (context) => ListView(
          padding: PageHead.under(
            context,
            EdgeInsets.only(bottom: PageFoot.of(context)),
          ),
          children: [
            if (_form)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: LookupForm(
                  title: _title,
                  creator: _isBook ? _creator : null,
                  isbn: _isBook ? _isbn : null,
                  year: _isBook ? null : _year,
                  onSearch: _busy || _linking ? null : _search,
                ),
              ),
            PhoneNote(
              _busy || found == null ? null : widget.service,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: LookupProblemNote(
                  message: _error!,
                  needsKey: _needsKey,
                  again: _search,
                ),
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (found != null && found.isEmpty)
              EmptyState(
                icon: Ti.worldSearch,
                title: context.tr('app.work.source_nothing'),
                hint: context.tr('app.work.source_nothing_hint'),
              ),
            if (found != null)
              for (final c in found)
                RowCard(
                  child: ListTile(
                    leading: _thumb(c),
                    title: Text(c.title),
                    subtitle: Text(
                      [
                        if (c.summary.isNotEmpty) c.summary,
                        coverSourceName(c.source),
                      ].join(' · '),
                    ),
                    // the row is a choice to press; at large text its words need the room
                    trailing: isLargeText(context)
                        ? null
                        : const Icon(Ti.chevronRight),
                    enabled: !_linking,
                    onTap: () => _pick(c),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
