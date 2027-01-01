import 'package:flutter/material.dart';

import '../../l10n/english.g.dart';
import '../../settings/settings_search.dart';
import '../listen/listen_settings_screen.dart';
import 'clips_page.dart';
import 'connections_page.dart';
import 'help_page.dart';
import 'library_page.dart';
import 'look_page.dart';
import 'reading_page.dart';
import 'server_page.dart';
import 'settings_doors.dart';

/// One thing Settings holds, as the search finds it: its name, the pages it is on, and the way to it. What this phone
/// cannot show (no account, not an administrator) is not listed; what it can show greyed is listed, and says why there.
class SettingsEntry {
  const SettingsEntry({
    required this.id,
    required this.name,
    required this.crumb,
    required this.open,
    this.also = const [],
    this.words = const [],
  });

  final String id;

  /// The token of its name, as its row draws it.
  final String name;

  /// The tokens of its other lines.
  final List<String> also;

  /// Its ids in the synonyms file.
  final List<String> words;

  /// The tokens of the pages it is on, outermost first.
  final List<String> crumb;

  final void Function(BuildContext context) open;
}

/// The setting each problem chip is the answer to, in the synonyms file's order of concerns: the first of them this
/// phone has.
const concernTargets = [
  ['sync_now', 'server_sync', 'connect'],
  ['text_size'],
  ['car_left'],
  ['password'],
  ['backup_phone'],
  ['lookups'],
  ['light_dark'],
  ['bin'],
];

