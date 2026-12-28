import 'package:flutter/material.dart';

import '../../api/server_standing.dart';
import '../../app_controller.dart';
import '../../harness/harness.dart';
import '../../tools/koreader_service.dart';
import '../../l10n/l10n.dart';
import '../../metadata/date_sweep.dart';
import '../abs_gateway_screen.dart';
import '../account_screen.dart';
import '../admin_backup_screen.dart';
import '../admin_screen.dart';
import '../admin_jobs_screen.dart';
import '../admin_sources_screen.dart';
import '../checks_screen.dart';
import '../connect_screen.dart';
import '../filtered_quotes_screen.dart';
import '../grimmory_gateway_screen.dart';
import '../koreader_setup_screen.dart';
import '../metadata_tools_screen.dart';
import '../pair_screen.dart';
import '../people_console_screen.dart';
import '../read_aloud_settings_screen.dart';
import '../source_files_screen.dart';
import '../staging_screen.dart';
import '../tags_screen.dart';
import '../tools_screens.dart';
import '../work_screen.dart' show showWorkSheet;

/// The ways from Settings to what is behind it, one each: a tile, a row and a search result that lead to the same place
/// call the same one. What a phone may not do (not paired, or a server without the feature) is answered here too.
class SettingsDoors {
  const SettingsDoors({
    required this.controller,
    required this.harness,
    this.onTakeTour,
  });

  final AppController controller;
  final Harness harness;

  /// Plays the first-run tour again; null where the app has no tour (a test about something else).
  final VoidCallback? onTakeTour;

  static Future<void> push(BuildContext context, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  // Why a row is greyed, or null.

  /// For what only the server holds, while the phone is not paired.
  String? needsPairing(BuildContext context, bool available) =>
      available ? null : context.tr('app.settings.needs_pairing');

  /// Where the server answered without the feature: the sentence naming the release that brings it (ADR-0123).
  /// Unknown (not asked yet) is not "lacks", and the screen itself says what it can.
  String? serverLacks(ServerFeature feature) {
    final capabilities = controller.check?.capabilities;
    return feature.lackedBy(capabilities)
        ? serverNeedsWords(feature, capabilities)
        : null;
  }

  bool get hasImport => harness.library != null || harness.imports != null;

  Widget accountScreen() => AccountScreen(account: harness.account!);

  Widget adminScreen({String? focus}) => AdminScreen(
    service: harness.admin,
    myName: controller.username ?? '',
    controller: controller,
    focus: focus,
  );

  void connect(BuildContext context) =>
      push(context, ConnectScreen(controller: controller));

  void pair(BuildContext context) =>
      push(context, PairScreen(controller: controller));

  Future<void> checks(BuildContext context, ChecksTab tab) => push(
    context,
    ChecksScreen(
      imports: harness.imports,
      checks: harness.checks,
      library: harness.library,
      picker: harness.importPicker,
      auto: harness.auto,
      initialTab: tab,
    ),
  );

  Future<void> approve(BuildContext context) => push(
    context,
    StagingScreen(
      service: harness.imports!,
      onApproved: () async => harness.auto?.syncNow(),
    ),
  );

  void jobs(BuildContext context) => push(
    context,
    AdminJobsScreen(service: harness.admin!, ownOnly: !controller.isAdmin),
  );

  void tags(BuildContext context) => push(
    context,
    TagsScreen(
      store: harness.library!,
      picker: harness.picker,
      service: harness.tags,
      anthologies: harness.anthologies,
    ),
  );

  void sourceFiles(BuildContext context) => push(
    context,
    SourceFilesScreen(
      service: harness.sources!,
      library: harness.library!,
      picker: harness.sourcePicker,
    ),
  );

  void people(BuildContext context) => push(
    context,
    Builder(
      builder: (context) => PeopleConsoleScreen(
        console: harness.peopleConsole!,
        onFilter: (f) => push(
          context,
          FilteredQuotesScreen(
            store: harness.library!,
            picker: harness.picker,
            title: f.name,
            query: f.name,
            anthologies: harness.anthologies,
          ),
        ),
      ),
    ),
  );

  void missingDetails(BuildContext context) => push(
    context,
    MetadataToolsScreen(
      service: harness.metadata!,
      admin: controller.isAdmin,
      onChanged: () => harness.auto?.scheduleSoon(),
      sweep: DateSweepService(controller, library: harness.library),
      onSwept: () async => harness.auto?.syncNow(),
      onOpenWork: (context, work) => showWorkSheet<Object?>(
        context,
        store: harness.library!,
        workId: work.id,
        picker: harness.picker,
        anthologies: harness.anthologies,
        lookup: harness.lookup,
      ),
    ),
  );

  void statistics(BuildContext context) => push(
    context,
    StatsScreen(
      tools: harness.tools!,
      store: harness.library,
      picker: harness.picker,
      anthologies: harness.anthologies,
    ),
  );

  void bin(BuildContext context) =>
      push(context, BinScreen(tools: harness.tools!));

  void audiobookshelf(BuildContext context) =>
      openAbsServerSettings(context, controller, harness.listen?.abs);

  void grimmory(BuildContext context) =>
      openGrimmorySettings(context, controller);

  void ereaders(BuildContext context) => push(
    context,
    KoreaderSetupScreen(
      service: harness.koreader!,
      sync: harness.koreaderSync,
      capabilities: controller.check?.capabilities,
    ),
  );

  void serverBackup(BuildContext context) => push(
    context,
    AdminBackupScreen(service: harness.admin!, files: harness.serverFiles),
  );

  void metadataSources(BuildContext context) =>
      push(context, AdminSourcesScreen(service: harness.admin!));

  void readAloud(BuildContext context) =>
      push(context, const ReadAloudSettingsScreen());

  /// Whether this phone can hand a book to another app at all.
  bool canChooseReader(BuildContext context) =>
      KoreaderScope.openerOf(context)?.supported ?? false;
}
