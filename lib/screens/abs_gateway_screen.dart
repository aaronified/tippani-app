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
import '../widgets/page_foot.dart';
import 'gateway_page.dart';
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

class _AbsGatewayScreenState extends State<AbsGatewayScreen>
    with GatewayPage<AbsGatewayScreen, AbsConnection> {
  bool _disconnecting = false;

  @override
  bool get supported => serverHasAbsGateway(widget.capabilities);

  @override
  DateTime Function()? get clock => widget.now;

  @override
  String get refusedWords => context.tr('app.abs_gateway.refused');

  @override
  String get syncStartedWords => context.tr('app.abs_gateway.sync_started');

  @override
  Future<AbsConnection> readStatus() => widget.call((a) => a.status());

  @override
  Future<List<AbsLibraryChoice>> readLibraryChoices() =>
      widget.call((a) => a.libraries());

  @override
  Future<AbsConnection> sendConnect({
    required String address,
    required String username,
    required String password,
  }) => widget.call(
    (a) => a.connect(address: address, username: username, password: password),
  );

  @override
  Future<void> sendLibraries(List<String> ids) =>
      widget.call((a) => a.chooseLibraries(ids));

  @override
  Future<void> sendSyncNow() => widget.call((a) => a.syncNow());

  // calls to Audiobookshelf go through the server from now on, without restarting the app (ADR-0053)
  @override
  void connected(AbsConnection s) => widget.phone?.gatewayChanged().ignore();

  Future<void> _disconnect() async {
    if (_disconnecting) return;
    setState(() => _disconnecting = true);
    final was = connection;
    setState(() => message = null);
    try {
      await widget.call((a) => a.disconnect());
      widget.phone?.gatewayChanged().ignore();
      if (!mounted) return;
      if (was != null) {
        addressBox.fill(was.address);
        userBox.text = was.username;
      }
      setState(() {
        connection = AbsConnection.fromJson({'connected': false});
        libraries = const [];
        chosen = {};
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => flag(wordsOf(e)));
    } finally {
      if (mounted) setState(() => _disconnecting = false);
    }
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
        builder: (context) => supported && !loading && loadProblem != null
            ? ProblemState(
                title: context.tr('app.abs_gateway.cannot_read'),
                cause: loadProblem!,
                detail: loadDetail,
                onRetry: load,
                retryLabel: context.tr('app.abs_gateway.try_again'),
              )
            : ListView(
                padding: PageHead.under(
                  context,
                  // the last card ends clear of the gesture bar
                  EdgeInsets.fromLTRB(16, 16, 16, PageFoot.of(context)),
                ),
                children: [
                  if (!supported) ..._tooOld(context) else ..._body(context),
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
    final s = connection;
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
    final s = connection;
    if (loading || s == null) return const [LinearProgressIndicator()];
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
      AddressFields(controller: addressBox),
      const SizedBox(height: 8),
      AppTextField(
        // beside a password field, whose label always stands above: one form, one label style
        floatingLabel: FloatingLabelBehavior.always,
        controller: userBox,
        textCapitalization: TextCapitalization.none,
        autocorrect: false,
        label: context.tr('app.abs_gateway.username'),
      ),
      const SizedBox(height: 16),
      PasswordField(
        controller: passwordBox,
        label: context.tr('app.abs_gateway.password'),
        errorText: formProblem,
        onSubmitted: (_) => connect(),
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: BusyButton(
          busy: connecting,
          onPressed: connect,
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
            'when': when(s.lastRunAt),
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
              (message == null || message != runSaid))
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
                busy: starting,
                onPressed: syncNow,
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
          if (message != null) ...[
            const SizedBox(height: 12),
            ErrorLine(message!, failed: messageIsProblem),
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
          if (libraries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(context.tr('app.abs_gateway.no_libraries')),
            ),
          for (final l in libraries)
            AppCheckRow(
              contentPadding: EdgeInsets.zero,
              title: Text(l.name),
              value: chosen.contains(l.id),
              onChanged: (v) => toggle(l, v ?? false),
            ),
        ],
      ),
    ];
  }
}
