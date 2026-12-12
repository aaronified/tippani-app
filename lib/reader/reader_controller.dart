/// What the reader knows and does, apart from how it is drawn: it takes the messages the book engine posts, keeps the state
/// the screen shows, and sends the engine its commands (Tippani ADR-0089). The engine is behind [EngineLink] so this runs
/// in a test with no WebView.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account/prefs_effects.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../speech/speaker.dart';
import 'reader_platform.dart';
import 'kosync.dart';
import 'reading_progress.dart';
import 'reader_style.dart';

/// Where commands go: the page's `window.reader.<fn>(...args)`.
abstract class EngineLink {
  Future<void> run(String fn, [List<Object?> args = const []]);
}

/// The colours a highlight is drawn in, by the app's own quote colour names.
const markColours = <String, String>{
  'yellow': '#ffd54f',
  'green': '#81c784',
  'blue': '#64b5f6',
  'pink': '#f48fb1',
  'orange': '#ffb74d',
  'purple': '#ba68c8',
};

/// A passage the reader marked: a quote of the work whose location is the passage's place in the book.
class ReaderMark {
  const ReaderMark({
    required this.quoteId,
    required this.cfi,
    required this.colour,
    required this.text,
    this.note = '',
  });

  final int quoteId;
  final String cfi;
  final String colour;
  final String text;
  final String note;

  Map<String, Object?> toEngine() => {
    'value': cfi,
    'color': markColours[colour] ?? markColours['yellow'],
    'style': 'highlight',
    'note': note,
  };
}

/// Every quote of the work as the Notes list shows it, wherever it was saved from. [cfi] is where it sits in this edition:
/// its own location when that is a place in a book, else where a search for its words found it, else null.
class ReaderNote {
  const ReaderNote({
    required this.quoteId,
    required this.text,
    required this.colour,
    required this.chapter,
    this.note = '',
    this.cfi,
  });

  final int quoteId;
  final String text, colour, chapter, note;
  final String? cfi;
}

