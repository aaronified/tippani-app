import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/capabilities.dart';
import '../api/server_standing.dart';
import '../app_controller.dart';
import '../settings/server_url.dart';
import '../l10n/l10n.dart';
import '../theme/material_surface.dart';
import '../widgets/address_fields.dart';
import 'server_link.dart' show serverLinkWords;
import '../widgets/problem_note.dart';

/// Where the reader says which Tippani server is theirs. It asks the server what it is before it keeps
/// anything, so a typo, a sleeping NAS, a web page that is not Tippani and a server too old or too new
/// for this app each get their own sentence rather than a silent failure later.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  // Host, Port (optional), Use HTTPS and the URL base, as the arr apps ask (ADR-0078); a saved address shows split.
  late final AddressFieldsController _address = AddressFieldsController(
    address: widget.controller.serverUrl ?? '',
  );
  bool _busy = false;
  String? _problem;
  String? _warning;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final url = normaliseServerUrl(_address.address ?? '');
    if (url == null) {
      setState(() {
        _problem = context.tr('app.connect.that_is_not_an_address_try');
        _warning = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
      _warning = null;
    });
    final check = await widget.controller.probe(url);
    if (!mounted) return;
    if (!check.usable) {
      setState(() {
        _busy = false;
        _problem = describeCheck(check);
      });
      return;
    }
    await widget.controller.connect(url, check);
    if (!mounted) return;
    if (isRiskyCleartext(url)) {
      // Kept, but said plainly: pairing will send a credential, and over plain http across the internet
      // anyone on the path can read it.
      setState(() {
        _busy = false;
        _warning = context.tr(
          'app.connect.connected_but_this_address_uses_plain',
        );
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        // the name of the row that opens it (ADR-0166): before a server is set that row asks to connect
        title: Text(
          context.tr(
            widget.controller.serverUrl == null
                ? 'app.home.connect_to_your_server'
                : 'app.hub.address',
          ),
        ),
      ),
      body: UnderTheBar(
        builder: (context) => ListView(
          padding: PageHead.under(context, const EdgeInsets.all(16)),
          children: [
            Text(
              context.tr('app.connect.tippani_runs_on_a_server_you'),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            AddressFields(
              controller: _address,
              enabled: !_busy,
              onSubmitted: _check,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _check,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(context.tr('app.connect.check_and_connect')),
            ),
            if (_problem != null) ...[
              const SizedBox(height: 16),
              ErrorLine(_problem!),
            ],
            if (_warning != null) ...[
              const SizedBox(height: 16),
              Text(_warning!),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.tr('home.daily.resume.label')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One line on how the server is, from the one answer every screen asks ([AppController.status], ADR-0123): being
/// asked, not asked yet, why it did not answer, the link lost, the app or the server too old, not paired, a version
/// to update to, or connected with its version. "Connected" is said only when nothing is wrong and nothing is missing.
String serverStatusLine(BuildContext context, AppController c) {
  final status = c.status;
  final version = status.version;
  final needs = status.needs;
  switch (status.standing) {
    case ServerStanding.noServer:
      return context.tr('app.home.not_connected_to_a_server_yet');
    case ServerStanding.checking:
      return context.tr('app.connect.asking_the_server');
    case ServerStanding.notChecked:
      return context.tr('app.connect.not_checked_yet');
    case ServerStanding.unanswered:
      return describeCheck(c.check!);
    case ServerStanding.unreachable:
      return context.tr('app.offline.strip_unreachable');
    case ServerStanding.failing:
      return context.tr('app.offline.strip_failing');
    case ServerStanding.showingCopy:
      return serverLinkWords(context, c.offline) ?? '';
    case ServerStanding.appTooOld:
      return needs == null
          ? context.tr('app.connect.this_tippani_server_is_newer_than')
          : context.tr('app.server_status.app_too_old', {'needs': needs});
    case ServerStanding.serverTooOld:
      return context.tr('app.connect.this_tippani_server_is_older_than');
    case ServerStanding.notPaired:
      return version.isEmpty
          ? context.tr('app.server_status.not_paired')
          : context.tr('app.server_status.not_paired_version', {
              'version': version,
            });
    case ServerStanding.outdated:
      return context.tr('app.server_status.outdated', {
        'version': version.isEmpty ? '?' : version,
        'needs': needs ?? '',
      });
    case ServerStanding.connected:
      return version.isEmpty
          ? context.tr('app.connect.connected')
          : context.tr('app.connect.connected_version', {'version': version});
  }
}

/// The one sentence for a row or a screen whose server feature [server] lacks. It names the one release to update to,
/// the same the Settings card names ([serverVersionNeeded]), not the release that first had this feature: a reader
/// updates once (ADR-0138).
String serverNeedsWords(ServerFeature feature, Capabilities? server) => tx(
  'app.server_status.needs_server',
  {'version': versionToUpdateTo(feature, server)},
);

/// One plain sentence for each way asking a server can go wrong. Pure, so the words are tested.
String describeCheck(ServerCheck check) {
  switch (check.verdict) {
    case Compatibility.serverTooOld:
      return tx('app.connect.this_tippani_server_is_older_than');
    case Compatibility.appTooOld:
      final caps = check.capabilities!;
      return appIsBelowMinimum(caps)
          ? tx('app.server_status.app_too_old', {'needs': caps.minAppVersion})
          : tx('app.connect.this_tippani_server_is_newer_than');
    case Compatibility.ok:
      return '';
    case null:
      break;
  }
  switch (check.failure) {
    case ApiFailure.timeout:
      return tx('app.connect.the_server_did_not_answer_in');
    case ApiFailure.network:
      return tx('app.connect.could_not_reach_that_address');
    case ApiFailure.badResponse:
      return tx('app.connect.something_answered_but_it_is_not');
    case ApiFailure.rateLimited:
      return tx('app.connect.the_server_is_asking_you_to');
    case ApiFailure.unauthorised:
    case ApiFailure.forbidden:
      // the question takes no sign-in, so something in front of the server asked for one; its words ("not logged in")
      // are a machine's and help nobody
      return tx('app.connect.the_server_refused_the_sign_in');
    case ApiFailure.server:
      return check.detail.isEmpty
          ? tx('app.connect.the_server_refused_the_question')
          : tx('app.connect.the_server_refused_the_question_why', {
              'detail': check.detail,
            });
    case null:
      return tx('app.connect.could_not_ask_the_server');
  }
}
