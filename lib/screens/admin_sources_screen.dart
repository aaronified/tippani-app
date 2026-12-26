import 'package:flutter/material.dart';

import '../widgets/message_bar.dart';
import '../admin/admin_service.dart';
import '../api/cached_read.dart';
import 'admin_widgets.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/toggles.dart';
import '../widgets/text_prompt.dart';

/// The name of a metadata source in words.
String sourceName(String s) =>
    {
      'google': tx('vocab.source.google.label'),
      'openlibrary': tx('vocab.source.openlibrary.label'),
      'amazon': 'Amazon',
      'tmdb': 'TMDB',
      'tvdb': 'TheTVDB',
      'igdb': 'IGDB',
      'wikipedia': 'Wikipedia',
      'wikidata': 'Wikidata',
      'imdb': 'IMDb',
      'fandom': 'Fandom',
      'letterboxd': tx('vocab.source.letterboxd.label'),
      'google-images': tx('vocab.source.google-images.label'),
      'hardcover': 'Hardcover',
      'epub': tx('vocab.source.epub.label'),
      'manual': tx('vocab.source.manual.label'),
    }[s] ??
    s;

/// What a source supplies, in the web's words for its four areas; an area the app has no word for is the server's own.
String _areaWords(String a) => switch (a) {
  'books' ||
  'films' ||
  'games' ||
  'pictures' ||
  'people' => tx('settings.metadata.area.$a.label'),
  _ => a,
};

String _stateWords(String s) => switch (s) {
  'needed' => tx('app.admin_sources.needs_a_key'),
  'optional' => tx('app.admin_sources.works_without_a_key'),
  'builtin' => tx('app.admin_sources.built_in'),
  'ok' => tx('app.admin_sources.working'),
  _ => s,
};

class _KeyField {
  const _KeyField(this.field, this.label, this.source, {this.secret = true});
  final String field, label, source;
  final bool secret;
}

final _keyFields = [
  _KeyField('tmdb_key', 'app.admin_sources.tmdb_key', 'tmdb'),
  _KeyField('tvdb_key', 'app.admin_sources.tvdb_key', 'tvdb'),
  _KeyField('tvdb_pin', 'app.admin_sources.tvdb_pin', 'tvdb'),
  _KeyField('igdb_client_id', 'app.admin_sources.igdb_client_id', 'igdb'),
  _KeyField('igdb_secret', 'app.admin_sources.igdb_secret', 'igdb'),
  _KeyField(
    'google_books_key',
    tx('app.admin_sources.google_books_key'),
    'google',
  ),
  _KeyField('amazon_cookie', tx('app.admin_sources.amazon_cookie'), 'amazon'),
  _KeyField(
    'amazon_domain',
    tx('app.admin_sources.amazon_domain'),
    'amazon',
    secret: false,
  ),
];

/// Who the server asks for details (books, films, people, pictures) and the keys it asks with. Each source can be
/// tested, a key can be set or cleared (a secret is never shown back), and the reading of Google's image results
/// switched on.
class AdminSourcesScreen extends StatefulWidget {
  const AdminSourcesScreen({super.key, required this.service});

  final AdminService service;

  @override
  State<AdminSourcesScreen> createState() => _AdminSourcesScreenState();
}

class _AdminSourcesScreenState extends State<AdminSourcesScreen> {
  List<MetadataSourceRow>? _sources;
  MetadataKeys? _keys;
  String? _problem;
  String? _asking;

  @override
  void initState() {
    super.initState();
    _read();
  }

  final _reads = CachedRead();

  /// The phone's copy at once, the server's answer in place of it when it lands (ADR-0032). [live] is the read
  /// after a test or a key was saved, which never answers from the phone.
  Future<void> _read({bool live = false}) =>
      _reads.run<({List<MetadataSourceRow> sources, MetadataKeys keys})>(
        load: () async => (
          sources: await widget.service.metadataSources(),
          keys: await widget.service.metadataKeys(),
        ),
        alive: () => mounted,
        haveCopy: _sources != null,
        live: live,
        draw: (v) => setState(() {
          _sources = v.sources;
          _keys = v.keys;
          _problem = null;
        }),
        fail: (e) => setState(() => _problem = problemText(e)),
      );

  Future<void> _test([String? source]) async {
    setState(() => _asking = source ?? 'all');
    final ok = await attempt(context, () => widget.service.testSources(source));
    if (ok) await _read(live: true);
    if (mounted) setState(() => _asking = null);
  }