/// Everything there is to find on this phone, in the order the pages show it.
List<SettingsEntry> settingsCatalogue(
  SettingsDoors doors,
  BuildContext context,
) {
  final h = doors.harness;
  final controller = doors.controller;
  final paired = controller.paired;
  final admin = controller.isAdmin;
  final url = controller.serverUrl;
  final kit = h.listen;
  final prefs = h.prefs != null;
  final out = <SettingsEntry>[];

  void page(
    List<String> crumb,
    Widget Function(String focus) build,
    List<(String, String, List<String>, List<String>)> rows,
  ) {
    for (final (id, title, words, also) in rows) {
      out.add(
        SettingsEntry(
          id: id,
          name: title,
          words: words,
          also: also,
          crumb: crumb,
          open: (context) => SettingsDoors.push(context, build(id)),
        ),
      );
    }
  }

  page(
    ['app.hub.library'],
    (id) => LibraryToolsPage(doors: doors, focus: id),
    [
      if (doors.hasImport)
        ('import', 'app.hub.import_file', ['import'], ['app.hub.import_note']),
      if (h.imports != null)
        ('approve', 'app.hub.waiting', ['approve'], ['app.hub.waiting_note']),
      if (h.admin != null)
        (
          'jobs',
          'settings.section.jobs.label',
          ['jobs'],
          ['app.hub.jobs_note'],
        ),
      if (h.metadata != null && h.library != null)
        (
          'missing',
          'app.hub.t_missing',
          ['missing_details'],
          ['app.hub.missing_note'],
        ),
      if (h.library != null)
        (
          'duplicates',
          'app.hub.t_duplicates',
          ['duplicates'],
          ['app.hub.duplicates_note'],
        ),
      if (doors.hasImport)
        ('checks', 'app.hub.t_checks', ['checks'], ['app.hub.checks_note']),
      if (h.library != null) ('tags', 'common.field.tags.label', ['tags'], []),
      if (h.peopleConsole != null && h.library != null)
        ('people', 'app.settings.people_and_characters', ['people'], []),
      if (h.sources != null && h.library != null)
        (
          'sources',
          'metadata.section.files.label',
          ['source_files'],
          ['app.hub.source_note'],
        ),
      if (h.tools != null) ...[
        ('statistics', 'app.settings.statistics', ['statistics'], []),
        ('bin', 'bin.title', ['bin'], ['app.hub.bin_note']),
      ],
    ],
  );

  if (kit != null) {
    page(
      ['app.hub.listening', 'app.hub.player'],
      (id) => ListenSettingsScreen(kit: kit, focus: id),
      [
        ('jump_back', 'app.hub.jump_back', ['jump'], []),
        ('jump_forward', 'app.hub.jump_forward', ['jump'], []),
        ('step_back', 'app.hub.step_back', ['jump'], []),
        ('fade', 'app.hub.fade', ['sleep'], []),
        ('total', 'app.hub.total', ['progress_bar'], []),
        ('chapter', 'app.hub.chapter', ['progress_bar'], []),
        ('scale', 'app.hub.scale', ['progress_bar'], []),
      ],
    );
    page(
      ['app.hub.listening', 'app.hub.car'],
      (id) => ListenSettingsScreen(kit: kit, focus: id),
      [
        ('car_left', 'app.listen.car_back', ['car'], []),
        ('car_right', 'app.listen.car_forward', ['car'], []),
        ('car_seek', 'app.listen.car_seek', ['car'], []),
      ],
    );
    page(
      ['app.hub.listening', 'app.hub.downloads'],
      (id) => ListenSettingsScreen(kit: kit, focus: id),
      [
        ('wifi', 'app.hub.wifi', ['downloads'], []),
        ('storage', 'app.listen.storage_limit', ['downloads'], []),
        (
          'delete_after',
          'app.listen.delete_after_finishing',
          ['downloads'],
          [],
        ),
      ],
    );
    page(
      ['app.hub.listening', 'app.hub.bookmarks_voice'],
      (id) => ListenSettingsScreen(kit: kit, focus: id),
      [
        ('kept_before', 'app.hub.kept_before', ['bookmarks'], []),
        ('kept_after', 'app.hub.kept_after', ['bookmarks'], []),
        ('clips', 'app.hub.clips', ['speech'], ['app.hub.clips_note']),
      ],
    );
    page(
      ['app.hub.listening', 'app.hub.clips'],
      (id) => ClipsPage(kit: kit, controller: controller, focus: id),
      [
        ('online', 'app.listen.allow_online_speech', ['speech'], []),
        ('speech_check', 'app.hub.try_each', ['speech'], ['app.hub.try_note']),
        if (paired) ('server_models', 'app.hub.server_models', ['speech'], []),
      ],
    );
  }
  out.add(
    SettingsEntry(
      id: 'read_aloud',
      name: 'speech.play.aria',
      words: const ['read_aloud'],
      also: const ['app.hub.aloud_note'],
      crumb: const ['app.hub.listening'],
      open: doors.readAloud,
    ),
  );
  if (kit != null) {
    page(
      ['app.hub.listening', 'app.hub.something_missing'],
      (id) => ListenSettingsScreen(kit: kit, focus: id),
      [
        ('abs_connection', 'app.hub.abs_connection', ['audiobookshelf'], []),
      ],
    );
  }

  page(
    ['app.hub.reading'],
    (id) => ReadingReviewPage(doors: doors, focus: id),
    [
      if (doors.canChooseReader(context))
        ('open_in', 'app.reader.choose_title', ['open_books_in'], []),
      if (prefs) ...[
        ('cards', 'app.prefs.cards_a_day', ['daily_review'], []),
        ('asks', 'app.hub.asks', ['daily_review'], ['app.hub.asks_note']),
      ],
      (
        'dictionaries',
        'app.dictionaries.title',
        ['dictionaries'],
        ['app.hub.dict_note'],
      ),
      (
        'saved_words',
        'app.saved_words.title',
        ['saved_words'],
        ['app.hub.saved_note'],
      ),
      if (prefs && h.contextRules != null && paired) ...[
        ('lines_before', 'app.hub.lines_before', ['context'], []),
        ('lines_after', 'app.hub.lines_after', ['context'], []),
      ],
      if (prefs)
        (
          'splitting',
          'app.hub.splitting',
          ['credit_names'],
          ['app.hub.splitting_note'],
        ),
    ],
  );

  page(
    ['app.hub.look'],
    (id) => LookPage(doors: doors, focus: id),
    [
      if (prefs) ('language', 'app.hub.app_language', ['app_language'], []),
      ('app_colours', 'app.theme.title', ['app_colours'], []),
      ('light_dark', 'app.hub.light_dark', ['theme'], []),
      if (prefs) ...[
        ('material', 'app.hub.material', ['material'], []),
        (
          'surfaces',
          'app.hub.surfaces',
          ['material'],
          ['app.hub.surfaces_note'],
        ),
        (
          'quote_colours',
          'app.hub.quote_colours',
          ['quote_colours'],
          ['app.hub.quote_colours_note'],
        ),
        ('text_size', 'settings.appearance.text-size.label', ['text_size'], []),
        ('quote_size', 'app.prefs.quote_size', ['text_size'], []),
        ('line_height', 'app.prefs.line_height', ['line_layout'], []),
        ('line_length', 'app.prefs.line_length', ['line_layout'], []),
        ('typeface', 'app.prefs.typeface_by_language', ['fonts'], []),
        ('tabs', 'app.hub.tabs', ['bottom_tabs'], ['app.hub.tabs_note']),
      ],
      if (kit != null)
        ('widgets', 'app.hub.widgets', ['widgets'], ['app.hub.widgets_note']),
      if (h.account != null && paired)
        (
          'widget_key',
          'app.account.widget_key',
          ['widgets'],
          ['app.hub.widget_key_note'],
        ),
    ],
  );

  page(
    ['app.hub.connections'],
    (id) => ConnectionsPage(doors: doors, focus: id),
    [
      if (url == null)
        ('connect', 'app.home.connect_to_your_server', ['server_address'], [])
      else
        ('server_sync', 'app.hub.server_sync', ['sync'], []),
      if (paired) ...[
        (
          'abs',
          'app.abs_gateway.title',
          ['audiobookshelf'],
          ['app.abs_gateway.row_subtitle'],
        ),
        (
          'grimmory',
          'app.grimmory_gateway.title',
          ['grimmory'],
          ['app.grimmory_gateway.row_subtitle'],
        ),
        if (h.koreader != null)
          (
            'ereaders',
            'app.hub.ereaders',
            ['ereaders'],
            ['app.hub.ereaders_note'],
          ),
      ],
      if (h.keys != null)
        ('lookups', 'app.hub.lookups', ['lookups'], ['app.hub.lookups_note']),
    ],
  );
  if (admin && h.admin != null && h.keys != null) {
    out.add(
      SettingsEntry(
        id: 'sources_server',
        name: 'metadata.help.metadata-sources.term',
        words: const ['lookups'],
        also: const ['app.hub.sources_note'],
        crumb: const ['app.hub.connections', 'app.hub.lookups'],
        open: doors.metadataSources,
      ),
    );
  }

  if (url != null) {
    page(
      ['app.hub.connections', 'app.hub.server_sync'],
      (id) => ServerSyncPage(doors: doors, focus: id),
      [
        if (paired && h.auto != null) ...[
          ('sync_auto', 'app.pull.sync_automatically', ['sync'], []),
          ('sync_now', 'app.pull.sync_now', ['sync'], []),
          ('conflicts', 'app.hub.conflicts', ['conflicts'], []),
        ],
        if (paired) ...[
          ('keep', 'app.hub.keep', ['offline_copy'], ['app.hub.keep_note']),
          if (h.sync != null) ('send', 'app.hub.send', ['sync'], []),
        ],
        ('address', 'app.hub.address', ['server_address'], []),
        if (!paired) ('pair', 'app.home.pair_this_phone', ['pairing'], []),
        if (paired)
          ('paired_devices', 'app.devices.paired_devices', ['pairing'], []),
        (
          'disconnect',
          'app.hub.disconnect',
          ['pairing', 'logout'],
          ['app.hub.disconnect_note'],
        ),
      ],
    );
  }

  if (h.account != null && paired) {
    page(
      ['app.hub.account', 'app.hub.you'],
      (id) => doors.accountScreen(),
      [
        ('profile', 'app.account.your_name', ['profile'], []),
        ('password', 'account.password.label', ['password'], []),
      ],
    );
    page(
      ['app.hub.account'],
      (id) => doors.accountScreen(),
      [
        ('alerts', 'app.hub.tell_me', ['alerts'], []),
      ],
    );
  }

  page(
    ['app.hub.backup', 'app.hub.back_up'],
    (id) => BackupHelpPage(doors: doors, focus: id),
    [
      ('backup_phone', 'app.hub.this_phone', ['backup'], ['app.hub.back_up']),
      if (admin && h.admin != null)
        ('backup_server', 'app.admin_backup.server_backup', ['backup'], []),
      ('restore', 'app.hub.restore', ['restore'], ['app.hub.restore_note']),
    ],
  );
  page(
    ['app.hub.backup'],
    (id) => BackupHelpPage(doors: doors, focus: id),
    [
      ('app_update', 'app.hub.app', ['updates'], ['app.hub.updates']),
      if (admin && h.admin != null)
        (
          'server_update',
          'app.admin_update.server_updates',
          ['updates'],
          ['app.hub.updates'],
        ),
      ('whats_new', 'app.changelog.what_s_new', ['help'], []),
      if (doors.onTakeTour != null) ('tour', 'app.tour.take', ['help'], []),
      ('about', 'app.hub.about', ['help'], []),
      ('phone_log', 'app.hub.phone_log', ['logs'], []),
      if (admin) ('server_log', 'app.server_log.server_log', ['logs'], []),
    ],
  );

  if (admin) {
    page(
      ['app.hub.admin'],
      (id) => doors.adminScreen(focus: id),
      [
        if (h.admin != null) ('users', 'app.admin.users', ['users'], []),
        if (paired)
          ('translation', 'app.translate_admin.switch', ['translation'], []),
        if (h.admin != null) ...[
          (
            'folders',
            'settings.library.folders.label',
            ['library_folders'],
            ['app.hub.folders_note'],
          ),
          ('index', 'app.hub.index', ['search_index'], ['app.hub.index_note']),
        ],
      ],
    );
  }
  return out;
}

