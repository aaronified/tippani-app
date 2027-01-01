import 'dart:async';

import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../metadata/supplier_keys.dart';
import '../theme/danger.dart';
import '../theme/material_surface.dart';
import '../widgets/message_bar.dart';
import 'admin_widgets.dart';
import '../widgets/toggles.dart';
import '../widgets/text_prompt.dart';

/// A text field's words, by the labels the server's Metadata sources page uses.
const _labels = {
  SupplierField.tmdbKey: 'app.admin_sources.tmdb_key',
  SupplierField.tvdbKey: 'app.admin_sources.tvdb_key',
  SupplierField.tvdbPin: 'app.admin_sources.tvdb_pin',
  SupplierField.igdbClientId: 'app.admin_sources.igdb_client_id',
  SupplierField.igdbSecret: 'app.admin_sources.igdb_secret',
  SupplierField.googleBooksKey: 'app.admin_sources.google_books_key',
  SupplierField.amazonCookie: 'app.admin_sources.amazon_cookie',
  SupplierField.amazonDomain: 'app.admin_sources.amazon_domain',
};

/// The suppliers' keys on this phone (ADR-0155). Anyone can type their own, with or without a server; for a paired
/// admin they are the server's keys. A secret is shown as saved, never printed back.
class SupplierKeysScreen extends StatefulWidget {
  const SupplierKeysScreen({
    super.key,
    required this.keys,
    required this.controller,
    this.title,
    this.more = const [],
  });

  final SupplierKeys keys;
  final AppController controller;

  /// The page's heading where the door that opens it names it otherwise.
  final String? title;

  /// Rows of the page's own that belong under the keys.
  final List<Widget> more;

  @override
  State<SupplierKeysScreen> createState() => _SupplierKeysScreenState();
}

class _SupplierKeysScreenState extends State<SupplierKeysScreen> {
  SupplierKeys get _keys => widget.keys;

  @override
  void initState() {
    super.initState();
    // reads what the phone keeps, then an admin's copy is brought up to date; both are heard of by the listener below
    unawaited(_keys.ready);
    unawaited(_keys.sync());
  }

  /// Saves [value] and says what came of it.
  Future<void> _save(String field, String value) async {
    final kept = await _keys.set(field, value);
    if (!mounted) return;
    say(
      context,
      !kept
          ? context.tr('app.supplier_keys.not_kept')
          : value.isEmpty
          ? context.tr('app.admin_sources.cleared')
          : context.tr('settings.keys.saved.tip'),
    );
  }

  Future<void> _type(String field) async {
    final secret = field != SupplierField.amazonDomain;
    final v = await askText(
      context,
      title: context.tr(_labels[field]!),
      // the short word: the admin page's "New value (kept secret)" is cut off in this box at large text
      label: context.tr('app.admin_sources.value'),
      secret: secret,
      initial: secret ? '' : _keys.saved(field),
      action: context.tr('common.action.save.label'),
      needed: false,
      trim: false,
    );
    // nothing typed changes nothing: clearing is its own button
    if (v == null || v.trim().isEmpty || !mounted) return;
    await _save(field, v.trim());
  }

  Future<void> _clear(String field) async {
    final yes = await confirmDialog(
      context,
      title: context.tr(_labels[field]!),
      body: context.tr(
        _keys.clearsOnServer(field)
            ? 'app.supplier_keys.clear_server'
            : 'app.supplier_keys.clear_here',
      ),
      yes: context.tr('app.filters.clear'),
      danger: true,
    );
    if (yes && mounted) await _save(field, '');
  }

  /// Where these keys live, in a sentence.
  String _where(BuildContext context) {
    if (_keys.admin) {
      return context.tr(
        _keys.fetched
            ? 'app.supplier_keys.synced'
            : 'app.supplier_keys.not_read',
      );
    }
    return context.tr(
      widget.controller.paired
          ? 'app.supplier_keys.on_phone'
          : 'app.supplier_keys.on_phone_unpaired',
    );
  }

  Widget _card(BuildContext context, Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: SurfaceCard(child: child),
  );

  Widget _field(BuildContext context, String field) {
    final saved = _keys.saved(field);
    final label = context.tr(_labels[field]!);
    final state = saved.isNotEmpty
        ? (field == SupplierField.amazonDomain
              ? saved
              : context.tr('settings.keys.saved.tip'))
        : context.tr(
            _keys.value(field).isNotEmpty
                ? 'app.admin_sources.built_in'
                : 'app.admin_sources.not_set',
          );
    return _card(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(title: Text(label), subtitle: Text(state)),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: Wrap(
              spacing: 8,
              children: [
                Tooltip(
                  message: context.tr(
                    saved.isEmpty
                        ? 'settings.keys.add.aria'
                        : 'settings.keys.replace.aria',
                    {'name': label},
                  ),
                  child: TextButton(
                    onPressed: () => _type(field),
                    child: Text(
                      context.tr(
                        saved.isEmpty
                            ? 'common.action.add.label'
                            : 'app.account.replace',
                      ),
                    ),
                  ),
                ),
                if (saved.isNotEmpty)
                  TextButton(
                    style: dangerTextStyle(context),
                    onPressed: () => _clear(field),
                    child: Text(context.tr('app.filters.clear')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: ShellAppBar(
      title: Text(widget.title ?? context.tr('app.hub.lookups')),
    ),
    body: AboveTheMessage(
      child: UnderTheBar(
        builder: (context) => ListenableBuilder(
          listenable: Listenable.merge([_keys, widget.controller]),
          builder: (context, _) {
            if (!_keys.loaded) {
              return const Center(child: CircularProgressIndicator());
            }
            final waiting = _keys.pending.value;
            return ListView(
              padding: PageHead.under(
                context,
                EdgeInsets.only(
                  top: 8,
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                ),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Text(
                    [
                      _where(context),
                      if (waiting > 0)
                        context.tr(
                          waiting == 1
                              ? 'app.anthologies.waiting_one'
                              : 'app.anthologies.waiting_many',
                          {'n': waiting},
                        ),
                    ].join('\n'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final f in SupplierField.texts) _field(context, f),
                _card(
                  context,
                  AppSwitchRow(
                    title: Text(
                      context.tr('settings.keys.google-scrape.title'),
                    ),
                    subtitle: Text(context.tr('app.supplier_keys.scrape_note')),
                    value: _keys.googleScrape,
                    onChanged: (on) =>
                        _keys.set(SupplierField.googleScrape, on ? 'true' : ''),
                  ),
                ),
                for (final row in widget.more) _card(context, row),
              ],
            );
          },
        ),
      ),
    ),
  );
}
