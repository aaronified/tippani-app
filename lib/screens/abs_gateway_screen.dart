import '../widgets/server_too_old.dart';
import '../listen/listen_kit.dart';
import '../listen/listen_scope.dart';
import 'listen/mirror_section.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/problem_note.dart';

import '../api/abs_gateway.dart';
import '../api/api_client.dart';
import '../api/capabilities.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';
import '../listen/abs/abs_account.dart';
import '../theme/material_surface.dart';
import '../widgets/address_fields.dart';
import '../widgets/account_line.dart';
import '../widgets/dialogs.dart';
import '../widgets/group_card.dart';
import '../widgets/outcome.dart';
import '../widgets/page_foot.dart';
import 'background_queue.dart';
import '../api/server_standing.dart';
import 'pair_screen.dart';
import '../widgets/app_field.dart';
import '../widgets/toggles.dart';
import '../widgets/busy_button.dart';

/// Runs one call on the Tippani server's Audiobookshelf routes. The screen asks through this so a test can answer
/// without a network.
typedef AbsGatewayCall = Future<T> Function<T>(
  Future<T> Function(AbsGatewayApi api) run,
);

/// The call the app makes: the paired phone's own client. A refused device token unpairs the phone, as everywhere.
AbsGatewayCall absGatewayCallFor(AppController controller) =>
    <T>(Future<T> Function(AbsGatewayApi api) run) async {
      if (!controller.paired) {
        throw const ApiException(ApiFailure.unauthorised, 'not paired');
      }
      final r = await controller.withClient((c) => run(AbsGatewayApi(c)));
      return r as T;
    };

/// Opens Settings > Server > Audiobookshelf, the screen that connects the server's own Audiobookshelf (ADR-0046). The
/// one place that builds it, for Settings and for the prompts that say Audiobookshelf is not available (ADR-0058).
Future<void> openAbsServerSettings(
  BuildContext context,
  AppController controller,
  AbsAccount? phone,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    // a phone with a server and no pairing cannot read or change the connection: pairing is what it needs first
    builder: (_) => controller.serverUrl != null && !controller.paired
        ? PairScreen(controller: controller)
        : AbsGatewayScreen(
            call: absGatewayCallFor(controller),
            capabilities: controller.check?.capabilities,
            phone: phone,
          ),
  ),
);

/// Settings > Server > Audiobookshelf: sets up the reader's Audiobookshelf on the Tippani server (ADR-0046). The
/// password goes to the server once and is not kept here; every message stays on the screen; nothing here is greyed
/// out while a request runs (ADR-0041).
class AbsGatewayScreen extends StatefulWidget {
  const AbsGatewayScreen({
    super.key,
    required this.call,
    required this.capabilities,
    this.phone,
    this.now,
  });

  final AbsGatewayCall call;

  /// What the server said it can do; the screen needs the `abs-gateway` feature.
  final Capabilities? capabilities;

  /// Told when the connection changes, so the listening screens choose their route again at once (ADR-0053).
  final AbsAccount? phone;

  final DateTime Function()? now;

  @override
  State<AbsGatewayScreen> createState() => _AbsGatewayScreenState();
}

class _AbsGatewayScreenState extends State<AbsGatewayScreen> {
  // Host, Port (optional), Use HTTPS and the URL base, as the arr apps ask (ADR-0078). What is sent is the same address as before.
  final _address = AddressFieldsController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  late final BackgroundQueue _queue;

  AbsConnection? _status;
  List<AbsLibraryChoice> _libraries = const [];
  Set<String> _chosen = {};
  bool _loading = true;
  bool _connecting = false;

  /// A press of Sync now that the server has not answered yet.
  bool _starting = false;
  bool _disconnecting = false;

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

  bool get _gateway => serverHasAbsGateway(widget.capabilities);