/// The index of [entries]: each one's names in English, Bengali and the language on screen, the synonyms of its ids,
/// and the problems it answers.
Future<SettingsIndex> buildSettingsIndex(
  List<SettingsEntry> entries, {
  required SettingsSynonyms synonyms,
  required Map<String, String> bengali,
  required String Function(String token) current,
}) {
  final names = {for (final e in entries) e.id};
  final answers = <String, List<String>>{};
  for (
    var i = 0;
    i < synonyms.concerns.length && i < concernTargets.length;
    i++
  ) {
    final target = concernTargets[i].where(names.contains).firstOrNull;
    if (target == null) continue;
    answers.putIfAbsent(target, () => []).addAll(synonyms.concerns[i].values);
  }
  String both(Iterable<String> tokens) => [
    for (final t in tokens) ...[?englishTokens[t], ?bengali[t]],
  ].join(' ');
  return SettingsIndex.build([
    for (final e in entries)
      SettingsDoc(
        id: e.id,
        title: {
          ?englishTokens[e.name],
          ?bengali[e.name],
          current(e.name),
        }.join(' '),
        words: [
          both(e.also),
          for (final w in e.words) synonyms.of(w),
        ].join(' '),
        section: both(e.crumb),
        concerns: answers[e.id] ?? const [],
      ),
  ]);
}
