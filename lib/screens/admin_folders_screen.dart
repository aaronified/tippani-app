import 'package:flutter/material.dart';

import '../widgets/problem_note.dart';

import '../admin/admin_service.dart';
import 'admin_widgets.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/page_foot.dart';
import '../widgets/toggles.dart';
import '../widgets/text_prompt.dart';

String _slug(String s) {
  final out = s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return out.isEmpty
      ? 'folder'
      : (out.length > 32 ? out.substring(0, 32) : out);
}

String _size(int bytes) {
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
  if (bytes >= 1 << 10) return '${(bytes / (1 << 10)).toStringAsFixed(0)} KB';
  return '$bytes bytes';
}

/// The folders on the server's disk its library is read from (books and films whose files give a quote its
/// context), whether the backup carries those saved files, and a tidy-up of saved files nothing uses.
class AdminFoldersScreen extends StatelessWidget {
  const AdminFoldersScreen({super.key, required this.service});

  final AdminService service;

  @override
  Widget build(BuildContext context) => Loader<LibraryFolders>(
    load: service.folders,
    frame: (context, body, folders, reload) => Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(context.tr('settings.library.folders.label')),
        // in the top bar: a floating button lay on the Tidy card (ADR-0128)
        actions: [
          if (folders != null)
            IconButton(
              tooltip: context.tr('settings.library.add.label'),
              icon: const Icon(Ti.folderPlus),
              onPressed: () => _add(context, folders, reload),
            ),
        ],
      ),
      body: UnderTheBar(builder: (context) => body),
    ),
    builder: (context, folders, reload) =>
        _Folders(service: service, folders: folders, reload: reload),
  );

  Future<void> _add(
    BuildContext context,
    LibraryFolders folders,
    Future<void> Function() reload,
  ) async {
    final path = await askText(
      context,
      title: context.tr('app.admin_folders.a_folder_on_the_server'),
      label: context.tr('app.admin_folders.path_on_the_server_like_books'),
      action: context.tr('common.date.picker.next.aria'),
      needed: false,
      trim: false,
    );
    if (path == null || path.trim().isEmpty || !context.mounted) return;
    final guess = path.trim().split('/').where((p) => p.isNotEmpty).lastOrNull;
    final label = await askText(
      context,
      title: context.tr('app.admin_folders.what_to_call_it'),
      label: context.tr('common.field.name.label'),
      initial: guess ?? path.trim(),
      action: context.tr('common.action.add.label'),
      needed: false,
      trim: false,
    );
    if (label == null || !context.mounted) return;
    final name = label.trim().isEmpty ? (guess ?? path.trim()) : label.trim();
    final taken = {for (final m in folders.mounts) m.id};
    var id = _slug(name);
    for (var n = 2; taken.contains(id); n++) {
      id = '${_slug(name)}-$n';
    }
    final ok = await attempt(
      context,
      () async => service.saveMounts([
        ...folders.mounts,
        MountInfo(id: id, label: name, path: path.trim()),
      ]),
    );
    if (ok) await reload();
  }
}

class _Folders extends StatelessWidget {
  const _Folders({
    required this.service,
    required this.folders,
    required this.reload,
  });

  final AdminService service;
  final LibraryFolders folders;
  final Future<void> Function() reload;

  Future<void> _remove(BuildContext context, MountInfo m) async {
    final ok = await confirmDialog(
      context,
      title: context.tr('app.admin_folders.stop_reading_label', {
        'label': m.label,
      }),
      body: context.tr('app.admin_folders.the_folder_itself_is_not_touched'),
      yes: context.tr('common.action.remove.label'),
    );
    if (!ok || !context.mounted) return;
    final done = await attempt(
      context,
      () async => service.saveMounts([
        for (final x in folders.mounts)
          if (x.id != m.id) x,
      ]),
    );
    if (done) await reload();
  }

  Future<void> _tidy(BuildContext context) async {
    int removed = 0;
    final ok = await attempt(context, () async {
      removed = await service.tidySources();
    });
    if (ok && context.mounted) {
      say(
        context,
        removed == 0
            ? context.tr('app.admin_folders.nothing_to_tidy')
            : trn('app.admin_folders.removed_files', removed),
      );
      await reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return RefreshIndicator(
      edgeOffset: PageHead.bar(context),
      onRefresh: reload,
      child: ListView(
        padding: PageHead.under(
          context,
          EdgeInsets.only(top: 8, bottom: PageFoot.of(context)),
        ),
        children: [
          if (folders.mounts.isEmpty)
            Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                context.tr(
                  'app.admin_folders.no_folder_is_shared_with_tippani',
                ),
                textAlign: TextAlign.center,
              ),
            ),
          for (final m in folders.mounts)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      leading: Icon(
                        m.ok ? Ti.folder : Ti.folderOff,
                        color: m.ok ? scheme.primary : scheme.error,
                      ),
                      title: Text(m.label),
                      // a folder the server cannot read says so in a sentence; the system's own words ("permission
                      // denied") wait behind Details for whoever fixes the mount
                      subtitle: m.ok
                          ? Text(m.path)
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.path),
                                const SizedBox(height: 4),
                                ProblemNote(
                                  message: context.tr(
                                    'app.admin_folders.cannot_read_folder',
                                  ),
                                  detail: m.error,
                                ),
                              ],
                            ),
                    ),
                    // in words: a bare cross took a folder off without saying it would. Under the row, so large
                    // text does not squeeze the path into a column
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Tooltip(
                          message: context.tr('common.action.remove.label'),
                          child: TextButton(
                            onPressed: () => _remove(context, m),
                            child: Text(
                              context.tr('common.action.remove.label'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          AdminHeading(context.tr('account.notify.event.backup.title')),
          SurfaceCard(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: AppSwitchRow(
              title: Text(
                context.tr('app.admin_folders.put_the_saved_files_in_backups'),
              ),
              subtitle: Text(
                context.tr('app.admin_folders.the_files_attached_to_works_are'),
              ),
              value: folders.backupWithSources,
              onChanged: (v) async {
                final ok = await attempt(
                  context,
                  () async => service.setBackupSources(v),
                );
                if (ok) await reload();
              },
            ),
          ),
          AdminHeading(context.tr('app.admin_folders.tidy_up')),
          SurfaceCard(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: ListTile(
              title: Text(
                folders.orphanFiles == 0
                    ? context.tr('app.admin_folders.no_saved_file_is_unused')
                    : trn(
                        'app.admin_folders.unused_files',
                        folders.orphanFiles,
                        {'size': _size(folders.orphanBytes)},
                      ),
              ),
              subtitle: Text(
                folders.missingFiles == 0
                    ? context.tr(
                        'app.admin_folders.every_attached_file_is_where_it',
                      )
                    : trn(
                        'app.admin_folders.missing_files',
                        folders.missingFiles,
                      ),
                style: text.bodySmall,
              ),
              trailing: FilledButton.tonal(
                onPressed: folders.orphanFiles == 0
                    ? null
                    : () => _tidy(context),
                child: Text(context.tr('app.admin_folders.tidy')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
