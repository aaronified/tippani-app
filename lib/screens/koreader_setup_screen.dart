import 'package:flutter/material.dart';

import '../api/koreader_gateway.dart';
import '../api/server_call.dart';
import '../koreader/koreader_folder_sync.dart';
import '../l10n/l10n.dart';
import 'koreader_folder_section.dart';
import 'reader_choice.dart';
import 'readest_access_section.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../text/human_date.dart';
import '../theme/tabler.dart';
import '../tools/koreader_service.dart';
import '../api/server_standing.dart';
import '../api/capabilities.dart';
import 'connect_screen.dart' show serverNeedsWords;
import '../widgets/problem_note.dart';

/// Settings > Servers and sync > KOReader: walks a reader through pairing a KOReader e-reader to the server (ADR-0098).
///
/// The server mints a pairing code; the plugin on the e-reader claims it; the screen ticks the steps as the server hears
/// them. Nothing here waits on a clock (the app wakes on no timer): the reader asks again with "Check again" or by pulling
/// the page down, and a code is made only when the button is pressed.
class KoreaderSetupScreen extends StatefulWidget {
  const KoreaderSetupScreen({
    super.key,
    required this.service,
    this.sync,
    this.capabilities,
  });

  /// What the server said it can do, to name the release to update to when it cannot set KOReader up.
  final Capabilities? capabilities;

  final KoreaderService service;

  /// The local folder the plugin writes into, and reading it; null where the app has none (ADR-0099).
  final KoreaderFolderSync? sync;

  @override
  State<KoreaderSetupScreen> createState() => _KoreaderSetupScreenState();
}

class _KoreaderSetupScreenState extends State<KoreaderSetupScreen> {
  KoreaderSetup? _setup;

  /// The code made on this screen, kept while the page stays open: a read of the setup never carries one.
  String _code = '';
  String _expires = '';
  bool _loading = true;
  bool _minting = false;
  String? _problem;

  /// Why the first read failed; the page is then the failure, and nothing else.
  ServerException? _unread;

  @override
  void initState() {
    super.initState();
    if (widget.service.setupAvailable) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    try {
      final s = await widget.service.setup();
      if (mounted) {
        setState(() {
          _setup = s;
          _problem = null;
          _unread = null;
          _loading = false;
        });
      }
    } on ServerException catch (e) {
      if (mounted) {
        setState(() {
          _unread = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _mint() async {
    setState(() => _minting = true);
    try {
      final s = await widget.service.mintCode();
      if (mounted) {
        setState(() {
          _setup = s;
          _code = s.code;
          _expires = s.expiresAt;
          _problem = null;
        });
      }
    } on ServerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _minting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.koreader.setup_title'))),
      body: UnderTheBar(
        builder: (context) => !widget.service.setupAvailable
            ? ListView(
                padding: PageHead.under(context, const EdgeInsets.all(16)),
                children: [
                  const ReaderChoice(),
                  Text(
                    serverNeedsWords(
                      ServerFeature.koreader,
                      widget.capabilities,
                    ),
                  ),
                  if (widget.sync != null)
                    KoreaderFolderSection(sync: widget.sync!),
                ],
              )
            : !_loading && _setup == null && _unread != null
            ? ProblemState(
                title: context.tr('app.koreader.cannot_read'),
                cause: causeWords(context, _unread!),
                detail: _unread!.detail,
                onRetry: _load,
              )
            : RefreshIndicator(
                edgeOffset: PageHead.bar(context),
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: PageHead.under(context, const EdgeInsets.all(16)),
                  children: _body(context),
                ),
              ),
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = _setup;
    if (_loading || s == null) return const [LinearProgressIndicator()];
    final text = Theme.of(context).textTheme;
    return [
      const ReaderChoice(),
      Text(context.tr('app.koreader.intro')),
      const SizedBox(height: 16),
      Text(
        context.tr('app.koreader.address_label'),
        style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
      ),
      SelectableText(s.serverAddress, style: text.titleMedium),
      Text(
        context.tr('app.koreader.address_note'),
        style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      ),
      const SizedBox(height: 16),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.icon(
          key: const ValueKey('koreader-make-code'),
          onPressed: _minting ? null : _mint,
          icon: const Icon(Ti.key, size: IconSizes.inline),
          label: Text(context.tr('app.koreader.make_code')),
        ),
      ),
      if (_code.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(
          context.tr('app.koreader.code_label'),
          style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
        ),
        SelectableText(
          _code,
          key: const ValueKey('koreader-code'),
          style: text.headlineMedium?.copyWith(letterSpacing: 4),
        ),
        Text(
          context.tr('app.koreader.code_expires', {
            'when': humanStamp(_expires, withTime: true) ?? _expires,
          }),
          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
      if (_problem != null) ...[
        const SizedBox(height: 8),
        Text(_problem!, style: TextStyle(color: scheme.error)),
      ],
      const SizedBox(height: 16),
      Text(
        context.tr('app.koreader.menu_label'),
        style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
      ),
      Text(context.tr('app.koreader.menu_path'), style: text.titleMedium),
      Text(context.tr('app.koreader.then_enter')),
      const SizedBox(height: 16),
      Text(context.tr('app.koreader.steps_title'), style: text.titleSmall),
      for (final (label, done) in [
        ('app.koreader.step_paired', s.steps.paired),
        ('app.koreader.step_connected', s.steps.connected),
        ('app.koreader.step_progress', s.steps.progressSent),
        ('app.koreader.step_notes', s.steps.notesSent),
      ])
        _Step(label: context.tr(label), done: done),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('koreader-refresh'),
          onPressed: _load,
          icon: const Icon(Ti.refresh, size: IconSizes.inline),
          label: Text(context.tr('app.koreader.refresh')),
        ),
      ),
      const SizedBox(height: 16),
      Text(context.tr('app.koreader.devices_title'), style: text.titleSmall),
      if (s.devices.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(context.tr('app.koreader.no_devices')),
        ),
      for (final d in s.devices)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Ti.deviceMobile),
          title: Text(d.name),
          subtitle: Text(
            [
              switch (humanStamp(d.lastSeenAt, withTime: true)) {
                null => context.tr('app.koreader.never_seen'),
                final seen => context.tr('app.koreader.seen', {'when': seen}),
              },
              trn('app.koreader.shelf_n', d.shelfCount),
            ].join(' · '),
          ),
        ),
      if (widget.service.kosyncAvailable)
        ReadestAccessSection(service: widget.service),
      if (widget.sync != null) KoreaderFolderSection(sync: widget.sync!),
    ];
  }
}

/// One step of the setup: ticked once the server has heard it, a clock before. An empty ring read as a radio button,
/// a choice to press, which a step the reader cannot choose is not (F-063).
class _Step extends StatelessWidget {
  const _Step({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            done ? Ti.circleCheck : Ti.clock,
            size: IconSizes.inline,
            color: done ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
        ],
      ),
    );
  }
}
