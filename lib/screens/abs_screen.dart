import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../listen/abs/abs_account.dart';
import '../listen/abs/abs_client.dart';
import '../listen/abs/abs_models.dart';
import '../listen/listen_kit.dart';
import '../theme/material_surface.dart';
import 'listen/mirror_section.dart';

/// The token of the sentence that says what went wrong with an Audiobookshelf call. Pure, so the words are
/// tested.
String absProblemToken(Object error) {
  if (error is AbsRefused) {
    return switch (error.why) {
      AbsRefusal.badAddress => 'app.listen.not_an_address',
      AbsRefusal.cleartext => 'app.listen.plain_http_refused',
    };
  }
  if (error is AbsException) {
    return switch (error.failure) {
      AbsFailure.network => 'app.listen.unreachable',
      AbsFailure.timeout => 'app.listen.timeout',
      AbsFailure.unauthorised => 'app.listen.wrong_login',
      AbsFailure.forbidden => 'app.listen.redirect_refused',
      AbsFailure.rateLimited => 'app.listen.rate_limited',
      AbsFailure.badResponse => 'app.listen.not_abs',
      AbsFailure.notFound => 'app.listen.not_abs',
      AbsFailure.server => 'app.listen.server_failed',
    };
  }
  return 'app.listen.sign_in_failed';
}