class ReaderSelection {
  const ReaderSelection({
    required this.text,
    required this.cfi,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text, cfi;
  final double left, top, right, bottom;
}

class SearchHit {
  const SearchHit(this.cfi, this.before, this.match, this.after, this.chapter);

  final String cfi, before, match, after, chapter;
}

enum ReaderPhase { loading, ready, failed }

/// Keeps where the reader was in each book, and how they like a page, on this phone.
class ReaderMemory {
  ReaderMemory(this._prefs);

  final SharedPreferences _prefs;

  static const _styleKey = 'reader.style';
  String _posKey(String book) => 'reader.pos.$book';

  ReaderStyle style() => ReaderStyle.decode(_prefs.getString(_styleKey));
  Future<void> saveStyle(ReaderStyle s) =>
      _prefs.setString(_styleKey, s.encode());

  ({String cfi, double fraction})? position(String book) {
    final v = _prefs.getString(_posKey(book));
    if (v == null) return null;
    try {
      final j = jsonDecode(v);
      if (j is Map && j['cfi'] is String) {
        return (
          cfi: j['cfi'] as String,
          fraction: (j['fraction'] as num?)?.toDouble() ?? 0,
        );
      }
    } on Object {
      // a damaged record is no position
    }
    return null;
  }

  static const _presetsKey = 'reader.presets';

  /// The looks the reader named and kept (a theme, size, font, spacing together), in the order they were made.
  List<({String name, ReaderStyle style})> presets() {
    final v = _prefs.getString(_presetsKey);
    if (v == null) return const [];
    try {
      final j = jsonDecode(v);
      if (j is! List) return const [];
      return [
        for (final e in j)
          if (e is Map && e['name'] is String && e['style'] is Map)
            (
              name: e['name'] as String,
              style: ReaderStyle.decode(jsonEncode(e['style'])),
            ),
      ];
    } on Object {
      return const [];
    }
  }

  /// Keeps [style] as [name]; a preset of that name is replaced.
  Future<void> savePreset(String name, ReaderStyle style) {
    final next = [
      for (final p in presets())
        if (p.name != name) p,
      (name: name, style: style),
    ];
    return _writePresets(next);
  }

  Future<void> deletePreset(String name) => _writePresets([
    for (final p in presets())
      if (p.name != name) p,
  ]);

  Future<void> _writePresets(List<({String name, ReaderStyle style})> l) =>
      _prefs.setString(
        _presetsKey,
        jsonEncode([
          for (final p in l) {'name': p.name, 'style': p.style.toJson()},
        ]),
      );

  Future<void> savePosition(String book, ReaderPlace p, {DateTime? at}) =>
      _prefs.setString(
        _posKey(book),
        jsonEncode({
          'cfi': p.cfi,
          'fraction': p.fraction,
          'at': (at ?? DateTime.now()).toUtc().toIso8601String(),
        }),
      );

  /// When the position of [book] was kept on this phone, or null when it never was.
  DateTime? positionAt(String book) {
    final v = _prefs.getString(_posKey(book));
    if (v == null) return null;
    try {
      final j = jsonDecode(v);
      return j is Map ? DateTime.tryParse('${j['at']}') : null;
    } on Object {
      return null;
    }
  }
}

/// A page's text as sentences, a line (a paragraph or heading) never running into the next. A fragment too short to be said on
/// its own ("Mr.") is joined to the one after it.
List<String> sentencesOf(String text) {
  final out = <String>[];
  final piece = RegExp(r'[^.!?…]+[.!?…]+["”’)\]]*|[^.!?…]+$');
  for (final line in text.split('\n')) {
    var carry = '';
    for (final m in piece.allMatches(line)) {
      carry = '$carry ${m[0]!}'.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (carry.length >= 12) {
        out.add(carry);
        carry = '';
      }
    }
    if (carry.isNotEmpty) out.add(carry);
  }
  return out;
}

class ReaderController extends ChangeNotifier {
  ReaderController({
    required this.link,
    required this.memory,
    required this.bookKey,
    this.store,
    this.workId,
    this.onProgress,
    this.onExternalLink,
    this.progress,
    this.deviceName = 'phone',
    Speaker? speaker,
    ReaderPlatform? platform,
    this.pageTurnPause = const Duration(milliseconds: 450),
  }) : style = memory.style(),
       speaker = speaker ?? PlatformSpeaker(),
       platform = platform ?? AndroidReaderPlatform();

  final EngineLink link;
  final ReaderMemory memory;

  /// The phone's own voice and translation service.
  final Speaker speaker;
  final ReaderPlatform platform;

  /// How long reading aloud waits after turning a page for the page to draw before it asks for its text.
  final Duration pageTurnPause;

  /// Names the book on this phone for the position kept (`work/FORMAT`).
  final String bookKey;
  final LibraryStore? store;
  final int? workId;

  /// Told the fraction read when it changes, for the work's own progress.
  final void Function(double fraction)? onProgress;
  final void Function(String href)? onExternalLink;

  /// The server's copy of the reading place, and what this phone calls itself in it.
  final ProgressRemote? progress;
  final String deviceName;

  /// The sync server (KOReader's protocol) for this book, when the reader has set one up; set by the screen before the book opens.
  KoSyncRemote? kosync;
  bool _koChecked = false;

  /// A place read on another device, newer than this phone's own, waiting for the reader to say whether to continue from it.
  RemotePlace? offer;
  bool _offerChecked = false;
  String? _restoredCfi;

  String get _format => bookKey.split('/').last;

  Future<void> _checkOffer() async {
    await _checkServerOffer();
    if (offer == null) await _checkKoOffer();
  }

  /// What KOReader's sync server holds for this book, offered like the Tippani server's. It carries a percentage (a CFI only when
  /// another Tippani wrote it), so the offer is to go to that fraction; one within half a percent of here is not worth offering.
  Future<void> _checkKoOffer() async {
    final k = kosync;
    if (k == null) return;
    final RemotePlace? there;
    try {
      there = await k.get();
    } on Object {
      return; // unreachable or refused: nothing is offered, and nothing is sent over what might be there
    }
    _koChecked = true;
    if (there == null) return;
    final mine = memory.positionAt(bookKey);
    final here = place?.fraction ?? memory.position(bookKey)?.fraction ?? 0;
    if ((there.fraction - here).abs() < 0.005) return;
    if (mine != null && !there.at.isAfter(mine)) return;
    offer = there;
    notifyListeners();
  }

  Future<void> _checkServerOffer() async {
    final r = progress, w = workId;
    if (r == null || w == null) return;
    final there = await r.get(w, _format);
    _offerChecked = true;
    if (there == null) return;
    final mine = memory.positionAt(bookKey);
    final here = place?.cfi ?? memory.position(bookKey)?.cfi;
    if (there.cfi == here) return;
    if (mine != null && !there.at.isAfter(mine)) return;
    offer = there;
    notifyListeners();
  }

  /// Goes to the place another device left, or leaves it.
  Future<void> answerOffer({required bool go}) async {
    final o = offer;
    offer = null;
    notifyListeners();
    if (go && o != null) {
      // a place from KOReader is a percentage, not a CFI
      await (o.cfi.isEmpty ? goToFraction(o.fraction) : goTo(o.cfi));
    }
  }

  ReaderStyle style;

  /// The `@font-face` rules for the reader's own fonts, set by the screen from the font library and the loopback's address.
  List<Map<String, Object?>> faces = const [];

  /// The typeface the book itself asks for, when the page has said ("Garamond"); empty when it has not.
  String bookFont = '';

  Map<String, Object?> _engineStyle() => {...style.toEngine(), 'faces': faces};

  /// Sends the reader's fonts to the page, which draws them from then on.
  Future<void> setFaces(List<Map<String, Object?>> next) async {
    faces = next;
    await link.run('setStyle', [_engineStyle()]);
  }

  ReaderPhase phase = ReaderPhase.loading;
  String error = '';
  String title = '';
  String author = '';
  String language = '';
  List<TocEntry> toc = const [];
  List<double> sections = const [];
  ReaderPlace? place;
  ReaderSelection? selection;
  List<ReaderMark> marks = const [];
  List<ReaderNote> notes = const [];

  /// Where a quote saved elsewhere was found by its words, for this open of the book; ids searched for and not found.
  final _located = <int, String>{};
  final _notFound = <int>{};
  final _asked = <int>{};
  ReaderMark? tapped;

  /// The passage the handles were dragged to while [tapped] is open, waiting for Save to be pressed.
  ReaderSelection? reshaped;

  bool chrome = true;
  List<SearchHit> hits = const [];
  bool searching = false;
  String lastQuery = '';

  Timer? _saver;

  /// The address and file name for the engine's `open`, and the saved place, are sent once the page says it has loaded.
  Future<void> open({required String url, required String name}) async {
    final saved = memory.position(bookKey);
    _restoredCfi = saved?.cfi;
    await link.run('open', [
      {
        'url': url,
        'name': name,
        'lastCFI': saved?.cfi,
        'style': _engineStyle(),
      },
    ]);
  }

  /// One message from the page, as the JSON text it posted.
  void onMessage(String text) {
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      return;
    }
    if (j is! Map) return;
    final m = j.cast<String, Object?>();
    switch (m['type']) {
      case 'ready':
        phase = ReaderPhase.ready;
        title = m['title'] as String? ?? '';
        author = m['author'] as String? ?? '';
        language = m['language'] as String? ?? '';
        toc = TocEntry.list(m['toc']);
        sections = [
          if (m['sections'] is List)
            for (final s in m['sections'] as List)
              if (s is num) s.toDouble(),
        ];
        hasPageList = m['pageList'] == true;
        // a place that came from a KOReader's folder is a percentage and has no CFI to open on (ADR-0099)
        final kept = memory.position(bookKey);
        if (kept != null && kept.cfi.isEmpty && kept.fraction > 0) {
          unawaited(goToFraction(kept.fraction));
        }
        unawaited(loadMarks());
        unawaited(_checkOffer());
        unawaited(platform.keepAwake(style.keepAwake));
      case 'go-to-page':
        pageMissing = m['found'] != true;
      case 'page-text':
        final w = _pageText;
        _pageText = null;
        w?.complete(m['text'] as String? ?? '');
        return;
      case 'relocate':
        final p = ReaderPlace.fromMessage(m);
        if (p == null) return;
        place = p;
        final bf = m['bookFont'];
        if (bf is String && bf.isNotEmpty) bookFont = bf;
        selection = null;
        _saver?.cancel();
        _saver = Timer(const Duration(milliseconds: 600), () {
          final at = DateTime.now();
          unawaited(memory.savePosition(bookKey, p, at: at));
          onProgress?.call(p.fraction);
          final k = kosync;
          if (k != null &&
              _koChecked &&
              offer == null &&
              p.cfi != _restoredCfi) {
            unawaited(
              k.put(p.cfi, p.fraction, deviceName).catchError((Object _) {}),
            );
          }
          final r = progress, w = workId;
          // only a move the reader made is the place to keep: opening the book on its saved place is not one, and nothing is
          // sent before the server's own place has been looked at, or it could be overwritten by an older one
          if (r != null &&
              w != null &&
              _offerChecked &&
              offer == null &&
              p.cfi != _restoredCfi) {
            unawaited(
              r
                  .put(
                    w,
                    _format,
                    RemotePlace(
                      cfi: p.cfi,
                      fraction: p.fraction,
                      device: deviceName,
                      at: at,
                    ),
                  )
                  .catchError((Object _) {}),
            );
          }
        });
      case 'selection':
        if (m['empty'] == true) {
          selection = null;
        } else {
          final r = m['rect'];
          if (r is Map && m['text'] is String && m['cfi'] is String) {
            double d(String k) => (r[k] as num?)?.toDouble() ?? 0;
            final sel = ReaderSelection(
              text: m['text'] as String,
              cfi: m['cfi'] as String,
              left: d('left'),
              top: d('top'),
              right: d('right'),
              bottom: d('bottom'),
            );
            if (tapped != null) {
              // the handles of an open quote: its new extent waits for Save, it is not a new selection
              reshaped = sel;
            } else {
              selection = sel;
              if (style.instant) unawaited(highlight(colour: _instantColour()));
            }
          }
        }
      case 'tap':
        if (tapped != null) {
          // a tap away from an open quote closes it, and is not a page turn
          dismissTapped();
          return;
        }
        if (selection != null) {
          unawaited(link.run('clearSelection'));
          selection = null;
        } else {
          _tapped(m);
        }
      case 'located':
        final id = int.tryParse('${m['key']}');
        if (id == null) return;
        final at = m['cfi'];
        if (at is String && at.startsWith('epubcfi(')) {
          _located[id] = at;
          _rebuild();
          unawaited(_draw());
        } else {
          _notFound.add(id);
          _rebuild();
        }
      case 'annotation-tap':
        final cfi = m['value'];
        tapped = marks.where((k) => k.cfi == cfi).firstOrNull;
        reshaped = null;
        if (tapped != null) {
          // the handles show at both ends of the quote, to take it longer or shorter
          unawaited(link.run('showMark', [cfi]));
        }
      case 'search-result':
        final ex = m['excerpt'];
        hits = [
          ...hits,
          SearchHit(
            m['cfi'] as String? ?? '',
            ex is Map ? '${ex['pre'] ?? ''}' : '',
            ex is Map ? '${ex['match'] ?? ''}' : '',
            ex is Map ? '${ex['post'] ?? ''}' : '',
            m['label'] as String? ?? '',
          ),
        ];
      case 'search-done':
        searching = false;
      case 'external-link':
        final h = m['href'];
        if (h is String) onExternalLink?.call(h);
      case 'error':
        phase = ReaderPhase.failed;
        error = m['message'] as String? ?? '';
      default:
        return;
    }
    notifyListeners();
  }

  /// A tap on the page, turned into going back, going forward or showing the bars, by the zones the reader chose.
  void _tapped(Map<String, Object?> m) {
    final w = (m['width'] as num?)?.toDouble() ?? 0;
    final h = (m['height'] as num?)?.toDouble() ?? 0;
    final x = (m['x'] as num?)?.toDouble() ?? w / 2;
    final y = (m['y'] as num?)?.toDouble() ?? h / 2;
    String zone;
    if (style.tapZones == readerTapZonesOff) {
      zone = 'centre';
    } else if (w <= 0 && h <= 0) {
      // a message that names its zone and gives no position: left and right are the sides
      zone = switch (m['zone']) {
        'left' => 'back',
        'right' => 'forward',
        _ => 'centre',
      };
      if (style.tapZones == 'reversed' && zone != 'centre') {
        zone = zone == 'back' ? 'forward' : 'back';
      }
    } else if (style.tapZones == 'tb') {
      zone = h <= 0 || (y >= h * 0.3 && y <= h * 0.7)
          ? 'centre'
          : (y < h * 0.3 ? 'back' : 'forward');
    } else if (style.tapZones == 'one') {
      // one hand: the thumb's side turns forward, a narrow strip back, and the middle brings the bars
      zone = w <= 0 || (x >= w * 0.25 && x <= w * 0.6)
          ? 'centre'
          : (x < w * 0.25 ? 'back' : 'forward');
    } else {
      zone = w <= 0 || (x >= w * 0.3 && x <= w * 0.7)
          ? 'centre'
          : (x < w * 0.3 ? 'back' : 'forward');
      if (style.tapZones == 'reversed' && zone != 'centre') {
        zone = zone == 'back' ? 'forward' : 'back';
      }
    }
    switch (zone) {
      case 'back':
        unawaited(
          style.paragraph
              ? link.run('paragraphStep', [-1])
              : link.run(style.tapZones == 'tb' ? 'prev' : 'goLeft'),
        );
      case 'forward':
        unawaited(
          style.paragraph
              ? link.run('paragraphStep', [1])
              : link.run(style.tapZones == 'tb' ? 'next' : 'goRight'),
        );
      default:
        chrome = !chrome;
    }
  }

  // ---- commands ------------------------------------------------------------------------------------------------------

  Future<void> next() => link.run('next');
  Future<void> prev() => link.run('prev');
  Future<void> goTo(String target) => link.run('goTo', [target]);

  /// Whether the book carries its own printed page numbers, and whether the last page asked for was not among them.
  bool hasPageList = false;
  bool pageMissing = false;

  Future<void> goToPage(String label) {
    pageMissing = false;
    return link.run('goToPage', [label]);
  }

  Future<void> goToFraction(double f) => link.run('goToFraction', [f]);

  Future<void> setStyle(ReaderStyle s) async {
    style = s;
    notifyListeners();
    await memory.saveStyle(s);
    unawaited(platform.keepAwake(s.keepAwake));
    await link.run('setStyle', [_engineStyle()]);
  }

  Future<void> search(
    String q, {
    bool matchCase = false,
    bool wholeWords = false,
  }) async {
    hits = const [];
    lastQuery = q;
    if (q.trim().isEmpty) {
      searching = false;
      notifyListeners();
      await link.run('clearSearch');
      return;
    }
    searching = true;
    notifyListeners();
    await link.run('search', [
      q,
      {'matchCase': matchCase, 'wholeWords': wholeWords},
    ]);
  }

  Future<void> clearSearch() async {
    hits = const [];
    searching = false;
    lastQuery = '';
    notifyListeners();
    await link.run('clearSearch');
  }

  // ---- marks: a highlight is a quote of the work -----------------------------------------------------------------------

  List<Quote> _quotes = const [];

  Future<void> loadMarks() async {
    final s = store, w = workId;
    if (s == null || w == null) return;
    _quotes = await s.quotes(workId: w);
    _rebuild();
    await _draw();
    await _findTheRest();
  }

  /// The quotes of the work as notes, and those with a place in this edition as the marks drawn on the page.
  void _rebuild() {
    String? where(Quote q) =>
        q.location.startsWith('epubcfi(') ? q.location : _located[q.id];
    notes = [
      for (final q in _quotes)
        ReaderNote(
          quoteId: q.id,
          text: q.text,
          colour: q.color,
          chapter: q.chapter,
          note: q.note,
          cfi: where(q),
        ),
    ];
    marks = [
      for (final n in notes)
        if (n.cfi != null)
          ReaderMark(
            quoteId: n.quoteId,
            cfi: n.cfi!,
            colour: n.colour,
            text: n.text,
            note: n.note,
          ),
    ];
    notifyListeners();
  }

  Future<void> _draw() => link.run('setAnnotations', [
    [for (final k in marks) k.toEngine()],
  ]);

  /// A quote saved from the web, the phone's scanner or another reader has no place in this edition; its words are looked
  /// for in the book, the same search the contexts use, so it is drawn on the page and opens from the list.
  Future<void> _findTheRest() async {
    final todo = [
      for (final n in notes)
        if (n.cfi == null &&
            !_asked.contains(n.quoteId) &&
            n.text.trim().length >= 8)
          n,
    ].take(60).toList();
    if (todo.isEmpty) return;
    _asked.addAll(todo.map((n) => n.quoteId));
    await link.run('locate', [
      [
        for (final n in todo) {'key': '${n.quoteId}', 'text': n.text},
      ],
    ]);
  }

  /// The work's quotes as the library holds them, for the list that draws them as the app's own cards.
  List<Quote> get quotes => _quotes;

  /// Whether [q] has a place in this edition (a mark on the page it can open).
  bool isInBook(Quote q) =>
      q.location.startsWith('epubcfi(') || _located.containsKey(q.id);

  /// Opens the book at [q] where it is known; false when it is not in this edition.
  Future<bool> openQuote(Quote q) async {
    final at = q.location.startsWith('epubcfi(') ? q.location : _located[q.id];
    if (at == null) return false;
    await goTo(at);
    return true;
  }

  /// The colour an instant highlight takes: the first of the app's colours the reader has not hidden.
  String _instantColour() => quoteColors.firstWhere(
    (c) => !PrefsEffects.current.colourHidden(c),
    orElse: () => 'yellow',
  );

  /// Marks the selected passage in [colour], keeping it as a quote of the work with the place in the book as its location.
  Future<ReaderMark?> highlight({
    String colour = 'yellow',
    String note = '',
  }) async {
    final sel = selection, s = store, w = workId;
    if (sel == null || s == null || w == null) return null;
    final q = await s.addQuote(
      QuoteDraft(
        text: sel.text,
        workId: w,
        chapter: place?.chapter ?? '',
        location: sel.cfi,
        note: note,
        color: colour,
      ),
    );
    final mark = ReaderMark(
      quoteId: q.id,
      cfi: sel.cfi,
      colour: q.color,
      text: q.text,
      note: q.note,
    );
    _quotes = [..._quotes, q];
    selection = null;
    _rebuild();
    await link.run('clearSelection');
    await link.run('addAnnotation', [mark.toEngine()]);
    return mark;
  }

  Future<void> recolour(ReaderMark m, String colour) async {
    final s = store;
    if (s == null) return;
    final q = await s.quote(m.quoteId);
    if (q == null) return;
    await s.updateQuote(m.quoteId, _draft(q, color: colour));
    await loadMarks();
    tapped = null;
    reshaped = null;
    unawaited(link.run('clearSelection'));
    notifyListeners();
  }

  Future<void> setNote(ReaderMark m, String note) async {
    final s = store;
    if (s == null) return;
    final q = await s.quote(m.quoteId);
    if (q == null) return;
    await s.updateQuote(m.quoteId, _draft(q, note: note));
    await loadMarks();
    tapped = null;
    reshaped = null;
    unawaited(link.run('clearSelection'));
    notifyListeners();
  }

  Future<void> removeMark(ReaderMark m) async {
    await store?.deleteQuote(m.quoteId);
    _quotes = [
      for (final q in _quotes)
        if (q.id != m.quoteId) q,
    ];
    tapped = null;
    reshaped = null;
    unawaited(link.run('clearSelection'));
    _rebuild();
    await link.run('removeAnnotation', [m.cfi]);
  }

  static QuoteDraft _draft(
    Quote q, {
    String? color,
    String? note,
    String? text,
    String? location,
  }) => QuoteDraft(
    text: text ?? q.text,
    workId: q.workId,
    translation: q.translation,
    language: q.language,
    speaker: q.speaker,
    chapter: q.chapter,
    location: location ?? q.location,
    note: note ?? q.note,
    color: color ?? q.color,
    favorite: q.favorite,
    notedAt: q.notedAt,
    source: q.source,
    tags: q.tags,
    boardId: q.boardId,
  );

  void toggleChrome([bool? show]) {
    chrome = show ?? !chrome;
    notifyListeners();
  }

  void dismissTapped() {
    final open = tapped != null;
    tapped = null;
    reshaped = null;
    if (open) unawaited(link.run('clearSelection'));
    notifyListeners();
  }

  /// The quote the handles were dragged to takes the new words and place; the page draws it as it now is.
  Future<void> saveReshaped() async {
    final m = tapped, r = reshaped, s = store;
    if (m == null || r == null || s == null) return;
    final q = await s.quote(m.quoteId);
    if (q == null) return;
    await s.updateQuote(m.quoteId, _draft(q, text: r.text, location: r.cfi));
    tapped = null;
    reshaped = null;
    await link.run('clearSelection');
    await loadMarks();
    notifyListeners();
  }

  /// The quote a mark stands for, as the library holds it (for the app's own edit form).
  Quote? quoteOf(ReaderMark m) =>
      _quotes.where((q) => q.id == m.quoteId).firstOrNull;

  /// Whether the page can be turned another way than by tapping its sides: a book that is open can be swiped and has
  /// its slider, and a scrolled one scrolls.
  bool get canTurnWithoutTaps => phase == ReaderPhase.ready;

  // ---- reading aloud and translating, both by the phone's own services ----------------------------------------------

  /// True from the press of Read aloud until it is stopped or the book runs out.
  bool readingAloud = false;
  int _readRun = 0;
  Completer<String>? _pageText;

  Future<String> _askPageText() async {
    final w = _pageText = Completer<String>();
    await link.run('pageText');
    return w.future.timeout(const Duration(seconds: 5), onTimeout: () => '');
  }

  /// Reads the page in view, turns the page and reads on until [stopReadingAloud] or the last page. False when the
  /// phone has no voice for the book's language (nothing is said).
  Future<bool> readAloud() async {
    if (readingAloud) {
      await stopReadingAloud();
      return true;
    }
    readingAloud = true;
    final run = ++_readRun;
    notifyListeners();
    var voice = true;
    String? last;
    while (readingAloud && run == _readRun) {
      final text = await _askPageText();
      if (!readingAloud || run != _readRun) break;
      if (text.trim().isEmpty || text == last) break;
      last = text;
      // a sentence at a time, each painted on the page as it is said, so the reader's eye can follow the voice
      for (final sentence in sentencesOf(text)) {
        if (!readingAloud || run != _readRun) break;
        await link.run('along', [sentence]);
        if (!await speaker.speak(sentence, language)) {
          voice = false;
          break;
        }
      }
      if (!voice || !readingAloud || run != _readRun) break;
      await next();
      await Future<void>.delayed(pageTurnPause);
    }
    await link.run('alongClear');
    if (run == _readRun) {
      readingAloud = false;
      notifyListeners();
    }
    return voice;
  }

  /// Speed reading: the page shown one word at a time in the middle of the screen at [wpm] words a minute, turning the page and
  /// reading on until [stopSpeedReading] or the last page. [speedWord] is the word in view.
  bool speedReading = false;
  String speedWord = '';
  int _speedRun = 0;

  Future<void> speedRead({int wpm = 300}) async {
    if (speedReading) {
      stopSpeedReading();
      return;
    }
    speedReading = true;
    final run = ++_speedRun;
    notifyListeners();
    final gap = Duration(milliseconds: (60000 / wpm.clamp(60, 1200)).round());
    String? last;
    bool live() => speedReading && run == _speedRun;
    while (live()) {
      final text = await _askPageText();
      if (!live() || text.trim().isEmpty || text == last) break;
      last = text;
      for (final w in text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
        if (!live()) break;
        speedWord = w;
        notifyListeners();
        // a longer word and a word that ends a sentence are given longer, or the eye cannot keep up
        final extra =
            (w.length > 8 ? 1 : 0) + (RegExp(r'[.!?;:]$').hasMatch(w) ? 1 : 0);
        await Future<void>.delayed(gap * (1 + extra * 0.5));
      }
      if (!live()) break;
      await next();
      await Future<void>.delayed(pageTurnPause);
    }
    if (run == _speedRun) {
      speedReading = false;
      speedWord = '';
      notifyListeners();
    }
  }

  void stopSpeedReading() {
    _speedRun++;
    speedReading = false;
    speedWord = '';
    _pageText?.complete('');
    notifyListeners();
  }

  Future<void> stopReadingAloud() async {
    _readRun++;
    readingAloud = false;
    _pageText?.complete('');
    notifyListeners();
    await speaker.stop();
    await link.run('alongClear');
  }

  /// Says just the selected passage.
  Future<bool> speakSelection(String text) async {
    if (readingAloud) await stopReadingAloud();
    return speaker.speak(text, language);
  }

  Future<bool> translate(String text) => platform.translate(text);

  @override
  void dispose() {
    _saver?.cancel();
    _readRun++;
    readingAloud = false;
    _pageText?.complete('');
    unawaited(speaker.stop());
    unawaited(platform.keepAwake(false));
    final p = place;
    if (p != null) unawaited(memory.savePosition(bookKey, p));
    super.dispose();
  }
}
