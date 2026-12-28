import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_controller.dart';
import '../harness/harness.dart';
import '../l10n/l10n.dart';
import '../settings/settings_search.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import '../widgets/bar_search.dart';
import '../widgets/app_chip.dart';
import '../widgets/chip_wrap.dart';
import 'dictionaries_screen.dart';
import 'checks_screen.dart';
import 'listen/listen_settings_screen.dart';
import 'settings/catalogue.dart';
import 'settings/connections_page.dart';
import 'settings/help_page.dart';
import 'settings/library_page.dart';
import 'settings/look_page.dart';
import 'settings/pending_imports.dart';
import 'settings/reading_page.dart';
import 'settings/settings_doors.dart';
import 'settings/settings_rows.dart';
import 'settings/status_card.dart';
import 'settings/tile_card.dart';

/// Settings (ADR-0162): a search over every setting, how the connection stands, the three things used most with their
/// tools one press away, and the rest in one card.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    required this.harness,
    this.onTakeTour,
    this.serverKey,
    this.syncKey,
  });

  /// Hung on the status card and on its Sync now, for the tour to point at.
  final Key? serverKey;
  final Key? syncKey;

  final AppController controller;
  final Harness harness;

  /// Plays the first-run tour again; null where the app has no tour (a test about something else).
  final VoidCallback? onTakeTour;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _words = TextEditingController();
  final _focus = FocusNode();

  /// The search has the screen: the problems are offered, or what was found.
  bool _searching = false;

  SettingsSynonyms? _synonyms;
  Map<String, String> _bengali = const {};
  Future<SettingsIndex>? _index;

  /// The words [_found] answers, so an answer that arrives late is not drawn for other words.
  String _asked = '';
  List<String>? _found;

  SettingsDoors get _doors => SettingsDoors(
    controller: widget.controller,
    harness: widget.harness,
    onTakeTour: widget.onTakeTour,
  );

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focused);
    widget.controller.addListener(_stale);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_stale);
    _focus.dispose();
    _words.dispose();
    _index?.then((i) => i.close());
    super.dispose();
  }

  /// What can be found depends on the connection, so the index is made again after it changes.
  void _stale() {
    _index?.then((i) => i.close());
    _index = null;
    if (_searching && mounted) _search(_words.text);
  }

  void _focused() {
    if (!_focus.hasFocus || _searching) return;
    setState(() => _searching = true);
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_synonyms != null) return;
    var synonyms = SettingsSynonyms.empty;
    try {
      synonyms = SettingsSynonyms.parse(
        await rootBundle.loadString(SettingsSynonyms.asset, cache: false),
      );
    } on Object {
      // without the words the names are still found
    }
    final bengali = await bundledBengali();
    if (!mounted) return;
    setState(() {
      _synonyms = synonyms;
      _bengali = bengali;
    });
  }

  Future<void> _search(String words) async {
    _asked = words;
    if (searchTerms(words).isEmpty) {
      setState(() => _found = null);
      return;
    }
    await _load();
    if (!mounted || _asked != words) return;
    final index = await (_index ??= buildSettingsIndex(
      settingsCatalogue(_doors, context),
      synonyms: _synonyms ?? SettingsSynonyms.empty,
      bengali: _bengali,
      current: context.tr,
    ));
    final found = await index.search(words);
    if (mounted && _asked == words) setState(() => _found = found);
  }

  void _ask(String words) {
    _words.text = words;
    _focus.unfocus();
    unawaited(_search(words));
  }

  void _clear() {
    _words.clear();
    _asked = '';
    _focus.unfocus();
    setState(() {
      _searching = false;
      _found = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hint = context.tr('app.hub.search');
    // back leaves the search before it leaves the screen; a tab not on screen has no say in it
    return PopScope(
      canPop: !_searching || !Visibility.of(context),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _clear();
      },
      // a tab with the bar the other pages have, so the title is not run over by what scrolls under it (ADR-0119)
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: ShellAppBar(
          title: Text(context.tr('nav.tab.settings.label')),
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(BarSearch.heightFor(context, hint)),
            child: BarSearch(
              hintText: hint,
              controller: _words,
              focusNode: _focus,
              onTap: _focused,
              onChanged: (v) => unawaited(_search(v)),
              trailing: _searching
                  ? IconButton(
                      tooltip: context.tr('app.hub.clear'),
                      icon: const Icon(Ti.x),
                      onPressed: _clear,
                    )
                  : null,
            ),
          ),
        ),
        body: UnderTheBar(
          builder: (context) => ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) => ListView(
              padding: PageHead.under(
                context,
                EdgeInsets.only(
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                ),
              ),
              children: !_searching
                  ? _home(context)
                  : searchTerms(_words.text).isEmpty
                  ? _problems(context)
                  : _results(context),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _problems(BuildContext context) {
    final synonyms = _synonyms;
    if (synonyms == null) return const [];
    final here = {for (final e in settingsCatalogue(_doors, context)) e.id};
    final language = L10nScope.of(context)?.code == 'bn' ? 'bn' : 'en';
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 16, 28, 12),
        child: Text(
          context.tr('app.hub.from_problem'),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ChipWrap(
          children: [
            for (
              var i = 0;
              i < synonyms.concerns.length && i < concernTargets.length;
              i++
            )
              if (concernTargets[i].any(here.contains))
                AppChip.action(
                  label: Text(synonyms.concerns[i][language]!),
                  onPressed: () => _ask(synonyms.concerns[i][language]!),
                ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _results(BuildContext context) {
    final found = _found;
    if (found == null) return const [];
    final entries = {
      for (final e in settingsCatalogue(_doors, context)) e.id: e,
    };
    final shown = [for (final id in found) ?entries[id]];
    return [
      SettingsCard(
        children: [
          if (shown.isEmpty)
            SettingsNote(
              context.tr('app.hub.nothing', {'q': _words.text.trim()}),
            ),
          for (final e in shown)
            ListTile(
              key: ValueKey('found-${e.id}'),
              title: Text(context.tr(e.name)),
              subtitle: Text(
                [for (final c in e.crumb) context.tr(c)].join(' › '),
              ),
              trailing: const Icon(Ti.chevronRight),
              onTap: () {
                _focus.unfocus();
                e.open(context);
              },
            ),
        ],
      ),
    ];
  }

  List<Widget> _home(BuildContext context) {
    final doors = _doors;
    final h = widget.harness;
    final controller = widget.controller;
    return [
      StatusCard(
        doors: doors,
        serverKey: widget.serverKey,
        syncKey: widget.syncKey,
      ),
      ..._tools(context, doors),
      _listening(context, doors),
      _reading(context, doors),
      SettingsCard(
        children: [
          SettingsRow(
            icon: Ti.palette,
            title: context.tr('app.hub.look'),
            subtitle: context.tr('app.hub.look_note'),
            onTap: () => SettingsDoors.push(context, LookPage(doors: doors)),
          ),
          SettingsRow(
            icon: Ti.cloud,
            title: context.tr('app.hub.connections'),
            subtitle: context.tr('app.hub.connections_note'),
            onTap: () =>
                SettingsDoors.push(context, ConnectionsPage(doors: doors)),
          ),
          if (h.account != null && controller.paired)
            SettingsRow(
              icon: Ti.userCircle,
              title: context.tr('app.hub.account'),
              subtitle: context.tr('app.hub.account_note'),
              onTap: () => SettingsDoors.push(context, doors.accountScreen()),
            ),
          SettingsRow(
            icon: Ti.databaseExport,
            title: context.tr('app.hub.backup'),
            subtitle: context.tr('app.hub.backup_note'),
            onTap: () =>
                SettingsDoors.push(context, BackupHelpPage(doors: doors)),
          ),
          if (controller.isAdmin)
            SettingsRow(
              icon: Ti.shieldLock,
              title: context.tr('app.hub.admin'),
              subtitle: context.tr('app.hub.admin_note'),
              onTap: () => SettingsDoors.push(context, doors.adminScreen()),
            ),
        ],
      ),
    ];
  }

  List<Widget> _tools(BuildContext context, SettingsDoors doors) {
    final h = widget.harness;
    if (!doors.hasImport && h.tools == null && h.metadata == null) {
      return const [];
    }
    HubTile tile(
      IconData icon,
      String token,
      VoidCallback onTap, {
      bool available = true,
    }) => HubTile(
      icon: icon,
      label: context.tr(token),
      onTap: onTap,
      whyNot: doors.needsPairing(context, available),
    );
    final library = h.library != null;
    return [
      PendingImports(
        controller: widget.controller,
        imports: h.imports,
        builder: (context, pending, refresh) => TileCard(
          title: context.tr('app.hub.library'),
          onAll: () =>
              SettingsDoors.push(context, LibraryToolsPage(doors: doors)),
          tiles: [
            if (doors.hasImport)
              tile(
                Ti.fileImport,
                'app.hub.t_import',
                () => doors.checks(context, ChecksTab.imports),
              ),
            if (h.imports != null)
              HubTile(
                icon: Ti.listCheck,
                label: context.tr('app.hub.t_approve'),
                badge: pending > 0 ? countText(pending) : null,
                badgeSays: pending > 0
                    ? trn('app.checks_entry.waiting', pending)
                    : null,
                whyNot: doors.needsPairing(context, h.imports!.available),
                onTap: () async {
                  await doors.approve(context);
                  refresh();
                },
              ),
            if (h.metadata != null && library)
              tile(
                Ti.worldSearch,
                'app.hub.t_missing',
                () => doors.missingDetails(context),
                available: h.metadata!.available,
              ),
            if (library)
              tile(
                Ti.copy,
                'app.hub.t_duplicates',
                () => doors.checks(context, ChecksTab.duplicates),
              ),
            if (doors.hasImport)
              tile(
                Ti.check,
                'app.hub.t_checks',
                () => doors.checks(context, ChecksTab.marks),
              ),
            if (library)
              tile(
                Ti.tag,
                'common.field.tags.label',
                () => doors.tags(context),
              ),
            if (h.peopleConsole != null && library)
              tile(
                Ti.usersGroup,
                'app.hub.t_people',
                () => doors.people(context),
                available: h.peopleConsole!.available,
              ),
            if (h.tools != null)
              tile(
                Ti.trash,
                'bin.title',
                () => doors.bin(context),
                available: h.tools!.available,
              ),
          ],
        ),
      ),
    ];
  }

  Widget _listening(BuildContext context, SettingsDoors doors) {
    final kit = widget.harness.listen;
    void at(String id) =>
        SettingsDoors.push(context, ListenSettingsScreen(kit: kit!, focus: id));
    return TileCard(
      title: context.tr('app.hub.listening'),
      onAll: kit == null
          ? null
          : () => SettingsDoors.push(context, ListenSettingsScreen(kit: kit)),
      tiles: [
        if (kit != null) ...[
          HubTile(
            icon: Ti.playerPlayFilled,
            label: context.tr('app.hub.t_player'),
            onTap: () => at('jump_back'),
          ),
          HubTile(
            icon: Ti.devices,
            label: context.tr('app.hub.t_car'),
            onTap: () => at('car_left'),
          ),
          HubTile(
            icon: Ti.download,
            label: context.tr('app.hub.t_downloads'),
            onTap: () => at('wifi'),
          ),
        ],
        HubTile(
          icon: Ti.speakerphone,
          label: context.tr('speech.play.aria'),
          onTap: () => doors.readAloud(context),
        ),
      ],
    );
  }

  Widget _reading(BuildContext context, SettingsDoors doors) {
    final prefs = widget.harness.prefs != null;
    ReadingReviewPage reading(String? id) =>
        ReadingReviewPage(doors: doors, focus: id);
    return TileCard(
      title: context.tr('app.hub.reading'),
      onAll: () => SettingsDoors.push(context, reading(null)),
      tiles: [
        if (prefs) ...[
          HubTile(
            icon: Ti.school,
            label: context.tr('app.prefs.daily_review'),
            onTap: () => SettingsDoors.push(context, reading('cards')),
          ),
          HubTile(
            icon: Ti.textSize,
            label: context.tr('settings.appearance.text-size.label'),
            onTap: () => SettingsDoors.push(
              context,
              LookPage(doors: doors, focus: 'text_size'),
            ),
          ),
        ],
        if (doors.canChooseReader(context))
          HubTile(
            icon: Ti.externalLink,
            label: context.tr('app.reader.choose_title'),
            onTap: () => SettingsDoors.push(context, reading('open_in')),
          ),
        HubTile(
          icon: Ti.book,
          label: context.tr('app.dictionaries.title'),
          onTap: () => SettingsDoors.push(context, const DictionariesScreen()),
        ),
      ],
    );
  }
}
