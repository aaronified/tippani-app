import 'package:flutter/material.dart';

import '../theme/danger.dart';

import '../api/api_client.dart';
import '../api/cached_read.dart';
import '../app_controller.dart';
import '../pairing/devices.dart';
import '../l10n/l10n.dart';
import '../text/human_date.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';

/// The devices paired with this account, so a lost phone can be unpaired from another. This phone is
/// marked and cannot be revoked from here (that is Unpair, in Settings), so a stray tap cannot cut off
/// the phone in your hand.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<DeviceInfo>? _devices;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  final _read = CachedRead();

  /// The phone's copy at once, the server's answer in place of it when it lands (ADR-0032). [live] is the read
  /// after unpairing one, so the device just removed does not come back.
  Future<void> _load({bool live = false}) => _read.run<List<DeviceInfo>>(
    load: () async => await widget.controller.devices() ?? const [],
    alive: () => mounted,
    haveCopy: _devices != null,
    live: live,
    draw: (list) => setState(() {
      _devices = list;
      _problem = null;
    }),
    fail: (e) => setState(() {
      _problem = e is ApiException && e.failure == ApiFailure.unauthorised
          ? context.tr('app.board_service.the_server_no_longer_accepts_this')
          : context.tr('app.devices.could_not_load_the_devices_check');
    }),
  );

  Future<void> _revoke(DeviceInfo d) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.devices.unpair_name', {'name': d.name})),
        content: Text(context.tr('app.devices.that_device_is_signed_out_of')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.devices.unpair')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await widget.controller.revoke(d.id);
    } on ApiException catch (e) {
      // 404 is "already gone": the list is about to say so
      if (e.status != 404 && mounted) {
        setState(
          () => _problem = context.tr(
            'app.devices.could_not_unpair_name_try_again',
            {'name': d.name},
          ),
        );
        return;
      }
    }
    await _load(live: true);
  }

  Future<void> _revokeAll() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.devices.unpair_every_device_title')),
        content: Text(context.tr('app.devices.unpair_every_device_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.devices.unpair_every_device')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await widget.controller.revokeAll();
      if (mounted) Navigator.of(context).maybePop();
    } on ApiException {
      if (!mounted) return;
      setState(
        () =>
            _problem = context.tr('app.devices.could_not_unpair_every_device'),
      );
    }
  }

  /// When a device was paired and last used, as days a person reads; a time the server could not have meant (the
  /// epoch's zero, a year far ahead) is left unsaid rather than printed as a date.
  String _seen(BuildContext context, DeviceInfo d) {
    if (d.current) return context.tr('app.devices.this_phone');
    final last = humanStamp(d.lastSeenAt, withTime: true);
    if (last != null) {
      return context.tr('app.devices.last_used_last_seen_at', {
        'last_seen_at': last,
      });
    }
    final paired = humanStamp(d.createdAt);
    return paired == null
        ? context.tr('app.devices.not_used_yet')
        : context.tr('app.devices.paired_created_at_not_used_yet', {
            'created_at': paired,
          });
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices;
    final scheme = Theme.of(context).colorScheme;
    final anyCurrent = devices?.any((d) => d.current) ?? false;
    // this phone first, then the others as the server lists them
    final ordered = [
      ...?devices?.where((d) => d.current),
      ...?devices?.where((d) => !d.current),
    ];
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(context.tr('app.devices.paired_devices')),
      ),
      body: UnderTheBar(
        builder: (context) => RefreshIndicator(
          edgeOffset: PageHead.bar(context),
          onRefresh: _load,
          child: ListView(
            padding: PageHead.under(context, const EdgeInsets.all(16)),
            children: [
              if (_problem != null)
                Text(_problem!, style: TextStyle(color: scheme.error)),
              if (devices == null && _problem == null)
                const LinearProgressIndicator(),
              if (devices != null && devices.isEmpty)
                Text(context.tr('app.devices.no_devices_are_paired')),
              if (devices != null && !anyCurrent && devices.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    context.tr('app.devices.this_server_is_too_old_to'),
                  ),
                ),
              for (final d in ordered)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SurfaceCard(
                    child: ListTile(
                      title: Text(
                        d.name.isEmpty
                            ? context.tr('app.devices.unnamed_device')
                            : d.name,
                      ),
                      subtitle: Text(_seen(context, d)),
                      trailing: d.current
                          ? const Icon(Ti.deviceMobile)
                          : TextButton(
                              style: dangerTextStyle(context),
                              onPressed: () => _revoke(d),
                              child: Text(context.tr('app.devices.unpair')),
                            ),
                    ),
                  ),
                ),
              // the most destructive thing on the page is its last, and says that this phone goes with it
              if (devices != null && devices.isNotEmpty) ...[
                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    style: dangerOutlinedStyle(context),
                    onPressed: _revokeAll,
                    child: Text(context.tr('app.devices.unpair_every_device')),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr('app.devices.this_phone_too'),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
