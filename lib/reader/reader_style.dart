/// How a page of the reader looks: the reader's choices, kept on this phone and sent to the book engine as one map
/// (Tippani ADR-0089). Pure Dart.
library;

import 'dart:convert';

/// A page's colours.
class ReaderTheme {
  const ReaderTheme(this.id, this.bg, this.fg, this.link);

  final String id;
  final String bg, fg, link;

  static const paper = ReaderTheme('paper', '#ffffff', '#1b1b1b', '#1a5fb4');
  static const sepia = ReaderTheme('sepia', '#f4ecd8', '#433422', '#8a5a1f');
  static const grey = ReaderTheme('grey', '#e0e0e0', '#222222', '#1a5fb4');
  static const dark = ReaderTheme('dark', '#1c1d1f', '#d6d6d6', '#7fb0f0');
  static const black = ReaderTheme('black', '#000000', '#b8b8b8', '#6f9fd8');
  static const all = [paper, sepia, grey, dark, black];

  static ReaderTheme byId(String? id) =>
      all.firstWhere((t) => t.id == id, orElse: () => paper);

  bool get isDark => id == 'dark' || id == 'black';
}

/// The typefaces offered: the book's own, and a few the phone has everywhere.
const readerFonts = <String, String>{
  'book': '',
  'serif': 'Georgia, "Noto Serif", serif',
  'sans': '"Noto Sans", Roboto, sans-serif',
  'mono': '"Noto Sans Mono", monospace',
  'libron': 'Libron, Georgia, serif',
  'atkinson': '"Atkinson Hyperlegible", "Noto Sans", sans-serif',
  'literata': 'Literata, Georgia, serif',
};

/// The faces that come with the app, by the key above: the Flutter family name each is registered under in pubspec.yaml,
/// and the name printed for it. Libron is by Nico Verbruggen, Atkinson Hyperlegible by the Braille Institute and Literata
/// by TypeTogether, all under the SIL Open Font Licence (assets/reader/fonts/LICENSE.md).
const readerBuiltInFonts = <String, String>{
  'libron': 'Libron',
  'atkinson': 'Atkinson Hyperlegible',
  'literata': 'Literata',
};

/// The key a font the reader added is kept under: `f:` and its family.
String userFontKey(String family) => 'f:$family';

String? userFontFamily(String key) =>
    key.startsWith('f:') && key.length > 2 ? key.substring(2) : null;

/// The CSS the engine is given for a font key.
String fontCss(String key) {
  final user = userFontFamily(key);
  if (user != null) {
    final clean = user.replaceAll(RegExp(r'["\\]'), '');
    return '"$clean", serif';
  }
  return readerFonts[key] ?? '';
}

/// The ways a tap on the page can be shared between going back, going forward and opening the bars.
const readerTapZones = ['lr', 'reversed', 'tb', 'one'];

/// Tap zones switched off: a tap only shows and hides the bars, and the page is turned by swiping or the slider.
const readerTapZonesOff = 'off';

class ReaderStyle {
  const ReaderStyle({
    this.theme = 'paper',
    this.fontSize = 18,
    this.font = 'book',
    this.overrideFont = false,
    this.lineHeight = 1.5,
    this.margin = 24,
    this.justify = true,
    this.hyphenate = true,
    this.scrolled = false,
    this.maxColumns = 2,
    this.paragraphSpacing = 0,
    this.overrideColors = false,
    this.animated = true,
    this.keepAwake = true,
    this.bold = false,
    this.weight = 0,
    this.wpm = 300,
    this.tapZones = 'lr',
    this.ruler = false,
    this.paragraph = false,
    this.instant = false,
  });

  final String theme;
  final double fontSize;
  final String font;
  final bool overrideFont;
  final double lineHeight;
  final double margin;
  final bool justify;
  final bool hyphenate;
  final bool scrolled;
  final int maxColumns;
  final double paragraphSpacing;
  final bool overrideColors;
  final bool animated;
  final bool keepAwake;

  /// A heavier weight for body text, easier to read on a dim or low-contrast screen.
  final bool bold;

  /// The weight body text is set in, 300 to 900 in steps of 100, or 0 for the book's own. Meant for a variable font, which has every
  /// step in between; a face with two weights shows the nearer.
  final int weight;

  /// Words a minute in speed reading, 100 to 900.
  final int wpm;

  /// Which parts of the page turn it: `lr` (left back, right forward), `reversed`, `tb` (top back, bottom forward), or `one` (the left quarter back, the right 40% forward, for a thumb).
  final String tapZones;

  /// A band that dims the rest of the page, to keep the eye on the line being read; the reader drags it.
  final bool ruler;

  /// Paragraph mode: one paragraph lit and the rest dimmed, a tap on the page moving the light by a paragraph.
  final bool paragraph;

  /// A passage is highlighted the moment it is selected, in the first colour the reader has not hidden, with no bar to press.
  final bool instant;

  ReaderTheme get colours => ReaderTheme.byId(theme);

  ReaderStyle copyWith({
    String? theme,
    double? fontSize,
    String? font,
    bool? overrideFont,
    double? lineHeight,
    double? margin,
    bool? justify,
    bool? hyphenate,
    bool? scrolled,
    int? maxColumns,
    double? paragraphSpacing,
    bool? overrideColors,
    bool? animated,
    bool? keepAwake,
    bool? bold,
    int? weight,
    int? wpm,
    String? tapZones,
    bool? ruler,
    bool? paragraph,
    bool? instant,
  }) => ReaderStyle(
    theme: theme ?? this.theme,
    fontSize: fontSize ?? this.fontSize,
    font: font ?? this.font,
    overrideFont: overrideFont ?? this.overrideFont,
    lineHeight: lineHeight ?? this.lineHeight,
    margin: margin ?? this.margin,
    justify: justify ?? this.justify,
    hyphenate: hyphenate ?? this.hyphenate,
    scrolled: scrolled ?? this.scrolled,
    maxColumns: maxColumns ?? this.maxColumns,
    paragraphSpacing: paragraphSpacing ?? this.paragraphSpacing,
    overrideColors: overrideColors ?? this.overrideColors,
    animated: animated ?? this.animated,
    keepAwake: keepAwake ?? this.keepAwake,
    bold: bold ?? this.bold,
    weight: weight ?? this.weight,
    wpm: wpm ?? this.wpm,
    tapZones: tapZones ?? this.tapZones,
    ruler: ruler ?? this.ruler,
    paragraph: paragraph ?? this.paragraph,
    instant: instant ?? this.instant,
  );

