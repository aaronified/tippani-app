/// Pictures: the suppliers that search for them, and the one fetch that brings one to the phone
/// (internal/metadata/image_search.go, google_scrape.go, covers.go).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'isbn.dart';
import 'lookup_http.dart';

/// One picture a search found: the address, a smaller one where the source gives it, and the source's short name.
class PictureHit {
  const PictureHit(this.url, this.source, [this.thumb = '']);
  final String url, source, thumb;
}

/// Amazon's picture CDN, which files a print book's cover under its ISBN-10. No key and no cookie.
List<String> amazonCoverUrls(String isbn) {
  final ten = isbn13to10(normalizeIsbn(isbn));
  return ten.isEmpty
      ? const []
      : ['https://images-na.ssl-images-amazon.com/images/P/$ten.01._SCLZZZZZZZ_.jpg'];
}

/// Whether there is a real picture at [url]: the CDN answers a missing cover with a tiny placeholder.
Future<bool> imageIsReal(LookupHttp http, String url) async {
  try {
    final answer = await http.head(Uri.parse(url));
    final length = answer.contentLength;
    return answer.status == 200 &&
        answer.contentType.startsWith('image/') &&
        !(length != null && length >= 0 && length < 512);
  } on LookupError {
    return false;
  }
}

final _amazonImage = RegExp(
  r'https://m\.media-amazon\.com/images/I/[A-Za-z0-9%+._-]+\.(?:jpg|png|webp)',
);
final _amazonSize = RegExp(r'\._[A-Za-z0-9,_]+_(\.[a-zA-Z]+)$');

/// The marketplace to ask; [domain] is the saved one, '' for the server's default. A value that is not a plain
/// Amazon host is not sent the cookie.
String amazonHost(String domain) {
  final d = domain.trim().toLowerCase();
  return RegExp(r'^(www\.)?amazon(\.[a-z]{2,3}){1,2}$').hasMatch(d)
      ? d
      : 'www.amazon.com';
}

/// The product art on one page of Amazon's search, full size. Only with the reader's own cookie.
Future<List<PictureHit>> amazonImageSearch(
  LookupHttp http,
  String query, {
  required String cookie,
  String domain = '',
  int n = 8,
}) async {
  if (query.trim().isEmpty || cookie.trim().isEmpty) return const [];
  final answer = await http.get(
    Uri.parse(
      'https://${amazonHost(domain)}/s?k=${Uri.encodeQueryComponent(query.trim())}',
    ),
    headers: {
      'User-Agent': LookupHttp.browserAgent,
      'Accept-Language': 'en-US,en;q=0.9',
      'Cookie': cookie.trim(),
    },
    maxBytes: LookupHttp.maxPage,
    cut: true,
  );
  if (answer.status != 200) return const [];
  final seen = <String>{};
  return [
    for (final m in _amazonImage.allMatches(answer.text))
      if (m[0]!.replaceFirstMapped(_amazonSize, (g) => g[1]!) case final full
          when seen.add(full))
        PictureHit(full, 'amazon'),
  ].take(n).toList();
}

final _gstatic = RegExp(
  r'https://encrypted-tbn\d\.gstatic\.com/images\?[A-Za-z0-9%&;=_:./+-]+',
);

/// The previews on Google's picture results page. Off unless the reader turned it on.
Future<List<PictureHit>> googleImageScrape(
  LookupHttp http,
  String query, {
  required bool enabled,
  int n = 8,
}) async {
  if (!enabled || query.trim().isEmpty) return const [];
  final answer = await http.get(
    Uri.parse(
      'https://www.google.com/search?tbm=isch&safe=active&q=${Uri.encodeQueryComponent(query.trim())}',
    ),
    headers: const {
      'User-Agent': LookupHttp.browserAgent,
      'Accept-Language': 'en-US,en;q=0.9',
      // what a browser that has answered the consent page sends
      'Cookie': 'CONSENT=YES+; SOCS=CAESHAgBEhJnd3NfMjAyNDA4MTUtMF9SQzIaAmVuIAEaBgiA_LyaBg',
    },
    maxBytes: LookupHttp.maxPage,
    cut: true,
  );
  if (answer.status != 200) return const [];
  final seen = <String>{};
  return [
    for (final m in _gstatic.allMatches(answer.text))
      if (m[0]!.replaceAll('&amp;', '&') case final u when seen.add(u))
        PictureHit(u, 'google', u),
  ].take(n).toList();
}

