import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../theme/tabler.dart';
import '../checks_screen.dart';
import '../prefs_widgets.dart';
import 'pending_imports.dart';
import 'settings_doors.dart';
import 'settings_rows.dart';

/// Settings > Library tools: what brings things in, what fixes them, and what keeps them in order.
class LibraryToolsPage extends StatelessWidget {
  const LibraryToolsPage({super.key, required this.doors, this.focus});

  final SettingsDoors doors;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final h = doors.harness;
    return ListenableBuilder(
      listenable: doors.controller,
      builder: (context, _) => SettingsPage(
        title: context.tr('app.hub.library'),
        focus: focus,
        children: [
          if (doors.hasImport || h.admin != null)
            PrefGroup(
              title: context.tr('app.hub.bring_in'),
              children: [
                if (doors.hasImport)
                  Marked(
                    'import',
                    child: SettingsRow(
                      icon: Ti.fileImport,
                      title: context.tr('app.hub.import_file'),
                      subtitle: context.tr('app.hub.import_note'),
                      onTap: () => doors.checks(context, ChecksTab.imports),
                    ),
                  ),
                if (h.imports != null)
                  Marked(
                    'approve',
                    child: PendingImports(
                      controller: doors.controller,
                      imports: h.imports,
                      builder: (context, pending, refresh) => SettingsRow(
                        icon: Ti.listCheck,
                        title: context.tr('app.hub.waiting'),
                        subtitle: pending > 0
                            ? trn('app.checks_entry.waiting', pending)
                            : context.tr('app.hub.waiting_note'),
                        count: pending,
                        countLabel: countText(pending),
                        whyNot: doors.needsPairing(
                          context,
                          h.imports!.available,
                        ),
                        onTap: () async {
                          await doors.approve(context);
                          refresh();
                        },
                      ),
                    ),
                  ),
                if (h.admin != null)
                  Marked(
                    'jobs',
                    child: SettingsRow(
                      icon: Ti.history,
                      title: context.tr('settings.section.jobs.label'),
                      subtitle: context.tr('app.hub.jobs_note'),
                      whyNot: doors.needsPairing(
                        context,
                        doors.controller.paired,
                      ),
                      onTap: () => doors.jobs(context),
                    ),
                  ),
              ],
            ),
          if (doors.hasImport)
            PrefGroup(
              title: context.tr('app.hub.fix'),
              children: [
                if (h.metadata != null && h.library != null)
                  Marked(
                    'missing',
                    child: SettingsRow(
                      icon: Ti.worldSearch,
                      title: context.tr('app.hub.t_missing'),
                      subtitle: context.tr('app.hub.missing_note'),
                      whyNot: doors.needsPairing(
                        context,
                        h.metadata!.available,
                      ),
                      onTap: () => doors.missingDetails(context),
                    ),
                  ),
                if (h.library != null)
                  Marked(
                    'duplicates',
                    child: SettingsRow(
                      icon: Ti.copy,
                      title: context.tr('app.hub.t_duplicates'),
                      subtitle: context.tr('app.hub.duplicates_note'),
                      onTap: () => doors.checks(context, ChecksTab.duplicates),
                    ),
                  ),
                Marked(
                  'checks',
                  child: SettingsRow(
                    icon: Ti.check,
                    title: context.tr('app.hub.t_checks'),
                    subtitle: context.tr('app.hub.checks_note'),
                    onTap: () => doors.checks(context, ChecksTab.marks),
                  ),
                ),
              ],
            ),
          PrefGroup(
            title: context.tr('app.hub.organise'),
            children: [
              if (h.library != null)
                Marked(
                  'tags',
                  child: SettingsRow(
                    icon: Ti.tag,
                    title: context.tr('common.field.tags.label'),
                    subtitle: context.tr(
                      'app.settings.rename_colour_merge_and_delete_your',
                    ),
                    onTap: () => doors.tags(context),
                  ),
                ),
              if (h.peopleConsole != null && h.library != null)
                Marked(
                  'people',
                  child: SettingsRow(
                    icon: Ti.usersGroup,
                    title: context.tr('app.settings.people_and_characters'),
                    subtitle: context.tr(
                      'app.settings.authors_actors_speakers_and_characters_spellings',
                    ),
                    whyNot: doors.needsPairing(
                      context,
                      h.peopleConsole!.available,
                    ),
                    onTap: () => doors.people(context),
                  ),
                ),
              if (h.sources != null && h.library != null)
                Marked(
                  'sources',
                  child: SettingsRow(
                    icon: Ti.fileText,
                    title: context.tr('metadata.section.files.label'),
                    subtitle: context.tr('app.hub.source_note'),
                    whyNot: doors.needsPairing(context, h.sources!.available),
                    onTap: () => doors.sourceFiles(context),
                  ),
                ),
              if (h.tools != null) ...[
                Marked(
                  'statistics',
                  child: SettingsRow(
                    icon: Ti.chartBar,
                    title: context.tr('app.settings.statistics'),
                    subtitle: context.tr(
                      'app.settings.the_numbers_the_server_keeps_about',
                    ),
                    whyNot: doors.needsPairing(context, h.tools!.available),
                    onTap: () => doors.statistics(context),
                  ),
                ),
                Marked(
                  'bin',
                  child: SettingsRow(
                    icon: Ti.trash,
                    title: context.tr('bin.title'),
                    subtitle: context.tr('app.hub.bin_note'),
                    whyNot: doors.needsPairing(context, h.tools!.available),
                    onTap: () => doors.bin(context),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
