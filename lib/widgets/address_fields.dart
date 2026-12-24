import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../settings/address_parts.dart';
import '../theme/app_theme.dart' show flushTextButton;
import '../theme/tabler.dart';
import 'field_pair.dart';

/// What an address form holds: the host, the port, the HTTPS switch and the URL base (ADR-0078). It makes the address the app
/// has always sent ([address]), and takes one apart again ([fill]), so a saved connection shows in the new form and a whole
/// address pasted into Host fills the rest.
class AddressFieldsController extends ChangeNotifier {
  AddressFieldsController({String address = '', bool https = true}) {
    _https = https;
    if (address.trim().isNotEmpty) fill(address);
  }

  final host = TextEditingController();
  final port = TextEditingController();
  final urlBase = TextEditingController();
  bool _https = true;

  bool get https => _https;
  set https(bool v) {
    if (v == _https) return;
    _https = v;
    notifyListeners();
  }

  /// Splits [raw] into the fields. The switch the reader had stays when [raw] names no scheme.
  void fill(String raw) {
    final p = AddressParts.parse(raw, https: _https);
    host.text = p.host;
    port.text = p.port;
    urlBase.text = p.basePath;
    _https = p.https;
    notifyListeners();
  }

  /// True while nothing has been typed in any field.
  bool get isEmpty =>
      host.text.trim().isEmpty &&
      port.text.trim().isEmpty &&
      urlBase.text.trim().isEmpty;

  /// The fields as they stand. Whole-address text still in Host (pasted a moment ago, or typed with a colon in it) is split
  /// here too, so the address is right even before the form has tidied itself.
  AddressParts get parts {
    if (AddressParts.isComposite(host.text)) {
      final q = AddressParts.parse(host.text, https: _https);
      return AddressParts(
        host: q.host,
        port: port.text.trim().isNotEmpty ? port.text : q.port,
        https: q.https,
        basePath: urlBase.text.trim().isNotEmpty ? urlBase.text : q.basePath,
      );
    }
    return AddressParts(
      host: host.text,
      port: port.text,
      https: _https,
      basePath: urlBase.text,
    );
  }

  /// The address to send, or null while the host or port cannot be used.
  String? get address => parts.address;

  @override
  void dispose() {
    host.dispose();
    port.dispose();
    urlBase.dispose();
    super.dispose();
  }
}

/// The arr-style address questions: Host, Port (which may be left empty), Use HTTPS, and, under Advanced, the URL base. The line under the
/// fields says that a whole address can be pasted, because the owner asked that it be written in the form itself. An empty port
/// adds nothing to the address, so behind a proxy only the host is typed.
class AddressFields extends StatefulWidget {
  const AddressFields({
    super.key,
    required this.controller,
    this.enabled = true,
    this.showUrlBase = true,
    this.onSubmitted,
  });

  final AddressFieldsController controller;
  final bool enabled;

  /// False for a service that has no path to live under.
  final bool showUrlBase;
  final VoidCallback? onSubmitted;

  @override
  State<AddressFields> createState() => _AddressFieldsState();
}

class _AddressFieldsState extends State<AddressFields> {
  final _hostFocus = FocusNode();
  int _was = 0;
  bool _advanced = false;

  AddressFieldsController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _was = _c.host.text.length;
    _advanced = _c.urlBase.text.isNotEmpty;
    _c.addListener(_changed);
    _c.host.addListener(_rebuild);
    _c.port.addListener(_rebuild);
    _hostFocus.addListener(() {
      if (!_hostFocus.hasFocus) _tidy();
    });
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    _c.host.removeListener(_rebuild);
    _c.port.removeListener(_rebuild);
    _hostFocus.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _changed() {
    _was = _c.host.text.length;
    if (_c.urlBase.text.isNotEmpty && !_advanced) {
      _advanced = true;
    }
    _rebuild();
  }

  /// A whole address arrives in one go (a paste), or has a scheme in it: split it at once. Text with only a colon or a path in it
  /// waits until the field is left, so typing a port after the host does not jump to the Port field.
  void _hostTyped(String text) {
    final pasted = text.length - _was > 1;
    _was = text.length;
    if (text.contains('://') || (pasted && AddressParts.isComposite(text))) {
      _c.fill(text);
    }
  }

  void _tidy() {
    if (AddressParts.isComposite(_c.host.text)) _c.fill(_c.host.text);
  }

  @override
  Widget build(BuildContext context) {
    final p = _c.parts;
    final hostText = _c.host.text.trim();
    final hostBad = hostText.isNotEmpty && !p.hostIsValid;
    final portBad = _c.port.text.trim().isNotEmpty && !p.portIsValid;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldPair(
          // room for five digits, and the rest for the host; at large text the two stand one above the other
          endWidth: MediaQuery.textScalerOf(context).scale(104),
          startWidth: MediaQuery.textScalerOf(context).scale(200),
          startLabel: context.tr('app.address.host'),
          endLabel: context.tr('app.address.port'),
          start: TextField(
            key: const Key('address-host'),
            controller: _c.host,
            focusNode: _hostFocus,
            enabled: widget.enabled,
            keyboardType: TextInputType.url,
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            enableSuggestions: false,
            // a long host wraps, so none of it is out of sight; it is still one line of text
            minLines: 1,
            maxLines: 3,
            inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
            textInputAction: TextInputAction.next,
            onChanged: _hostTyped,
            onSubmitted: (_) => _tidy(),
            decoration: InputDecoration(
              labelText: context.tr('app.address.host'),
              hintText: context.tr('app.address.host_hint'),
              errorText: hostBad ? context.tr('app.address.bad_host') : null,
              errorMaxLines: 3,
            ),
          ),
          end: TextField(
            key: const Key('address-port'),
            controller: _c.port,
            enabled: widget.enabled,
            keyboardType: TextInputType.number,
            textCapitalization: TextCapitalization.none,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: context.tr('app.address.port'),
              errorText: portBad
                  ? context.tr('app.address.bad_port_short')
                  : null,
              errorMaxLines: 3,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.tr('app.address.paste_hint'),
          key: const Key('address-paste-hint'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        SwitchListTile(
          key: const Key('address-https'),
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('app.address.use_https')),
          value: _c.https,
          onChanged: widget.enabled ? (v) => _c.https = v : null,
        ),
        if (widget.showUrlBase)
          if (_advanced) ...[
            TextField(
              key: const Key('address-url-base'),
              controller: _c.urlBase,
              enabled: widget.enabled,
              keyboardType: TextInputType.url,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => widget.onSubmitted?.call(),
              decoration: InputDecoration(
                labelText: context.tr('app.address.url_base'),
                helperText: context.tr('app.address.url_base_hint'),
                helperMaxLines: 2,
              ),
            ),
          ] else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('address-advanced'),
                style: flushTextButton,
                onPressed: () => setState(() => _advanced = true),
                // the chevron says it opens something under it
                icon: const Icon(Ti.chevronDown),
                iconAlignment: IconAlignment.end,
                label: Text(context.tr('app.address.advanced')),
              ),
            ),
      ],
    );
  }
}