  Future<void> _set(_KeyField f) async {
    final v = await askText(
      context,
      title: context.tr(f.label),
      label: f.secret
          ? context.tr('app.admin_sources.new_value_kept_secret')
          : context.tr('app.admin_sources.value'),
      secret: f.secret,
      initial: f.secret ? '' : (_keys?.text(f.field) ?? ''),
      action: context.tr('common.action.save.label'),
      needed: false,
      trim: false,
    );
    if (v == null || !mounted) return;
    final ok = await attempt(context, () async {
      _keys = await widget.service.saveMetadataKey(f.field, v.trim());
    });
    if (ok && mounted) {
      say(
        context,
        v.trim().isEmpty
            ? context.tr('app.admin_sources.cleared')
            : context.tr('settings.keys.saved.tip'),
      );
      await _read(live: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final sources = _sources, keys = _keys;
    return Scaffold(
      appBar: ShellAppBar(
        title: Text(context.tr('metadata.help.metadata-sources.term')),
        actions: [
          Tooltip(
            message: context.tr('app.admin_sources.test_every_source'),
            child: _asking == 'all'
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  )
                : TextButton(
                    onPressed: _asking == null ? () => _test() : null,
                    child: Text(context.tr('settings.sources.test-all.label')),
                  ),
          ),
        ],
      ),
      body: AboveTheMessage(
        child: Column(
          children: [
            Expanded(
              child: _problem != null && sources == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_problem!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _read,
                              child: Text(context.tr('common.source.retry')),
                            ),
                          ],
                        ),
                      ),
                    )
                  : sources == null || keys == null
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _read,
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 32),
                        children: [
                          AdminHeading(
                            context.tr('app.admin_sources.who_the_server_asks'),
                          ),
                          for (final s in sources)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              child: SurfaceCard(
                                child: ListTile(
                                  title: Text(sourceName(s.source)),
                                  subtitle: Text(
                                    [
                                      _stateWords(s.state),
                                      if (s.areas.isNotEmpty)
                                        s.areas.map(_areaWords).join(', '),
                                      if (s.works > 0 || s.people > 0)
                                        tx('app.admin_sources.supplied', {
                                          'works': countWords('work', s.works),
                                          'people': countWords(
                                            'person',
                                            s.people,
                                          ),
                                        }),
                                    ].join(' · '),
                                  ),
                                  trailing: _asking == s.source
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                      : Tooltip(
                                          message: context.tr(
                                            'app.admin_sources.test_x',
                                            {'x': sourceName(s.source)},
                                          ),
                                          child: TextButton(
                                            onPressed: _asking == null
                                                ? () => _test(s.source)
                                                : null,
                                            child: Text(
                                              context.tr(
                                                'app.admin_sources.test',
                                              ),
                                            ),
                                          ),
                                        ),
                                  leading: Icon(
                                    s.state == 'needed'
                                        ? Ti.keyOff
                                        : Ti.cloudCheck,
                                    color: s.state == 'needed'
                                        ? scheme.error
                                        : scheme.primary,
                                  ),
                                ),
                              ),
                            ),
                          AdminHeading(
                            context.tr(
                              'app.admin_sources.keys_and_credentials',
                            ),
                          ),
                          for (final f in _keyFields)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              child: SurfaceCard(
                                child: ListTile(
                                  title: Text(context.tr(f.label)),
                                  subtitle: Text(
                                    f.secret
                                        ? (keys.isSet(f.field)
                                              ? context.tr(
                                                  'settings.keys.saved.tip',
                                                )
                                              : context.tr(
                                                  'app.admin_sources.not_set',
                                                ))
                                        : (keys.text(f.field).isEmpty
                                              ? context.tr(
                                                  'app.admin_sources.not_set',
                                                )
                                              : keys.text(f.field)),
                                    style: text.bodySmall,
                                  ),
                                  trailing: const Icon(Ti.pencil),
                                  onTap: () => _set(f),
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            child: SurfaceCard(
                              child: AppSwitchRow(
                                // the server web's own words for this switch, as on the phone's keys page
                                title: Text(
                                  context.tr(
                                    'settings.keys.google-scrape.title',
                                  ),
                                ),
                                subtitle: Text(
                                  context.tr(
                                    'settings.keys.google-scrape.info.body',
                                  ),
                                ),
                                value: keys.flag('google_scrape'),
                                onChanged: (v) async {
                                  final ok = await attempt(context, () async {
                                    _keys = await widget.service
                                        .saveMetadataKey('google_scrape', v);
                                  });
                                  if (ok) await _read(live: true);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
