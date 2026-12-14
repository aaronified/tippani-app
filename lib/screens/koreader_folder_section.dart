import 'package:flutter/material.dart';

import '../api/server_call.dart';
import '../koreader/koreader_folder.dart';
import '../koreader/koreader_folder_sync.dart';
import '../koreader/koreader_opener.dart';
import '../l10n/l10n.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../tools/koreader_service.dart';

/// "KOReader folder" on the KOReader setup screen: choose the local folder the plugin writes into, and read it on a press
/// (ADR-0099). Nothing here runs on its own: the folder is read when "Import from KOReader" is pressed and never otherwise.
class KoreaderFolderSection extends StatefulWidget {
  const KoreaderFolderSection({super.key, required this.sync});

  final KoreaderFolderSync sync;

  @override
  State<KoreaderFolderSection> createState() => _KoreaderFolderSectionState();
}

class _KoreaderFolderSectionState extends State<KoreaderFolderSection> {
  KoFolderChoice? _folder;
  bool _loaded = false;
  bool _busy = false;
  KoreaderImportReport? _report;
  String? _problem;

  KoreaderFolder get _f => widget.sync.folder;

  @override
  void initState() {
    super.initState();
    _f.chosen().then((c) {
      if (mounted) {
        setState(() {
          _folder = c;
          _loaded = true;
        });
      }
    });
  }

  Future<void> _choose() async {
    final c = await _f.choose();
    if (c != null && mounted) {
      setState(() {
        _folder = c;
        _report = null;
        _problem = null;
      });
    }
  }

  Future<void> _forget() async {
    await _f.forget();
    if (mounted) {
      setState(() {
        _folder = null;
        _report = null;
        _problem = null;
      });
    }
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _problem = null;
      _report = null;
    });
    try {
      final r = await widget.sync.run();
      if (mounted) setState(() => _report = r);
    } on KoFolderUnreadable {
      if (mounted) setState(() => _problem = 'app.koreader.folder_unreadable');
    } on ServerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_f.supported || !_loaded) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final folder = _folder;
    final r = _report;
    final opener = KoreaderScope.openerOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (opener != null && opener.supported) ...[
          const SizedBox(height: 24),
          Text(context.tr('app.reader.choose_title'), style: text.titleSmall),
          const SizedBox(height: 8),
          ValueListenableBuilder(
            valueListenable: opener.reader,
            builder: (context, which, _) => SegmentedButton<EbookReader>(
              key: const ValueKey('reader-choice'),
              showSelectedIcon: false,
              segments: [
                for (final r in EbookReader.values)
                  ButtonSegment(value: r, label: Text(r.name)),
              ],
              selected: {which},
              onSelectionChanged: (v) => opener.choose(v.single),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Text(context.tr('app.koreader.folder_title'), style: text.titleSmall),
        Text(
          context.tr('app.koreader.folder_note'),
          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        if (folder == null)
          Text(context.tr('app.koreader.folder_none'))
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Ti.folder),
            title: Text(
              folder.name.isEmpty
                  ? context.tr('app.koreader.folder_title')
                  : folder.name,
              key: const ValueKey('koreader-folder-name'),
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('koreader-folder-choose'),
              onPressed: _busy ? null : _choose,
              icon: const Icon(Ti.folderOpen, size: IconSizes.inline),
              label: Text(
                context.tr(
                  folder == null
                      ? 'app.koreader.folder_choose'
                      : 'app.koreader.folder_change',
                ),
              ),
            ),
            if (folder != null)
              TextButton(
                key: const ValueKey('koreader-folder-forget'),
                onPressed: _busy ? null : _forget,
                child: Text(context.tr('app.koreader.folder_forget')),
              ),
          ],
        ),
        if (folder != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              key: const ValueKey('koreader-folder-import'),
              onPressed: _busy ? null : _import,
              icon: const Icon(Ti.fileImport, size: IconSizes.inline),
              label: Text(context.tr('app.koreader.folder_import')),
            ),
          ),
        if (_busy) const LinearProgressIndicator(),
        if (_problem != null)
          Text(context.tr(_problem!), style: TextStyle(color: scheme.error)),
        if (r != null) ..._lines(context, r),
      ],
    );
  }

  List<Widget> _lines(BuildContext context, KoreaderImportReport r) {
    final lines = <String>[
      if (r.files == 0 && r.unreadable == 0)
        context.tr('app.koreader.folder_empty')
      else ...[
        trn('app.koreader.import_files', r.files),
        if (r.staged > 0) trn('app.koreader.import_staged', r.staged),
        if (r.alreadyImported > 0)
          context.tr('app.koreader.import_known', {'n': r.alreadyImported}),
        if (r.unreadable > 0)
          context.tr('app.koreader.import_unreadable', {'n': r.unreadable}),
        if (r.failed > 0)
          context.tr('app.koreader.import_failed', {'n': r.failed}),
        if (r.needsServer) context.tr('app.koreader.import_needs_server'),
        if (r.staged == 0 && !r.needsServer)
          context.tr('app.koreader.import_nothing'),
      ],
    ];
    return [const SizedBox(height: 8), for (final l in lines) Text(l)];
  }
}
