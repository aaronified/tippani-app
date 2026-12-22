import 'koreader_sidecar.dart';

/// Reads what Readest's annotation export writes (`$format: "readest-annotations"`, version 1) as the same book-and-
/// highlights shape a KOReader sidecar has, so the folder import that dedupes, matches and queues them needs no second
/// path (ADR-0103). Null when [j] is not one. A bookmark has no text and an entry without text is passed over, like an
/// empty KOReader highlight.
KoSidecar? readestExport(Map<dynamic, dynamic> j) {
  if (j[r'$format'] != 'readest-annotations') return null;
  final book = j['book'];
  if (book is! Map) return null;
  String s(Object? v) => v is String ? v : '';
  // Readest's hash of the file is the partial MD5 KOReader uses; failing that, its hash of the metadata still tells two
  // books apart for the dedupe key.
  final id =
      (s(book['hash']).isNotEmpty ? s(book['hash']) : s(book['metaHash']))
          .trim()
          .toLowerCase();
  if (id.isEmpty) return null;
  final notes = j['annotations'];
  return KoSidecar(
    md5: id,
    title: s(book['title']).trim(),
    authors: s(book['author']).trim(),
    format: s(book['format']).trim().toUpperCase(),
    position: '',
    percentage: 0,
    device: 'Readest',
    deviceId: '',
    updatedAt: _at(j['exportedAt']),
    annotations: [
      if (notes is List)
        for (final a in notes)
          if (a is Map && s(a['text']).trim().isNotEmpty)
            KoAnnotation(
              text: s(a['text']),
              note: s(a['note']),
              color: s(a['color']),
              datetime: _stamp(a['createdAt']),
            ),
    ],
  );
}

DateTime? _at(Object? ms) => ms is num && ms > 0
    ? DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true)
    : null;

/// The `YYYY-MM-DD HH:MM:SS` form a KOReader highlight carries its date in.
String _stamp(Object? ms) {
  final d = _at(ms);
  return d == null
      ? ''
      : d.toIso8601String().substring(0, 19).replaceFirst('T', ' ');
}
