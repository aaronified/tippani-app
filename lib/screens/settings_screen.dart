import 'admin_jobs_screen.dart';
import 'admin_screen.dart';
import 'admin_sources_screen.dart' show sourceName;
import 'supplier_keys_screen.dart';
import 'checks_entry.dart';
import 'metadata_tools_screen.dart';
import 'source_files_screen.dart';
import 'filtered_quotes_screen.dart';
import 'people_console_screen.dart';
import 'conflicts_screen.dart';
import 'read_aloud_settings_screen.dart';
import 'theme_colours_screen.dart';
import 'tools_screens.dart';

import 'package:flutter/material.dart';

import '../theme/danger.dart';

import '../app_controller.dart';
import '../harness/backup_screen.dart';
import '../harness/changelog_screen.dart';
import '../harness/harness.dart';
import '../harness/log_screen.dart';
import '../harness/server_log_screen.dart';
import '../api/server_standing.dart';
import 'abs_gateway_screen.dart';
import 'grimmory_gateway_screen.dart';
import 'koreader_setup_screen.dart';
import 'speech_models_admin_screen.dart';
import 'translate_admin_screen.dart';
import 'devices_screen.dart';
import 'libraries_screen.dart' show AbsEntries;
import 'prefs_entries.dart';
import 'prefs_widgets.dart' show CardRows;
import 'materials_screen.dart';
import 'tags_screen.dart';
import 'pair_screen.dart';
import 'pull_screen.dart';
import 'sync_screen.dart';
import '../harness/update_controller.dart';
import '../harness/update_ui.dart';
import '../harness/version.dart';
import 'connect_screen.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../text/soft_breaks.dart';
import 'server_link.dart' show retryServer;

