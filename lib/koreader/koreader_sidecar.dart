import 'dart:convert';

import 'readest_export.dart';

/// One highlight in a KOReader sidecar.
class KoAnnotation {
  const KoAnnotation({
    required this.text,
    this.note = '',
    this.chapter = '',
    this.color = '',
    this.datetime = '',
    this.pos0 = '',
    this.pos1 = '',
  });

  final String text, note, chapter, color, datetime, pos0, pos1;

  /// When it was made, read as UTC; null when the plugin wrote no date or one that is not a date.
  DateTime? get at {
    final m = RegExp(r'^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2}:\d{2})')
        .firstMatch(datetime);
    return m == null ? null : DateTime.tryParse('${m[1]}T${m[2]}Z');
  }
}

/// What the Tippani plugin writes into `<folder>/<md5>.json` for one book: where the reader is and what they marked.
/// A Readest annotation export reads as one too (`readest_export.dart`). The plugin's schema, version 1:
/// `{version, md5, title, authors, format, position, percentage 0..1, device, device_id, updated_at, annotations: [...]}`.
class KoSidecar {
  const KoSidecar({
    required this.md5,
    required this.title,
    required this.authors,
    required this.format,
    required this.position,
    required this.percentage,
    required this.device,
    required this.deviceId,
    required this.updatedAt,
    required this.annotations,
  });

  final String md5, title, authors, format, position, device, deviceId;
  final double percentage;

  /// When the place was left (`YYYY-MM-DD HH:MM:SS UTC` in the file); null when absent or unreadable.
  final DateTime? updatedAt;
  final List<KoAnnotation> annotations;

  /// The sidecar in [bytes], or null when it is not one: not JSON, not an object, not version 1, or naming no book.
  static KoSidecar? parse(List<int> bytes) {
    final Object? raw;
    try {
      raw = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
    if (raw is Map && raw[r'$format'] != null) return readestExport(raw);
    if (raw is! Map || raw['version'] != 1) return null;
    final j = raw;
    String s(String k) {
      final v = j[k];
      // "authors" may be a list as well as KOReader's own newline-joined string
      if (v is List) return v.map((e) => '$e').join(', ');
      return v is String ? v : '';
    }

    final md5 = s('md5').trim().toLowerCase();
    if (md5.isEmpty) return null;
    final p = j['percentage'];
    final notes = j['annotations'];
    return KoSidecar(
      md5: md5,
      title: s('title').trim(),
      authors: s('authors')
          .split('\n')
          .map((a) => a.trim())
          .where((a) => a.isNotEmpty)
          .join(', '),
      format: s('format').trim().toUpperCase(),
      position: s('position'),
      percentage: p is num ? p.toDouble().clamp(0.0, 1.0) : 0,
      device: s('device'),
      deviceId: s('device_id'),
      updatedAt: _utc(s('updated_at')),
      annotations: [
        if (notes is List)
          for (final a in notes)
            if (a is Map &&
                a['text'] is String &&
                (a['text'] as String).trim().isNotEmpty)
              KoAnnotation(
                text: a['text'] as String,
                note: a['note'] is String ? a['note'] as String : '',
                chapter: a['chapter'] is String ? a['chapter'] as String : '',
                color: a['color'] is String ? a['color'] as String : '',
                datetime: a['datetime'] is String
                    ? a['datetime'] as String
                    : '',
                pos0: a['pos0'] is String ? a['pos0'] as String : '',
                pos1: a['pos1'] is String ? a['pos1'] as String : '',
              ),
      ],
    );
  }

  static DateTime? _utc(String v) {
    final m = RegExp(r'^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2}:\d{2})')
        .firstMatch(v.trim());
    return m == null ? null : DateTime.tryParse('${m[1]}T${m[2]}Z');
  }
}