Future<bool> _openInBrowser(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// The Audiobookshelf server: the address and how the person signs in, or who is signed in.
class AbsScreen extends StatefulWidget {
  const AbsScreen({
    super.key,
    required this.abs,
    this.openBrowser,
    this.kit,
    this.embedded = false,
    this.footer = const [],
    this.openServerSettings,
  });

  final AbsAccount abs;

  /// The listening kit, for the mirror section; null leaves it out.
  final ListenKit? kit;

  /// Drawn as a tab of the Server screen: no bar of its own, and [footer] under the sign-in.
  final bool embedded;
  final List<Widget> footer;

  /// Opens Settings > Server > Audiobookshelf, where the server route is connected (ADR-0058). Null leaves the
  /// button out.
  final VoidCallback? openServerSettings;

  /// Opens the identity provider's page; the system browser unless a test says otherwise.
  final Future<bool> Function(Uri url)? openBrowser;

  @override
  State<AbsScreen> createState() => _AbsScreenState();
}

class _AbsScreenState extends State<AbsScreen> {
  final _address = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _checking = false;
  bool _waitingForBrowser = false;
  String? _problem;
  String? _checkedUrl;
  AbsStatus? _status;

  AbsAccount get abs => widget.abs;

  @override
  void initState() {
    super.initState();
    abs.addListener(_changed);
    abs.awaitingReturn().then((w) {
      if (mounted && w) setState(() => _waitingForBrowser = true);
    });
  }

  void _changed() {
    if (!mounted) return;
    // the link came back and finished the sign-in
    if (abs.signedIn && _waitingForBrowser) _waitingForBrowser = false;
    setState(() {});
  }

  @override
  void dispose() {
    abs.removeListener(_changed);
    _address.dispose();
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _problem = null;
      _status = null;
    });
    try {
      final r = await abs.check(_address.text);
      if (!mounted) return;
      setState(() {
        _checking = false;
        _checkedUrl = r.url;
        _status = r.status;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _problem = absProblemToken(e);
      });
    }
  }

  Future<void> _password_() async {
    setState(() => _problem = null);
    try {
      await abs.signInWithPassword(
        _checkedUrl ?? _address.text,
        _user.text.trim(),
        _password.text,
      );
      _password.clear();
    } on Object catch (e) {
      if (mounted) setState(() => _problem = absProblemToken(e));
    }
  }

  Future<void> _browser() async {
    setState(() => _problem = null);
    try {
      final url = await abs.beginBrowserSignIn(_checkedUrl ?? _address.text);
      final opened = await (widget.openBrowser ?? _openInBrowser)(url);
      if (!mounted) return;
      setState(() {
        _waitingForBrowser = opened;
        if (!opened) _problem = 'app.listen.open_browser_failed';
      });
    } on Object catch (e) {
      if (mounted) setState(() => _problem = absProblemToken(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (abs.signedIn)
          ..._signedIn(context)
        else ...[
          // through the server, or not at all: say which, and point to the server route before the direct sign-in
          ..._serverRoute(context),
          ..._signIn(context),
        ],
        if (_problem != null) ...[
          const SizedBox(height: 16),
          Text(context.tr(_problem!), style: TextStyle(color: scheme.error)),
        ],
        ...widget.footer,
      ],
    );
    if (widget.embedded) return list;
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('app.listen.abs_title'))),
      body: list,
    );
  }

  /// What stands above the direct sign-in form while this phone has no direct sign-in of its own: that the server is
  /// connected (with the mirror), or that Audiobookshelf is not connected and where to connect it.
  List<Widget> _serverRoute(BuildContext context) {
    final button = widget.openServerSettings == null
        ? null
        : FilledButton.tonal(
            key: const ValueKey('abs-open-server-settings'),
            onPressed: widget.openServerSettings,
            child: Text(context.tr('app.listen.open_server_settings')),
          );
    if (abs.viaGateway) {
      return [
        ListTile(
          key: const ValueKey('abs-via-server'),
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('app.listen.via_server')),
          subtitle: Text(abs.gateway?.address ?? ''),
        ),
        if (button != null) ...[const SizedBox(height: 8), button],
        if (widget.kit?.mirror != null) MirrorSection(kit: widget.kit!),
        const SizedBox(height: 24),
        Text(
          context.tr('app.listen.or_sign_in_here'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
      ];
    }
    return [
      Text(
        context.tr('app.listen.connect_via_server'),
        key: const ValueKey('abs-connect-prompt'),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      if (button != null) ...[const SizedBox(height: 12), button],
      const SizedBox(height: 24),
      Text(
        context.tr('app.listen.or_sign_in_here'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
    ];
  }

  List<Widget> _signedIn(BuildContext context) => [
    ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        context.tr('app.listen.signed_in_as', {'name': abs.username ?? ''}),
      ),
      subtitle: Text(abs.serverUrl ?? ''),
    ),
    const SizedBox(height: 8),
    Text(context.tr('app.listen.sign_out_note')),
    const SizedBox(height: 16),
    OutlinedButton(
      onPressed: abs.busy ? null : abs.signOut,
      child: Text(context.tr('app.listen.sign_out')),
    ),
    if (widget.kit?.mirror != null) MirrorSection(kit: widget.kit!),
  ];

  List<Widget> _signIn(BuildContext context) {
    final s = _status;
    final working = abs.busy || _checking;
    return [
      Text(
        context.tr('app.listen.abs_intro'),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _address,
        enabled: !working,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textCapitalization: TextCapitalization.none,
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _check(),
        onChanged: (_) {
          if (_status != null) setState(() => _status = null);
        },
        decoration: InputDecoration(
          labelText: context.tr('app.listen.address'),
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: working ? null : _check,
        child: _checking
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(context.tr('app.listen.check')),
      ),
      if (s != null) ...[
        const SizedBox(height: 16),
        Text(context.tr('app.listen.server_version', {'version': s.version})),
        if (!s.hasOpenId && !s.hasPassword) ...[
          const SizedBox(height: 8),
          Text(context.tr('app.listen.no_method')),
        ],
        if (s.hasOpenId) ...[
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: working ? null : _browser,
            child: Text(
              s.openIdButtonText.isNotEmpty
                  ? s.openIdButtonText
                  : context.tr('app.listen.sign_in_browser'),
            ),
          ),
          if (_waitingForBrowser) ...[
            const SizedBox(height: 8),
            Text(context.tr('app.listen.browser_waiting')),
          ],
        ],
        if (s.hasPassword) ...[
          const SizedBox(height: 24),
          TextField(
            controller: _user,
            enabled: !working,
            autocorrect: false,
            textCapitalization: TextCapitalization.none,
            autofillHints: const [AutofillHints.username],
            decoration: InputDecoration(
              labelText: context.tr('app.listen.username'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            enabled: !working,
            obscureText: true,
            textCapitalization: TextCapitalization.none,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _password_(),
            decoration: InputDecoration(
              labelText: context.tr('app.listen.password'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: working ? null : _password_,
            child: Text(context.tr('app.listen.sign_in')),
          ),
        ],
      ],
    ];
  }
}
