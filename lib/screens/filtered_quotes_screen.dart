import 'package:flutter/material.dart';

import '../detail/detail_frame.dart' show showDetailSheet;

import '../anthologies/anthologies.dart';
import '../harness/harness.dart' show BackupPicker;
import '../library/library_store.dart';
import '../library/models.dart';
import 'quote_menu.dart';
import 'library_widgets.dart';
import 'quote_screen.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';

/// The quotes that carry one tag, or match one search (a person's name, a work's title), as a plain list: the place
/// a name or a tag on a statistics or tags page leads to.
class FilteredQuotesScreen extends StatefulWidget {
  const FilteredQuotesScreen({
    super.key,
    required this.store,
    required this.picker,
    required this.title,
    this.tag,
    this.query = '',
    this.anthologies,
  });

  final LibraryStore store;
  final BackupPicker picker;

  /// The heading of a search. A tag's page writes its own: the tag and how many quotes wear it.
  final String title;

  /// Keeps only quotes with this tag.
  final String? tag;

  /// Keeps only quotes matching this search (words, who said it, the work, the tags).
  final String query;
  final AnthologyService? anthologies;

  @override
  State<FilteredQuotesScreen> createState() => _FilteredQuotesScreenState();
}

class _FilteredQuotesScreenState extends State<FilteredQuotesScreen> {
  /// Read a page at a time, the next as the reader nears the end: a tag can be on thousands of quotes.
  static const _pageSize = 60;

  List<Quote>? _quotes;

  /// Every quote that matches, however many are read so far.
  int _total = 0;
  Map<int, Work> _works = const {};
  bool _readingMore = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<Quote>> _read(int offset, int limit) => widget.store.quotes(
    tag: widget.tag,
    query: widget.query,
    limit: limit,
    offset: offset,
  );

  /// Reads the list again, as many as were read already (a change keeps the reader's place).
  Future<void> _load() async {
    final gen = ++_gen;
    final want = _quotes == null || _quotes!.length < _pageSize
        ? _pageSize
        : _quotes!.length;
    final quotes = await _read(0, want);
    final total = quotes.length < want
        ? quotes.length
        : await widget.store.countQuotes(tag: widget.tag, query: widget.query);
    // the works from the shelf every screen shares, not one read per quote
    final works = (await widget.store.worksIndex()).byId;
    if (!mounted || gen != _gen) return;
    setState(() {
      _quotes = quotes;
      _total = total;
      _works = works;
    });
  }

  Future<void> _readMore() async {
    final have = _quotes;
    if (have == null || _readingMore || have.length >= _total) return;
    _readingMore = true;
    final gen = _gen;
    try {
      final page = await _read(have.length, _pageSize);
      if (!mounted || gen != _gen) return;
      final ids = {for (final q in have) q.id};
      setState(() {
        _quotes = [
          ...have,
          for (final q in page)
            if (ids.add(q.id)) q,
        ];
        if (page.isEmpty) _total = _quotes!.length;
      });
    } finally {
      _readingMore = false;
    }
  }

  String _heading(BuildContext context) {
    final tag = widget.tag;
    if (tag == null) return widget.title;
    return [
      context.tr('app.search.name', {'name': tag}),
      if (_quotes != null) countWords('quote', _total),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final quotes = _quotes;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(_heading(context))),
      body: UnderTheBar(
        builder: (context) => quotes == null
            ? const Center(child: CircularProgressIndicator())
            : quotes.isEmpty
            ? EmptyState(
                icon: Ti.quote,
                title: context.tr('app.filtered_quotes.no_quotes_here'),
                hint: context.tr(
                  'app.filtered_quotes.nothing_on_this_phone_matches',
                ),
              )
            : ListView.builder(
                padding: PageHead.under(
                  context,
                  const EdgeInsets.only(top: 8, bottom: 24),
                ),
                itemCount: quotes.length + (quotes.length < _total ? 1 : 0),
                itemBuilder: (context, i) {
                  if (quotes.length < _total && i >= quotes.length - 20) {
                    _readMore();
                  }
                  if (i >= quotes.length) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final q = quotes[i];
                  return QuoteTile(
                    quote: q,
                    leadTag: widget.tag,
                    work: _works[q.workId],
                    onChip: (_) {},
                    onFavourite: () async {
                      await widget.store.setFavorite(q.id, !q.favorite);
                      await _load();
                    },
                    menu: QuoteMenu(
                      store: widget.store,
                      quote: q,
                      work: _works[q.workId],
                      picker: widget.picker,
                      anthologies: widget.anthologies,
                      onChanged: _load,
                    ),
                    onTap: () async {
                      await showDetailSheet<Object?>(
                        context,
                        (_) => QuoteScreen(
                          store: widget.store,
                          quoteId: q.id,
                          picker: widget.picker,
                          anthologies: widget.anthologies,
                        ),
                      );
                      await _load();
                    },
                  );
                },
              ),
      ),
    );
  }
}
