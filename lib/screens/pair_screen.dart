import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../pairing/pairing_code.dart';
import '../pairing/pairing_service.dart';
import '../l10n/l10n.dart';
import '../theme/material_surface.dart';

/// One plain sentence for each way a pairing can fail. Pure, so the words are tested.
String pairFailureText(PairFailure f) => switch (f) {
  PairFailure.invalidCode => tx('app.pair.that_code_did_not_work_codes'),
  PairFailure.rateLimited => tx('app.pair.too_many_tries_wait_a_minute'),
  PairFailure.unreachable => tx('app.pair.could_not_reach_the_server_check'),
  PairFailure.unexpected => tx('app.pair.the_server_answered_in_a_way'),
};

/// Pairs this phone with the server: the reader makes a code in Tippani's Settings on a computer, and types
/// it here. The code is good for five minutes and once; the phone gets a device token that the reader can
/// revoke from Settings, and no password ever touches the phone.
class PairScreen extends StatefulWidget {
  const PairScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController(text: tx('app.pair.my_android_phone'));
  bool _busy = false;
  String? _problem;

  /// Said under the code field, where the sample form of a code otherwise stands.
  String? _codeProblem;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    final code = normalisePairingCode(_code.text);
    if (code == null) {
      setState(() => _codeProblem = _codeForm(context));
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
      _codeProblem = null;
    });
    final name = _name.text.trim().isEmpty
        ? context.tr('app.pair.my_android_phone')
        : _name.text;
    final result = await widget.controller.pair(code, name);
    if (!mounted) return;
    if (result.ok) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _problem = pairFailureText(result.failure!);
    });
  }

  String _codeForm(BuildContext context) => context.tr(
    'app.pair.a_pairing_code_is_pairing_code',
    {'pairing_code_length': pairingCodeLength},
  );

  /// Unlit, and said to be unavailable, until a code is typed. Built that way rather than with no `onPressed`, so that
  /// a press reads the field as it is at that moment and never as it was at the last frame.
  Widget _pairButton(BuildContext context) => ValueListenableBuilder(
    valueListenable: _code,
    builder: (context, code, _) {
      final typed = code.text.trim().isNotEmpty;
      final scheme = Theme.of(context).colorScheme;
      void press() {
        if (_code.text.trim().isNotEmpty) _pair();
      }

      return Semantics(
        container: true,
        button: true,
        enabled: !_busy && typed,
        label: context.tr('app.pair.pair'),
        onTap: !_busy && typed ? press : null,
        excludeSemantics: true,
        child: FilledButton(
          style: typed
              ? null
              : FilledButton.styleFrom(
                  backgroundColor: scheme.onSurface.withValues(alpha: 0.12),
                  foregroundColor: scheme.onSurface.withValues(alpha: 0.38),
                  shadowColor: Colors.transparent,
                  overlayColor: Colors.transparent,
                  splashFactory: NoSplash.splashFactory,
                  enabledMouseCursor: SystemMouseCursors.basic,
                  enableFeedback: false,
                ),
          onPressed: _busy ? null : press,
          child: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(context.tr('app.pair.pair')),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.home.pair_this_phone'))),
      body: UnderTheBar(
        builder: (context) => ListView(
          padding: PageHead.under(context, const EdgeInsets.all(16)),
          children: [
            Text(context.tr('app.pair.on_a_computer_open_tippani_go')),
            const SizedBox(height: 16),
            TextField(
              controller: _code,
              enabled: !_busy,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_codeProblem != null) setState(() => _codeProblem = null);
              },
              decoration: InputDecoration(
                labelText: context.tr('settings.devices.code.info.title'),
                helperText: _codeForm(context),
                helperMaxLines: 3,
                errorText: _codeProblem,
                errorMaxLines: 3,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              textCapitalization: TextCapitalization.words,
              controller: _name,
              enabled: !_busy,
              maxLength: 64,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _pair(),
              decoration: InputDecoration(
                labelText: context.tr('app.pair.name_for_this_phone'),
                // the limit holds; a running count of it says nothing to someone naming a phone
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            _pairButton(context),
            if (_problem != null) ...[
              const SizedBox(height: 16),
              Text(_problem!, style: TextStyle(color: scheme.error)),
            ],
          ],
        ),
      ),
    );
  }
}
