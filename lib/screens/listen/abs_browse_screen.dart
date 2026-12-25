import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/abs/abs_models.dart';
import '../../theme/material_surface.dart';
import '../../theme/tabler.dart';
import '../../listen/abs/abs_problem.dart';
import 'play_item.dart';
import 'abs_cover.dart';
import 'listen_format.dart';
import '../../theme/elevation.dart';
import '../../widgets/fading_tabs.dart';
import '../../widgets/row_card.dart';
import '../../widgets/large_text.dart';

/// One book in a list: cover, title, author, length, and how far the listener is.
class AbsBookTile extends StatelessWidget {
  const AbsBookTile({
    super.key,
    required this.book,
    required this.client,
    required this.onTap,
    this.progress,
  });

  final AbsBook book;
  final AbsClient client;
  final AbsProgress? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final fraction = p == null || p.duration <= 0
        ? 0.0
        : (p.currentTime / p.duration).clamp(0.0, 1.0);
    return RowCard(
      child: ListTile(
        onTap: onTap,
        leading: AbsCover(
          uri: client.coverUri(book.id, width: 160, stamp: book.updatedAt),
        ),
        title: Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (book.author.isNotEmpty)
              Text(book.author, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (book.duration > 0) Text(spanWords(context.tr, book.duration)),
            if (fraction > 0 && !(p?.finished ?? false)) ...[
              const SizedBox(height: 4),
              LinearProgressIndicator(value: fraction),
            ],
            if (p?.finished ?? false)
              Text(
                context.tr('app.listen.finished'),
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
          ],
        ),
      ),
    );
  }
}

/// A server problem in words, with Try again, for any screen that loads from ABS.
class AbsProblem extends StatelessWidget {
  const AbsProblem({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final unauth =
        error is AbsException &&
        (error as AbsException).failure == AbsFailure.unauthorised;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr(
                unauth ? 'app.listen.sign_in_again' : absProblemToken(error),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (!unauth)
              OutlinedButton(
                onPressed: onRetry,
                child: Text(context.tr('app.listen.try_again')),
              ),
          ],
        ),
      ),
    );
  }
}

