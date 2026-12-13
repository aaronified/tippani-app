/// The built-in reader (Tippani ADR-0089): the book engine runs in a WebView over the loopback [ReaderServer], and this
/// screen is the chrome around it, the sheets and the marks. A highlight is a quote of the work.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../dictionary/dictionary_service.dart';
import '../dictionary/lookup_sheet.dart';
import '../dictionary/saved_words.dart';
import '../anthologies/anthologies.dart' show AnthologyService;
import '../harness/harness.dart' show BackupPicker, SystemBackupPicker;
import '../dictionary/wiki_lookup.dart';
import '../l10n/l10n.dart';
import '../screens/library_widgets.dart' show QuoteTile;
import '../screens/quote_menu.dart' show QuoteMenu, QuoteAction;
import '../library/library_store.dart';
import '../account/prefs_effects.dart';
import '../library/models.dart';
import '../screens/dictionaries_screen.dart';
import '../screens/fonts_screen.dart';
import '../screens/quote_form_screen.dart' show quoteColour, quoteColourName;
import '../theme/tabler.dart';
import 'font_library.dart';
import 'kosync.dart';
import 'kosync_screen.dart';
import 'bookmarks.dart';
import 'reader_controller.dart';
import 'reader_fonts_sheet.dart';
import 'reader_server.dart';
import 'reader_style.dart';
import 'reading_progress.dart';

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
    this.picker = const SystemBackupPicker(),
    this.anthologies,
  });

  final Work work;
  final String path;
  final String format;
  final ReaderMemory memory;
  final LibraryStore? store;
  final BackupPicker picker;
  final AnthologyService? anthologies;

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
      progress: ServerProgress.instance,
    )..addListener(() => setState(() {}));
    FontLibrary.instance.addListener(_offerFonts);
    _boot();
  }

  Future<void> _boot() async {
    try {
      await _server.start();
      _bookUrl = _server.offer(File(widget.path));
      try {
        _c.kosync = await KoSyncBook.forFile(File(widget.path));
      } on Object {
        // sync is an extra: a book that cannot be matched is simply read without it
      }
      await FontLibrary.instance.load();
      await _offerFonts();
      unawaited(FontLibrary.instance.refresh());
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

  /// Makes the reader's fonts fetchable by the page and tells the page about them.
  Future<void> _offerFonts() async {
    final lib = FontLibrary.instance;
    final files = <String, File>{};
    for (final f in lib.fonts) {
      files['${f.id}.${f.format}'] = await lib.fileOf(f);
    }
    _server.offerFonts(files);
    if (mounted) await _c.setFaces(lib.faces(_server.origin));
  }

  @override
  void dispose() {
    FontLibrary.instance.removeListener(_offerFonts);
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
              if (_c.style.ruler && _c.phase == ReaderPhase.ready)
                _ruler(context, fg),
              if (_c.phase == ReaderPhase.loading && !_failed)
                Center(child: CircularProgressIndicator(color: fg)),
              if (_c.chrome && _c.phase == ReaderPhase.ready)
                _top(context, fg, colours),
              if (_c.chrome && _c.phase == ReaderPhase.ready)
                _bottom(context, fg, colours),
              if (_c.speedReading) _speedView(context, fg, colours),
              if (_c.selection != null) _selectionBar(context),
              if (_c.tapped != null) _markBar(context, _c.tapped!),
              if (_c.offer != null) _offerBar(context, _c.offer!),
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
          color: colours.bgColor.withValues(alpha: 0.97),
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: fg.withValues(alpha: 0.10)),
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: context.tr('app.reader.close'),
                  icon: Icon(Ti.arrowLeft, color: fg),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _c.title.isEmpty ? widget.work.title : _c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fg,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        if ((_c.place?.chapter ?? '').isNotEmpty)
                          Text(
                            _c.place!.chapter,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fg.withValues(alpha: 0.65),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('bookmark-page'),
                  tooltip: context.tr(
                    _bookmarkHere() == null
                        ? 'app.reader.bookmark_add'
                        : 'app.reader.bookmark_remove',
                  ),
                  icon: Icon(
                    _bookmarkHere() == null ? Ti.bookmark : Ti.bookmarkFilled,
                    color: _bookmarkHere() == null
                        ? fg
                        : Theme.of(context).colorScheme.primary,
                  ),
                  onPressed: _toggleBookmark,
                ),
              ],
            ),
          ),
        ),
      );

  double _rulerAt = 0.4;

  /// Dims the page above and below a band of about three lines. The dim lets touches through, so the page still turns and
  /// selects; only the handle at the band's edge is dragged.
  /// Speed reading: one word at a time in the middle of the page, with the pace to change and a way to stop.
  Widget _speedView(
    BuildContext context,
    Color fg,
    ReaderTheme colours,
  ) => Positioned.fill(
    child: Material(
      key: const ValueKey('speed-view'),
      color: colours.bgColor.withValues(alpha: 0.96),
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _c.speedWord,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: fg,
                      fontSize: 40,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: context.tr('app.reader.speed_slower'),
                  icon: Icon(Ti.minus, color: fg),
                  onPressed: () => _c.setStyle(
                    _c.style.copyWith(wpm: (_c.style.wpm - 50).clamp(100, 900)),
                  ),
                ),
                Expanded(
                  child: Text(
                    context.tr('app.reader.speed_wpm', {
                      'n': '${_c.style.wpm}',
                    }),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: fg),
                  ),
                ),
                IconButton(
                  tooltip: context.tr('app.reader.speed_faster'),
                  icon: Icon(Ti.plus, color: fg),
                  onPressed: () => _c.setStyle(
                    _c.style.copyWith(wpm: (_c.style.wpm + 50).clamp(100, 900)),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                key: const ValueKey('speed-stop'),
                icon: const Icon(Ti.playerStop),
                label: Text(context.tr('app.reader.speed_stop')),
                onPressed: _c.stopSpeedReading,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _ruler(BuildContext context, Color fg) => LayoutBuilder(
    builder: (context, box) {
      final h = box.maxHeight;
      final band = (_c.style.fontSize * _c.style.lineHeight * 3.2).clamp(
        60.0,
        h / 2,
      );
      final top = (_rulerAt * h).clamp(0.0, h - band);
      final dim = Colors.black.withValues(alpha: 0.55);
      return Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: top,
            child: IgnorePointer(child: ColoredBox(color: dim)),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: top + band,
            bottom: 0,
            child: IgnorePointer(child: ColoredBox(color: dim)),
          ),
          Positioned(
            right: 4,
            top: top + band / 2 - 28,
            child: GestureDetector(
              key: const ValueKey('ruler-handle'),
              onVerticalDragUpdate: (d) => setState(
                () => _rulerAt = ((top + d.delta.dy) / h).clamp(
                  0.0,
                  (h - band) / h,
                ),
              ),
              child: Container(
                width: 28,
                height: 56,
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Ti.arrowsUpDown, size: 18, color: fg),
              ),
            ),
          ),
        ],
      );
    },
  );

  /// The bookmark on the page in view, if there is one. A page reflows with the font, so a bookmark within half a page counts.
  Bookmark? _bookmarkHere() {
    final p = _c.place, b = Bookmarks.instance;
    if (p == null || b == null) return null;
    final t = p.total ?? 0;
    return b.at(widget.work.id, p.cfi, p.fraction, reach: t > 0 ? 0.5 / t : 0);
  }

  Future<void> _toggleBookmark() async {
    final p = _c.place, b = Bookmarks.instance;
    if (p == null || b == null) return;
    final here = _bookmarkHere();
    if (here != null) {
      await b.remove(here);
    } else {
      await b.add(widget.work.id, p.cfi, p.fraction, chapter: p.chapter);
    }
  }

  Widget _bottom(BuildContext context, Color _, ReaderTheme colours) {
    final p = _c.place;
    final f = (p?.fraction ?? 0).clamp(0.0, 1.0);
    final scheme = Theme.of(context).colorScheme;
    final fg = scheme.onSurface;
    Widget tool(
      IconData icon,
      String token,
      VoidCallback on, {
      int badge = 0,
      bool main = false,
    }) => Expanded(
      child: Semantics(
        button: true,
        label: context.tr(token),
        child: InkWell(
          onTap: on,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(
                  isLabelVisible: badge > 0,
                  label: Text('$badge'),
                  child: main
                      ? Container(
                          width: 52,
                          height: 40,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Icon(icon, color: scheme.onPrimary, size: 24),
                        )
                      : SizedBox(
                          height: 44,
                          child: Icon(icon, color: fg, size: 24),
                        ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr(token),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg.withValues(alpha: main ? 1 : 0.75),
                    fontSize: 12,
                    fontWeight: main ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // floats above the page with a shadow, so it reads as a layer over the book and not a strip of it
    return Positioned(
      bottom: 12 + MediaQuery.paddingOf(context).bottom,
      left: 12,
      right: 12,
      child: Material(
        color: scheme.surfaceContainerHigh,
        elevation: 10,
        shadowColor: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        p?.chapter ?? '',
                        key: const ValueKey('bar-chapter'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg.withValues(alpha: 0.75),
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      '${(f * 100).round()}%',
                      style: TextStyle(
                        color: fg,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 14,
                  ),
                ),
                child: Slider(value: f, onChanged: (v) => _c.goToFraction(v)),
              ),
              Row(
                children: [
                  tool(
                    Ti.list,
                    'app.reader.contents',
                    () => _sheet(
                      'app.reader.contents',
                      _ContentsSheet(c: _c, workId: widget.work.id),
                    ),
                  ),
                  tool(
                    Ti.search,
                    'app.reader.find',
                    () => _sheet('app.reader.search', _SearchSheet(c: _c)),
                  ),
                  tool(
                    _c.readingAloud ? Ti.playerStop : Ti.headphones,
                    _c.readingAloud
                        ? 'app.reader.stop_reading'
                        : 'app.reader.listen',
                    () => _say(_c.readAloud()),
                    main: true,
                  ),
                  tool(
                    Ti.notes,
                    'app.reader.notes',
                    () => _sheet(
                      'app.reader.notes',
                      ReaderNotesSheet(
                        c: _c,
                        work: widget.work,
                        picker: widget.picker,
                        anthologies: widget.anthologies,
                      ),
                    ),
                    badge: _c.notes.length,
                  ),
                  tool(
                    Ti.typography,
                    'app.reader.reading',
                    () => _sheet(
                      'app.reader.settings',
                      ReaderStyleSheet(c: _c),
                      titled: false,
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

  /// Where the bar over a selection goes: above its first line when there is room, else below its last.
  Widget _floating(BuildContext context, Rect at, Widget bar) => LayoutBuilder(
    builder: (context, box) {
      const w = 296.0, h = 112.0;
      final left = (at.center.dx - w / 2).clamp(
        8.0,
        (box.maxWidth - w - 8).clamp(8.0, double.infinity),
      );
      final above = at.top - h - 28;
      final top = above >= 64 ? above : (at.bottom + 40);
      return Positioned(
        left: left,
        top: top.clamp(8.0, (box.maxHeight - h - 8).clamp(8.0, 9999.0)),
        width: w,
        child: bar,
      );
    },
  );

  Widget _dots(
    BuildContext context,
    void Function(String) on, {
    String current = '',
  }) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    runSpacing: 6,
    children: [
      for (final name in quoteColors)
        if (name == current || !PrefsEffects.current.colourHidden(name))
          Semantics(
            button: true,
            label: quoteColourName(name),
            child: InkWell(
              key: ValueKey('mark-$name'),
              customBorder: const CircleBorder(),
              onTap: () => on(name),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: quoteColour(name),
                  shape: BoxShape.circle,
                  border: name == current
                      ? Border.all(width: 2.5, color: Colors.white)
                      : null,
                ),
              ),
            ),
          ),
    ],
  );

  Widget _action(IconData icon, String token, VoidCallback on) => Expanded(
    child: Semantics(
      button: true,
      label: context.tr(token),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: on,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: Colors.white),
              const SizedBox(height: 2),
              Text(
                context.tr(token),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _pill(List<Widget> children) => Material(
    elevation: 8,
    color: const Color(0xF2202327),
    borderRadius: BorderRadius.circular(16),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  void _tell(String token) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.tr('app.reader.$token'))));
  }

  /// Runs a speaking command and says so when the phone has no voice for the book.
  void _say(Future<bool> spoke) => unawaited(
    spoke.then((ok) {
      if (!ok) _tell('no_voice');
    }),
  );

  Widget _selectionBar(BuildContext context) {
    final sel = _c.selection!;
    return _floating(
      context,
      Rect.fromLTRB(sel.left, sel.top, sel.right, sel.bottom),
      _pill([
        _dots(context, (name) => _c.highlight(colour: name)),
        const SizedBox(height: 6),
        Row(
          children: [
            _action(Ti.pencil, 'app.reader.note_short', _noteForSelection),
            _action(Ti.copy, 'app.reader.copy', () {
              Clipboard.setData(ClipboardData(text: sel.text));
              _c.onMessage('{"type":"selection","empty":true}');
              unawaited(_c.link.run('clearSelection'));
            }),
            _action(
              Ti.share,
              'app.reader.share',
              () => SharePlus.instance.share(ShareParams(text: sel.text)),
            ),
            _action(Ti.book, 'app.dictionary.define', () {
              final word = sel.text;
              _c.onMessage('{"type":"selection","empty":true}');
              unawaited(_c.link.run('clearSelection'));
              _define(word);
            }),
            _action(Ti.headphones, 'app.reader.read', () {
              _say(_c.speakSelection(sel.text));
            }),
            _action(Ti.language, 'app.reader.translate', () async {
              final text = sel.text;
              if (!await _c.translate(text) && mounted) _tell('no_translate');
            }),
            _action(Ti.search, 'app.reader.find', () {
              final q = sel.text;
              _c.onMessage('{"type":"selection","empty":true}');
              unawaited(_c.link.run('clearSelection'));
              unawaited(_c.search(q));
              _sheet('app.reader.search', _SearchSheet(c: _c));
            }),
          ],
        ),
      ]),
    );
  }

  /// Another device is further on: continue from there, or stay.
  Widget _offerBar(BuildContext context, RemotePlace o) => Positioned(
    left: 12,
    right: 12,
    top: 12 + MediaQuery.paddingOf(context).top,
    child: Material(
      key: const ValueKey('continue-offer'),
      elevation: 8,
      borderRadius: BorderRadius.circular(16),
      color: Theme.of(context).colorScheme.inverseSurface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                context.tr('app.reader.continue_from', {
                  'device': o.device.isEmpty
                      ? context.tr('app.reader.another_device')
                      : o.device,
                  'percent': '${(o.fraction * 100).round()}',
                }),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onInverseSurface,
                ),
              ),
            ),
            TextButton(
              onPressed: () => _c.answerOffer(go: false),
              child: Text(context.tr('app.reader.stay')),
            ),
            FilledButton(
              key: const ValueKey('continue-go'),
              onPressed: () => _c.answerOffer(go: true),
              child: Text(context.tr('app.reader.continue_go')),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _markBar(BuildContext context, ReaderMark m) => Positioned(
    left: 12,
    right: 12,
    bottom: 12,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: _pill([
          if (m.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
              child: Text(
                m.note,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
          _dots(context, (name) => _c.recolour(m, name), current: m.colour),
          const SizedBox(height: 6),
          Row(
            children: [
              // the app's own edit form for the quote
              _action(Ti.pencil, 'app.reader.edit_note', () async {
                final q = _c.quoteOf(m);
                if (q == null) return;
                _c.dismissTapped();
                await readerQuoteMenu(
                  _c,
                  widget.work,
                  q,
                  picker: widget.picker,
                  anthologies: widget.anthologies,
                ).run(context, QuoteAction.edit);
              }),
              if (_c.reshaped != null)
                _action(Ti.check, 'app.reader.save_range', _c.saveReshaped),
              _action(
                Ti.trash,
                'app.reader.delete_note',
                () => _c.removeMark(m),
              ),
              _action(Ti.x, 'app.reader.close', _c.dismissTapped),
            ],
          ),
        ]),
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

  /// What the selected word means, in the book's language, with Back, a star and the way to Dictionaries (ADR-0094).
  void _define(String word) {
    final svc = DictionaryService.instance, kept = SavedWords.instance;
    if (svc == null || kept == null) {
      _tell('no_dictionary');
      return;
    }
    _sheet(
      'app.dictionary.define',
      DictionarySheet(
        word: word,
        language: _c.language,
        service: svc,
        saved: kept,
        workId: _c.workId,
        workTitle: _c.title,
        wiki: WikiLookup.instance,
        onSearchBook: (w) {
          Navigator.pop(context);
          unawaited(_c.search(w));
          _sheet('app.reader.search', _SearchSheet(c: _c));
        },
        onManage: () {
          Navigator.pop(context);
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const DictionariesScreen()),
          );
        },
      ),
    );
  }

  Future<void> _sheet(String title, Widget child, {bool titled = true}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => FractionallySizedBox(
          heightFactor: 0.78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (titled)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    ctx.tr(title),
                    style: Theme.of(ctx).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              Expanded(child: child),
            ],
          ),
        ),
      );
}

Color colourOf(String hex) =>
    Color(int.parse('ff${hex.substring(1)}', radix: 16));

extension ReaderThemeColours on ReaderTheme {
  Color get bgColor => colourOf(bg);
  Color get fgColor => colourOf(fg);
}

/// Chapters and bookmarks of the book, one list at a time.
class _ContentsSheet extends StatefulWidget {
  const _ContentsSheet({required this.c, required this.workId});

  final ReaderController c;
  final int workId;

  @override
  State<_ContentsSheet> createState() => _ContentsSheetState();
}

class _ContentsSheetState extends State<_ContentsSheet> {
  bool _marks = false;

  @override
  void initState() {
    super.initState();
    Bookmarks.instance?.addListener(_changed);
    Bookmarks.instance?.sync(widget.workId);
  }

  @override
  void dispose() {
    Bookmarks.instance?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _rename(Bookmark b) async {
    final c = TextEditingController(text: b.label);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('app.reader.bookmark_name')),
        content: TextField(
          key: const ValueKey('bookmark-name'),
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: b.chapter),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tr('app.reader.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(ctx.tr('app.reader.save')),
          ),
        ],
      ),
    );
    if (v != null) await Bookmarks.instance?.rename(b, v);
  }

  @override
  Widget build(BuildContext context) {
    final store = Bookmarks.instance;
    final marks = store?.of(widget.workId) ?? const <Bookmark>[];
    return Column(
      children: [
        if (store != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(context.tr('app.reader.chapters')),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(context.tr('app.reader.bookmarks')),
                ),
              ],
              selected: {_marks},
              onSelectionChanged: (v) => setState(() => _marks = v.first),
            ),
          ),
        if (widget.c.hasPageList)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              key: const ValueKey('go-to-page'),
              textInputAction: TextInputAction.go,
              textCapitalization: TextCapitalization.none,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Ti.book, size: 18),
                hintText: context.tr('app.reader.go_to_page'),
                errorText: widget.c.pageMissing
                    ? context.tr('app.reader.no_such_page')
                    : null,
              ),
              onSubmitted: (v) async {
                final nav = Navigator.of(context);
                await widget.c.goToPage(v);
                // the page answers in a moment; a page that exists closes the sheet, one that does not is said so
                await Future<void>.delayed(const Duration(milliseconds: 300));
                if (!mounted) return;
                if (widget.c.pageMissing) {
                  setState(() {});
                } else {
                  nav.pop();
                }
              },
            ),
          ),
        Expanded(
          child: !_marks
              ? _TocSheet(c: widget.c)
              : marks.isEmpty
              ? Center(child: Text(context.tr('app.reader.bookmarks_none')))
              : ListView(
                  children: [
                    for (final b in marks)
                      ListTile(
                        key: ValueKey('bookmark-${b.location}'),
                        title: Text(
                          b.title.isEmpty
                              ? '${(b.fraction * 100).round()}%'
                              : b.title,
                        ),
                        subtitle: Text('${(b.fraction * 100).round()}%'),
                        onTap: () {
                          Navigator.pop(context);
                          widget.c.goTo(b.location);
                        },
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: context.tr('app.reader.bookmark_name'),
                              icon: const Icon(Ti.pencil),
                              onPressed: () => _rename(b),
                            ),
                            IconButton(
                              tooltip: context.tr('app.reader.bookmark_remove'),
                              icon: const Icon(Ti.trash),
                              onPressed: () => store?.remove(b),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _TocSheet extends StatelessWidget {
  const _TocSheet({required this.c});

  final ReaderController c;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      children: [
        for (final e in c.toc)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.only(
              left: 20.0 + 16 * e.depth,
              right: 20,
            ),
            title: Text(
              e.label,
              style: e.href == c.place?.tocHref
                  ? TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    )
                  : null,
            ),
            trailing: e.href == c.place?.tocHref
                ? Icon(Ti.check, size: 18, color: scheme.primary)
                : null,
            onTap: () {
              Navigator.pop(context);
              c.goTo(e.href);
            },
          ),
      ],
    );
  }
}

