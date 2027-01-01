import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/server_too_old.dart';
import '../widgets/problem_note.dart';

import '../settings/address_parts.dart';
import '../api/api_client.dart';
import '../api/capabilities.dart';
import '../api/grimmory_gateway.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';
import '../theme/material_surface.dart';
import '../widgets/address_fields.dart';
import '../widgets/account_line.dart';
import '../widgets/dialogs.dart';
import '../widgets/group_card.dart';
import '../widgets/outcome.dart';
import '../widgets/page_foot.dart';
import 'background_queue.dart';
import '../api/server_standing.dart';
import '../widgets/app_field.dart';
import '../widgets/toggles.dart';
import '../widgets/above_keyboard.dart';
import '../widgets/busy_button.dart';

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

  /// A press of Sync now that the server has not answered yet.
  bool _starting = false;
  bool _disconnecting = false;

  /// A request to turn the database reading off is running.
  bool _turningOff = false;

  /// A setup request is running: the screen says so and stays usable.
  bool _dbBusy = false;

  /// Under the setup form: why the server turned the request down before trying (a missing field), or why it could not be
  /// asked at all. A failed setup's own words are the status's, and stay there.
  String? _dbProblem;

  /// One sentence on what the last turn-off did to the read-only login, kept until the next action.
  String? _dbNote;

  /// The server's words when the connection could not be read.
  String? _loadProblem;

  /// The server's own words behind [_loadProblem], shown only on asking.
  String _loadDetail = '';

  /// Under the password: why the server turned the sign-in down.
  String? _formProblem;

  /// One line under the buttons that stays until the next action: how a sync went, or why an action failed.
  String? _message;
  bool _messageIsProblem = false;

  /// The press of Sync now being followed, so only the latest says how it went.
  int _press = 0;

  /// How a followed run failed, as said under the buttons: the card's line about the last run says nothing twice.
  String? _runSaid;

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
    if (e is ApiException && e.detail.trim().isNotEmpty) {
      return serverWords(e.detail.trim());
    }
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
        // a plain sentence; the server's raw words wait behind Details
        _loadProblem = causeWords(context, e);
        _loadDetail = serverWordsOf(e);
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
    setState(() => _connecting = true);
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
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _disconnect() async {
    if (_disconnecting) return;
    setState(() => _disconnecting = true);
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
          _message = serverWords(left);
          _messageIsProblem = false;
        }
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _flag(_words(e)));
    } finally {
      if (mounted) setState(() => _disconnecting = false);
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
    if (_turningOff) return;
    setState(() {
      _turningOff = true;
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
        if (s != null && s.words.isNotEmpty) _dbNote = serverWords(s.words);
      });
      if (s == null) await _refresh();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _dbProblem = _words(e));
    } finally {
      if (mounted) setState(() => _turningOff = false);
    }
  }

  void _dismissDatabase() => _turnOffDatabase();

  /// "Turn off": the two ways, with the administrator login asked for only when the login is to be removed.
  Future<void> _askTurnOff(GrimmoryConnection s) async {
    final r = await showModalBottomSheet<_TurnOffResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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
    setState(() {
      _message = null;
      _starting = true;
    });
    final press = ++_press;
    _queue.add(() async {
      var before = _status?.lastRunAt ?? '';
      try {
        // a run since this one is what the press asked for
        before = (await widget.call((a) => a.status())).lastRunAt;
      } on Object {
        // the one on the screen will do
      }
      try {
        await widget.call((a) => a.syncNow());
        if (!mounted) return;
        setState(() {
          _message = context.tr('app.grimmory_gateway.sync_started');
          _messageIsProblem = false;
        });
        unawaited(_follow(press, before));
      } on Object catch (e) {
        if (mounted) setState(() => _flag(syncedWords(why: _words(e))));
      } finally {
        if (mounted && press == _press) setState(() => _starting = false);
      }
    });
  }

  /// Says how the sync just asked for went, once the server has run it.
  Future<void> _follow(int press, String before) async {
    bool wanted() => mounted && press == _press;
    final end = await syncOutcome(
      before: before,
      alive: wanted,
      read: () async {
        final s = await widget.call((a) => a.status());
        // a change still going out is drawn from the screen's own state until it lands
        if (!s.syncing && wanted() && !_queue.working) {
          setState(() => _status = s);
        }
        return (
          running: s.syncing,
          ranAt: s.lastRunAt,
          failed: s.lastOutcome.isNotEmpty && s.lastOutcome != 'ok',
          why: s.lastMessage,
        );
      },
    );
    // nothing else has been done on the screen in the meantime
    if (end == null || !wanted()) return;
    setState(() {
      _message = end.words;
      _messageIsProblem = end.failed;
      _runSaid = end.failed ? end.words : null;
    });
  }

  /// A ratings setting changes on the screen at once and goes to the server in the background; the server's own words
  /// for it replace the local ones when its answer lands, and a refusal stays on the screen in the server's words.
  void _save({bool? push}) {
    final was = _status;
    if (was == null) return;
    setState(() {
      _status = was.withSettings(push: push);
      _message = null;
    });
    _queue.add(() async {
      try {
        final s = await widget.call((a) => a.saveSettings(push: push));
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
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(context.tr('app.grimmory_gateway.title')),
      ),
      body: UnderTheBar(
        builder: (context) => _supported && !_loading && _loadProblem != null
            ? ProblemState(
                title: context.tr('app.grimmory_gateway.cannot_read'),
                cause: _loadProblem!,
                detail: _loadDetail,
                onRetry: _load,
                retryLabel: context.tr('app.grimmory_gateway.try_again'),
              )
            : ListView(
                padding: PageHead.under(
                  context,
                  // the last card ends clear of the gesture bar
                  EdgeInsets.fromLTRB(16, 16, 16, PageFoot.of(context)),
                ),
                children: [
                  if (!_supported) ..._tooOld(context) else ..._body(context),
                ],
              ),
      ),
    );
  }

  List<Widget> _tooOld(BuildContext context) => [
    ServerTooOld(
      feature: ServerFeature.grimmory,
      capabilities: widget.capabilities,
    ),
  ];

  List<Widget> _body(BuildContext context) {
    final s = _status;
    if (_loading || s == null) return const [LinearProgressIndicator()];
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
    return [
      ErrorLine(
        s.needsLogin
            ? context.tr('app.grimmory_gateway.needs_login')
            : context.tr('app.grimmory_gateway.intro'),
        failed: s.needsLogin,
      ),
      const SizedBox(height: 16),
      AddressFields(controller: _address),
      const SizedBox(height: 8),
      AppTextField(
        controller: _user,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        label: context.tr('app.grimmory_gateway.username'),
      ),
      const SizedBox(height: 16),
      PasswordField(
        controller: _password,
        label: context.tr('app.grimmory_gateway.password'),
        errorText: _formProblem,
        onSubmitted: (_) => _connect(),
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: BusyButton(
          busy: _connecting,
          onPressed: _connect,
          label: context.tr(
            s.needsLogin
                ? 'app.grimmory_gateway.sign_in'
                : 'app.grimmory_gateway.connect',
          ),
          busyLabel: context.tr('app.gateway.connecting'),
        ),
      ),
      // what a disconnect left behind in Grimmory's database, in the server's words
      if (_message != null) ...[
        const SizedBox(height: 12),
        ErrorLine(_message!, failed: _messageIsProblem),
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
            'linked': countText(s.linked),
            'missing': countText(s.missing),
          });
    final failed = s.lastOutcome.isNotEmpty && s.lastOutcome != 'ok';
    return [
      GroupCard(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(
                context.tr('app.grimmory_gateway.connected'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          AccountLine(
            together: context.tr('app.grimmory_gateway.account_on', {
              'user': s.username,
              'host': _host(s.address),
            }),
            account: s.username,
            server: _host(s.address),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(last),
          if (s.syncing) Text(context.tr('app.grimmory_gateway.syncing')),
          // the last sync's own words, in the reader's language: what it did, or why it stopped or stopped sending
          if (s.lastMessage.isNotEmpty &&
              (_message == null || _message != _runSaid))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: failed
                  ? ErrorLine(
                      context.tr('app.grimmory_gateway.last_failed', {
                        'why': serverWords(s.lastMessage),
                      }),
                    )
                  // how many are missing is in the line above, so the server's summary does not say it again
                  : Text(
                      serverRunSummary(
                        s.lastMessage.replaceFirst(
                          RegExp(r', \d+ missing from Grimmory'),
                          '',
                        ),
                      ),
                    ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              BusyButton(
                busy: _starting,
                onPressed: _syncNow,
                label: context.tr('app.grimmory_gateway.sync_now'),
                busyLabel: context.tr('app.gateway.starting_sync'),
              ),
              BusyButton(
                outlined: true,
                busy: _disconnecting,
                onPressed: _disconnect,
                label: context.tr('app.grimmory_gateway.disconnect'),
                busyLabel: context.tr('app.gateway.disconnecting'),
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
            ErrorLine(_message!, failed: _messageIsProblem),
          ],
        ],
      ),
      const SizedBox(height: GroupCard.gap),
      GroupCard(
        children: [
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
            AppCheckRow(
              contentPadding: EdgeInsets.zero,
              title: Text(l.name),
              value: _chosen.contains(l.id),
              onChanged: (v) => _toggle(l, v ?? false),
            ),
        ],
      ),
      const SizedBox(height: GroupCard.gap),
      GroupCard(children: _ratings(context, s)),
      if (serverHasGrimmoryDatabase(widget.capabilities)) ...[
        const SizedBox(height: GroupCard.gap),
        GroupCard(children: _database(context, s)),
      ],
    ];
  }

  /// The ratings setting: the switch for sending. Grimmory counts out of 10, so there is no scale to choose (ADR-0082).
  List<Widget> _ratings(BuildContext context, GrimmoryConnection s) {
    final theme = Theme.of(context);
    return [
      AppSwitchRow(
        contentPadding: EdgeInsets.zero,
        title: Text(context.tr('app.grimmory_gateway.push')),
        value: s.push,
        onChanged: (v) => _save(push: v),
      ),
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
      AppTextField(
        controller: _dbHost,
        keyboardType: TextInputType.url,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        label: context.tr('app.grimmory_gateway.db_host'),
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: AppTextField(
              controller: _dbPort,
              keyboardType: TextInputType.number,
              textCapitalization: TextCapitalization.none,
              label: context.tr('app.grimmory_gateway.db_port'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AppTextField(
              controller: _dbName,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              label: context.tr('app.grimmory_gateway.db_name'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      AppTextField(
        controller: _dbAdminUser,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        label: context.tr('app.grimmory_gateway.db_admin_user'),
      ),
      const SizedBox(height: 16),
      PasswordField(
        controller: _dbAdminPassword,
        label: context.tr('app.grimmory_gateway.db_admin_password'),
        errorText: _dbProblem,
        onSubmitted: (_) => _setUpDatabase(),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton(onPressed: _setUpDatabase, child: Text(button)),
          if (_status?.dbState == grimmoryDbFailed)
            BusyButton(
              outlined: true,
              busy: _turningOff,
              onPressed: _dismissDatabase,
              label: context.tr('app.grimmory_gateway.db_dismiss'),
              busyLabel: context.tr('app.gateway.dismissing'),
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
      ] else if (ready) ...[
        DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
          Text(serverWords(s.dbWords)),
        ],
        const SizedBox(height: 12),
        BusyButton(
          outlined: true,
          busy: _turningOff,
          onPressed: () => _askTurnOff(s),
          label: context.tr('app.grimmory_gateway.db_turn_off'),
          busyLabel: context.tr('app.gateway.turning_off'),
        ),
      ] else ...[
        if (failed && s.dbWords.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ErrorLine(serverWords(s.dbWords)),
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
        ErrorLine(_dbProblem!),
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
    return AboveKeyboard(
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                    AppRadioRow<bool>(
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
                    AppRadioRow<bool>(
                      contentPadding: EdgeInsets.zero,
                      value: false,
                      title: Text(
                        context.tr('app.grimmory_gateway.db_off_only'),
                      ),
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
                AppTextField(
                  controller: _user,
                  textCapitalization: TextCapitalization.none,
                  autocorrect: false,
                  label: context.tr('app.grimmory_gateway.db_admin_user'),
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _password,
                  label: context.tr('app.grimmory_gateway.db_admin_password'),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                children: [
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(
                      _TurnOffResult(
                        _remove,
                        _user.text.trim(),
                        _password.text,
                      ),
                    ),
                    child: Text(
                      context.tr('app.grimmory_gateway.db_off_confirm'),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      context.tr('app.grimmory_gateway.db_off_cancel'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
