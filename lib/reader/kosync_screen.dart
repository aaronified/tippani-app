import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../l10n/l10n.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import 'kosync.dart';

/// Sets up KOReader sync: the server, the user name and the password. Save asks the server whether it knows them before keeping
/// them, so a mistyped address or password is said here and not discovered as a place that never arrives. Pops true when saved or
/// removed.
class KoSyncScreen extends StatefulWidget {
  const KoSyncScreen({super.key, this.settings, this.client});

  final KoSyncSettings? settings;
  final http.Client? client;

  @override
  State<KoSyncScreen> createState() => _KoSyncScreenState();
}

class _KoSyncScreenState extends State<KoSyncScreen> {
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  KoSyncAccount? _saved;
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  KoSyncSettings? get _settings => widget.settings ?? KoSyncSettings.instance;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final a = await _settings?.load();
    if (!mounted) return;
    setState(() {
      _saved = a;
      _url.text = a?.url ?? '';
      _user.text = a?.username ?? '';
      _pass.text = a?.password ?? '';
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final url = _url.text.trim();
    final user = _user.text.trim();
    if (url.isEmpty || user.isEmpty || _pass.text.isEmpty) {
      setState(() => _error = context.tr('app.kosync.need_all'));
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      setState(() => _error = context.tr('app.kosync.url_bad'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final account = KoSyncAccount(
      url: url,
      username: user,
      password: _pass.text,
      deviceId: _saved?.deviceId ?? KoSyncSettings.newDeviceId(),
    );
    final bool ok;
    try {
      ok = await KoSyncClient(account, client: widget.client).authorize();
    } on Object {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = context.tr('app.kosync.unreachable');
        });
      }
      return;
    }
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = context.tr('app.kosync.refused');
      });
      return;
    }
    await _settings?.save(account);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _remove() async {
    await _settings?.clear();
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ShellAppBar(
      title: Text(context.tr('app.kosync.title')),
      actions: [
        TextButton(
          key: const ValueKey('kosync-save'),
          onPressed: _busy || !_loaded ? null : _save,
          child: Text(context.tr('common.action.save.label')),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(context.tr('app.kosync.explain')),
        const SizedBox(height: 16),
        if (_error != null) ...[
          Text(
            _error!,
            key: const ValueKey('kosync-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          key: const ValueKey('kosync-url'),
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: InputDecoration(
            labelText: context.tr('app.kosync.url'),
            hintText: context.tr('app.kosync.url_hint'),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('kosync-user'),
          controller: _user,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: InputDecoration(labelText: context.tr('app.kosync.user')),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('kosync-pass'),
          controller: _pass,
          obscureText: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: InputDecoration(labelText: context.tr('app.kosync.pass')),
        ),
        if (_saved != null) ...[
          const SizedBox(height: 24),
          OutlinedButton(
            key: const ValueKey('kosync-remove'),
            onPressed: _busy ? null : _remove,
            child: Text(context.tr('app.kosync.remove')),
          ),
        ],
      ],
    ),
  );
}

/// The row that says whether KOReader sync is set up and opens its screen: in the reader's settings, and anywhere else the
/// reader may want to find it.
class KoSyncRow extends StatefulWidget {
  const KoSyncRow({super.key, this.settings});

  final KoSyncSettings? settings;

  @override
  State<KoSyncRow> createState() => _KoSyncRowState();
}

class _KoSyncRowState extends State<KoSyncRow> {
  late Future<KoSyncAccount?> _account;

  KoSyncSettings? get _settings => widget.settings ?? KoSyncSettings.instance;

  @override
  void initState() {
    super.initState();
    _account = _load();
  }

  Future<KoSyncAccount?> _load() async => _settings?.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<KoSyncAccount?>(
    future: _account,
    builder: (context, snap) => ListTile(
      key: const ValueKey('kosync-row'),
      leading: const Icon(Ti.refresh),
      title: Text(context.tr('app.kosync.title')),
      subtitle: Text(
        snap.data == null
            ? context.tr('app.kosync.off')
            : context.tr('app.kosync.on', {
                'user': snap.data!.username,
                'server': Uri.tryParse(snap.data!.url)?.host ?? '',
              }),
      ),
      onTap: () async {
        await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => KoSyncScreen(settings: widget.settings),
          ),
        );
        if (mounted) setState(() => _account = _load());
      },
    ),
  );
}
