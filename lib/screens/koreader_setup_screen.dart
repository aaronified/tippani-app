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
import '../theme/app_theme.dart' show flushTextButton;
import 'connect_screen.dart' show serverNeedsWords;
import 'prefs_widgets.dart';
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
  /// The cards bring their own margin at the sides.
  static const _pagePadding = EdgeInsets.only(bottom: 16);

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
                padding: PageHead.under(context, _pagePadding),
                children: [
                  const ReaderChoice(),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 8,
                    ),
                    child: Text(
                      serverNeedsWords(
                        ServerFeature.koreader,
                        widget.capabilities,
                      ),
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
                  padding: PageHead.under(context, _pagePadding),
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
    final quiet = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return [
      const ReaderChoice(),
      PrefGroup(
        title: context.tr('app.koreader.setup_card'),
        children: [
          Padding(
            padding: const EdgeInsets.all(prefInset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Text(context.tr('app.koreader.intro')),
                _Numbered(1, inset: 10, [
                  FilledButton.icon(
                    key: const ValueKey('koreader-make-code'),
                    onPressed: _minting ? null : _mint,
                    icon: const Icon(Ti.key, size: IconSizes.inline),
                    label: Text(context.tr('app.koreader.make_code')),
                  ),
                  if (_code.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(context.tr('app.koreader.code_label'), style: quiet),
                    SelectableText(
                      _code,
                      key: const ValueKey('koreader-code'),
                      style: text.headlineMedium?.copyWith(letterSpacing: 4),
                    ),
                    Text(
                      context.tr('app.koreader.code_expires', {
                        'when':
                            humanStamp(_expires, withTime: true) ?? _expires,
                      }),
                      style: quiet,
                    ),
                  ],
                  if (_problem != null)
                    Text(_problem!, style: TextStyle(color: scheme.error)),
                ]),
                _Numbered(2, [
                  Text(context.tr('app.koreader.menu_label')),
                  Text(
                    context.tr('app.koreader.menu_path'),
                    style: text.titleMedium,
                  ),
                ]),
                _Numbered(3, [
                  Text(context.tr('app.koreader.then_enter')),
                  const SizedBox(height: 4),
                  Text(context.tr('app.koreader.address_label'), style: quiet),
                  SelectableText(s.serverAddress, style: text.titleMedium),
                ]),
              ],
            ),
          ),
        ],
      ),
      PrefGroup(
        title: context.tr('app.koreader.steps_title'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: prefInset,
              vertical: 12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (label, done) in [
                  ('app.koreader.step_paired', s.steps.paired),
                  ('app.koreader.step_connected', s.steps.connected),
                  ('app.koreader.step_progress', s.steps.progressSent),
                  ('app.koreader.step_notes', s.steps.notesSent),
                ])
                  _Step(label: context.tr(label), done: done),
                TextButton.icon(
                  key: const ValueKey('koreader-refresh'),
                  style: flushTextButton,
                  onPressed: _load,
                  icon: const Icon(Ti.refresh, size: IconSizes.inline),
                  label: Text(context.tr('app.koreader.refresh')),
                ),
              ],
            ),
          ),
        ],
      ),
      PrefGroup(
        title: context.tr('app.koreader.devices_title'),
        children: [
          if (s.devices.isEmpty)
            Padding(
              padding: const EdgeInsets.all(prefInset),
              child: Text(context.tr('app.koreader.no_devices')),
            ),
          for (final d in s.devices)
            ListTile(
              leading: const Icon(Ti.deviceMobile),
              title: Text(d.name),
              subtitle: Text(
                [
                  switch (humanStamp(d.lastSeenAt, withTime: true)) {
                    null => context.tr('app.koreader.never_seen'),
                    final seen => context.tr('app.koreader.seen', {
                      'when': seen,
                    }),
                  },
                  trn('app.koreader.shelf_n', d.shelfCount),
                ].join(' · '),
              ),
            ),
        ],
      ),
      if (widget.sync != null) KoreaderFolderSection(sync: widget.sync!),
      // the other product last, in a card of its own
      if (widget.service.kosyncAvailable)
        ReadestAccessSection(service: widget.service),
    ];
  }
}

/// One numbered step of the pairing: the number at the side, what to do beside it.
class _Numbered extends StatelessWidget {
  const _Numbered(this.number, this.children, {this.inset = 0});

  /// How far down the number stands, to sit level with a button that starts the step.
  final double inset;
  final int number;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: EdgeInsets.only(top: inset),
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$number',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// One thing the server waits to hear: a tick and "Done" once it has, a clock and "Not yet" before, so a list of them
/// does not read as done. An empty ring read as a radio button, a choice to press, which a step the reader cannot
/// choose is not (F-063).
class _Step extends StatelessWidget {
  const _Step({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final colour = done ? scheme.primary : scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            done ? Ti.circleCheck : Ti.clock,
            size: IconSizes.inline,
            color: colour,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Text(
            context.tr(
              done ? 'common.action.done.label' : 'app.koreader.not_yet',
            ),
            style: text.bodySmall?.copyWith(color: colour),
          ),
        ],
      ),
    );
  }
}
