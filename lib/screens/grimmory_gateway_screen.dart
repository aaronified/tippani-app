import 'package:flutter/material.dart';

import '../settings/address_parts.dart';
import '../api/api_client.dart';
import '../api/capabilities.dart';
import '../api/grimmory_gateway.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../theme/material_surface.dart';
import '../widgets/address_fields.dart';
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
  // Host, Port (optional), Use HTTPS and the URL base, as the arr apps ask (ADR-0078). What is sent is the same address as before.
  final _address = AddressFieldsController();
  final _user = TextEditingController();
  final _password = TextEditingController();

  // The database setup (ADR-0077): the same questions an arr app asks for a database, all in sight. The address starts as the
  // host of the Grimmory address (a guess to edit), the port and the name as the usual 3306 and grimmory; the administrator
  // login goes to the server once and is cleared from the field the moment it is pressed.
  final _dbHost = TextEditingController();
  final _dbPort = TextEditingController(text: '$grimmoryDatabasePort');
  final _dbName = TextEditingController(text: grimmoryDatabaseName);
  final _dbAdminUser = TextEditingController();
  final _dbAdminPassword = TextEditingController();
  late final BackgroundQueue _queue;

  GrimmoryConnection? _status;
  List<GrimmoryLibraryChoice> _libraries = const [];
  Set<String> _chosen = {};
  bool _loading = true;
  bool _connecting = false;
  bool _disconnecting = false;

  /// A setup request is running: the screen says so and stays usable.
  bool _dbBusy = false;

  /// Under the setup form: why the server turned the request down before trying (a missing field), or why it could not be
  /// asked at all. A failed setup's own words are the status's, and stay there.
  String? _dbProblem;

  /// One sentence on what the last turn-off did to the read-only login, kept until the next action.
  String? _dbNote;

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
    _dbHost.dispose();
    _dbPort.dispose();
    _dbName.dispose();
    _dbAdminUser.dispose();
    _dbAdminPassword.dispose();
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
      _guessDatabaseHost(s);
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

  /// The database address starts as the host of the Grimmory address the reader connected with: a guess, in the field to be
  /// edited, since Grimmory and its database are often on one machine. Never replaces what the reader typed.
  void _guessDatabaseHost(GrimmoryConnection s) {
    if (_dbHost.text.isEmpty && s.address.isNotEmpty) {
      _dbHost.text = _host(s.address);
    }
  }

  /// Fills the address and username from the server's note of the connection.
  void _fillForm(GrimmoryConnection s) {
    if (s.connected && !s.needsLogin) return;
    if (_address.isEmpty && s.address.isNotEmpty) {
      _address.fill(s.address);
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
    final address = _address.address;
    if (address == null) {
      // said on the form and kept there; nothing is sent
      setState(
        () => _formProblem = context.tr(
          _address.parts.portIsValid
              ? 'app.address.bad_host'
              : 'app.address.bad_port',
        ),
      );
      return;
    }
    _connecting = true;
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
      _guessDatabaseHost(s);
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
      // the server's words about the read-only login it leaves in Grimmory's database, when there is one
      final left = await widget.call((a) => a.disconnect());
      if (!mounted) return;
      if (was != null) {
        _address.fill(was.address);
        _user.text = was.username;
      }
      setState(() {
        _status = GrimmoryConnection.fromJson({'connected': false});
        _libraries = const [];
        _chosen = {};
        _dbNote = null;
        if (left.isNotEmpty) {
          _message = left;
          _messageIsProblem = false;
        }
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _flag(_words(e)));
    } finally {
      _disconnecting = false;
    }
  }

  /// Sets up the read-only login on Grimmory's database. The administrator password is cleared from its field before the
  /// request goes out and is never held in state, so a failed try leaves the field empty and nothing here can show it.
  Future<void> _setUpDatabase() async {
    if (_dbBusy) return;
    // What was typed may be a whole address (http://192.168.0.75): only the host is the database's.
    final host = _host(_dbHost.text.trim());
    final port = int.tryParse(_dbPort.text.trim()) ?? grimmoryDatabasePort;
    final name = _dbName.text.trim().isEmpty
        ? grimmoryDatabaseName
        : _dbName.text.trim();
    final admin = _dbAdminUser.text.trim();
    final password = _dbAdminPassword.text;
    _dbAdminPassword.clear();
    setState(() {
      _dbBusy = true;
      _dbProblem = null;
      _dbNote = null;
    });
    try {
      final s = await widget.call(
        (a) => a.setUpDatabase(
          host: host,
          port: port,
          name: name,
          adminUser: admin,
          adminPassword: password,
        ),
      );
      if (!mounted) return;
      setState(() => _status = s);
    } on Object catch (e) {
      if (!mounted) return;
      // A setup the server tried and could not do is on the status in its words (db_state failed): read it back. A request
      // it refused before trying, or could not be asked at all, is said under the form.
      await _refresh();
      if (!mounted) return;
      if (_status?.dbState != grimmoryDbFailed) {
        setState(() => _dbProblem = _words(e));
      }
    } finally {
      if (mounted) setState(() => _dbBusy = false);
    }
  }

  /// Stops reading the database. With [adminUser] the server also removes its login from the database; without it the login
  /// stays there and the server's words say how to remove it. Also dismisses a failed setup's message.
  Future<void> _turnOffDatabase({
    String? adminUser,
    String? adminPassword,
  }) async {
    setState(() {
      _dbProblem = null;
      _dbNote = null;
    });
    try {
      final s = await widget.call(
        (a) => a.turnOffDatabase(
          adminUser: adminUser,
          adminPassword: adminPassword,
        ),
      );
      if (!mounted) return;
      setState(() {
        if (s != null) _status = s;
        if (s != null && s.words.isNotEmpty) _dbNote = s.words;
      });
      if (s == null) await _refresh();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _dbProblem = _words(e));
    }
  }

  void _dismissDatabase() => _turnOffDatabase();

  /// "Turn off": the two ways, with the administrator login asked for only when the login is to be removed.
  Future<void> _askTurnOff(GrimmoryConnection s) async {
    final r = await showModalBottomSheet<_TurnOffResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _TurnOffSheet(dbUser: s.dbUser, adminUser: _dbAdminUser.text),
    );
    if (r == null || !mounted) return;
    await _turnOffDatabase(
      adminUser: r.remove ? r.user : null,
      adminPassword: r.remove ? r.password : null,
    );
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

  /// The host of an address, with no scheme, port or path: the database is not on the web port, and a host name that
  /// still carries `http://` is not one a database can be reached at.
  String _host(String address) {
    final h = AddressParts.parse(address).host;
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
      AddressFields(controller: _address),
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
      // what a disconnect left behind in Grimmory's database, in the server's words
      if (_message != null) ...[
        const SizedBox(height: 12),
        Text(
          _message!,
          style: _messageIsProblem ? TextStyle(color: scheme.error) : null,
        ),
      ],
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
      if (s.dbState == grimmoryDbReady && s.dbUser.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            context.tr('app.grimmory_gateway.disconnect_db_note', {
              'user': s.dbUser,
            }),
          ),
        ),
      if (_message != null) ...[
        const SizedBox(height: 12),
        Text(
          _message!,
          style: _messageIsProblem ? TextStyle(color: scheme.error) : null,
        ),
      ],
      const SizedBox(height: 24),
      ..._ratings(context, s),
      if (serverHasGrimmoryDatabase(widget.capabilities)) ...[
        const SizedBox(height: 24),
        ..._database(context, s),
      ],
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

  /// The questions an arr app asks for a database, all in sight: the address, the port, the name, and the administrator login
  /// used once, with the Set up button (ADR-0077).
  List<Widget> _dbForm(BuildContext context, {required String button}) {
    return [
      TextField(
        controller: _dbHost,
        keyboardType: TextInputType.url,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: context.tr('app.grimmory_gateway.db_host'),
          helperText: context.tr('app.grimmory_gateway.db_host_help'),
          helperMaxLines: 4,
        ),
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: TextField(
              controller: _dbPort,
              keyboardType: TextInputType.number,
              textCapitalization: TextCapitalization.none,
              decoration: InputDecoration(
                labelText: context.tr('app.grimmory_gateway.db_port'),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _dbName,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: context.tr('app.grimmory_gateway.db_name'),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _dbAdminUser,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: context.tr('app.grimmory_gateway.db_admin_user'),
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _dbAdminPassword,
        obscureText: true,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: (_) => _setUpDatabase(),
        decoration: InputDecoration(
          labelText: context.tr('app.grimmory_gateway.db_admin_password'),
          errorText: _dbProblem,
          errorMaxLines: 6,
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton(onPressed: _setUpDatabase, child: Text(button)),
          if (_status?.dbState == grimmoryDbFailed)
            OutlinedButton(
              onPressed: _dismissDatabase,
              child: Text(context.tr('app.grimmory_gateway.db_dismiss')),
            ),
        ],
      ),
    ];
  }

  /// "Faster reading (optional)": reading Grimmory's database through a login that can only read, which the server makes
  /// itself from an administrator login given once (ADR-0077, Tippani ADR-0964). Not set up, setting up, ready, failed.
  List<Widget> _database(BuildContext context, GrimmoryConnection s) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ready = s.dbState == grimmoryDbReady;
    final failed = s.dbState == grimmoryDbFailed;
    return [
      Text(
        context.tr('app.grimmory_gateway.db_title'),
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      if (_dbBusy) ...[
        Text(context.tr('app.grimmory_gateway.db_setting_up')),
        const SizedBox(height: 4),
        Text(
          context.tr('app.grimmory_gateway.db_cleared'),
          style: theme.textTheme.bodySmall,
        ),
      ] else if (ready) ...[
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
                      context.tr('app.grimmory_gateway.db_ready'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr('app.grimmory_gateway.db_ready_title'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr('app.grimmory_gateway.db_as', {
                    'user': s.dbUser,
                    'where': '${s.dbHost}:${s.dbPort}/${s.dbName}',
                  }),
                ),
                if (s.dbWords.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(s.dbWords),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () => _askTurnOff(s),
            child: Text(context.tr('app.grimmory_gateway.db_turn_off')),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          context.tr('app.grimmory_gateway.db_still_api'),
          style: theme.textTheme.bodySmall,
        ),
      ] else ...[
        if (failed && s.dbWords.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(s.dbWords, style: TextStyle(color: scheme.error)),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(context.tr('app.grimmory_gateway.db_intro')),
          ),
        ..._dbForm(
          context,
          button: context.tr(
            failed
                ? 'app.grimmory_gateway.db_try_again'
                : 'app.grimmory_gateway.db_set_up',
          ),
        ),
      ],
      if (_dbNote != null) ...[const SizedBox(height: 12), Text(_dbNote!)],
      if (_dbProblem != null && (ready || _dbBusy)) ...[
        const SizedBox(height: 12),
        Text(_dbProblem!, style: TextStyle(color: scheme.error)),
      ],
    ];
  }
}

/// What the turn-off sheet answers: whether to remove the login too, and the administrator login to do it with.
class _TurnOffResult {
  const _TurnOffResult(this.remove, this.user, this.password);

  final bool remove;
  final String user;
  final String password;
}

/// The sheet behind "Turn off": remove the read-only login (which asks for the administrator login once more) or turn
/// off only (the login stays in the database and the server's words say how to remove it). It owns its fields, and the
/// password in it is never kept past the answer.
class _TurnOffSheet extends StatefulWidget {
  const _TurnOffSheet({required this.dbUser, required this.adminUser});

  final String dbUser;
  final String adminUser;

  @override
  State<_TurnOffSheet> createState() => _TurnOffSheetState();
}

class _TurnOffSheetState extends State<_TurnOffSheet> {
  late final _user = TextEditingController(text: widget.adminUser);
  final _password = TextEditingController();
  bool _remove = true;

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('app.grimmory_gateway.db_off_title'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            RadioGroup<bool>(
              groupValue: _remove,
              onChanged: (v) => setState(() => _remove = v ?? true),
              child: Column(
                children: [
                  RadioListTile<bool>(
                    contentPadding: EdgeInsets.zero,
                    value: true,
                    title: Text(
                      context.tr('app.grimmory_gateway.db_off_remove'),
                    ),
                    subtitle: Text(
                      context.tr('app.grimmory_gateway.db_off_remove_note', {
                        'user': widget.dbUser,
                      }),
                    ),
                  ),
                  RadioListTile<bool>(
                    contentPadding: EdgeInsets.zero,
                    value: false,
                    title: Text(context.tr('app.grimmory_gateway.db_off_only')),
                    subtitle: Text(
                      context.tr('app.grimmory_gateway.db_off_only_note', {
                        'user': widget.dbUser,
                      }),
                    ),
                  ),
                ],
              ),
            ),
            if (_remove) ...[
              TextField(
                controller: _user,
                textCapitalization: TextCapitalization.none,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: context.tr('app.grimmory_gateway.db_admin_user'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _password,
                obscureText: true,
                textCapitalization: TextCapitalization.none,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: context.tr(
                    'app.grimmory_gateway.db_admin_password',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              children: [
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(
                    _TurnOffResult(_remove, _user.text.trim(), _password.text),
                  ),
                  child: Text(
                    context.tr('app.grimmory_gateway.db_off_confirm'),
                  ),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(context.tr('app.grimmory_gateway.db_off_cancel')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
