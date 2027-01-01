import 'dart:io';

import 'package:flutter/material.dart';

import '../account/account_service.dart';
import '../capture/photo_source.dart';
import '../l10n/l10n.dart';
import '../library/cover_cache.dart';
import 'prefs_widgets.dart';
import '../theme/tabler.dart';
import '../text/soft_breaks.dart';
import '../widgets/dialogs.dart';
import '../widgets/form_keys.dart';
import '../widgets/app_field.dart';
import '../widgets/toggles.dart';
import '../widgets/text_prompt.dart';

/// The reader's account on the server: picture and name, password and notifications. The widget key is with the screen's
/// other choices, under Look & language ([WidgetKeyCard]).
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.account, this.photos});

  final AccountService account;

  /// Where a new picture comes from; null uses the phone's own gallery and camera.
  final PhotoSource? photos;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  AccountInfo? _me;
  NotifySettings? _notify;
  String? _problem;
  bool _busy = false;
  bool _loading = true;

  final _pushUser = TextEditingController();
  final _appToken = TextEditingController();
  bool _onDaily = false, _onImport = false, _onFetch = false, _onBackup = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pushUser.dispose();
    _appToken.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    // the two questions go out together: a server that cannot be reached makes each wait out its own timeout,
    // and one after another that was a blank page for as long as both together
    final asked = (widget.account.me(), widget.account.notifications());
    final me = await asked.$1;
    final n = await asked.$2;
    if (!mounted) return;
    setState(() {
      _loading = false;
      _problem = me.error;
      _me = me.value;
      _notify = n.value;
      final s = n.value;
      if (s != null) {
        _pushUser.text = s.pushoverUser;
        _onDaily = s.onDaily;
        _onImport = s.onImport;
        _onFetch = s.onFetch;
        _onBackup = s.onBackup;
      }
    });
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(
    Future<Outcome<Object?>> Function() job,
    String done,
  ) async {
    setState(() => _busy = true);
    final r = await job();
    if (!mounted) return;
    setState(() => _busy = false);
    _say(r.ok ? done : r.error!);
    if (r.ok) await _load();
  }

  Future<void> _newPicture() async {
    final photos = widget.photos ?? DevicePhotos();
    final path = await photos.choose();
    if (path == null || !mounted) return;
    final bytes = await File(path).readAsBytes();
    if (!mounted) return;
    final name = path.split(RegExp(r'[\\/]')).last;
    await _run(
      () => widget.account.setAvatar(bytes, name),
      context.tr('app.account.picture_changed'),
    );
  }

  Future<void> _rename() async {
    final name = await askText(
      context,
      title: context.tr('app.account.your_name'),
      initial: _me?.username ?? '',
      action: context.tr('app.admin.ok'),
      needed: false,
      trim: false,
    );
    if (name == null || name.isEmpty || !mounted) return;
    await _run(
      () => widget.account.rename(name),
      context.tr('app.account.name_changed'),
    );
  }

  Future<void> _password() async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _PasswordDialog(account: widget.account),
    );
    if (done == true && mounted) {
      _say(context.tr('app.account.password_changed'));
    }
  }

  /// Whether what is on the page differs from what the server keeps, so Save has something to save.
  bool get _notifyChanged {
    final s = _notify;
    return s != null &&
        (_pushUser.text.trim() != s.pushoverUser ||
            _appToken.text.trim().isNotEmpty ||
            _onDaily != s.onDaily ||
            _onImport != s.onImport ||
            _onFetch != s.onFetch ||
            _onBackup != s.onBackup);
  }

  Future<void> _saveNotify() async {
    final patch = <String, Object?>{
      'pushover_user': _pushUser.text.trim(),
      if (_appToken.text.trim().isNotEmpty) 'app_token': _appToken.text.trim(),
      'on_daily': _onDaily,
      'on_import': _onImport,
      'on_fetch': _onFetch,
      'on_backup': _onBackup,
    };
    await _run(
      () => widget.account.saveNotifications(patch),
      context.tr('app.account.notification_settings_saved'),
    );
    _appToken.clear();
  }

  @override
  Widget build(BuildContext context) {
    final me = _me;
    final theme = Theme.of(context);
    return PrefPage(
      title: context.tr('app.hub.account'),
      children: [
        if (_busy || _loading) const LinearProgressIndicator(),
        if (_problem != null) ...[
          PrefNote(_problem!),
          // trying again cannot help a phone that is not paired
          if (widget.account.available)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  onPressed: _loading ? null : _load,
                  child: Text(context.tr('common.source.retry')),
                ),
              ),
            ),
        ],
        if (me != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                _Avatar(name: me.username, file: me.avatar),
                const SizedBox(height: 12),
                BreakableText(me.username, style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _newPicture,
                      icon: const Icon(Ti.camera),
                      label: Text(context.tr('app.account.change_picture')),
                    ),
                    // the screen's buttons are of two weights only: the filled one saves, every other press is
                    // outlined (F-047)
                    if (me.avatar.isNotEmpty)
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _run(
                                widget.account.clearAvatar,
                                context.tr('app.account.picture_removed'),
                              ),
                        child: Text(context.tr('common.action.remove.label')),
                      ),
                  ],
                ),
              ],
            ),
          ),
          PrefGroup(
            title: context.tr('app.hub.you'),
            children: [
              ListTile(
                leading: const Icon(Ti.idBadge),
                title: Text(context.tr('app.account.your_name')),
                subtitle: BreakableText(me.username),
                onTap: _rename,
              ),
              ListTile(
                leading: const Icon(Ti.password),
                title: Text(context.tr('account.password.label')),
                subtitle: me.mustChangePassword
                    ? Text(
                        context.tr(
                          'app.account.an_admin_chose_this_password_choose',
                        ),
                      )
                    : null,
                onTap: _password,
              ),
            ],
          ),
        ],
        if (_notify != null)
          PrefGroup(
            title: context.tr('app.hub.tell_me'),
            footer: context.tr('app.account.pushover_sends_a_note_to_your'),
            children: [
              AppSwitchRow(
                title: Text(context.tr('app.account.daily_review_is_ready')),
                value: _onDaily,
                onChanged: (v) => setState(() => _onDaily = v),
              ),
              AppSwitchRow(
                title: Text(context.tr('app.account.an_import_is_waiting')),
                value: _onImport,
                onChanged: (v) => setState(() => _onImport = v),
              ),
              AppSwitchRow(
                title: Text(
                  context.tr('app.account.a_metadata_fetch_finished'),
                ),
                value: _onFetch,
                onChanged: (v) => setState(() => _onFetch = v),
              ),
              AppSwitchRow(
                title: Text(context.tr('app.account.a_backup_finished')),
                value: _onBackup,
                onChanged: (v) => setState(() => _onBackup = v),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(prefInset, 12, prefInset, 4),
                child: AppTextField(
                  // beside a password field, whose label always stands above: one form, one label style
                  floatingLabel: FloatingLabelBehavior.always,
                  textCapitalization: TextCapitalization.none,
                  controller: _pushUser,
                  label: context.tr('account.notify.user.label'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (!_notify!.serverAppToken)
                Padding(
                  // 16 below the user key: the token's label stands on its border
                  padding: const EdgeInsets.fromLTRB(
                    prefInset,
                    12,
                    prefInset,
                    4,
                  ),
                  child: PasswordField(
                    controller: _appToken,
                    label: context.tr('app.account.pushover_app_token'),
                    onChanged: (_) => setState(() {}),
                    helperText: _notify!.hasAppToken
                        ? context.tr('app.account.one_is_saved_type_a_new')
                        : null,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: prefInset,
                  vertical: 16,
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // off until something differs from what is saved: a button that looks ready with nothing
                    // to save teaches the reader to stop reading it
                    FilledButton(
                      onPressed: _busy || !_notifyChanged ? null : _saveNotify,
                      child: Text(context.tr('common.action.save.label')),
                    ),
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                              widget.account.testNotification,
                              context.tr('app.account.a_test_note_was_sent'),
                            ),
                      child: Text(context.tr('account.notify.test.action')),
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// The reader's picture as a circle, or their initial where there is none.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.file});

  final String name;
  final String file;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = CircleAvatar(
      radius: 48,
      backgroundColor: scheme.primaryContainer,
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: Theme.of(context).textTheme.headlineMedium
            ?.copyWith(color: scheme.onPrimaryContainer),
      ),
    );
    final covers = CoverScope.of(context);
    if (file.isEmpty || covers == null) return initial;
    return FutureBuilder<File?>(
      future: pictureFor(
        covers,
        file,
        96,
        96,
        MediaQuery.devicePixelRatioOf(context),
      ),
      builder: (context, snap) {
        final f = snap.data;
        if (f == null) return initial;
        return ClipOval(
          child: Image.file(
            f,
            width: 96,
            height: 96,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => initial,
          ),
        );
      },
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.account});

  final AccountService account;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_next.text != _again.text) {
      setState(() => _error = context.tr('app.account.the_two_do_not_match'));
      return;
    }
    setState(() => _busy = true);
    final r = await widget.account.changePassword(_current.text, _next.text);
    if (!mounted) return;
    if (r.ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = r.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('account.password.label')),
    content: DialogFields(
      children: [
        PasswordField(
          key: const ValueKey('password-current'),
          controller: _current,
          autofocus: true,
          label: context.tr('app.account.current_password'),
          onChanged: (_) => setState(() {}),
        ),
        PasswordField(
          key: const ValueKey('password-new'),
          controller: _next,
          label: context.tr('app.account.new_password'),
          onChanged: (_) => setState(() {}),
        ),
        PasswordField(
          key: const ValueKey('password-again'),
          controller: _again,
          label: context.tr('app.account.new_password_again'),
          errorText: _error,
          onChanged: (_) => setState(() {}),
        ),
      ],
    ),
    actions: [
      DialogKeys(
        label: context.tr('account.password.label'),
        action: context.tr('settings.languages.iso.change.label'),
        // lit once each box holds something: there is then a password to change to
        armed:
            _current.text.isNotEmpty &&
            _next.text.isNotEmpty &&
            _again.text.isNotEmpty,
        // nothing to press while the server is answering
        onSave: _busy ? null : _submit,
        onDiscard: () => Navigator.pop(context, false),
      ),
    ],
  );
}
