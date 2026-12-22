import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// A description as the reader should see it. Providers send HTML (`<b>`, `<br>`, `&#8211;`), people type Markdown,
/// and both are drawn as formatting instead of as the marks. Nothing here runs: `<script>` and `<style>` are dropped
/// with their contents, an `on…` handler or a `javascript:` link is never kept, and only http(s) and mailto links
/// are made tappable. The words are never changed, only how they are drawn.
class RichDescription extends StatefulWidget {
  const RichDescription(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.textDirection,
  });

  final String text;
  final TextDirection? textDirection;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  State<RichDescription> createState() => _RichDescriptionState();
}

class _RichDescriptionState extends State<RichDescription> {
  final _taps = <TapGestureRecognizer>[];

  void _release() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _release();
    final base = widget.style ?? DefaultTextStyle.of(context).style;
    final link = Theme.of(context).colorScheme.primary;
    return Text.rich(
      TextSpan(
        children: richSpans(
          widget.text,
          base,
          linkColour: link,
          onLink: (url) {
            final t = TapGestureRecognizer()
              ..onTap = () => launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              );
            _taps.add(t);
            return t;
          },
        ),
      ),
      maxLines: widget.maxLines,
      overflow: widget.overflow ?? TextOverflow.clip,
      textAlign: widget.textAlign,
      textDirection: widget.textDirection,
    );
  }
}

const _entities = <String, String>{
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': '\u00a0',
  'ndash': '–',
  'mdash': '—',
  'hellip': '…',
  'lsquo': '‘',
  'rsquo': '’',
  'ldquo': '“',
  'rdquo': '”',
  'copy': '©',
  'reg': '®',
  'trade': '™',
  'laquo': '«',
  'raquo': '»',
  'middot': '·',
  'bull': '•',
  'eacute': 'é',
  'egrave': 'è',
  'agrave': 'à',
  'aacute': 'á',
  'uuml': 'ü',
  'ouml': 'ö',
  'auml': 'ä',
};

/// `&amp;`, `&#8211;` and `&#x2014;` as the characters they stand for; an entity this does not know is left as written.
String decodeEntities(String s) =>
    s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);'), (m) {
      final e = m.group(1)!;
      if (e.startsWith('#x')) {
        final n = int.tryParse(e.substring(2), radix: 16);
        return n == null || n > 0x10ffff ? m.group(0)! : String.fromCharCode(n);
      }
      if (e.startsWith('#')) {
        final n = int.tryParse(e.substring(1));
        return n == null || n > 0x10ffff ? m.group(0)! : String.fromCharCode(n);
      }
      return _entities[e] ?? m.group(0)!;
    });

