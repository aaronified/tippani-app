import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/capabilities.dart';
import '../api/grimmory_gateway.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../theme/material_surface.dart';
import 'background_queue.dart';

/// Runs one call on the Tippani server's Grimmory routes. The screen asks through this so a test can answer without a
/// network.
typedef GrimmoryGatewayCall = Future<T> Function<T>(
  Future<T> Function(GrimmoryGatewayApi api) run,
);

/// The call the app makes: the paired phone's own client. A refused device token unpairs the phone, as everywhere.
GrimmoryGatewayCall grimmoryGatewayCallFor(AppController controller) =>
    <T>(Future<T> Function(GrimmoryGatewayApi api) run) async {
      if (!controller.paired) {
        throw const ApiException(ApiFailure.unauthorised, 'not paired');
      }
      final r = await controller.withClient((c) => run(GrimmoryGatewayApi(c)));
      return r as T;
    };

/// Opens Settings > Server > Grimmory, the screen that connects the server's own Grimmory (ADR-0076).
Future<void> openGrimmorySettings(
  BuildContext context,
  AppController controller,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => GrimmoryGatewayScreen(
      call: grimmoryGatewayCallFor(controller),
      capabilities: controller.check?.capabilities,
    ),
  ),
);

/// Settings > Server > Grimmory: sets up the reader's Grimmory on the Tippani server (ADR-0076). The password goes to the
/// server once and is not kept here; every message stays on the screen; nothing here is greyed out while a request runs
/// (ADR-0041). Beside the Audiobookshelf screen's connection and libraries it has the two ratings settings: how many
/// stars Grimmory counts to, and the switch that lets the server send to Grimmory.
class GrimmoryGatewayScreen extends StatefulWidget {
  const GrimmoryGatewayScreen({
    super.key,
    required this.call,
    required this.capabilities,
    this.now,
  });

  final GrimmoryGatewayCall call;

  /// What the server said it can do; the screen needs the `grimmory-sync` feature.
  final Capabilities? capabilities;

  final DateTime Function()? now;

  @override
  State<GrimmoryGatewayScreen> createState() => _GrimmoryGatewayScreenState();
}

class _GrimmoryGatewayScreenState extends State<GrimmoryGatewayScreen> {
  final _address = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  late final BackgroundQueue _queue;

  GrimmoryConnection? _status;
  List<GrimmoryLibraryChoice> _libraries = const [];
  Set<String> _chosen = {};
  bool _loading = true;
  bool _connecting = false;
  bool _disconnecting = false;

  /// The server's words when the connection could not be read.
  String? _loadProblem;

  /// Under the password: why the server turned the sign-in down.
  String? _formProblem;

  /// One line under the buttons that stays until the next action: "Sync started", or why an action failed.
  String? _message;
  bool _messageIsProblem = false;

  bool get _supported => serverHasGrimmory(widget.capabilities);