/// Every quote of the book, wherever it was saved from, drawn with the same [QuoteTile] the work's page uses (without
/// the work's header, which the reader already names). A quote found in this edition opens the book at it; the menu
/// on the card is the app's own, so editing, tagging and deleting happen where they do everywhere else.
class ReaderNotesSheet extends StatefulWidget {
  const ReaderNotesSheet({
    super.key,
    required this.c,
    required this.work,
    this.picker = const SystemBackupPicker(),
    this.anthologies,
  });

  final ReaderController c;
  final Work work;
  final BackupPicker picker;
  final AnthologyService? anthologies;

  @override
  State<ReaderNotesSheet> createState() => ReaderNotesSheetState();
}

/// The app's own menu for a quote, built for a quote of the book being read. One builder for the Notes list and for a quote
/// tapped on the page, so both edit, tag and delete through the same screens.
QuoteMenu readerQuoteMenu(
  ReaderController c,
  Work work,
  Quote q, {
  BackupPicker picker = const SystemBackupPicker(),
  AnthologyService? anthologies,
}) => QuoteMenu(
  store: c.store!,
  quote: q,
  work: null,
  chipWork: work,
  picker: picker,
  anthologies: anthologies,
  onChanged: c.loadMarks,
);

class ReaderNotesSheetState extends State<ReaderNotesSheet> {
  String _only = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) {
      final scheme = Theme.of(context).colorScheme;
      final c = widget.c;
      final all = c.quotes;
      final present = [
        for (final k in quoteColors)
          if (all.any((q) => q.color == k)) k,
      ];
      final shown = [
        for (final q in all)
          if (_only.isEmpty || q.color == _only) q,
      ];
      if (all.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Ti.notes, size: 40, color: scheme.outline),
                const SizedBox(height: 12),
                Text(
                  context.tr('app.reader.notes_empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        );
      }
      final store = c.store;
      return Column(
        children: [
          if (present.length > 1)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        '${context.tr('app.reader.notes_all')} · ${all.length}',
                      ),
                      selected: _only.isEmpty,
                      onSelected: (_) => setState(() => _only = ''),
                    ),
                  ),
                  for (final k in present)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: CircleAvatar(backgroundColor: quoteColour(k)),
                        label: Text(
                          '${quoteColourName(k)} · '
                          '${all.where((q) => q.color == k).length}',
                        ),
                        selected: _only == k,
                        onSelected: (_) =>
                            setState(() => _only = _only == k ? '' : k),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: shown.length,
              itemBuilder: (context, i) {
                final q = shown[i];
                final here = c.isInBook(q);
                final menu = readerQuoteMenu(
                  c,
                  widget.work,
                  q,
                  picker: widget.picker,
                  anthologies: widget.anthologies,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    QuoteTile(
                      quote: q,
                      work: null,
                      chipWork: widget.work,
                      omitAuthor: true,
                      // a quote with no place in this edition has nowhere to open the book at, so it opens for editing
                      onTap: () {
                        if (here) {
                          Navigator.pop(context);
                          c.openQuote(q);
                        } else {
                          menu.run(context, QuoteAction.edit);
                        }
                      },
                      onFavourite: () async {
                        await store!.setFavorite(q.id, !q.favorite);
                        await c.loadMarks();
                      },
                      menu: menu,
                    ),
                    if (!here)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                        child: Text(
                          context.tr('app.reader.notes_missing'),
                          style: TextStyle(fontSize: 12, color: scheme.outline),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      );
    },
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
            autofocus: c.lastQuery.isEmpty,
            textCapitalization: TextCapitalization.none,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.tr('app.reader.search_hint'),
              prefixIcon: const Icon(Ti.search),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: c.search,
          ),
        ),
        const SizedBox(height: 8),
        if (c.searching) const LinearProgressIndicator(),
        Expanded(
          child: c.hits.isEmpty && !c.searching && c.lastQuery.isNotEmpty
              ? Center(child: Text(context.tr('app.reader.no_results')))
              : ListView(
                  children: [
                    for (final h in c.hits)
                      ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ),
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

class ReaderStyleSheet extends StatefulWidget {
  const ReaderStyleSheet({super.key, required this.c});

  final ReaderController c;

  @override
  State<ReaderStyleSheet> createState() => _ReaderStyleSheetState();
}

class _ReaderStyleSheetState extends State<ReaderStyleSheet> {
  ReaderStyle get s => widget.c.style;

  void _set(ReaderStyle n) {
    widget.c.setStyle(n);
    setState(() {});
  }

  String _fontName(BuildContext context, String key) {
    final user = userFontFamily(key);
    if (user != null) return user;
    final built = readerBuiltInFonts[key];
    if (built != null) return built;
    if (key == 'book' && widget.c.bookFont.isNotEmpty) {
      return "${context.tr('app.reader.font_book')} · ${widget.c.bookFont}";
    }
    return context.tr('app.reader.font_$key');
  }

  String? _fontFace(String key) {
    final user = userFontFamily(key);
    if (user != null) return 'user:$user';
    final built = readerBuiltInFonts[key];
    if (built != null) return built;
    return switch (key) {
      'serif' => 'serif',
      'sans' => 'sans-serif',
      'mono' => 'monospace',
      _ => null,
    };
  }

  Future<void> _savePreset() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('app.reader.preset_save')),
        content: TextField(
          key: const ValueKey('preset-name'),
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tr('app.reader.cancel')),
          ),
          FilledButton(
            key: const ValueKey('preset-name-save'),
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(ctx.tr('app.reader.save')),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await widget.c.memory.savePreset(name, s);
    if (mounted) setState(() {});
  }

  Widget _heading(String token) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(
      context.tr(token).toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  int _tab = 0;

  /// A rounded group of rows on one surface, a hairline between them.
  Widget _group(List<Widget> rows, {EdgeInsets pad = EdgeInsets.zero}) {
    final line = Theme.of(context).colorScheme.outlineVariant;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: pad.add(const EdgeInsets.symmetric(horizontal: 14)),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: line),
              rows[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _switchRow(
    String token,
    bool value,
    ValueChanged<bool> on, {
    String? sub,
    Key? key,
  }) => SwitchListTile(
    key: key,
    contentPadding: EdgeInsets.zero,
    title: Text(context.tr(token)),
    subtitle: sub == null ? null : Text(context.tr(sub)),
    value: value,
    onChanged: on,
  );

  /// The page as it will read, in the colours, face, size and spacing now chosen.
  Widget _preview(BuildContext context) {
    final t = s.colours;
    return Container(
      key: const ValueKey('style-preview'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: EdgeInsets.symmetric(
        horizontal: 16 + s.margin / 4,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: t.bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Text(
        context.tr('app.reader.preview_text'),
        maxLines: 3,
        overflow: TextOverflow.fade,
        textAlign: s.justify ? TextAlign.justify : TextAlign.start,
        style: TextStyle(
          color: t.fgColor,
          fontFamily: _fontFace(s.font),
          fontSize: s.fontSize.clamp(12.0, 26.0),
          height: s.lineHeight,
          fontWeight: s.bold ? FontWeight.w700 : null,
        ),
      ),
    );
  }

  /// The three tabs in one rounded track, the chosen one filled.
  Widget _tabs(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          for (final (i, token) in [
            'app.reader.tab_look',
            'app.reader.tab_modes',
            'app.reader.tab_controls',
          ].indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: _tab == i,
                child: InkWell(
                  borderRadius: BorderRadius.circular(19),
                  onTap: () => setState(() => _tab = i),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _tab == i ? scheme.primary : null,
                      borderRadius: BorderRadius.circular(19),
                    ),
                    child: Text(
                      context.tr(token),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: _tab == i ? FontWeight.w600 : null,
                        color: _tab == i ? scheme.onPrimary : scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A rounded toggle that fills with the accent when on.
  Widget _pill(
    String token,
    bool on,
    ValueChanged<bool> set, {
    bool bold = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Semantics(
        button: true,
        toggled: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => set(!on),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? scheme.primary.withValues(alpha: 0.16) : null,
              border: Border.all(color: on ? scheme.primary : scheme.outline),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(
              context.tr(token),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: bold ? FontWeight.w700 : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepButton(String label, double size, String tip, VoidCallback on) =>
      Tooltip(
        message: tip,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: on,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: Text(label, style: TextStyle(fontSize: size)),
          ),
        ),
      );

  Widget _inlineSlider(
    String token,
    double v,
    double lo,
    double hi,
    ValueChanged<double> on, {
    Key? key,
    int? divisions,
  }) => SizedBox(
    height: 52,
    child: Row(
      children: [
        SizedBox(width: 104, child: Text(context.tr(token))),
        Expanded(
          child: Slider(
            key: key,
            value: v.clamp(lo, hi),
            min: lo,
            max: hi,
            divisions: divisions,
            onChanged: on,
          ),
        ),
      ],
    ),
  );

  Widget _look(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final presets = widget.c.memory.presets();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: [
        _preview(context),
        _heading('app.reader.presets'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in presets)
              InputChip(
                key: ValueKey('preset-${p.name}'),
                shape: const StadiumBorder(),
                label: Text(p.name),
                onPressed: () => _set(p.style),
                onDeleted: () async {
                  await widget.c.memory.deletePreset(p.name);
                  if (mounted) setState(() {});
                },
                deleteButtonTooltipMessage: context.tr(
                  'app.reader.preset_delete',
                ),
              ),
            ActionChip(
              key: const ValueKey('preset-save'),
              shape: StadiumBorder(side: BorderSide(color: scheme.outline)),
              avatar: const Icon(Ti.plus, size: 18),
              label: Text(context.tr('app.reader.preset_save')),
              onPressed: _savePreset,
            ),
          ],
        ),
        _heading('app.reader.section_theme'),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 8,
          children: [
            for (final t in ReaderTheme.all)
              Semantics(
                button: true,
                selected: s.theme == t.id,
                label: context.tr('app.reader.theme_${t.id}'),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _set(s.copyWith(theme: t.id)),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: t.bgColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: s.theme == t.id ? 3 : 1,
                              color: s.theme == t.id
                                  ? scheme.primary
                                  : scheme.outlineVariant,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Aa',
                            style: TextStyle(
                              color: t.fgColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.tr('app.reader.theme_${t.id}'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: s.theme == t.id
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        _heading('app.reader.section_text'),
        _group([
          SizedBox(
            height: 56,
            child: Row(
              children: [
                Expanded(child: Text(context.tr('app.reader.font'))),
                OutlinedButton(
                  key: const ValueKey('font-row'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () =>
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        showDragHandle: true,
                        builder: (_) => SizedBox(
                          height: MediaQuery.of(context).size.height * 0.7,
                          child: ReaderFontSheet(
                            c: widget.c,
                            onManage: () {
                              Navigator.of(context).pop();
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const FontsScreen(),
                                ),
                              );
                            },
                          ),
                        ),
                      ).then((_) {
                        if (mounted) setState(() {});
                      }),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          _fontName(context, s.font),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: _fontFace(s.font)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Ti.chevronDown, size: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 56,
            child: Row(
              children: [
                Expanded(child: Text(context.tr('app.reader.font_size'))),
                _stepButton(
                  'A',
                  14,
                  context.tr('app.reader.smaller'),
                  () => _set(
                    s.copyWith(fontSize: (s.fontSize - 1).clamp(10, 48)),
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${s.fontSize.round()}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ),
                _stepButton(
                  'A',
                  21,
                  context.tr('app.reader.larger'),
                  () => _set(
                    s.copyWith(fontSize: (s.fontSize + 1).clamp(10, 48)),
                  ),
                ),
              ],
            ),
          ),
          _inlineSlider(
            'app.reader.line_height',
            s.lineHeight,
            1.0,
            2.4,
            (v) => _set(s.copyWith(lineHeight: v)),
          ),
          _inlineSlider(
            'app.reader.margin',
            s.margin,
            0,
            80,
            (v) => _set(s.copyWith(margin: v)),
          ),
          _inlineSlider(
            'app.reader.weight_label',
            s.weight == 0 ? 200 : s.weight.toDouble(),
            200,
            900,
            (v) => _set(s.copyWith(weight: v.round() <= 200 ? 0 : v.round())),
            key: const ValueKey('weight-slider'),
            divisions: 7,
          ),
        ]),
        const SizedBox(height: 12),
        Row(
          children: [
            _pill(
              'app.reader.bold',
              s.bold,
              (v) => _set(s.copyWith(bold: v)),
              bold: true,
            ),
            const SizedBox(width: 8),
            _pill(
              'app.reader.justify',
              s.justify,
              (v) => _set(s.copyWith(justify: v)),
            ),
            const SizedBox(width: 8),
            _pill(
              'app.reader.hyphenate',
              s.hyphenate,
              (v) => _set(s.copyWith(hyphenate: v)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _modes(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
    children: [
      _heading('app.reader.section_focus'),
      _group([
        _switchRow(
          'app.reader.paragraph',
          s.paragraph,
          (v) => _set(s.copyWith(paragraph: v)),
          sub: 'app.reader.paragraph_sub',
          key: const ValueKey('paragraph-switch'),
        ),
        _switchRow(
          'app.reader.ruler',
          s.ruler,
          (v) => _set(s.copyWith(ruler: v)),
          sub: 'app.reader.ruler_sub',
          key: const ValueKey('ruler-switch'),
        ),
        ListTile(
          key: const ValueKey('speed-start'),
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('app.reader.speed_start')),
          subtitle: Text(context.tr('app.reader.speed_sub')),
          trailing: const Icon(Ti.chevronRight),
          onTap: () {
            Navigator.of(context).maybePop();
            unawaited(widget.c.speedRead(wpm: s.wpm));
          },
        ),
      ]),
      _heading('app.reader.section_selecting'),
      _group([
        _switchRow(
          'app.reader.instant',
          s.instant,
          (v) => _set(s.copyWith(instant: v)),
          sub: 'app.reader.instant_sub',
          key: const ValueKey('instant-switch'),
        ),
      ]),
      _heading('app.reader.section_page'),
      _group([
        _switchRow(
          'app.reader.scrolled',
          s.scrolled,
          (v) => _set(s.copyWith(scrolled: v)),
        ),
        _switchRow(
          'app.reader.animated',
          s.animated,
          (v) => _set(s.copyWith(animated: v)),
        ),
        _switchRow(
          'app.reader.keep_awake',
          s.keepAwake,
          (v) => _set(s.copyWith(keepAwake: v)),
        ),
      ]),
    ],
  );

  /// A little phone with each part that turns the page shaded and named, and the middle that brings the bars.
  Widget _zoneTile(BuildContext context, String z) {
    final scheme = Theme.of(context).colorScheme;
    final on = s.tapZones == z;
    Widget part(int flex, String token) {
      final turns = token != 'menu';
      return Expanded(
        flex: flex,
        child: Container(
          color: !turns
              ? null
              : on
              ? scheme.primary.withValues(alpha: 0.28)
              : scheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: Text(
            context.tr('app.reader.zone_$token'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: on && turns ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final body = switch (z) {
      'reversed' => Row(
        children: [part(3, 'next'), part(4, 'menu'), part(3, 'back')],
      ),
      'tb' => Column(
        children: [part(3, 'back'), part(4, 'menu'), part(3, 'next')],
      ),
      'one' => Row(
        children: [part(25, 'back'), part(35, 'menu'), part(40, 'next')],
      ),
      _ => Row(children: [part(3, 'back'), part(4, 'menu'), part(3, 'next')]),
    };
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: context.tr('app.reader.zones_$z'),
        child: InkWell(
          key: ValueKey('zones-$z'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _set(s.copyWith(tapZones: z)),
          child: Column(
            children: [
              Container(
                height: 112,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    width: 2,
                    color: on ? scheme.primary : scheme.outlineVariant,
                  ),
                ),
                child: body,
              ),
              const SizedBox(height: 6),
              Text(
                context.tr('app.reader.zones_$z'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                  color: on ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
    children: [
      _heading('app.reader.tap_zones'),
      _group(pad: const EdgeInsets.only(bottom: 14), [
        _switchRow('app.reader.tap_zones_on', s.tapZones != readerTapZonesOff, (
          on,
        ) {
          if (!on && !widget.c.canTurnWithoutTaps) {
            // with the zones off nothing else would turn the page, so they stay
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(context.tr('app.reader.tap_zones_needed')),
              ),
            );
            return;
          }
          _set(s.copyWith(tapZones: on ? 'lr' : readerTapZonesOff));
        }, key: const ValueKey('tap-zones-switch')),
        if (s.tapZones != readerTapZonesOff)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                Row(
                  spacing: 10,
                  children: [
                    for (final z in readerTapZones) _zoneTile(context, z),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr('app.reader.zones_help'),
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ]),
      _heading('app.reader.sync'),
      _group([const KoSyncRow()]),
    ],
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 8, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                context.tr('app.reader.reading'),
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: context.tr('app.reader.close'),
              icon: const Icon(Ti.x),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
      ),
      _tabs(context),
      Expanded(
        child: switch (_tab) {
          0 => _look(context),
          1 => _modes(context),
          _ => _controls(context),
        },
      ),
    ],
  );
}
