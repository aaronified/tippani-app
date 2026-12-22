import 'package:flutter/material.dart';

import '../dictionary/dictionary_service.dart';
import '../dictionary/pack_downloads.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import 'admin_widgets.dart' show confirmDialog;
import 'prefs_widgets.dart';

/// Settings > Dictionaries: English comes with the app; any other language is fetched once, kept on the phone and works
/// offline. Without one, a word is looked up on Wiktionary while the phone is online (Tippani ADR-0094).
class DictionariesScreen extends StatefulWidget {
  const DictionariesScreen({super.key, this.service});

  final DictionaryService? service;

  @override
  State<DictionariesScreen> createState() => _DictionariesScreenState();
}

class _DictionariesScreenState extends State<DictionariesScreen> {
  DictionaryService get svc => widget.service ?? DictionaryService.instance!;
  PackDownloads get dl => svc.downloads;
  List<PackOffer>? _offers;
  Set<String> _have = {};

  @override
  void initState() {
    super.initState();
    dl.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    dl.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final offers = await dl.catalogue(refresh: true);
    final have = await dl.installed();
    if (mounted) {
      setState(() {
        _offers = offers;
        _have = have;
      });
    }
  }

  Future<void> _get(PackOffer o) async {
    if (await dl.download(o.code)) svc.forget(o.code);
    final have = await dl.installed();
    if (mounted) setState(() => _have = have);
  }

  Future<void> _remove(PackOffer o) async {
    final ok = await confirmDialog(
      context,
      title: context.tr('app.dictionaries.remove_title', {'language': o.name}),
      body: context.tr('app.dictionaries.remove_body'),
      yes: context.tr('app.dictionaries.remove'),
      danger: true,
    );
    if (!ok) return;
    await dl.remove(o.code);
    svc.forget(o.code);
    final have = await dl.installed();
    if (mounted) setState(() => _have = have);
  }

  String _mb(int b) => (b / 1048576).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final offers = _offers;
    return PrefPage(
      title: context.tr('app.dictionaries.title'),
      children: [
        PrefGroup(
          title: context.tr('app.dictionaries.built_in'),
          footer: context.tr('app.dictionaries.built_in_footer'),
          children: [
            ListTile(
              leading: const Icon(Ti.book),
              title: Text(context.tr('app.dictionaries.english')),
              subtitle: Text(context.tr('app.dictionaries.english_sub')),
            ),
          ],
        ),
        PrefGroup(
          title: context.tr('app.dictionaries.downloadable'),
          footer: context.tr('app.dictionaries.downloadable_footer'),
          children: [
            if (offers == null)
              const ListTile(
                title: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (offers.isEmpty)
              ListTile(title: Text(context.tr('app.dictionaries.none'))),
            for (final o in offers ?? const <PackOffer>[])
              ListTile(
                key: ValueKey('pack-${o.code}'),
                leading: dl.downloading(o.code)
                    ? SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: dl.progress[o.code],
                        ),
                      )
                    : Icon(_have.contains(o.code) ? Ti.check : Ti.download),
                title: Text(o.name),
                subtitle: Text(
                  dl.failed[o.code] != null
                      ? context.tr('app.dictionary.failed_${dl.failed[o.code]}')
                      : context.tr('app.dictionaries.size', {
                          'size': _mb(o.bytes),
                          'words': '${o.words}',
                        }),
                ),
                trailing: _have.contains(o.code)
                    ? IconButton(
                        tooltip: context.tr('app.dictionaries.remove'),
                        icon: const Icon(Ti.trash),
                        onPressed: () => _remove(o),
                      )
                    : null,
                onTap: dl.downloading(o.code) || _have.contains(o.code)
                    ? null
                    : () => _get(o),
              ),
          ],
        ),
      ],
    );
  }
}
