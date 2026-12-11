/// The built-in reader (Tippani ADR-0089): the book engine runs in a WebView over the loopback [ReaderServer], and this
/// screen is the chrome around it, the sheets and the marks. A highlight is a quote of the work.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/l10n.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../theme/tabler.dart';
import 'reader_controller.dart';
import 'reader_server.dart';
import 'reader_style.dart';

/// Formats the engine opens.
const readableFormats = {
  'EPUB',
  'MOBI',
  'AZW3',
  'AZW',
  'KF8',
  'FB2',
  'CBZ',
  'PDF',
  'TXT',
};

bool isReadable(String format) =>
    readableFormats.contains(format.toUpperCase());

class _WebLink implements EngineLink {
  _WebLink(this.web);

  final WebViewController web;

  @override
  Future<void> run(String fn, [List<Object?> args = const []]) {
    final a = args.map(jsonEncode).join(',');
    return web.runJavaScript('window.reader && window.reader.$fn($a)');
  }
}

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.work,
    required this.path,
    required this.format,
    required this.memory,
    this.store,
  });

  final Work work;
  final String path;
  final String format;
  final ReaderMemory memory;
  final LibraryStore? store;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final _server = ReaderServer();
  late final WebViewController _web;
  late final ReaderController _c;
  String? _bookUrl;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController();
    _c = ReaderController(
      link: _WebLink(_web),
      memory: widget.memory,
      bookKey: '${widget.work.id}/${widget.format.toUpperCase()}',
      store: widget.store,
      workId: widget.work.id,
    )..addListener(() => setState(() {}));
    _boot();
  }

  Future<void> _boot() async {
    try {
      await _server.start();
      _bookUrl = _server.offer(File(widget.path));
      await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _web.setBackgroundColor(_c.style.colours.bgColor);
      await _web.addJavaScriptChannel(
        'Tippani',
        onMessageReceived: (m) {
          final text = m.message;
          if (text.contains('"type":"loaded"') ||
              text.contains('"type": "loaded"')) {
            _c.open(url: _bookUrl!, name: widget.path.split('/').last);
          }
          _c.onMessage(text);
        },
      );
      await _web.loadRequest(Uri.parse('${_server.origin}/tippani.html'));
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _server.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colours = _c.style.colours;
    final fg = colours.fgColor;
    return PopScope(
      canPop: _c.selection == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _c.onMessage('{"type":"selection","empty":true}');
      },
      child: Scaffold(
        backgroundColor: colours.bgColor,
        body: SafeArea(
          child: Stack(
            children: [
              if (_failed || _c.phase == ReaderPhase.failed)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      context.tr('app.reader.failed'),
                      style: TextStyle(color: fg),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                WebViewWidget(controller: _web),
              if (_c.phase == ReaderPhase.loading && !_failed)
                Center(child: CircularProgressIndicator(color: fg)),
              if (_c.chrome && _c.phase == ReaderPhase.ready)
                _top(context, fg, colours),
              if (_c.chrome && _c.phase == ReaderPhase.ready)
                _bottom(context, fg, colours),
              if (_c.selection != null) _selectionBar(context),
              if (_c.tapped != null) _markBar(context, _c.tapped!),
            ],
          ),
        ),
      ),
    );
  }

  Widget _top(BuildContext context, Color fg, ReaderTheme colours) =>
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Material(
          color: colours.bgColor.withValues(alpha: 0.96),
          child: Row(
            children: [
              IconButton(
                tooltip: context.tr('app.reader.close'),
                icon: Icon(Ti.arrowLeft, color: fg),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Text(
                  _c.title.isEmpty ? widget.work.title : _c.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: context.tr('app.reader.search'),
                icon: Icon(Ti.search, color: fg),
                onPressed: () => _sheet(_SearchSheet(c: _c)),
              ),
              IconButton(
                tooltip: context.tr('app.reader.contents'),
                icon: Icon(Ti.list, color: fg),
                onPressed: () => _sheet(_TocSheet(c: _c)),
              ),
              IconButton(
                tooltip: context.tr('app.reader.settings'),
                icon: Icon(Ti.typography, color: fg),
                onPressed: () => _sheet(_StyleSheet(c: _c)),
              ),
            ],
          ),
        ),
      );

  Widget _bottom(BuildContext context, Color fg, ReaderTheme colours) {
    final p = _c.place;
    final f = (p?.fraction ?? 0).clamp(0.0, 1.0);
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Material(
        color: colours.bgColor.withValues(alpha: 0.96),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Slider(value: f, onChanged: (v) => _c.goToFraction(v)),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p?.chapter ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg.withValues(alpha: 0.7),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    '${(f * 100).round()}%',
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.7),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _selectionBar(BuildContext context) => Positioned(
    left: 8,
    right: 8,
    bottom: 12,
    child: Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            for (final name in markColours.keys)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Semantics(
                  button: true,
                  label: name,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _c.highlight(colour: name),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: colourOf(markColours[name]!),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            const Spacer(),
            IconButton(
              tooltip: context.tr('app.reader.note'),
              icon: const Icon(Ti.pencil),
              onPressed: _noteForSelection,
            ),
            IconButton(
              tooltip: context.tr('app.reader.copy'),
              icon: const Icon(Ti.copy),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _c.selection!.text));
                _c.onMessage('{"type":"selection","empty":true}');
              },
            ),
            IconButton(
              tooltip: context.tr('app.reader.share'),
              icon: const Icon(Ti.share),
              onPressed: () => SharePlus.instance.share(
                ShareParams(text: _c.selection!.text),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _markBar(BuildContext context, ReaderMark m) => Positioned(
    left: 8,
    right: 8,
    bottom: 12,
    child: Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.note.isNotEmpty)
              Padding(padding: const EdgeInsets.all(4), child: Text(m.note)),
            Row(
              children: [
                for (final name in markColours.keys)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _c.recolour(m, name),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: colourOf(markColours[name]!),
                          shape: BoxShape.circle,
                          border: name == m.colour
                              ? Border.all(
                                  width: 2,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: context.tr('app.reader.note'),
                  icon: const Icon(Ti.pencil),
                  onPressed: () async {
                    final t = await _askNote(m.note);
                    if (t != null) await _c.setNote(m, t);
                  },
                ),
                IconButton(
                  tooltip: context.tr('app.reader.remove'),
                  icon: const Icon(Ti.trash),
                  onPressed: () => _c.removeMark(m),
                ),
                IconButton(
                  tooltip: context.tr('app.reader.close'),
                  icon: const Icon(Ti.x),
                  onPressed: _c.dismissTapped,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _noteForSelection() async {
    final t = await _askNote('');
    if (t != null) await _c.highlight(note: t);
  }

  Future<String?> _askNote(String initial) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(hintText: ctx.tr('app.reader.note_hint')),
        ),
        actions: [
          IconButton(
            tooltip: ctx.tr('app.reader.cancel'),
            icon: const Icon(Ti.x, color: Colors.red),
            onPressed: () => Navigator.pop(ctx),
          ),
          IconButton(
            tooltip: ctx.tr('app.reader.save'),
            icon: const Icon(Ti.check),
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
          ),
        ],
      ),
    );
  }

  Future<void> _sheet(Widget child) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.7, child: child),
  );
}

