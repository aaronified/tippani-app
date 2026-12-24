import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/koreader_gateway.dart';
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../tools/koreader_service.dart';
import 'prefs_widgets.dart';

/// "Readest" on the KOReader setup screen: makes the address, name and password Readest's KOReader sync asks for, so the
/// place a book is at is the same in Readest and in KOReader (ADR-0103). The password is made on a press, shown here, and
/// gone when the screen is: the server keeps only a hash of it.
class ReadestAccessSection extends StatefulWidget {
  const ReadestAccessSection({super.key, required this.service});

  final KoreaderService service;

  @override
  State<ReadestAccessSection> createState() => _ReadestAccessSectionState();
}

class _ReadestAccessSectionState extends State<ReadestAccessSection> {
  ReadestAccess? _access;
  bool _busy = false;
  String? _problem;

  Future<void> _make() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final a = await widget.service.readestAccess();
      if (mounted) setState(() => _access = a);
    } on ServerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } on FormatException {
      if (mounted) setState(() => _problem = context.tr('app.readest.failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final a = _access;
    return PrefGroup(
      title: context.tr('app.readest.title'),
      children: [
        Padding(
          padding: const EdgeInsets.all(prefInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('app.readest.note'),
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              // tonal: the screen's one filled button is the pairing code
              FilledButton.tonalIcon(
                key: const ValueKey('readest-make'),
                onPressed: _busy ? null : _make,
                icon: const Icon(Ti.key, size: IconSizes.inline),
                label: Text(context.tr('app.readest.make')),
              ),
              if (_problem != null)
                Text(_problem!, style: TextStyle(color: scheme.error)),
              if (a != null) ...[
                const SizedBox(height: 8),
                _Field('app.readest.address', a.address, 'readest-address'),
                _Field('app.readest.username', a.username, 'readest-username'),
                _Field('app.readest.password', a.password, 'readest-password'),
                Text(
                  context.tr('app.readest.shown_once'),
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, this.name);

  final String label, value, name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(
        context.tr(label),
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: scheme.onSurfaceVariant),
      ),
      subtitle: SelectableText(value, key: ValueKey(name)),
      trailing: IconButton(
        tooltip: context.tr('app.readest.copy'),
        icon: const Icon(Ti.copy, size: IconSizes.inline),
        onPressed: () => Clipboard.setData(ClipboardData(text: value)),
      ),
    );
  }
}
