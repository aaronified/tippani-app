import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../theme/material_surface.dart';

/// Settings > Server > Translation (ADR-0068): the admin's switch for the server's on-demand translation engine. Off
/// until switched on, and it cannot be switched on where no engine is installed.
class TranslateAdminScreen extends StatefulWidget {
  const TranslateAdminScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<TranslateAdminScreen> createState() => _TranslateAdminScreenState();
}

class _TranslateAdminScreenState extends State<TranslateAdminScreen> {
  bool _loading = true;
  bool _installed = false;
  bool _enabled = false;
  bool _failed = false;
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
        _failed = r is! Map;
        if (r is Map) {
          _installed = r['installed'] == true;
          _enabled = r['enabled'] == true;
        }
      });
    } on ApiException {
      if (mounted) setState(() => _failed = true);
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
    final revision = widget.controller.check?.capabilities?.apiRevision ?? 0;
    final tooOld = revision < translateAdminRevision;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.translate_admin.title'))),
      body: UnderTheBar(
        builder: (context) => ListView(
          padding: PageHead.under(context, const EdgeInsets.all(16)),
          children: [
            if (_loading)
              const LinearProgressIndicator()
            else if (tooOld)
              Text(context.tr('app.translate_admin.too_old'))
            else if (_failed)
              Text(context.tr('app.translate_admin.failed'))
            else ...[
              SwitchListTile(
                key: const ValueKey('translate-switch'),
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('app.translate_admin.switch')),
                value: _enabled,
                onChanged: _installed && !_saving ? _set : null,
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  _installed
                      ? 'app.translate_admin.explain'
                      : 'app.translate_admin.not_installed',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The first server revision with the translation routes.
const int translateAdminRevision = 19;
