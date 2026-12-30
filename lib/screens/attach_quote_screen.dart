/// "Attach to a work" (ADR-0165): the standalone quote, every work to choose from, and the tick and cross at the
/// foot. It says afterwards which work the quote went to, with a way to open it.
library;

import 'package:flutter/material.dart';

import '../anthologies/anthologies.dart';
import '../api/api_client.dart';
import '../detail/inline_edit.dart';
import '../harness/harness.dart' show BackupPicker;
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../sync/quote_attach.dart';
import '../text/text_direction.dart';
import '../theme/material_surface.dart';
import '../widgets/message_bar.dart';
import '../widgets/outcome.dart';
import '../widgets/work_picker.dart';
import 'work_screen.dart' show showWorkSheet;

/// Opens the panel over [quote] and says what came of the tick. True when the quote was moved. [before] runs after
/// the tick and before the move (a form saves what was typed); false from it leaves the panel open.
Future<bool> attachQuote(
  BuildContext context, {
  required QuoteAttach attach,
  required LibraryStore store,
  required Quote quote,
  required BackupPicker picker,
  AnthologyService? anthologies,
  Future<bool> Function()? before,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  // the screen that asked may be gone when the reader presses Open, so the work opens from the navigator's own
  // context, which outlives it
  final navigator = Navigator.of(context, rootNavigator: true);
  final outcome = await navigator.push<AttachOutcome>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => AttachQuoteScreen(
        attach: attach,
        store: store,
        quote: quote,
        before: before,
      ),
    ),
  );
  sayAttached(
    messenger,
    navigator,
    outcome,
    store: store,
    picker: picker,
    anthologies: anthologies,
  );
  return outcome is Attached;
}

/// Says what came of a move: the work the quote went to, or that it has the words already, with a way to open it
/// (where there is a [picker] to open it with).
void sayAttached(
  ScaffoldMessengerState messenger,
  NavigatorState navigator,
  AttachOutcome? outcome, {
  required LibraryStore store,
  BackupPicker? picker,
  AnthologyService? anthologies,
}) {
  final (String token, Work work)? said = switch (outcome) {
    Attached(:final work) => ('quote.attach.done', work),
    AlreadyOnWork(:final work) => ('quote.attach.duplicate', work),
    AttachGone() || null => null,
  };
  if (said == null) return;
  sayOutcome(
    messenger,
    tx(said.$1, {'title': said.$2.title}),
    action: picker == null
        ? null
        : SnackBarAction(
            label: tx('quote.attach.open'),
            onPressed: () {
              if (!navigator.mounted) return;
              showWorkSheet<void>(
                navigator.context,
                store: store,
                workId: said.$2.id,
                picker: picker,
                anthologies: anthologies,
              );
            },
          ),
  );
}

class AttachQuoteScreen extends StatefulWidget {
  const AttachQuoteScreen({
    super.key,
    required this.attach,
    required this.store,
    required this.quote,
    this.before,
  });

  final QuoteAttach attach;
  final LibraryStore store;
  final Quote quote;
  final Future<bool> Function()? before;

  @override
  State<AttachQuoteScreen> createState() => _AttachQuoteScreenState();
}

class _AttachQuoteScreenState extends State<AttachQuoteScreen> {
  List<Work>? _works;
  int? _chosen;
  bool _moving = false;

  @override
  void initState() {
    super.initState();
    widget.store.works().then((all) {
      if (mounted) setState(() => _works = all);
    });
  }

  Future<void> _confirm() async {
    final work = _works?.where((w) => w.id == _chosen).firstOrNull;
    if (work == null || _moving) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _moving = true);
    try {
      if (widget.before != null && !await widget.before!()) {
        if (mounted) setState(() => _moving = false);
        return;
      }
      final outcome = await widget.attach.attach(widget.quote, work);
      if (mounted) Navigator.of(context).pop(outcome);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _moving = false);
      sayOutcome(messenger, serverWords(e.detail));
    }
  }

  @override
  Widget build(BuildContext context) {
    final works = _works;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('quote.attach.title'))),
      body: works == null
          ? const Center(child: CircularProgressIndicator())
          // the tick and the cross stand above a message, such as why the server would not
          : AboveTheMessage(
              child: Column(
                children: [
                  if (_moving) const LinearProgressIndicator(),
                  Expanded(
                    child: WorkPicker(
                      works: works,
                      chosen: _chosen,
                      onChosen: (id) => setState(() => _chosen = id),
                      header: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: LibraryText(
                            widget.quote.text,
                            language: widget.quote.language,
                            quoted: true,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _foot(context),
                ],
              ),
            ),
    );
  }

  Widget _foot(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('quote.attach.note'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              EditKeys(
                label: context.tr('quote.attach.title'),
                saveTip: context.tr(
                  _chosen == null
                      ? 'quote.attach.blocked'
                      : 'quote.attach.save',
                ),
                discardTip: context.tr('common.action.cancel.label'),
                armed: _chosen != null,
                count: 1,
                onSave: _confirm,
                onDiscard: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
