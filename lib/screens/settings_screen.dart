import 'admin_jobs_screen.dart';
import 'admin_screen.dart';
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
import '../api/abs_gateway.dart';
import '../api/grimmory_gateway.dart';
import '../api/speech_models.dart';
import 'abs_gateway_screen.dart';
import 'grimmory_gateway_screen.dart';
import 'koreader_setup_screen.dart';
import '../api/koreader_gateway.dart';
import 'speech_models_admin_screen.dart';
import 'translate_admin_screen.dart';
import 'devices_screen.dart';
import 'libraries_screen.dart' show AbsEntries;
import 'prefs_entries.dart';
import 'tags_screen.dart';
import 'pair_screen.dart';
import 'pull_screen.dart';
import 'sync_screen.dart';
import '../harness/update_controller.dart';
import '../harness/update_ui.dart';
import '../harness/version.dart';
import 'connect_screen.dart';
import 'server_link.dart' show serverLinkWords;
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';

/// Settings: the connection to the server first, then a short list of groups (the library, syncing, preferences,
/// audiobooks, look, administration, about), each opening its own page.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    required this.harness,
    this.onTakeTour,
  });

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
    // a tab with no bar: the page runs up under the status bar, under the shadow at the top of the screen (ADR-0119)
    return UnderTopBar(
      bar: const SizedBox.shrink(),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final url = controller.serverUrl;
          return ListView(
            padding: EdgeInsets.only(
              top: PageHead.of(context),
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              _Title(context.tr('nav.tab.settings.label')),
              // what a reader needs first and most: is the phone connected to its server
              const SizedBox(height: 8),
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
                    _category(
                      context,
                      icon: Ti.cloud,
                      title: context.tr('app.settings.cat_sync'),
                      note: context.tr('app.settings.cat_sync_note'),
                      page: (c) => _serversAndSync(c, url),
                      plain: true,
                    ),
                  if (harness.prefs != null)
                    _category(
                      context,
                      icon: Ti.settings,
                      title: context.tr('app.settings.cat_prefs'),
                      note: context.tr('app.settings.cat_prefs_note'),
                      page: (c) => [
                        PrefsEntries(controller: controller, harness: harness),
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

  /// The connection, which stays on the first screen: the server, whether it answers, and pairing.
  List<Widget> _connection(BuildContext context, String? url) => [
    ListenableBuilder(
      // the reads' own state too: a server that answers "what are you" but refuses every read is not "connected" to
      // the reader, and the card says so rather than only the mark in a bar
      listenable: Listenable.merge([
        controller.offline.servedFrom,
        controller.offline.refusal,
      ]),
      builder: (context, _) => _serverRow(context, url),
    ),
    if (controller.revoked)
      ListTile(
        leading: Icon(
          Ti.alertTriangle,
          color: Theme.of(context).colorScheme.error,
        ),
        title: Text(
          context.tr('app.settings.this_phone_was_unpaired_from_the'),
        ),
        subtitle: Text(context.tr('app.settings.pair_it_again_to_use_your')),
        trailing: const Icon(Ti.chevronRight),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PairScreen(controller: controller),
          ),
        ),
      ),
    if (url != null)
      ListTile(
        leading: const Icon(Ti.refresh),
        title: Text(context.tr('app.admin_update.check_again')),
        enabled: !controller.checking,
        onTap: controller.refresh,
      ),
    if (url != null && !controller.paired)
      ListTile(
        leading: const Icon(Ti.deviceMobileCode),
        title: Text(context.tr('app.home.pair_this_phone')),
        subtitle: Text(context.tr('app.settings.needed_to_use_your_library')),
        trailing: const Icon(Ti.chevronRight),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PairScreen(controller: controller),
          ),
        ),
      ),
  ];

  /// The Server row: the address and how the server is. A failure (the server does not answer, is too old or too new,
  /// refused the question, or turns the reads down while the phone shows its copy) wears the danger colour and the
  /// warning mark, so it cannot be read as the healthy line it replaces.
  Widget _serverRow(BuildContext context, String? url) {
    final red = Theme.of(context).colorScheme.error;
    final check = controller.check;
    final failed =
        url != null && !controller.checking && check != null && !check.usable;
    final reads = url == null || failed
        ? null
        : serverLinkWords(context, controller.offline);
    final problem = failed || reads != null;
    return ListTile(
      leading: problem
          ? Icon(Ti.alertTriangle, color: red)
          : const Icon(Ti.server),
      title: Text(
        context.tr(
          url == null
              ? 'app.home.connect_to_your_server'
              : 'app.settings.server',
        ),
      ),
      subtitle: url == null
          ? Text(context.tr('app.home.not_connected_to_a_server_yet'))
          : Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '$url\n'),
                  TextSpan(
                    text: serverStatusLine(controller),
                    style: failed ? TextStyle(color: red) : null,
                  ),
                  if (reads != null)
                    TextSpan(
                      text: '\n$reads',
                      style: TextStyle(color: red),
                    ),
                ],
              ),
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
    ] else
      // Unpaired, the page holds one row; say what pairing would bring here rather than leave it unexplained (F-064).
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Text(
          context.tr('app.settings.sync_needs_pairing'),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    _Group(children: _sync(context, url)),
  ];

  /// The rows for the servers the Tippani server connects to for this reader. Each opens its own form.
  List<Widget> _serverRows(BuildContext context) => [
    ListTile(
      leading: const Icon(Ti.headphones),
      title: Text(context.tr('app.abs_gateway.title')),
      subtitle: Text(
        serverHasAbsGateway(controller.check?.capabilities)
            ? context.tr('app.abs_gateway.row_subtitle')
            : context.tr('app.abs_gateway.too_old'),
      ),
      trailing: const Icon(Ti.chevronRight),
      onTap: () =>
          openAbsServerSettings(context, controller, harness.listen?.abs),
    ),
    ListTile(
      leading: const Icon(Ti.stack2),
      title: Text(context.tr('app.grimmory_gateway.title')),
      subtitle: Text(
        serverHasGrimmory(controller.check?.capabilities)
            ? context.tr('app.grimmory_gateway.row_subtitle')
            : context.tr('app.grimmory_gateway.too_old'),
      ),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => openGrimmorySettings(context, controller),
    ),
    if (harness.koreader != null)
      ListTile(
        leading: const Icon(Ti.notebook),
        title: Text(context.tr('app.koreader.title')),
        subtitle: Text(
          serverHasKoreaderSetup(controller.check?.capabilities)
              ? context.tr('app.koreader.row_subtitle')
              : context.tr('app.koreader.too_old'),
        ),
        trailing: const Icon(Ti.chevronRight),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => KoreaderSetupScreen(
              service: harness.koreader!,
              sync: harness.koreaderSync,
            ),
          ),
        ),
      ),
    ListTile(
      leading: const Icon(Ti.microphone),
      title: Text(context.tr('app.speech_admin.title')),
      subtitle: Text(
        serverHasSpeechModels(controller.check?.capabilities)
            ? context.tr('app.speech_admin.intro')
            : context.tr('app.speech_admin.too_old'),
      ),
      trailing: const Icon(Ti.chevronRight),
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
        ListTile(
          leading: const Icon(Ti.history),
          title: Text(context.tr('settings.section.jobs.label')),
          subtitle: Text(
            context.tr('app.admin.what_is_running_and_waiting_what'),
          ),
          trailing: const Icon(Ti.chevronRight),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  AdminJobsScreen(service: harness.admin!, ownOnly: true),
            ),
          ),
        ),
      if (harness.sources != null && harness.library != null)
        ListTile(
          leading: const Icon(Ti.fileText),
          title: Text(context.tr('metadata.section.files.label')),
          subtitle: Text(
            context.tr('app.settings.the_ebooks_and_subtitles_your_quotes'),
          ),
          trailing: const Icon(Ti.chevronRight),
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
        ListTile(
          leading: const Icon(Ti.usersGroup),
          title: Text(context.tr('app.settings.people_and_characters')),
          subtitle: Text(
            context.tr(
              'app.settings.authors_actors_speakers_and_characters_spellings',
            ),
          ),
          trailing: const Icon(Ti.chevronRight),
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
        ListTile(
          leading: const Icon(Ti.worldSearch),
          title: Text(context.tr('app.settings.details_and_duplicates')),
          subtitle: Text(context.tr('app.settings.works_that_lack_a_cover_or')),
          trailing: const Icon(Ti.chevronRight),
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
    ],
    if (harness.tools != null) ...[
      ListTile(
        leading: const Icon(Ti.chartBar),
        title: Text(context.tr('app.settings.statistics')),
        subtitle: Text(
          context.tr('app.settings.the_numbers_the_server_keeps_about'),
        ),
        trailing: const Icon(Ti.chevronRight),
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
      ListTile(
        leading: const Icon(Ti.trash),
        title: Text(context.tr('bin.title')),
        subtitle: Text(
          context.tr('app.settings.what_you_deleted_lately_to_bring'),
        ),
        trailing: const Icon(Ti.chevronRight),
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
          child: AbsEntries(kit: harness.listen!, more: [readAloud]),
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
  ];

  /// Only an administrator sees these.
  List<Widget> _admin(BuildContext context) => [
    if (controller.paired && controller.isAdmin)
      ListTile(
        leading: const Icon(Ti.language),
        title: Text(context.tr('app.translate_admin.title')),
        subtitle: Text(context.tr('app.translate_admin.row_subtitle')),
        trailing: const Icon(Ti.chevronRight),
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
        onTap: onTakeTour,
      ),
    ListTile(
      leading: const Icon(Ti.sparkles),
      title: Text(context.tr('app.changelog.what_s_new')),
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
      subtitle: Text(
        '${context.tr('app.settings.free_software_gpl_3_0_source')}\n${context.tr('app.settings.icons_by_tabler')}',
      ),
      isThreeLine: true,
      trailing: const Icon(Ti.chevronRight),
      onTap: () => showLicensePage(
        context: context,
        applicationName: 'Tippani',
        applicationVersion: appVersion,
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
        child: Column(mainAxisSize: MainAxisSize.min, children: [...children]),
      ),
    );
  }
}

/// The name of the tab, in line with the section headings and the icons below it.
class _Title extends StatelessWidget {
  const _Title(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    // the page's edge, where every other tab's title starts (an app bar's title spacing is 16)
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
    child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
  );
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