/// Audiobookshelf's library on the phone: what the listener is partway through, every book, and the series.
class AbsBrowseScreen extends StatefulWidget {
  const AbsBrowseScreen({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<AbsBrowseScreen> createState() => _AbsBrowseScreenState();
}

class _AbsBrowseScreenState extends State<AbsBrowseScreen> {
  AbsClient? _client;
  List<AbsLibrary> _libraries = const [];
  AbsLibrary? _library;
  Map<String, AbsProgress> _progress = const {};
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final c = widget.kit.abs.client();
    if (c == null) {
      setState(() {
        _loading = false;
        _error = const AbsException(AbsFailure.unauthorised);
      });
      return;
    }
    _client?.close();
    _client = c;
    try {
      final libs = [
        for (final l in await c.libraries())
          if (l.isBooks) l,
      ];
      final me = await c.me();
      if (!mounted) return;
      setState(() {
        _libraries = libs;
        _library = libs.isEmpty ? null : (_library ?? libs.first);
        _progress = {for (final p in me.progress) p.itemId: p};
        _loading = false;
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  void _open(AbsBook b) => openBook(context, widget.kit, b);

  @override
  Widget build(BuildContext context) {
    final c = _client;
    final lib = _library;
    // the tabs stand in the bar, as Import and checks holds its own (#332); not where there is nothing to switch
    final tabbed = _error == null && (_loading || (c != null && lib != null));
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: ShellAppBar(
          title: Text(lib?.name ?? context.tr('app.listen.abs_title')),
          actions: [
            if (_libraries.length > 1)
              PopupMenuButton<AbsLibrary>(
                icon: const Icon(Ti.books),
                onSelected: (l) => setState(() => _library = l),
                itemBuilder: (_) => [
                  for (final l in _libraries)
                    PopupMenuItem(value: l, child: Text(l.name)),
                ],
              ),
          ],
          bottom: !tabbed
              ? null
              : FadingTabs([
                  Tab(text: context.tr('app.listen.tab_continue')),
                  Tab(text: context.tr('app.listen.tab_library')),
                  Tab(text: context.tr('app.listen.tab_series')),
                ]),
        ),
        body: UnderTheBar.padded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? AbsProblem(error: _error!, onRetry: _load)
              : c == null || lib == null
              ? Center(child: Text(context.tr('app.listen.no_book_library')))
              : TabBarView(
                  children: [
                    _InProgress(client: c, progress: _progress, onOpen: _open),
                    _AllBooks(
                      key: ValueKey(lib.id),
                      client: c,
                      library: lib,
                      progress: _progress,
                      onOpen: _open,
                    ),
                    _SeriesList(
                      key: ValueKey('s${lib.id}'),
                      client: c,
                      library: lib,
                      progress: _progress,
                      onOpen: _open,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The air a tab's cards keep under the bar, and over the phone's gesture strip.
EdgeInsets _listRoom(BuildContext context) =>
    EdgeInsets.only(top: 8, bottom: 8 + MediaQuery.paddingOf(context).bottom);

class _InProgress extends StatefulWidget {
  const _InProgress({
    required this.client,
    required this.progress,
    required this.onOpen,
  });
  final AbsClient client;
  final Map<String, AbsProgress> progress;
  final void Function(AbsBook) onOpen;

  @override
  State<_InProgress> createState() => _InProgressState();
}

class _InProgressState extends State<_InProgress>
    with AutomaticKeepAliveClientMixin {
  late Future<List<AbsBook>> _future = widget.client.inProgress();

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<List<AbsBook>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return AbsProblem(
            error: snap.error!,
            onRetry: () => setState(() => _future = widget.client.inProgress()),
          );
        }
        final books = snap.data!;
        if (books.isEmpty) {
          return Center(child: Text(context.tr('app.listen.nothing_started')));
        }
        return ListView(
          padding: _listRoom(context),
          children: [
            for (final b in books)
              AbsBookTile(
                book: b,
                client: widget.client,
                progress: widget.progress[b.id],
                onTap: () => widget.onOpen(b),
              ),
          ],
        );
      },
    );
  }
}

class _AllBooks extends StatefulWidget {
  const _AllBooks({
    super.key,
    required this.client,
    required this.library,
    required this.progress,
    required this.onOpen,
  });
  final AbsClient client;
  final AbsLibrary library;
  final Map<String, AbsProgress> progress;
  final void Function(AbsBook) onOpen;

  @override
  State<_AllBooks> createState() => _AllBooksState();
}

class _AllBooksState extends State<_AllBooks>
    with AutomaticKeepAliveClientMixin {
  static const _page = 60;
  final _books = <AbsBook>[];
  final _scroll = ScrollController();
  final _query = TextEditingController();
  Timer? _debounce;
  int _total = 0;
  bool _loading = false;
  Object? _error;
  AbsSearchResult? _found;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _more();
    });
    _more();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  Future<void> _more() async {
    if (_loading || (_books.isNotEmpty && _books.length >= _total)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.client.books(
        widget.library.id,
        page: _books.length ~/ _page,
        limit: _page,
      );
      if (!mounted) return;
      setState(() {
        _books.addAll(page.books);
        _total = page.total;
        _loading = false;
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  void _search(String text) {
    _debounce?.cancel();
    final q = text.trim();
    if (q.isEmpty) {
      setState(() => _found = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await widget.client.search(widget.library.id, q);
        if (mounted && _query.text.trim() == q) setState(() => _found = r);
      } on Object catch (e) {
        if (mounted) setState(() => _error = e);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final found = _found;
    final shown = found?.books ?? _books;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Raised(
            borderRadius: BorderRadius.circular(4),
            child: TextField(
              controller: _query,
              onChanged: _search,
              textCapitalization: TextCapitalization.none,
              decoration: InputDecoration(
                prefixIcon: const Icon(Ti.search),
                hintText: context.tr('app.listen.search'),
                hintMaxLines: hintLines(context),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
        ),
        Expanded(
          child: _error != null && shown.isEmpty
              ? AbsProblem(
                  error: _error!,
                  onRetry: () {
                    _error = null;
                    _more();
                  },
                )
              : found != null && shown.isEmpty
              ? Center(child: Text(context.tr('app.listen.nothing_found')))
              : ListView.builder(
                  controller: _scroll,
                  itemCount: shown.length + (_loading ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i >= shown.length) {
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final b = shown[i];
                    return AbsBookTile(
                      book: b,
                      client: widget.client,
                      progress: widget.progress[b.id],
                      onTap: () => widget.onOpen(b),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SeriesList extends StatefulWidget {
  const _SeriesList({
    super.key,
    required this.client,
    required this.library,
    required this.progress,
    required this.onOpen,
  });
  final AbsClient client;
  final AbsLibrary library;
  final Map<String, AbsProgress> progress;
  final void Function(AbsBook) onOpen;

  @override
  State<_SeriesList> createState() => _SeriesListState();
}

class _SeriesListState extends State<_SeriesList>
    with AutomaticKeepAliveClientMixin {
  late Future<List<AbsSeries>> _future = widget.client.series(
    widget.library.id,
  );

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<List<AbsSeries>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return AbsProblem(
            error: snap.error!,
            onRetry: () => setState(
              () => _future = widget.client.series(widget.library.id),
            ),
          );
        }
        final list = snap.data!;
        if (list.isEmpty) {
          return Center(child: Text(context.tr('app.listen.no_series')));
        }
        return ListView(
          padding: _listRoom(context),
          children: [
            for (final s in list)
              RowCard(
                child: ListTile(
                  leading: AbsCover(
                    uri: s.books.isEmpty
                        ? null
                        : widget.client.coverUri(s.books.first.id, width: 160),
                  ),
                  title: Text(s.name),
                  subtitle: Text(
                    context.tr('app.listen.books_count', {'n': s.books.length}),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _SeriesBooks(
                        series: s,
                        client: widget.client,
                        progress: widget.progress,
                        onOpen: widget.onOpen,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SeriesBooks extends StatelessWidget {
  const _SeriesBooks({
    required this.series,
    required this.client,
    required this.progress,
    required this.onOpen,
  });
  final AbsSeries series;
  final AbsClient client;
  final Map<String, AbsProgress> progress;
  final void Function(AbsBook) onOpen;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: ShellAppBar(title: Text(series.name)),
    body: UnderTheBar(
      builder: (context) => ListView(
        padding: PageHead.under(context),
        children: [
          for (final b in series.books)
            AbsBookTile(
              book: b,
              client: client,
              progress: progress[b.id],
              onTap: () => onOpen(b),
            ),
        ],
      ),
    ),
  );
}
