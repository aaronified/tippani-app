import 'package:flutter/material.dart';

import '../api/cached_read.dart';
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../widgets/dialogs.dart';
import '../widgets/section_heading.dart';
import '../widgets/app_field.dart';

/// Reads something from the server and draws it: a bar while it loads, the server's own words and a Try again
/// when it cannot be read, and [builder] with the data and a way to read it again when it can.
class Loader<T> extends StatefulWidget {
  const Loader({
    super.key,
    required this.load,
    required this.builder,
    this.frame,
  });

  final Future<T> Function() load;

  /// What stands round the page, for a page whose top bar acts on what was read: [body] is the page or what is shown
  /// until then, and [data] is null until it has been read.
  final Widget Function(
    BuildContext context,
    Widget body,
    T? data,
    Future<void> Function() reload,
  )?
  frame;
  final Widget Function(
    BuildContext context,
    T data,
    Future<void> Function() reload,
  )
  builder;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? _data;
  bool _have = false;
  String? _problem;
  final _reads = CachedRead();

  @override
  void initState() {
    super.initState();
    _read();
  }

  /// The phone's copy at once, the server's answer in place of it when it lands (ADR-0032). [live] is the read the
  /// screen asks for after a change it made, which never answers from the phone.
  Future<void> _read({bool live = false}) => _reads.run<T>(
    load: widget.load,
    alive: () => mounted,
    haveCopy: _have,
    live: live,
    draw: (d) => setState(() {
      _data = d;
      _have = true;
      _problem = null;
    }),
    fail: (e) => setState(
      () => _problem = e is ServerException
          ? e.message
          : context.tr('app.admin.that_could_not_be_read'),
    ),
  );

  Future<void> _again() => _read(live: true);

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    return widget.frame?.call(context, body, _have ? _data : null, _again) ??
        body;
  }

  Widget _body(BuildContext context) {
    if (_have) {
      return Column(
        children: [
          Expanded(child: widget.builder(context, _data as T, _again)),
        ],
      );
    }
    if (_problem != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_problem!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () {
                  setState(() => _problem = null);
                  _read();
                },
                child: Text(context.tr('common.source.retry')),
              ),
            ],
          ),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}

/// A heading above a group of cards, as [PrefGroup] draws its own: one heading style on every settings page. For a list
/// whose cards are 16 in from the sides.
class AdminHeading extends StatelessWidget {
  const AdminHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 16, 16, 8),
    child: Text(text.toUpperCase(), style: headingStyle(context)),
  );
}

/// Says [text] in a bar at the bottom of the screen.
void say(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Runs [action] and tells the reader what the server said when it refuses. Returns whether it worked.
Future<bool> attempt(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } on ServerException catch (e) {
    if (context.mounted) say(context, e.message);
    return false;
  }
}

/// Asks "are you sure" with a [title] and [body]; true when the reader pressed [yes].
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  String? yes,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes ?? context.tr('vocab.yes.label')),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Asks for one line of text; null when cancelled.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String label = '',
  String initial = '',
  bool secret = false,
  String? yes,
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: secret
          ? PasswordField(
              controller: c,
              autofocus: true,
              label: label,
              onSubmitted: (v) => Navigator.pop(context, v),
            )
          : AppTextField(
              textCapitalization: TextCapitalization.none,
              controller: c,
              autofocus: true,
              label: label,
              onSubmitted: (v) => Navigator.pop(context, v),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, c.text),
          child: Text(yes ?? context.tr('app.admin.ok')),
        ),
      ],
    ),
  );
}