  /// What the engine's `setStyle` takes.
  Map<String, Object?> toEngine() {
    final c = colours;
    return {
      'flow': scrolled ? 'scrolled' : 'paginated',
      'fontSize': fontSize,
      'lineHeight': lineHeight,
      'fontFamily': fontCss(font),
      'overrideFont': overrideFont && font != 'book',
      'justify': justify,
      'hyphenate': hyphenate,
      'paragraphSpacing': paragraphSpacing,
      'margin': margin,
      'maxColumns': maxColumns,
      'bg': c.bg,
      'fg': c.fg,
      'link': c.link,
      'overrideColors': overrideColors,
      'animated': animated,
      'bold': bold,
      'weight': weight,
      'paragraph': paragraph,
    };
  }

  Map<String, Object?> toJson() => {
    'theme': theme,
    'fontSize': fontSize,
    'font': font,
    'overrideFont': overrideFont,
    'lineHeight': lineHeight,
    'margin': margin,
    'justify': justify,
    'hyphenate': hyphenate,
    'scrolled': scrolled,
    'maxColumns': maxColumns,
    'paragraphSpacing': paragraphSpacing,
    'overrideColors': overrideColors,
    'animated': animated,
    'keepAwake': keepAwake,
    'bold': bold,
    'weight': weight,
    'wpm': wpm,
    'tapZones': tapZones,
    'ruler': ruler,
    'paragraph': paragraph,
    'instant': instant,
  };

  String encode() => jsonEncode(toJson());

  /// Reads what [encode] wrote; anything unreadable or out of range falls back to the default. Never throws.
  static ReaderStyle decode(String? s) {
    if (s == null || s.isEmpty) return const ReaderStyle();
    try {
      final j = jsonDecode(s);
      if (j is! Map) return const ReaderStyle();
      double n(String k, double d, double lo, double hi) =>
          j[k] is num ? (j[k] as num).toDouble().clamp(lo, hi) : d;
      bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      final font = j['font'];
      return ReaderStyle(
        theme: ReaderTheme.byId(j['theme'] as String?).id,
        fontSize: n('fontSize', 18, 10, 48),
        font:
            font is String &&
                (readerFonts.containsKey(font) || userFontFamily(font) != null)
            ? font
            : 'book',
        overrideFont: b('overrideFont', false),
        lineHeight: n('lineHeight', 1.5, 1.0, 2.4),
        margin: n('margin', 24, 0, 96),
        justify: b('justify', true),
        hyphenate: b('hyphenate', true),
        scrolled: b('scrolled', false),
        maxColumns: (n('maxColumns', 2, 1, 3)).round(),
        paragraphSpacing: n('paragraphSpacing', 0, 0, 2),
        overrideColors: b('overrideColors', false),
        animated: b('animated', true),
        keepAwake: b('keepAwake', true),
        bold: b('bold', false),
        weight: j['weight'] is num
            ? (((j['weight'] as num).round() ~/ 100) * 100).clamp(0, 900) == 0
                  ? 0
                  : (((j['weight'] as num).round() ~/ 100) * 100).clamp(
                      300,
                      900,
                    )
            : 0,
        wpm: n('wpm', 300, 100, 900).round(),
        tapZones:
            readerTapZones.contains(j['tapZones']) ||
                j['tapZones'] == readerTapZonesOff
            ? j['tapZones'] as String
            : 'lr',
        ruler: b('ruler', false),
        paragraph: b('paragraph', false),
        instant: b('instant', false),
      );
    } on Object {
      return const ReaderStyle();
    }
  }
}

/// What the engine says it is showing, from a `relocate` message.
class ReaderPlace {
  const ReaderPlace({
    required this.fraction,
    required this.cfi,
    this.current,
    this.total,
    this.chapter = '',
    this.page,
    this.tocHref = '',
  });

  final double fraction;
  final String cfi;
  final int? current, total;
  final String chapter;
  final String? page;
  final String tocHref;

  static ReaderPlace? fromMessage(Map<String, Object?> m) {
    final f = m['fraction'];
    final c = m['cfi'];
    if (f is! num || c is! String) return null;
    return ReaderPlace(
      fraction: f.toDouble().clamp(0, 1),
      cfi: c,
      current: m['current'] is num ? (m['current'] as num).round() : null,
      total: m['total'] is num ? (m['total'] as num).round() : null,
      chapter: m['tocLabel'] is String ? m['tocLabel'] as String : '',
      page: m['page'] is String ? m['page'] as String : null,
      tocHref: m['tocHref'] is String ? m['tocHref'] as String : '',
    );
  }
}

class TocEntry {
  const TocEntry(this.label, this.href, this.depth);

  final String label, href;
  final int depth;

  static List<TocEntry> list(Object? j) => [
    if (j is List)
      for (final e in j)
        if (e is Map && e['href'] is String)
          TocEntry(
            (e['label'] as String? ?? '').trim(),
            e['href'] as String,
            e['depth'] is int ? e['depth'] as int : 0,
          ),
  ];
}