  @override
  void initState() {
    super.initState();
    _queue = BackgroundQueue(resync: _refresh);
    if (_supported) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _queue.dispose();
    _address.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  String _words(Object e) {
    if (e is ApiException && e.detail.trim().isNotEmpty) return e.detail.trim();
    return context.tr('app.grimmory_gateway.refused');
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadProblem = null;
    });
    try {
      final s = await widget.call((a) => a.status());
      if (!mounted) return;
      _fillForm(s);
      setState(() => _status = s);
      await _readLibraries(s);
      if (!mounted) return;
      setState(() => _loading = false);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadProblem = e is ApiException && e.detail.trim().isNotEmpty
            ? e.detail.trim()
            : context.tr('app.grimmory_gateway.cannot_read');
      });
    }
  }

  /// Fills the address and username from the server's note of the connection.
  void _fillForm(GrimmoryConnection s) {
    if (s.connected && !s.needsLogin) return;
    if (_address.text.isEmpty && s.address.isNotEmpty) {
      _address.text = s.address;
    }
    if (_user.text.isEmpty && s.username.isNotEmpty) _user.text = s.username;
  }

  Future<void> _readLibraries(GrimmoryConnection s) async {
    if (!s.connected || s.needsLogin || s.offline) return;
    try {
      final libs = await widget.call((a) => a.libraries());
      if (!mounted) return;
      setState(() {
        _libraries = libs;
        _chosen = {
          for (final l in libs)
            if (l.chosen) l.id,
        };
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _flag(_words(e)));
    }
  }

  void _flag(String words) {
    _message = words;
    _messageIsProblem = true;
  }

  /// The quiet read after a change: the screen stays as it is until the answer lands.
  Future<void> _refresh() async {
    try {
      final s = await widget.call((a) => a.status());
      if (!mounted) return;
      setState(() => _status = s);
      await _readLibraries(s);
    } on Object {
      // keep what is shown; the next action or a reopen reads it again
    }
  }

  Future<void> _connect() async {
    if (_connecting) return;
    _connecting = true;
    final address = _address.text.trim();
    final user = _user.text.trim();
    final password = _password.text;
    setState(() {
      _formProblem = null;
      _message = null;
    });
    try {
      final s = await widget.call(
        (a) => a.connect(address: address, username: user, password: password),
      );
      if (!mounted) return;
      _password.clear();
      setState(() => _status = s);
      await _readLibraries(s);
    } on Object catch (e) {
      if (!mounted) return;
      _password.clear();
      setState(() => _formProblem = _words(e));
    } finally {
      _connecting = false;
    }
  }

  Future<void> _disconnect() async {
    if (_disconnecting) return;
    _disconnecting = true;
    final was = _status;
    setState(() => _message = null);
    try {
      await widget.call((a) => a.disconnect());
      if (!mounted) return;
      if (was != null) {
        _address.text = was.address;
        _user.text = was.username;
      }
      setState(() {
        _status = GrimmoryConnection.fromJson({'connected': false});
        _libraries = const [];
        _chosen = {};
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _flag(_words(e)));
    } finally {
      _disconnecting = false;
    }
  }

  void _toggle(GrimmoryLibraryChoice l, bool on) {
    setState(() {
      on ? _chosen.add(l.id) : _chosen.remove(l.id);
      _message = null;
    });
    _queue.add(() async {
      final ids = [
        for (final x in _libraries)
          if (_chosen.contains(x.id)) x.id,
      ];
      try {
        await widget.call((a) => a.chooseLibraries(ids));
      } on Object catch (e) {
        if (mounted) setState(() => _flag(_words(e)));
      }
    });
  }

  void _syncNow() {
    setState(() => _message = null);
    _queue.add(() async {
      try {
        await widget.call((a) => a.syncNow());
        if (!mounted) return;
        setState(() {
          _message = context.tr('app.grimmory_gateway.sync_started');
          _messageIsProblem = false;
        });
      } on Object catch (e) {
        if (mounted) setState(() => _flag(_words(e)));
      }
    });
  }

  /// A ratings setting changes on the screen at once and goes to the server in the background; the server's own words
  /// for it replace the local ones when its answer lands, and a refusal stays on the screen in the server's words.
  void _save({int? scale, bool? push}) {
    final was = _status;
    if (was == null) return;
    setState(() {
      _status = was.withSettings(ratingScale: scale, push: push);
      _message = null;
    });
    _queue.add(() async {
      try {
        final s = await widget.call(
          (a) => a.saveSettings(ratingScale: scale, push: push),
        );
        if (mounted) setState(() => _status = s);
      } on Object catch (e) {
        if (mounted) setState(() => _flag(_words(e)));
      }
    });
  }

  String _when(String iso) {
    final at = DateTime.tryParse(iso);
    if (at == null) return iso;
    final d = (widget.now ?? DateTime.now)().difference(at);
    if (d.inMinutes < 1) return context.tr('app.grimmory_gateway.just_now');
    if (d.inHours < 1) {
      return context.tr('app.grimmory_gateway.minutes_ago', {'n': d.inMinutes});
    }
    if (d.inDays < 1) {
      return context.tr('app.grimmory_gateway.hours_ago', {'n': d.inHours});
    }
    return context.tr('app.grimmory_gateway.days_ago', {'n': d.inDays});
  }

  String _host(String address) {
    final h = Uri.tryParse(address)?.host ?? '';
    return h.isEmpty ? address : h;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ShellAppBar(
        title: Text(context.tr('app.grimmory_gateway.title')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [if (!_supported) ..._tooOld(context) else ..._body(context)],
      ),
    );
  }

  List<Widget> _tooOld(BuildContext context) => [
    Text(context.tr('app.grimmory_gateway.too_old')),
  ];

  List<Widget> _body(BuildContext context) {
    final s = _status;
    if (_loading) return const [LinearProgressIndicator()];
    if (_loadProblem != null || s == null) {
      return [
        Text(
          _loadProblem ?? context.tr('app.grimmory_gateway.cannot_read'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _load,
            child: Text(context.tr('app.grimmory_gateway.try_again')),
          ),
        ),
      ];
    }
    return [
      if (s.offline) ...[
        Text(context.tr('app.grimmory_gateway.offline')),
        const SizedBox(height: 16),
      ],
      if (s.connected && !s.needsLogin)
        ..._connected(context, s)
      else if (!(s.offline && !s.connected))
        ..._form(context, s),
    ];
  }

  List<Widget> _form(BuildContext context, GrimmoryConnection s) {
    final scheme = Theme.of(context).colorScheme;
    return [
      Text(
        s.needsLogin
            ? context.tr('app.grimmory_gateway.needs_login')
            : context.tr('app.grimmory_gateway.intro'),
        style: s.needsLogin ? TextStyle(color: scheme.error) : null,
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _address,
        keyboardType: TextInputType.url,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: context.tr('app.grimmory_gateway.address'),
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _user,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: context.tr('app.grimmory_gateway.username'),
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _password,
        obscureText: true,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: (_) => _connect(),
        decoration: InputDecoration(
          labelText: context.tr('app.grimmory_gateway.password'),
          errorText: _formProblem,
          errorMaxLines: 6,
        ),
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(
          onPressed: _connect,
          child: Text(
            context.tr(
              s.needsLogin
                  ? 'app.grimmory_gateway.sign_in'
                  : 'app.grimmory_gateway.connect',
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _connected(BuildContext context, GrimmoryConnection s) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final last = s.lastRunAt.isEmpty
        ? context.tr('app.grimmory_gateway.never_synced')
        : context.tr('app.grimmory_gateway.last_sync', {
            'when': _when(s.lastRunAt),
            'linked': s.linked,
            'missing': s.missing,
          });
    final failed = s.lastOutcome.isNotEmpty && s.lastOutcome != 'ok';
    return [
      SurfaceCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(
                    context.tr('app.grimmory_gateway.connected'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('app.grimmory_gateway.account_on', {
                  'user': s.username,
                  'host': _host(s.address),
                }),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(last),
              if (s.syncing) Text(context.tr('app.grimmory_gateway.syncing')),
              // the last sync's own words: what it did, or why it stopped, or why sending was switched off
              if (s.lastMessage.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: failed
                      ? Text(
                          context.tr('app.grimmory_gateway.last_failed', {
                            'why': s.lastMessage,
                          }),
                          style: TextStyle(color: scheme.error),
                        )
                      : Text(s.lastMessage),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        context.tr('app.grimmory_gateway.libraries'),
        style: theme.textTheme.titleSmall,
      ),
      if (_libraries.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(context.tr('app.grimmory_gateway.no_libraries')),
        ),
      for (final l in _libraries)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(l.name),
          value: _chosen.contains(l.id),
          onChanged: (v) => _toggle(l, v ?? false),
        ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: _syncNow,
            child: Text(context.tr('app.grimmory_gateway.sync_now')),
          ),
          OutlinedButton(
            onPressed: _disconnect,
            child: Text(context.tr('app.grimmory_gateway.disconnect')),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(context.tr('app.grimmory_gateway.disconnect_note')),
      if (_message != null) ...[
        const SizedBox(height: 12),
        Text(
          _message!,
          style: _messageIsProblem ? TextStyle(color: scheme.error) : null,
        ),
      ],
      const SizedBox(height: 24),
      ..._ratings(context, s),
    ];
  }

  /// The ratings settings: the scale, in the server's words, and the switch for sending (ADR-0076).
  List<Widget> _ratings(BuildContext context, GrimmoryConnection s) {
    final theme = Theme.of(context);
    return [
      Text(
        context.tr('app.grimmory_gateway.ratings'),
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      Text(context.tr('app.grimmory_gateway.scale')),
      const SizedBox(height: 8),
      SegmentedButton<int>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(
            value: 0,
            label: Text(context.tr('app.grimmory_gateway.scale_none')),
          ),
          ButtonSegment(
            value: 5,
            label: Text(context.tr('app.grimmory_gateway.scale_5')),
          ),
          ButtonSegment(
            value: 10,
            label: Text(context.tr('app.grimmory_gateway.scale_10')),
          ),
        ],
        selected: {s.ratingScale},
        onSelectionChanged: (v) => _save(scale: v.single),
      ),
      const SizedBox(height: 8),
      if (s.ratingWords.isNotEmpty) Text(s.ratingWords),
      const SizedBox(height: 4),
      Text(
        context.tr(
          s.ratingScale == 0
              ? 'app.grimmory_gateway.scale_unset_note'
              : 'app.grimmory_gateway.scale_note',
        ),
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.tr('app.grimmory_gateway.push')),
        subtitle: s.pushWords.isEmpty ? null : Text(s.pushWords),
        value: s.push,
        onChanged: (v) => _save(push: v),
      ),
      const SizedBox(height: 4),
      Text(
        context.tr('app.grimmory_gateway.audio_note'),
        style: theme.textTheme.bodySmall,
      ),
    ];
  }
}