final _catalogueHosts = [
  for (final h in const [
    r'covers\.openlibrary\.org',
    r'books\.google\.com',
    r'books\.googleusercontent\.com',
    r'image\.tmdb\.org',
    r'artworks\.thetvdb\.com',
    r'images-na\.ssl-images-amazon\.com',
    r'm\.media-amazon\.com',
    r'commons\.wikimedia\.org',
    r'upload\.wikimedia\.org',
    r'thumb\.wikimedia\.org',
    r'images\.igdb\.com',
    r'static\.wikia\.nocookie\.net',
    r'archive\.org',
    r'ia\d+\.us\.archive\.org',
  ])
    RegExp('^$h\$'),
];

/// Whether a picture address a supplier answered with may be fetched: https, on a host that serves pictures.
bool isCatalogueImage(Uri u) =>
    u.scheme == 'https' && _catalogueHosts.any((h) => h.hasMatch(u.host));

/// The kind of picture [bytes] are ('jpg', 'png', 'webp', 'gif', 'svg'), or '' when they are not one.
String imageKind(Uint8List b) {
  bool starts(List<int> sig, [int at = 0]) {
    if (b.length < at + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (b[at + i] != sig[i]) return false;
    }
    return true;
  }

  if (starts(const [0xFF, 0xD8, 0xFF])) return 'jpg';
  if (starts(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return 'png';
  }
  if (starts(utf8.encode('RIFF')) && starts(utf8.encode('WEBPVP'), 8)) {
    return 'webp';
  }
  if (starts(utf8.encode('GIF87a')) || starts(utf8.encode('GIF89a'))) {
    return 'gif';
  }
  var head = utf8.decode(
    b.sublist(0, b.length > 1024 ? 1024 : b.length),
    allowMalformed: true,
  );
  head = head
      .replaceFirst('﻿', '')
      .replaceAll(
        RegExp(r'<\?.*?\?>|<!--.*?-->|<!DOCTYPE[^>]*>', dotAll: true),
        '',
      )
      .trimLeft();
  return head.startsWith('<svg') ? 'svg' : '';
}

/// A supplier's picture, brought to the phone: the hosts above only, at most 10 MB, and really a picture.
/// Null when it cannot be had.
Future<(Uint8List, String)?> fetchCatalogueImage(
  LookupHttp http,
  String url, {
  int redirects = 2,
}) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !isCatalogueImage(uri)) return null;
  try {
    final answer = await http.get(
      uri,
      maxBytes: LookupHttp.maxImage,
      redirects: redirects,
      allow: isCatalogueImage,
    );
    if (answer.status != 200) return null;
    final kind = imageKind(answer.bytes);
    if (kind.isEmpty) return null;
    // a tracking pixel is a picture and not a cover
    if (answer.bytes.length < (kind == 'svg' ? 48 : 512)) return null;
    return (answer.bytes, kind);
  } on LookupError {
    return null;
  }
}

/// How many pixels wide a JPEG, PNG or GIF says it is; 0 for anything else, as the server reads it.
int imageWidth(Uint8List b) {
  final kind = imageKind(b);
  int be(int at) => (b[at] << 8) | b[at + 1];
  if (kind == 'png' && b.length >= 24) return (be(16) << 16) | be(18);
  if (kind == 'gif' && b.length >= 8) return b[6] | (b[7] << 8);
  if (kind != 'jpg') return 0;
  var at = 2;
  while (at + 8 < b.length && b[at] == 0xFF) {
    final marker = b[at + 1];
    // the start-of-frame markers, but not the tables that share their range
    if (marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC) {
      return be(at + 7);
    }
    at += marker == 0xFF ? 1 : 2 + be(at + 2);
  }
  return 0;
}
