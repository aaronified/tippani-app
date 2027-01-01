import 'package:flutter/material.dart';

import '../admin/admin_service.dart';
import '../api/capabilities.dart';
import '../api/server_standing.dart';
import '../l10n/l10n.dart';
import '../screens/admin_update_screen.dart';
import '../screens/connect_screen.dart';
import '../theme/tabler.dart';

/// The way to Server updates for whoever may update the server: the app puts it over its pages, and a page whose
/// feature the server lacks offers it ([ServerTooOld]). Null admin for everybody else, who get the sentence alone.
class ServerUpdateScope extends InheritedWidget {
  const ServerUpdateScope({
    super.key,
    required this.admin,
    required this.isAdmin,
    required super.child,
  });

  /// The server's admin pages.
  final AdminService? admin;

  /// Whether the paired account is an admin now: asked when a page is built, since pairing comes and goes under it.
  final bool Function() isAdmin;

  static AdminService? of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<ServerUpdateScope>();
    return scope != null && scope.isAdmin() ? scope.admin : null;
  }

  @override
  bool updateShouldNotify(ServerUpdateScope old) => old.admin != admin;
}

/// What a page shows in place of a feature the server is too old for: the one sentence that names the release to
/// update to, and for an admin a button to Server updates. One widget, so every such page ends the same way and none
/// is a dead end for the one reader who can do something about it.
class ServerTooOld extends StatelessWidget {
  const ServerTooOld({super.key, required this.feature, this.capabilities});

  final ServerFeature feature;
  final Capabilities? capabilities;

  @override
  Widget build(BuildContext context) {
    final admin = ServerUpdateScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(serverNeedsWords(feature, capabilities)),
        if (admin != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.tonalIcon(
              icon: const Icon(Ti.reload),
              label: Text(context.tr('app.admin_update.server_updates')),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AdminUpdateScreen(service: admin),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
