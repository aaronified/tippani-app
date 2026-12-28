import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import 'settings/settings_rows.dart';
import '../api/server_standing.dart';
import 'connect_screen.dart' show serverNeedsWords;
import '../widgets/problem_note.dart';
import '../widgets/toggles.dart';

/// Settings > Server admin > Offer translation (ADR-0068): the admin's switch for the server's on-demand translation
/// engine. Off until switched on, and it cannot be switched on where no engine is installed.
class TranslateSwitch extends StatefulWidget {
  const TranslateSwitch({super.key, required this.controller});

  final AppController controller;

  @override
  State<TranslateSwitch> createState() => _TranslateSwitchState();
}

class _TranslateSwitchState extends State<TranslateSwitch> {
  bool _loading = true;
  bool _installed = false;
  bool _enabled = false;
  ApiException? _failed;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _read(Future<Object?> Function(ApiClient c) ask) async {
    try {
      final r = await widget.controller.withClient(ask);
      if (!mounted) return;
      setState(() {
        _failed = r is Map
            ? null
            : const ApiException(ApiFailure.badResponse, '');
        if (r is Map) {
          _installed = r['installed'] == true;
          _enabled = r['enabled'] == true;
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _failed = e);
    }
  }

  Future<void> _load() async {
    await _read((c) => c.getJsonLive('/admin/translate'));
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _set(bool on) async {
    setState(() => _saving = true);
    await _read((c) => c.putJson('/admin/translate', {'enabled': on}));
    // the capabilities carry `translate` only while it is on, and the quote popup reads them
    await widget.controller.refresh();
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final capabilities = widget.controller.check?.capabilities;
    final tooOld = !ServerFeature.translation.on(capabilities);
    final title = Text(context.tr('app.translate_admin.switch'));
    if (!_loading && !tooOld && _failed != null) {
      return ListTile(
        leading: const Icon(Ti.language),
        title: title,
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('app.translate_admin.failed')),
            const SizedBox(height: 4),
            ProblemNote(
              message: causeWords(context, _failed!),
              detail: _failed!.detail,
              onRetry: _load,
            ),
          ],
        ),
      );
    }
    if (tooOld) {
      return ListTile(
        enabled: false,
        leading: const Icon(Ti.language),
        title: title,
        subtitle: Text(
          serverNeedsWords(ServerFeature.translation, capabilities),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSwitchRow(
          controlKey: const ValueKey('translate-switch'),
          secondary: const Icon(Ti.language),
          title: title,
          subtitle: Text(context.tr('app.hub.translation_note')),
          value: _enabled,
          onChanged: _installed && !_loading && !_saving ? _set : null,
        ),
        if (!_loading)
          SettingsNote(
            context.tr(
              _installed
                  ? 'app.translate_admin.explain'
                  : 'app.translate_admin.not_installed',
            ),
          ),
      ],
    );
  }
}