  @override
  void initState() {
    super.initState();
    _queue = BackgroundQueue(resync: _refresh);
    if (_gateway) {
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
    if (e is ApiException && e.detail.trim().isNotEmpty) {
      return serverWords(e.detail.trim());
    }
    return context.tr('app.abs_gateway.refused');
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
        // a plain sentence; the server's raw words wait behind Details
        _loadProblem = causeWords(context, e);
        _loadDetail = serverWordsOf(e);
      });
    }
  }

  /// Fills the address and username from the server's note of the connection.
  void _fillForm(AbsConnection s) {
    if (s.connected && !s.needsLogin) return;
    if (_address.isEmpty && s.address.isNotEmpty) {
      _address.fill(s.address);
    }
    if (_user.text.isEmpty && s.username.isNotEmpty) _user.text = s.username;
  }

  Future<void> _readLibraries(AbsConnection s) async {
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
      // calls to Audiobookshelf go through the server from now on, without restarting the app (ADR-0053)
      widget.phone?.gatewayChanged().ignore();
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
      await widget.call((a) => a.disconnect());
      widget.phone?.gatewayChanged().ignore();
      if (!mounted) return;
      if (was != null) {
        _address.fill(was.address);
        _user.text = was.username;
      }
      setState(() {
        _status = AbsConnection.fromJson({'connected': false});
        _libraries = const [];
        _chosen = {};
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _flag(_words(e)));
    } finally {
      if (mounted) setState(() => _disconnecting = false);
    }
  }

  void _toggle(AbsLibraryChoice l, bool on) {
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
          _message = context.tr('app.abs_gateway.sync_started');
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

  String _when(String iso) {
    final at = DateTime.tryParse(iso);
    if (at == null) return iso;
    final d = (widget.now ?? DateTime.now)().difference(at);
    if (d.inMinutes < 1) return context.tr('app.abs_gateway.just_now');
    if (d.inHours < 1) {
      return context.tr('app.abs_gateway.minutes_ago', {'n': d.inMinutes});
    }
    if (d.inDays < 1) {
      return context.tr('app.abs_gateway.hours_ago', {'n': d.inHours});
    }
    return context.tr('app.abs_gateway.days_ago', {'n': d.inDays});
  }

  String _host(String address) {
    final h = Uri.tryParse(address)?.host ?? '';
    return h.isEmpty ? address : h;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.abs_gateway.title'))),
      body: UnderTheBar(
        builder: (context) => _gateway && !_loading && _loadProblem != null
            ? ProblemState(
                title: context.tr('app.abs_gateway.cannot_read'),
                cause: _loadProblem!,
                detail: _loadDetail,
                onRetry: _load,
                retryLabel: context.tr('app.abs_gateway.try_again'),
              )
            : ListView(
                padding: PageHead.under(
                  context,
                  // the last card ends clear of the gesture bar
                  EdgeInsets.fromLTRB(16, 16, 16, PageFoot.of(context)),
                ),
                children: [
                  if (!_gateway) ..._tooOld(context) else ..._body(context),
                  if (_mirrored(context) case final kit?)
                    MirrorSection(kit: kit),
                ],
              ),
      ),
    );
  }

  /// The kit whose libraries can be shown in the library from here: the server's Audiobookshelf is connected and
  /// signed in, and this phone has a library to mirror into.
  ListenKit? _mirrored(BuildContext context) {
    final s = _status;
    if (s == null || !s.connected || s.needsLogin) return null;
    final kit = ListenScope.of(context)?.kit;
    return kit?.mirror != null && kit!.abs.available ? kit : null;
  }

  List<Widget> _tooOld(BuildContext context) => [
    ServerTooOld(
      feature: ServerFeature.audiobookshelf,
      capabilities: widget.capabilities,
    ),
  ];

  List<Widget> _body(BuildContext context) {
    final s = _status;
    if (_loading || s == null) return const [LinearProgressIndicator()];
    return [
      if (s.offline) ...[
        Text(context.tr('app.abs_gateway.offline')),
        const SizedBox(height: 16),
      ],
      if (s.connected && !s.needsLogin)
        ..._connected(context, s)
      else if (!(s.offline && !s.connected))
        ..._form(context, s),
    ];
  }

  List<Widget> _form(BuildContext context, AbsConnection s) {
    return [
      ErrorLine(
        s.needsLogin
            ? context.tr('app.abs_gateway.needs_login')
            : context.tr('app.abs_gateway.intro'),
        failed: s.needsLogin,
      ),
      const SizedBox(height: 16),
      AddressFields(controller: _address),
      const SizedBox(height: 8),
      AppTextField(
        // beside a password field, whose label always stands above: one form, one label style
        floatingLabel: FloatingLabelBehavior.always,
        controller: _user,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        label: context.tr('app.abs_gateway.username'),
      ),
      const SizedBox(height: 16),
      PasswordField(
        controller: _password,
        label: context.tr('app.abs_gateway.password'),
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
                ? 'app.abs_gateway.sign_in'
                : 'app.abs_gateway.connect',
          ),
          busyLabel: context.tr('app.gateway.connecting'),
        ),
      ),
    ];
  }

  List<Widget> _connected(BuildContext context, AbsConnection s) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final last = s.lastRunAt.isEmpty
        ? context.tr('app.abs_gateway.never_synced')
        : context.tr('app.abs_gateway.last_sync', {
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
                context.tr('app.abs_gateway.connected'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          AccountLine(
            together: context.tr('app.abs_gateway.account_on', {
              'user': s.username,
              'host': _host(s.address),
            }),
            account: s.username,
            server: _host(s.address),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(last),
          if (s.syncing) Text(context.tr('app.abs_gateway.syncing')),
          if (failed &&
              s.lastMessage.isNotEmpty &&
              (_message == null || _message != _runSaid))
            ErrorLine(
              context.tr('app.abs_gateway.last_failed', {
                'why': serverWords(s.lastMessage),
              }),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              BusyButton(
                busy: _starting,
                onPressed: _syncNow,
                label: context.tr('app.abs_gateway.sync_now'),
                busyLabel: context.tr('app.gateway.starting_sync'),
              ),
              BusyButton(
                outlined: true,
                busy: _disconnecting,
                onPressed: _disconnect,
                label: context.tr('app.abs_gateway.disconnect'),
                busyLabel: context.tr('app.gateway.disconnecting'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(context.tr('app.abs_gateway.disconnect_note')),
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
            context.tr('app.abs_gateway.libraries'),
            style: theme.textTheme.titleSmall,
          ),
          if (_libraries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(context.tr('app.abs_gateway.no_libraries')),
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
    ];
  }
}
