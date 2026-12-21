import 'package:flutter/material.dart';

import '../widgets/floating_button.dart';

import '../admin/admin_service.dart';
import 'admin_widgets.dart';
import '../l10n/l10n.dart';
import '../text/human_date.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/page_foot.dart';
import '../text/soft_breaks.dart';

/// The accounts on the server: add one, make one an admin or step them down, remove one. The server refuses to
/// remove yourself or another admin, and says why; its words are shown as they come.
class AdminUsersScreen extends StatelessWidget {
  const AdminUsersScreen({super.key, required this.service, this.myName = ''});

  final AdminService service;

  /// The account this phone is paired as, marked in the list.
  final String myName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.admin_users.users'))),
      body: UnderTheBar(
        builder: (context) => Loader<List<AdminUser>>(
          load: service.users,
          builder: (context, users, reload) => _Users(
            service: service,
            users: users,
            reload: reload,
            myName: myName,
          ),
        ),
      ),
    );
  }
}

class _Users extends StatelessWidget {
  const _Users({
    required this.service,
    required this.users,
    required this.reload,
    required this.myName,
  });

  final AdminService service;
  final List<AdminUser> users;
  final Future<void> Function() reload;
  final String myName;

  Future<void> _add(BuildContext context) async {
    final name = await askText(
      context,
      title: context.tr('app.admin_users.new_user'),
      label: context.tr('common.field.username.label'),
      yes: context.tr('common.date.picker.next.aria'),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    final pass = await askText(
      context,
      title: context.tr('app.admin_users.a_password_for_trim', {
        'trim': name.trim(),
      }),
      label: context.tr('common.field.password.label'),
      secret: true,
      yes: context.tr('common.action.add.label'),
    );
    if (pass == null || pass.isEmpty || !context.mounted) return;
    if (await attempt(context, () => service.addUser(name.trim(), pass)) &&
        context.mounted) {
      say(
        context,
        context.tr('app.admin_users.is_added', {'name': name.trim()}),
      );
      await reload();
    }
  }

  Future<void> _toggleAdmin(BuildContext context, AdminUser u) async {
    final make = !u.isAdmin;
    final ok = await confirmDialog(
      context,
      title: make
          ? context.tr('app.admin_users.make_username_an_admin', {
              'username': u.username,
            })
          : context.tr('app.admin_users.step_username_down', {
              'username': u.username,
            }),
      body: make
          ? context.tr('app.admin_users.an_admin_can_see_every_job')
          : context.tr('app.admin_users.no_longer_admin', {
              'username': u.username,
            }),
      yes: make
          ? context.tr('account.users.make-admin')
          : context.tr('account.users.step-down'),
    );
    if (!ok || !context.mounted) return;
    if (await attempt(context, () => service.setAdmin(u.id, make))) {
      await reload();
    }
  }

  Future<void> _delete(BuildContext context, AdminUser u) async {
    final ok = await confirmDialog(
      context,
      title: context.tr('app.admin_users.remove_username', {
        'username': u.username,
      }),
      body: context.tr('app.admin_users.their_whole_library_goes_with_them'),
      yes: context.tr('common.action.remove.label'),
      danger: true,
    );
    if (!ok || !context.mounted) return;
    if (await attempt(context, () => service.deleteUser(u.id))) {
      await reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        RefreshIndicator(
          edgeOffset: PageHead.bar(context),
          onRefresh: reload,
          child: ListView(
            padding: PageHead.under(
              context,
              EdgeInsets.fromLTRB(
                16,
                8,
                16,
                PageFoot.of(context, withButton: true),
              ),
            ),
            children: [
              for (final u in users)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: SurfaceCard(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: u.isAdmin
                            ? scheme.primaryContainer
                            : scheme.secondaryContainer,
                        child: Text(u.username.characters.first.toUpperCase()),
                      ),
                      title: BreakableText(u.username),
                      // A user with nothing to say under the name has no second line, so the name sits in the
                      // middle of the row rather than over an empty one (F-063).
                      subtitle: switch ([
                        if (u.isAdmin) context.tr('app.admin_users.admin'),
                        if (u.username == myName)
                          context.tr('app.admin_users.you'),
                        if (humanStamp(u.createdAt) case final day?)
                          context.tr('app.admin_users.joined', {'date': day}),
                      ]) {
                        [] => null,
                        final facts => Text(facts.join(' · ')),
                      },
                      // The server's own rules: only an admin can step themselves down, and an admin is removed only
                      // after they have. So another admin has nothing to offer here.
                      trailing: u.isAdmin && u.username != myName
                          ? null
                          : PopupMenuButton<String>(
                              icon: const Icon(Ti.dotsVertical),
                              tooltip: context.tr(
                                'settings.appearance.contrast.more.label',
                              ),
                              onSelected: (v) => v == 'admin'
                                  ? _toggleAdmin(context, u)
                                  : _delete(context, u),
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'admin',
                                  child: Text(
                                    u.isAdmin
                                        ? context.tr(
                                            'app.admin_users.step_down_from_admin',
                                          )
                                        : context.tr(
                                            'account.users.make-admin',
                                          ),
                                  ),
                                ),
                                if (!u.isAdmin)
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      context.tr(
                                        'app.admin_users.remove_this_user',
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          right: 16,
          // above the phone's gesture bar, as a Scaffold places its own button
          bottom: 16 + MediaQuery.paddingOf(context).bottom,
          child: FloatingButton(
            heroTag: 'add-user',
            onPressed: () => _add(context),
            icon: const Icon(Ti.userPlus),
            label: Text(context.tr('app.admin_users.add_a_user')),
          ),
        ),
      ],
    );
  }
}