/// Settings: the connection to the server first, then a short list of groups (the library, syncing, preferences,
/// audiobooks, look, administration, about), each opening its own page.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    required this.harness,
    this.onTakeTour,
    this.serverKey,
    this.syncKey,
  });

  /// Hung on the "Server" row and on the "Servers and sync" row, for the tour to point at.
  final Key? serverKey;
  final Key? syncKey;

  final AppController controller;
  final Harness harness;

  /// Plays the first-run tour again; null where the app has no tour (a test about something else).
  final VoidCallback? onTakeTour;

  Future<void> _forget(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.settings.forget_this_server')),
        content: Text(
          context.tr('app.settings.the_app_forgets_the_server_address'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.settings.forget')),
          ),
        ],
      ),
    );
    if (yes == true) await controller.forget();
  }

  Future<void> _unpair(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.settings.unpair_this_phone')),
        content: Text(context.tr('app.settings.the_server_is_told_to_forget')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.devices.unpair')),
          ),
        ],
      ),
    );
    if (yes == true) await controller.unpair();
  }

  @override
  Widget build(BuildContext context) {
    // a tab with the bar the other pages have, so the title is not run over by what scrolls under it (ADR-0119)
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('nav.tab.settings.label'))),
      body: UnderTheBar(
        builder: (context) => ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final url = controller.serverUrl;
            return ListView(
              padding: PageHead.under(
                context,
                EdgeInsets.only(
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                ),
              ),
              children: [
                // what a reader needs first and most: is the phone connected to its server
                _Group(children: _connection(context, url)),
                const SizedBox(height: 16),
                _Group(
                  children: [
                    if (harness.library != null || harness.imports != null)
                      _category(
                        context,
                        icon: Ti.books,
                        title: context.tr('app.settings.cat_library'),
                        note: context.tr('app.settings.cat_library_note'),
                        page: (c) => _library(c, url),
                      ),
                    if (url != null)
                      KeyedSubtree(
                        key: syncKey,
                        child: _category(
                          context,
                          icon: Ti.cloud,
                          title: context.tr('app.settings.cat_sync'),
                          note: context.tr('app.settings.cat_sync_note'),
                          page: (c) => _serversAndSync(c, url),
                          plain: true,
                        ),
                      ),
                    if (harness.prefs != null)
                      _category(
                        context,
                        icon: Ti.settings,
                        title: context.tr('app.settings.cat_prefs'),
                        note: context.tr('app.settings.cat_prefs_note'),
                        page: (c) => [
                          PrefsEntries(
                            controller: controller,
                            harness: harness,
                          ),
                        ],
                        plain: true,
                      ),
                    if (harness.listen != null)
                      _category(
                        context,
                        icon: Ti.headphones,
                        title: context.tr('app.settings.cat_audio'),
                        note: context.tr('app.settings.cat_audio_note'),
                        page: _audio,
                        plain: true,
                      ),
                    _category(
                      context,
                      icon: Ti.palette,
                      title: context.tr('app.settings.cat_look'),
                      note: context.tr('app.settings.cat_look_note'),
                      page: _look,
                    ),
                    if (controller.isAdmin)
                      _category(
                        context,
                        icon: Ti.shieldLock,
                        title: context.tr('app.settings.cat_admin'),
                        note: context.tr('app.settings.cat_admin_note'),
                        page: _admin,
                      ),
                    _category(
                      context,
                      icon: Ti.infoCircle,
                      title: context.tr('app.settings.cat_about'),
                      note: context.tr('app.settings.cat_about_note'),
                      page: _about,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// One row of the hub: it opens a page of its own holding that group's rows, so the first screen stays short.
  Widget _category(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String note,
    required List<Widget> Function(BuildContext) page,
    bool plain = false,
  }) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(note),
    trailing: const Icon(Ti.chevronRight),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _CategoryPage(
          title: title,
          controller: controller,
          plain: plain,
          children: page,
        ),
      ),
    ),
  );

  /// What the reads came to: the phone's copy on screen, a refusal, and how the last request was answered.
  Listenable get _readsState => Listenable.merge([
    controller.offline.servedFrom,
    controller.offline.refusal,
    controller.offline.link,
  ]);

  /// The connection, which stays on the first screen: the server, whether it answers, and pairing.
  List<Widget> _connection(BuildContext context, String? url) => [
    KeyedSubtree(
      key: serverKey,
      child: ListenableBuilder(
        // the reads' own state too: a server that answers "what are you" but refuses every read is not "connected" to
        // the reader, and the card says so rather than only the mark in a bar
        listenable: _readsState,
        builder: (context, _) => _serverRow(context, url),
      ),
    ),
    // while the card says what failed it carries its own Try again, so the row would say the same thing twice
    if (url != null)
      ListenableBuilder(
        listenable: _readsState,
        builder: (context, _) => _serverTrouble(context) || controller.revoked
            ? const SizedBox.shrink()
            : ListTile(
                leading: const Icon(Ti.refresh),
                title: Text(context.tr('app.admin_update.check_again')),
                enabled: !controller.checking,
                onTap: controller.refresh,
              ),
      ),
    if (url != null && !controller.paired)
      ListenableBuilder(
        listenable: _readsState,
        builder: (context, _) => _cardOffersPairing(context)
            ? const SizedBox.shrink()
            : ListTile(
                leading: const Icon(Ti.deviceMobileCode),
                title: Text(context.tr('app.home.pair_this_phone')),
                subtitle: Text(context.tr('app.settings.needed_to_sync')),
                trailing: const Icon(Ti.chevronRight),
                onTap: () => _pair(context),
              ),
      ),
  ];

  void _pair(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PairScreen(controller: controller)),
  );

  /// Whether the Server card says the server unpaired this phone, and carries the Pair button itself.
  bool _cardOffersPairing(BuildContext context) =>
      controller.revoked && !_serverTrouble(context);

  /// What is wrong with the server, in a sentence, or null while nothing is: the one answer ([AppController.status],
  /// ADR-0123) says whether the question failed, the link is lost or failing (ADR-0122), a screen shows the phone's
  /// copy, or the app or the server is too old to talk. Never "Connected" while any of these holds.
  String? _troubleLine(BuildContext context) =>
      controller.status.trouble ? serverStatusLine(context, controller) : null;

  bool _serverTrouble(BuildContext context) => _troubleLine(context) != null;

  Future<void> _tryAgain(BuildContext context) =>
      retryServer(controller, harness.auto, ScaffoldMessenger.of(context));

  /// The Server row: the address and how the server is. A failure (the server does not answer, is too old or too new,
  /// refused the question, or fails the reads) is said in a sentence in the danger colour with the warning mark and a
  /// Try again, in place of the healthy line, so it cannot be read as "Connected".
  Widget _serverRow(BuildContext context, String? url) {
    final red = dangerColor(context);
    final trouble = _troubleLine(context);
    final unpaired = _cardOffersPairing(context);
    // a server that works and lacks something the app offers wears the warning mark without the red: nothing failed
    final outdated = controller.status.standing == ServerStanding.outdated;
    return ListTile(
      leading: trouble != null || unpaired
          ? Icon(Ti.alertTriangle, color: red)
          : Icon(outdated ? Ti.alertTriangle : Ti.server),
      title: Text(
        context.tr(
          url == null
              ? 'app.home.connect_to_your_server'
              : 'app.settings.server',
        ),
      ),
      subtitle: url == null
          ? Text(context.tr('app.home.not_connected_to_a_server_yet'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // a long address breaks after a dot or a slash, never inside its port number
                BreakableText(url),
                Text(
                  unpaired
                      ? context.tr(
                          'app.settings.this_phone_was_unpaired_from_the',
                        )
                      : trouble ?? serverStatusLine(context, controller),
                  style: trouble == null && !unpaired
                      ? null
                      : TextStyle(color: red),
                ),
                if (unpaired)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: FilledButton.icon(
                      onPressed: () => _pair(context),
                      icon: const Icon(Ti.deviceMobileCode),
                      label: Text(context.tr('app.home.pair_this_phone')),
                    ),
                  ),
                if (trouble != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: OutlinedButton.icon(
                      onPressed: controller.checking
                          ? null
                          : () => _tryAgain(context),
                      icon: const Icon(Ti.refresh),
                      label: Text(context.tr('app.listen.try_again')),
                    ),
                  ),
              ],
            ),
      // not isThreeLine: that pins the icon to the first line, off the centre of the three it sits beside
      trailing: const Icon(Ti.chevronRight),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ConnectScreen(controller: controller),
        ),
      ),
    );
  }

  /// Servers and sync, one page (ADR-0079): the servers this phone talks to through the Tippani server (Audiobookshelf,
  /// Grimmory and the speech models), then what keeps the phone and the Tippani server alike. The Tippani server itself is
  /// the connection card at the top of Settings (ADR-0071).
  List<Widget> _serversAndSync(BuildContext context, String? url) => [
    if (controller.paired) ...[
      _Group(children: _serverRows(context)),
      const SizedBox(height: 16),
    ] else ...[
      // Unpaired, the page holds one row; say what pairing would bring here rather than leave it unexplained (F-064),
      // and offer to do it here, before the one thing left (Forget this server).
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Text(
          context.tr('app.settings.sync_needs_pairing'),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: () => _pair(context),
            icon: const Icon(Ti.deviceMobileCode),
            label: Text(context.tr('app.home.pair_this_phone')),
          ),
        ),
      ),
    ],
    _Group(children: _sync(context, url)),
  ];

  /// Why a row is greyed out. In the ordinary subtitle colour, not the disabled one, so it can be read.
  Widget _why(BuildContext context, String words) => Text(
    words,
    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );

  /// A row for something only the server holds. While [available] is false (the phone is not paired) it is greyed, says
  /// so, and opens nothing (ADR-0138).
  Widget _serverOnly(
    BuildContext context, {
    required bool available,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) => ListTile(
    enabled: available,
    leading: Icon(icon),
    title: Text(title),
    subtitle: available
        ? Text(subtitle)
        : _why(context, context.tr('app.settings.needs_pairing')),
    trailing: available ? const Icon(Ti.chevronRight) : null,
    onTap: available ? onTap : null,
  );

  /// A row that opens a screen for a server feature. Where the server answered without the feature the row is greyed
  /// out and does nothing, and says the one sentence naming the release that brings it (ADR-0123); unknown (not asked
  /// yet) is not "lacks", and the screen itself says what it can.
  Widget _featureRow(
    BuildContext context, {
    required ServerFeature feature,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final lacks = feature.lackedBy(controller.check?.capabilities);
    return ListTile(
      enabled: !lacks,
      leading: Icon(icon),
      title: Text(title),
      subtitle: lacks
          ? _why(
              context,
              serverNeedsWords(feature, controller.check?.capabilities),
            )
          : Text(subtitle),
      trailing: lacks ? null : const Icon(Ti.chevronRight),
      onTap: lacks ? null : onTap,
    );
  }

  /// The rows for the servers the Tippani server connects to for this reader. Each opens its own form.
  List<Widget> _serverRows(BuildContext context) => [
    _featureRow(
      context,
      feature: ServerFeature.audiobookshelf,
      icon: Ti.headphones,
      title: context.tr('app.abs_gateway.title'),
      subtitle: context.tr('app.abs_gateway.row_subtitle'),
      onTap: () =>
          openAbsServerSettings(context, controller, harness.listen?.abs),
    ),
    _featureRow(
      context,
      feature: ServerFeature.grimmory,
      icon: Ti.stack2,
      title: context.tr('app.grimmory_gateway.title'),
      subtitle: context.tr('app.grimmory_gateway.row_subtitle'),
      onTap: () => openGrimmorySettings(context, controller),
    ),
    if (harness.koreader != null)
      _featureRow(
        context,
        feature: ServerFeature.koreader,
        icon: Ti.notebook,
        title: context.tr('app.koreader.title'),
        subtitle: context.tr('app.koreader.row_subtitle'),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => KoreaderSetupScreen(
              service: harness.koreader!,
              sync: harness.koreaderSync,
              capabilities: controller.check?.capabilities,
            ),
          ),
        ),
      ),
    _featureRow(
      context,
      feature: ServerFeature.speechModels,
      icon: Ti.microphone,
      title: context.tr('app.speech_admin.title'),
      subtitle: context.tr('app.speech_admin.row_subtitle'),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SpeechModelsAdminScreen(
            call: speechModelsCallFor(controller),
            capabilities: controller.check?.capabilities,
            admin: controller.isAdmin,
          ),
        ),
      ),
    ),
  ];

  /// Syncing the library and the devices it is shared with.
  List<Widget> _sync(BuildContext context, String? url) => [
    if (controller.paired && harness.auto != null)
      ListenableBuilder(
        listenable: harness.auto!,
        builder: (context, _) {
          final auto = harness.auto!;
          final n = auto.conflicts.length;
          return Column(
            children: [
              ListTile(
                leading: auto.syncing
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Ti.arrowsUpDown),
                title: Text(context.tr('app.pull.sync_with_server')),
                subtitle: Text(
                  auto.failure != null
                      ? context.tr('app.settings.the_last_try_did_not_finish')
                      : auto.lastSynced != null
                      ? (auto.enabled
                            ? context.tr('app.settings.automatic_up_to_date')
                            : context.tr('app.settings.automatic_sync_is_off'))
                      : (auto.enabled
                            ? context.tr('app.settings.automatic')
                            : context.tr('app.settings.automatic_sync_is_off')),
                ),
                trailing: const Icon(Ti.chevronRight),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PullScreen(auto: auto),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Ti.refreshAlert),
                title: Text(context.tr('app.conflicts.sync_conflicts')),
                subtitle: Text(
                  n == 0
                      ? context.tr('app.settings.nothing_to_settle')
                      : trn('app.settings.waiting_for_you', n),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (n > 0)
                      Badge(
                        backgroundColor: dangerColor(context),
                        textColor: Theme.of(context).colorScheme.onError,
                        label: Text(countText(n)),
                      ),
                    const SizedBox(width: 8),
                    const Icon(Ti.chevronRight),
                  ],
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ConflictsScreen(auto: auto),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    if (controller.paired)
      StatefulBuilder(
        builder: (context, set) => SwitchListTile(
          key: const ValueKey('keep-all-offline'),
          secondary: const Icon(Ti.download),
          title: Text(context.tr('app.settings.keep_all_offline')),
          subtitle: Text(context.tr('app.settings.keep_all_offline_note')),
          value: harness.settings.keepAllOffline,
          onChanged: (on) async {
            await harness.settings.setKeepAllOffline(on);
            set(() {});
          },
        ),
      ),
    if (controller.paired && harness.sync != null)
      ListTile(
        leading: const Icon(Ti.cloudUpload),
        title: Text(context.tr('app.settings.send_library_to_server')),
        subtitle: Text(context.tr('app.settings.adds_what_is_only_on_this')),
        trailing: const Icon(Ti.chevronRight),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SyncScreen(sync: harness.sync!),
          ),
        ),
      ),
    if (controller.paired)
      ListTile(
        leading: const Icon(Ti.devices),
        title: Text(context.tr('app.devices.paired_devices')),
        subtitle: Text(
          context.tr('app.settings.paired_as_name', {
            'name': controller.username ?? '',
          }),
        ),
        trailing: const Icon(Ti.chevronRight),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DevicesScreen(controller: controller),
          ),
        ),
      ),
    if (controller.paired)
      dangerListTile(
        context,
        icon: Ti.deviceMobileOff,
        title: context.tr('app.settings.unpair_this_phone_2'),
        onTap: () => _unpair(context),
      ),
    if (url != null)
      dangerListTile(
        context,
        icon: Ti.unlink,
        title: context.tr('app.settings.forget_this_server_2'),
        onTap: () => _forget(context),
      ),
  ];

  /// The reader's own library and the tools that keep it in order.
  List<Widget> _library(BuildContext context, String? url) => [
    if (harness.library != null || harness.imports != null) ...[
      ChecksEntry(controller: controller, harness: harness),
      if (harness.library != null)
        ListTile(
          leading: const Icon(Ti.tag),
          title: Text(context.tr('common.field.tags.label')),
          subtitle: Text(
            context.tr('app.settings.rename_colour_merge_and_delete_your'),
          ),
          trailing: const Icon(Ti.chevronRight),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TagsScreen(
                store: harness.library!,
                picker: harness.picker,
                service: harness.tags,
                anthologies: harness.anthologies,
              ),
            ),
          ),
        ),
      if (harness.admin != null && !controller.isAdmin)
        _serverOnly(
          context,
          available: controller.paired,
          icon: Ti.history,
          title: context.tr('settings.section.jobs.label'),
          subtitle: context.tr('app.admin.what_is_running_and_waiting_what'),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  AdminJobsScreen(service: harness.admin!, ownOnly: true),
            ),
          ),
        ),
      if (harness.sources != null && harness.library != null)
        _serverOnly(
          context,
          available: harness.sources!.available,
          icon: Ti.fileText,
          title: context.tr('metadata.section.files.label'),
          subtitle: context.tr(
            'app.settings.the_ebooks_and_subtitles_your_quotes',
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SourceFilesScreen(
                service: harness.sources!,
                library: harness.library!,
                picker: harness.sourcePicker,
              ),
            ),
          ),
        ),
      if (harness.peopleConsole != null && harness.library != null)
        _serverOnly(
          context,
          available: harness.peopleConsole!.available,
          icon: Ti.usersGroup,
          title: context.tr('app.settings.people_and_characters'),
          subtitle: context.tr(
            'app.settings.authors_actors_speakers_and_characters_spellings',
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => PeopleConsoleScreen(
                console: harness.peopleConsole!,
                onFilter: (f) => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => FilteredQuotesScreen(
                      store: harness.library!,
                      picker: harness.picker,
                      title: f.name,
                      query: f.name,
                      anthologies: harness.anthologies,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (harness.metadata != null && harness.library != null)
        _serverOnly(
          context,
          available: harness.metadata!.available,
          icon: Ti.worldSearch,
          title: context.tr('app.settings.details_and_duplicates'),
          subtitle: context.tr('app.settings.works_that_lack_a_cover_or'),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MetadataToolsScreen(
                service: harness.metadata!,
                admin: controller.isAdmin,
                onChanged: () => harness.auto?.scheduleSoon(),
              ),
            ),
          ),
        ),
      // the suppliers' keys are kept on the phone, so this row needs no server (ADR-0155)
      if (harness.keys != null)
        ListTile(
          leading: const Icon(Ti.key),
          title: Text(context.tr('app.admin_sources.keys_and_credentials')),
          subtitle: Text(
            [
              for (final s in const [
                'tmdb',
                'tvdb',
                'igdb',
                'google',
                'amazon',
              ])
                sourceName(s),
            ].join(', '),
          ),
          trailing: const Icon(Ti.chevronRight),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SupplierKeysScreen(
                keys: harness.keys!,
                controller: controller,
              ),
            ),
          ),
        ),
    ],
    if (harness.tools != null) ...[
      _serverOnly(
        context,
        available: harness.tools!.available,
        icon: Ti.chartBar,
        title: context.tr('app.settings.statistics'),
        subtitle: context.tr('app.settings.the_numbers_the_server_keeps_about'),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StatsScreen(
              tools: harness.tools!,
              store: harness.library,
              picker: harness.picker,
              anthologies: harness.anthologies,
            ),
          ),
        ),
      ),
      _serverOnly(
        context,
        available: harness.tools!.available,
        icon: Ti.trash,
        title: context.tr('bin.title'),
        subtitle: context.tr('app.settings.what_you_deleted_lately_to_bring'),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BinScreen(tools: harness.tools!),
          ),
        ),
      ),
    ],
  ];

  /// Audiobooks and voice: listening (the library, history, downloads, bookmarks and the listening settings) and the voice
  /// the phone reads aloud with. The servers are in [_serversAndSync] (ADR-0079).
  List<Widget> _audio(BuildContext context) {
    final readAloud = ListTile(
      leading: const Icon(Ti.speakerphone),
      title: Text(context.tr('speech.play.aria')),
      subtitle: Text(context.tr('app.settings.voice_speed_and_pitch')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ReadAloudSettingsScreen(),
        ),
      ),
    );
    // Audiobooks and the read-aloud voice are one card of rows, drawn the same way, rather than a bare list above a
    // card of one (F-048).
    if (harness.listen != null) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: AbsEntries(
            kit: harness.listen!,
            more: [readAloud],
            onPair: controller.serverUrl != null && !controller.paired
                ? () => _pair(context)
                : null,
          ),
        ),
      ];
    }
    return [
      _Group(children: [readAloud]),
    ];
  }

  List<Widget> _look(BuildContext context) => [
    ListTile(
      leading: const Icon(Ti.palette),
      title: Text(context.tr('app.theme.title')),
      subtitle: Text(context.tr('app.theme.settings_note')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ThemeColoursScreen(choice: harness.themeChoice),
        ),
      ),
    ),
    // what the app is made of is how it looks, so it sits beside the app's colours rather than under Preferences
    // (F-050); the account keeps it, so it needs the account's preferences
    if (harness.prefs != null)
      ListTile(
        key: const ValueKey('open-materials'),
        leading: const Icon(Ti.layoutBoard),
        title: Text(context.tr('app.materials.title')),
        subtitle: Text(context.tr('app.materials.sub')),
        trailing: const Icon(Ti.chevronRight),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => MaterialsScreen(paired: controller.paired),
          ),
        ),
      ),
  ];

  /// Only an administrator sees these.
  List<Widget> _admin(BuildContext context) => [
    if (controller.paired && controller.isAdmin)
      _featureRow(
        context,
        feature: ServerFeature.translation,
        icon: Ti.language,
        title: context.tr('app.translate_admin.title'),
        subtitle: context.tr('app.translate_admin.row_subtitle'),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TranslateAdminScreen(controller: controller),
          ),
        ),
      ),
    if (harness.admin != null)
      ListTile(
        leading: const Icon(Ti.layoutDashboard),
        title: Text(context.tr('app.admin.server_administration')),
        subtitle: Text(
          context.tr('app.settings.users_jobs_backups_updates_library_folders'),
        ),
        trailing: const Icon(Ti.chevronRight),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AdminScreen(
              service: harness.admin!,
              files: harness.serverFiles,
              myName: controller.username ?? '',
            ),
          ),
        ),
      ),
    ListTile(
      leading: const Icon(Ti.article),
      title: Text(context.tr('app.server_log.server_log')),
      subtitle: Text(context.tr('app.settings.the_tippani_server_s_own_log')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ServerLogScreen(controller: controller),
        ),
      ),
    ),
  ];

  /// The app itself: updates, the tour, what is new, backup, the log and the licence.
  List<Widget> _about(BuildContext context) => [
    ListenableBuilder(
      listenable: harness.updates,
      builder: (context, _) {
        final u = harness.updates;
        // A download that finished (or an installer the reader backed out of) leaves the update waiting: the
        // row offers to install it rather than to check again.
        final waiting =
            u.release != null &&
            (u.stage == UpdateStage.installing ||
                u.stage == UpdateStage.failed);
        return ListTile(
          leading: const Icon(Ti.circleArrowDown),
          title: Text(
            waiting
                ? context.tr('app.update_ui.ready_to_install')
                : u.stage == UpdateStage.available
                ? context.tr('app.settings.update_available')
                : context.tr('settings.updates.check.label'),
          ),
          subtitle: Text(checkResultText(u)),
          trailing: const Icon(Ti.chevronRight),
          onTap: u.stage == UpdateStage.checking
              ? null
              : waiting
              ? () => showUpdateDialog(context, u, startNow: true)
              : () async {
                  if (u.stage != UpdateStage.available) {
                    await u.checkNow();
                  }
                  if (context.mounted && u.stage == UpdateStage.available) {
                    await showUpdateDialog(context, u);
                  }
                },
        );
      },
    ),
    if (onTakeTour != null)
      ListTile(
        leading: const Icon(Ti.mapPin),
        title: Text(context.tr('app.tour.take')),
        subtitle: Text(context.tr('app.tour.take_note')),
        trailing: const Icon(Ti.chevronRight),
        onTap: onTakeTour,
      ),
    ListTile(
      leading: const Icon(Ti.sparkles),
      title: Text(context.tr('app.changelog.what_s_new')),
      subtitle: Text(context.tr('app.settings.whats_new_note')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChangelogScreen(harness: harness),
        ),
      ),
    ),
    ListTile(
      leading: const Icon(Ti.databaseExport),
      title: Text(context.tr('app.backup.backup_and_restore')),
      subtitle: Text(context.tr('app.settings.backup_note')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => BackupScreen(harness: harness)),
      ),
    ),
    // TWO LOGS, KEPT APART: the app's log is this phone's own record; the server's is the server's, kept there, and only an
    // administrator can read it. They never share a screen.
    ListTile(
      leading: const Icon(Ti.receipt),
      title: Text(context.tr('app.settings.app_log')),
      subtitle: Text(context.tr('app.settings.what_this_app_did_on_this')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => LogScreen(log: harness.log)),
      ),
    ),
    ListTile(
      leading: Icon(Ti.infoCircle),
      title: Text(
        context.tr('app.settings.tippani_for_android_app_version', {
          'app_version': appVersion,
        }),
      ),
      subtitle: Text(context.tr('app.settings.licences_note')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => showLicensePage(
        context: context,
        applicationName: 'Tippani',
        applicationVersion: appVersion,
        // the licence, where the source is and whose the icons are, said on the page the row opens
        applicationLegalese:
            '${context.tr('app.settings.free_software_gpl_3_0_source')}\n${context.tr('app.settings.icons_by_tabler')}',
      ),
    ),
  ];
}

/// A group of settings on one rounded surface, so the screen reads as a few blocks and not one long list.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SurfaceCard(
        child: CardRows(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [...children],
          ),
        ),
      ),
    );
  }
}

/// A group's own page: its rows, redrawn when the connection changes. [plain] puts the children on the page as they are
/// (they draw their own cards); otherwise they stand on one card.
class _CategoryPage extends StatelessWidget {
  const _CategoryPage({
    required this.title,
    required this.controller,
    required this.children,
    this.plain = false,
  });

  final String title;
  final AppController controller;
  final List<Widget> Function(BuildContext) children;
  final bool plain;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: ShellAppBar(title: Text(title)),
    body: UnderTheBar(
      builder: (context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => ListView(
          padding: PageHead.under(
            context,
            const EdgeInsets.only(top: 8, bottom: 24),
          ),
          children: plain
              ? children(context)
              : [_Group(children: children(context))],
        ),
      ),
    ),
  );
}
