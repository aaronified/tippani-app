import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../api/server_call.dart';
import '../library/models.dart';
import '../tools/cover_search.dart';
import '../l10n/l10n.dart';
import '../lookup/lookups.dart' show LookupProblem;
import '../lookup/notes.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/lookup_form.dart';
import '../widgets/page_foot.dart';
import 'library_widgets.dart' show EmptyState;
import '../widgets/app_chip.dart';

/// Finds a cover or poster online: search by title, creator or ISBN (the work's own are filled in), see what the
/// catalogues and picture suppliers have with the name of each, and press one to use it. Pops the chosen picture's
/// bytes and a file name, for the caller to send to the server.
class CoverSearchScreen extends StatefulWidget {
  const CoverSearchScreen({
    super.key,
    required this.search,
    required this.work,
  });

  final CoverSearch search;
  final Work work;

  @override
  State<CoverSearchScreen> createState() => _CoverSearchScreenState();
}

class _CoverSearchScreenState extends State<CoverSearchScreen> {
  late final _title = TextEditingController(text: widget.work.title);
  late final _creator = TextEditingController(text: widget.work.creator);
  late final _isbn = TextEditingController(text: widget.work.details.isbn);
  List<CoverOption>? _found;
  bool _busy = false;
  String? _problem;

  /// Whether a key typed on the keys screen would help with [_problem].
  bool _needsKey = false;
  String _source = '';

  bool get _book =>
      widget.work.kind == WorkKind.book || widget.work.kind == WorkKind.other;

  @override
  void initState() {
    super.initState();
    _go();
  }

  @override
  void dispose() {
    _title.dispose();
    _creator.dispose();
    _isbn.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _problem = null;
      _source = '';
    });
    try {
      final r = await widget.search.find(
        kind: widget.work.kind,
        title: _title.text,
        creator: _book ? _creator.text : '',
        isbn: _isbn.text,
        year: widget.work.year,
      );
      if (mounted) setState(() => _found = r);
    } on ServerException catch (e) {
      if (mounted) {
        setState(() {
          _needsKey = e is LookupProblem && e.needsKey;
          _problem = e.message;
        });
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _use(CoverOption o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.cover_search.use_this_cover')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 240,
              child: Image.network(
                o.url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    const Icon(Ti.photoOff, size: IconSizes.empty),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('app.cover_search.from_source', {'source': o.source}),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.cover_search.use_it')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final Uint8List bytes = await widget.search.download(o.url);
      final ext = o.url.toLowerCase().contains('.png')
          ? 'png'
          : (o.url.toLowerCase().contains('.webp') ? 'webp' : 'jpg');
      if (mounted) {
        Navigator.of(context).pop((bytes: bytes, name: 'cover.$ext'));
      }
    } on ServerException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  /// How tall the tallest of [names] is under a picture [width] wide. Every picture gives its name that much, so a
  /// name that takes two lines is said whole and the pictures stay one size.
  double _nameHeight(
    BuildContext context,
    Iterable<String> names,
    double width,
  ) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      textAlign: TextAlign.center,
    );
    // measured as Text will draw it, the phone's bold text setting included
    var style = DefaultTextStyle.of(context).style
        .merge(Theme.of(context).textTheme.labelSmall);
    if (MediaQuery.boldTextOf(context)) {
      style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    var tallest = 0.0;
    for (final name in names) {
      painter.text = TextSpan(text: name, style: style);
      painter.layout(maxWidth: width);
      tallest = math.max(tallest, painter.height);
    }
    painter.dispose();
    return tallest.ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final sources = {for (final o in found ?? const <CoverOption>[]) o.source}
        .toList();
    final shown = [
      for (final o in found ?? const <CoverOption>[])
        if (_source.isEmpty || o.source == _source) o,
    ];
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(context.tr('app.cover_search.find_a_cover_online')),
      ),
      body: UnderTheBar(
        builder: (context) => CustomScrollView(
          slivers: [
            SliverPadding(
              padding: PageHead.under(
                context,
                const EdgeInsets.fromLTRB(16, 16, 16, 12),
              ),
              sliver: SliverToBoxAdapter(
                child: LookupForm(
                  title: _title,
                  creator: _book ? _creator : null,
                  isbn: _book ? _isbn : null,
                  onSearch: _busy ? null : _go,
                ),
              ),
            ),
            if (sources.length > 1)
              SliverToBoxAdapter(
                child: EdgeFade(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        for (final s in sources)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: AppChip.filter(
                              label: Text(s),
                              selected: _source == s,
                              onSelected: (v) =>
                                  setState(() => _source = v ? s : ''),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_busy)
              const SliverToBoxAdapter(child: LinearProgressIndicator()),
            if (!_busy && found != null)
              SliverToBoxAdapter(
                child: PhoneNote(
                  widget.search,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                ),
              ),
            if (_problem != null)
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(
                  child: LookupProblemNote(
                    message: _problem!,
                    needsKey: _needsKey,
                    again: _go,
                  ),
                ),
              )
            else if (found != null && !_busy && shown.isEmpty)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Ti.photoOff,
                  title: context.tr('app.cover_search.no_cover_found'),
                  hint: context.tr(
                    _book
                        ? 'app.cover_search.try_the_isbn'
                        : 'app.cover_search.try_another_spelling',
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverLayoutBuilder(
                  builder: (context, box) {
                    final name = _nameHeight(context, {
                      for (final o in shown) o.source,
                    }, (box.crossAxisExtent - 24) / 3);
                    return SliverGrid.count(
                      crossAxisCount: 3,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.62,
                      children: [
                        for (final o in shown)
                          InkWell(
                            onTap: _busy ? null : () => _use(o),
                            borderRadius: BorderRadius.circular(8),
                            child: Column(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      o.shown,
                                      fit: BoxFit.cover,
                                      width: double.infinity,
                                      errorBuilder: (_, _, _) => const Center(
                                        child: Icon(Ti.photoOff),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                SizedBox(
                                  height: name,
                                  child: Text(
                                    o.source,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.only(bottom: PageFoot.of(context)),
            ),
          ],
        ),
      ),
    );
  }
}