/// The HTML in [src] turned into Markdown, with the tags this app can draw kept as their Markdown marks and every
/// other tag dropped. Scripts, styles and comments go with their contents.
String htmlToMarkdown(String src) {
  var s = src
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
      .replaceAll(
        RegExp(
          r'<(script|style|iframe|object|embed)\b[^>]*>.*?</\1\s*>',
          caseSensitive: false,
          dotAll: true,
        ),
        '',
      );
  s = s.replaceAllMapped(
    RegExp(
      r'''<a\s[^>]*?href\s*=\s*["']([^"']*)["'][^>]*>(.*?)</a\s*>''',
      caseSensitive: false,
      dotAll: true,
    ),
    (m) {
      final url = decodeEntities(m.group(1)!).trim();
      final label = m.group(2)!;
      return _safeUrl(url) ? '[$label]($url)' : label;
    },
  );
  s = s
      .replaceAll(RegExp(r'<(b|strong)\b[^>]*>', caseSensitive: false), '**')
      .replaceAll(RegExp(r'</(b|strong)\s*>', caseSensitive: false), '**')
      .replaceAll(RegExp(r'<(i|em)\b[^>]*>', caseSensitive: false), '*')
      .replaceAll(RegExp(r'</(i|em)\s*>', caseSensitive: false), '*')
      .replaceAll(RegExp(r'<code\b[^>]*>', caseSensitive: false), '`')
      .replaceAll(RegExp(r'</code\s*>', caseSensitive: false), '`')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<h[1-6]\b[^>]*>', caseSensitive: false), '\n\n# ')
      .replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n- ')
      .replaceAll(
        RegExp(r'<blockquote\b[^>]*>', caseSensitive: false),
        '\n\n> ',
      )
      .replaceAll(
        RegExp(r'</(p|div|h[1-6]|blockquote)\s*>', caseSensitive: false),
        '\n\n',
      )
      .replaceAll(RegExp(r'</(li|ul|ol)\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</?[a-zA-Z][^>]*>'), '');
  return decodeEntities(s)
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

bool _safeUrl(String u) {
  final l = u.toLowerCase();
  return l.startsWith('http://') ||
      l.startsWith('https://') ||
      l.startsWith('mailto:');
}

final _inline = RegExp(
  r'\*\*(?!\s)(.+?)(?<!\s)\*\*'
  r'|__(?!\s)(.+?)(?<!\s)__'
  r'|~~(?!\s)(.+?)(?<!\s)~~'
  r'|`([^`]+)`'
  r'|\[([^\]]+)\]\(([^)\s]+)\)'
  r'|(?<![\w*])\*(?![\s*])(.+?)(?<![\s*])\*(?![\w*])'
  r'|(?<![\w_])_(?![\s_])(.+?)(?<![\s_])_(?![\w_])',
  dotAll: true,
);

/// The words of [src] with its formatting marks taken out, for measuring and for a plain-text use.
String plainText(String src) {
  final out = StringBuffer();
  for (final s in richSpans(src, const TextStyle(), linkColour: Colors.blue)) {
    out.write(s.toPlainText());
  }
  return out.toString();
}

/// [src] (HTML, Markdown or both) as spans in [base]. [onLink] gives the tap handler for a link; without it a link is
/// only drawn.
List<InlineSpan> richSpans(
  String src,
  TextStyle base, {
  required Color linkColour,
  GestureRecognizer? Function(String url)? onLink,
}) {
  final md = htmlToMarkdown(src);
  final out = <InlineSpan>[];
  final lines = md.split('\n');
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    var style = base;
    var lead = '';
    final h = RegExp(r'^\s{0,3}(#{1,6})\s+(.*)$').firstMatch(line);
    final li = RegExp(r'^\s{0,3}([-*+•]|\d+[.)])\s+(.*)$').firstMatch(line);
    final q = RegExp(r'^\s{0,3}>\s?(.*)$').firstMatch(line);
    if (h != null) {
      line = h.group(2)!;
      style = base.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: (base.fontSize ?? 14) * (h.group(1)!.length <= 2 ? 1.2 : 1.1),
      );
    } else if (li != null) {
      final m = li.group(1)!;
      lead = RegExp(r'^\d').hasMatch(m) ? '$m ' : '•  ';
      line = li.group(2)!;
    } else if (q != null) {
      line = q.group(1)!;
      style = base.copyWith(fontStyle: FontStyle.italic);
      lead = '│ ';
    }
    if (lead.isNotEmpty) out.add(TextSpan(text: lead, style: style));
    out.addAll(_inlineSpans(line, style, linkColour, onLink));
    if (i < lines.length - 1) out.add(TextSpan(text: '\n', style: base));
  }
  return out;
}

List<InlineSpan> _inlineSpans(
  String s,
  TextStyle style,
  Color linkColour,
  GestureRecognizer? Function(String url)? onLink, [
  int depth = 0,
]) {
  final out = <InlineSpan>[];
  var at = 0;
  for (final m in _inline.allMatches(s)) {
    if (m.start > at) out.add(TextSpan(text: s.substring(at, m.start)));
    final inner = depth < 4;
    List<InlineSpan> nest(String t, TextStyle st) => inner
        ? _inlineSpans(t, st, linkColour, onLink, depth + 1)
        : [TextSpan(text: t, style: st)];
    if (m.group(1) != null || m.group(2) != null) {
      out.addAll(
        nest(
          (m.group(1) ?? m.group(2))!,
          style.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    } else if (m.group(3) != null) {
      out.addAll(
        nest(
          m.group(3)!,
          style.copyWith(decoration: TextDecoration.lineThrough),
        ),
      );
    } else if (m.group(4) != null) {
      out.add(
        TextSpan(
          text: m.group(4),
          style: style.copyWith(
            fontFamily: 'monospace',
            backgroundColor: linkColour.withValues(alpha: 0.12),
          ),
        ),
      );
    } else if (m.group(5) != null) {
      final url = m.group(6)!;
      final ok = _safeUrl(url);
      out.addAll(
        nest(
          m.group(5)!,
          ok
              ? style.copyWith(
                  color: linkColour,
                  decoration: TextDecoration.underline,
                )
              : style,
        ).map(
          (c) => ok && c is TextSpan && c.recognizer == null && onLink != null
              ? TextSpan(
                  text: c.text,
                  style: c.style,
                  children: c.children,
                  recognizer: onLink(url),
                )
              : c,
        ),
      );
    } else {
      out.addAll(
        nest(
          (m.group(7) ?? m.group(8))!,
          style.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    }
    at = m.end;
  }
  if (at < s.length) out.add(TextSpan(text: s.substring(at)));
  return out
      .map(
        (c) => c is TextSpan && c.style == null && c.recognizer == null
            ? TextSpan(text: c.text, style: style, children: c.children)
            : c,
      )
      .toList();
}
