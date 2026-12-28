import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account_service.dart';
import '../l10n/l10n.dart';
import '../theme/danger.dart';
import '../theme/tabler.dart';
import '../widgets/dialogs.dart';

/// The key a home-screen widget reads quotes with: made, replaced and removed here.
class WidgetKeyRow extends StatefulWidget {
  const WidgetKeyRow({super.key, required this.account});

  final AccountService account;

  @override
  State<WidgetKeyRow> createState() => _WidgetKeyRowState();
}

class _WidgetKeyRowState extends State<WidgetKeyRow> {
  String? _made; // the date it was made, or null
  bool _has = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final k = await widget.account.widgetKey();
    if (!mounted) return;
    setState(() {
      _has = k.ok && k.value != null;
      _made = k.value;
    });
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _remove() async {
    final done = context.tr('app.account.key_removed');
    if (!await confirmDialog(
          context,
          title: context.tr('app.account.remove_key'),
          body: context.tr('app.account.remove_key_body'),
          yes: context.tr('common.action.remove.label'),
          danger: true,
        ) ||
        !mounted) {
      return;
    }
    setState(() => _busy = true);
    final r = await widget.account.removeWidgetKey();
    if (!mounted) return;
    setState(() => _busy = false);
    _say(r.ok ? done : r.error!);
    if (r.ok) await _load();
  }

  Future<void> _makeKey() async {
    setState(() => _busy = true);
    final r = await widget.account.makeWidgetKey();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.ok) {
      _say(r.error!);
      return;
    }
    final key = r.value ?? '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('app.account.your_widget_key')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ctx.tr('app.account.this_is_shown_once_copy_it')),
            const SizedBox(height: 12),
            SelectableText(
              key,
              key: const ValueKey('widget-key'),
              style: const TextStyle(fontFamily: 'IBMPlexMono'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: key)),
            child: Text(ctx.tr('common.action.copy.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tr('common.action.done.label')),
          ),
        ],
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Ti.key),
    title: Text(context.tr('app.account.widget_key')),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('app.hub.widget_key_note')),
        const SizedBox(height: 8),
        // the buttons stand beside the words where both fit, and go under them where they would leave the words a
        // column one word wide (a small phone at large text)
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              _has
                  ? context.tr('app.account.made_when', {'when': _made ?? ''})
                  : context.tr('app.account.no_key_yet'),
            ),
            Wrap(
              spacing: 4,
              children: [
                OutlinedButton(
                  onPressed: _busy ? null : _makeKey,
                  child: Text(
                    _has
                        ? context.tr('app.account.replace')
                        : context.tr('account.widget.make.action'),
                  ),
                ),
                if (_has)
                  IconButton(
                    tooltip: context.tr('common.action.remove.label'),
                    icon: Icon(Ti.trash, color: dangerColor(context)),
                    onPressed: _busy ? null : _remove,
                  ),
              ],
            ),
          ],
        ),
      ],
    ),
  );
}
