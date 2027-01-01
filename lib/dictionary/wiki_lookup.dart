/// What Wikipedia and the book's own Fandom wiki say about a selected name or phrase, asked of the server so that one
/// implementation answers the app and the web, and the server's offline switch holds (Tippani ADR-0097; the server half is
/// Tippani ADR-0971, `GET /lookup/wiki`).
library;

import '../api/api_client.dart';
import '../api/capabilities.dart';

class WikiPage {
  const WikiPage({
    required this.title,
    required this.extract,
    required this.url,
    this.image = '',
    this.wiki = '',
  });

  final String title;
  final String extract;
  final String url;
  final String image;

  /// For Fandom, the wiki's name ("vfv"), which says whose wiki it was.
  final String wiki;

  static WikiPage? from(Object? j) {
    if (j is! Map || j['extract'] is! String || j['title'] is! String) {
      return null;
    }
    return WikiPage(
      title: j['title'] as String,
      extract: j['extract'] as String,
      url: j['url'] as String? ?? '',
      image: j['image'] as String? ?? '',
      wiki: j['wiki'] as String? ?? '',
    );
  }
}

class WikiResult {
  const WikiResult({this.wikipedia, this.fandom});

  final WikiPage? wikipedia, fandom;
}

class WikiLookup {
  const WikiLookup(this.api, {this.offered});

  final ApiClient? Function() api;

  /// Whether the server offers the lookup; not given, it is taken to.
  final bool Function()? offered;

  bool get isOffered => offered?.call() ?? true;

  /// The server's name for the lookup in its `features`.
  static const feature = 'wiki-lookup';

  /// Whether a server offers the lookup: never with no server paired. One not asked yet, or not answering, is not taken
  /// to lack it.
  static bool serverOffers({required bool paired, Capabilities? server}) =>
      paired && (server == null || server.has(feature));

  /// The app's one lookup, set by the harness.
  static WikiLookup? instance;

  /// Both answers, either of which may be absent. A server without the lookup, no connection, or no page gives none.
  Future<WikiResult> lookup(String q, String lang, {int? workId}) async {
    final c = api();
    if (c == null) return const WikiResult();
    try {
      final j = await c.getJson(
        '/lookup/wiki?q=${Uri.encodeQueryComponent(q)}'
        '&lang=${Uri.encodeQueryComponent(lang)}'
        '${workId == null ? '' : '&work_id=$workId'}',
      );
      if (j is! Map) return const WikiResult();
      return WikiResult(
        wikipedia: WikiPage.from(j['wikipedia']),
        fandom: WikiPage.from(j['fandom']),
      );
    } on Object {
      return const WikiResult();
    }
  }
}
