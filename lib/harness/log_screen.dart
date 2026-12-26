import 'package:flutter/material.dart';

import '../widgets/message_bar.dart';
import '../theme/danger.dart';

import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'app_log.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../screens/prefs_widgets.dart' show prefInset;
import '../text/human_date.dart';
import '../widgets/toggles.dart';

/// Shares text through Android's share sheet. A function so a test can stand in for it.
typedef ShareText = Future<void> Function(String text, String subject);

Future<void> shareThroughSheet(String text, String subject) async {
  await SharePlus.instance.share(ShareParams(text: text, subject: subject));
}

final _stamped = RegExp(r'^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2}:\d{2}) ');

/// The log as the screen reads it: each day said once, in [day]'s style, above its lines, and each line with its
/// clock time, as the server's log is (ADR-0139). Copy and Share keep the full stamps.
TextSpan _asRead(String text, TextStyle? day) {
  final spans = <TextSpan>[];
  final lines = StringBuffer();
  String? on;
  for (final line in text.trimRight().split('\n')) {
    final m = _stamped.firstMatch(line);
    if (m != null && m[1] != on) {
      if (on != null) lines.write('\n');
      if (lines.isNotEmpty) spans.add(TextSpan(text: lines.toString()));
      lines.clear();
      on = m[1];
      spans.add(
        TextSpan(text: '${humanDay(DateTime.parse(on!))}\n', style: day),
      );
    }
    lines.writeln(m == null ? line : '${m[2]} ${line.substring(m.end)}');
  }
  spans.add(TextSpan(text: lines.toString().trimRight()));
  return TextSpan(children: spans);
}

/// The app's log, readable on the phone. A reader who has a problem can look at what the app did, copy it,
/// or send it; nothing leaves the phone unless they press Share, and the log never holds a credential or
/// anything they wrote ([AppLog]).
class LogScreen extends StatefulWidget {
  const LogScreen({
    super.key,
    required this.log,
    this.share = shareThroughSheet,
  });

  final AppLog log;
  final ShareText share;

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  bool _history = false;

  String get _text => widget.log.text(includeHistory: _history);

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.tr('app.log.log_copied'))));
  }

  Future<void> _share() async {
    await widget.log.flush();
    await widget.share(_text, 'Tippani log');
  }

  Future<void> _clear() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.log.clear_the_log')),
        content: Text(context.tr('app.log.this_empties_the_log_on_this')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('common.selection.shelf.clear.label')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await widget.log.clear();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final text = _text;
    return Scaffold(
      appBar: ShellAppBar(
        // the name of the row that opens it
        title: Text(context.tr('app.settings.app_log')),
        actions: [
          IconButton(
            tooltip: context.tr('common.action.copy.label'),
            icon: const Icon(Ti.copy),
            onPressed: text.isEmpty ? null : _copy,
          ),
          IconButton(
            tooltip: context.tr('common.action.share.label'),
            icon: const Icon(Ti.share2),
            onPressed: text.isEmpty ? null : _share,
          ),
        ],
      ),
      body: AboveTheMessage(
        child: Column(
          // a short log starts at the margin too, rather than standing in the middle
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSwitchRow(
              title: Text(context.tr('app.log.include_earlier_runs')),
              value: _history,
              onChanged: (v) => setState(() => _history = v),
            ),
            const Divider(height: 1),
            Expanded(
              child: text.isEmpty
                  ? Center(child: Text(context.tr('app.log.the_log_is_empty')))
                  : SingleChildScrollView(
                      // the margin of the switch row above, on both sides
                      padding: const EdgeInsets.symmetric(
                        horizontal: prefInset,
                        vertical: 12,
                      ),
                      child: SelectableText.rich(
                        _asRead(text, Theme.of(context).textTheme.labelLarge),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
            ),
            // at the foot, in words, well away from Share
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Tooltip(
                    message: context.tr('common.selection.shelf.clear.label'),
                    child: TextButton.icon(
                      style: dangerTextStyle(context),
                      onPressed: _clear,
                      icon: const Icon(Ti.trash),
                      label: Text(context.tr('app.log.clear')),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