Color colourOf(String hex) =>
    Color(int.parse('ff${hex.substring(1)}', radix: 16));

extension ReaderThemeColours on ReaderTheme {
  Color get bgColor => colourOf(bg);
  Color get fgColor => colourOf(fg);
}

class _TocSheet extends StatelessWidget {
  const _TocSheet({required this.c});

  final ReaderController c;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      for (final e in c.toc)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(left: 16.0 + 16 * e.depth, right: 16),
          title: Text(e.label),
          selected: e.href == c.place?.tocHref,
          onTap: () {
            Navigator.pop(context);
            c.goTo(e.href);
          },
        ),
    ],
  );
}

class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.c});

  final ReaderController c;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  late final _ctl = TextEditingController(text: widget.c.lastQuery);

  @override
  void initState() {
    super.initState();
    widget.c.addListener(_r);
  }

  void _r() => setState(() {});

  @override
  void dispose() {
    widget.c.removeListener(_r);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _ctl,
            autofocus: true,
            textCapitalization: TextCapitalization.none,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.tr('app.reader.search_hint'),
            ),
            onSubmitted: c.search,
          ),
        ),
        if (c.searching) const LinearProgressIndicator(),
        Expanded(
          child: c.hits.isEmpty && !c.searching && c.lastQuery.isNotEmpty
              ? Center(child: Text(context.tr('app.reader.no_results')))
              : ListView(
                  children: [
                    for (final h in c.hits)
                      ListTile(
                        dense: true,
                        title: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: h.before),
                              TextSpan(
                                text: h.match,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              TextSpan(text: h.after),
                            ],
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: h.chapter.isEmpty ? null : Text(h.chapter),
                        onTap: () {
                          Navigator.pop(context);
                          c.goTo(h.cfi);
                        },
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _StyleSheet extends StatefulWidget {
  const _StyleSheet({required this.c});

  final ReaderController c;

  @override
  State<_StyleSheet> createState() => _StyleSheetState();
}

class _StyleSheetState extends State<_StyleSheet> {
  ReaderStyle get s => widget.c.style;

  void _set(ReaderStyle n) {
    widget.c.setStyle(n);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final t in ReaderTheme.all)
            ChoiceChip(
              label: Text(context.tr('app.reader.theme_${t.id}')),
              selected: s.theme == t.id,
              avatar: CircleAvatar(backgroundColor: t.bgColor),
              onSelected: (_) => _set(s.copyWith(theme: t.id)),
            ),
        ],
      ),
      _slider(
        context,
        'app.reader.font_size',
        s.fontSize,
        10,
        48,
        (v) => _set(s.copyWith(fontSize: v)),
      ),
      _slider(
        context,
        'app.reader.line_height',
        s.lineHeight,
        1.0,
        2.4,
        (v) => _set(s.copyWith(lineHeight: v)),
      ),
      _slider(
        context,
        'app.reader.margin',
        s.margin,
        0,
        80,
        (v) => _set(s.copyWith(margin: v)),
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final f in readerFonts.keys)
            ChoiceChip(
              label: Text(context.tr('app.reader.font_$f')),
              selected: s.font == f,
              onSelected: (_) =>
                  _set(s.copyWith(font: f, overrideFont: f != 'book')),
            ),
        ],
      ),
      SwitchListTile(
        title: Text(context.tr('app.reader.scrolled')),
        value: s.scrolled,
        onChanged: (v) => _set(s.copyWith(scrolled: v)),
      ),
      SwitchListTile(
        title: Text(context.tr('app.reader.justify')),
        value: s.justify,
        onChanged: (v) => _set(s.copyWith(justify: v)),
      ),
      SwitchListTile(
        title: Text(context.tr('app.reader.hyphenate')),
        value: s.hyphenate,
        onChanged: (v) => _set(s.copyWith(hyphenate: v)),
      ),
      SwitchListTile(
        title: Text(context.tr('app.reader.animated')),
        value: s.animated,
        onChanged: (v) => _set(s.copyWith(animated: v)),
      ),
    ],
  );

  Widget _slider(
    BuildContext context,
    String token,
    double v,
    double lo,
    double hi,
    void Function(double) on,
  ) => Row(
    children: [
      SizedBox(width: 110, child: Text(context.tr(token))),
      Expanded(
        child: Slider(value: v.clamp(lo, hi), min: lo, max: hi, onChanged: on),
      ),
    ],
  );
}
