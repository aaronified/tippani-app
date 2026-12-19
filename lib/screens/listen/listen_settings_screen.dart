import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/listen_prefs.dart';
import '../../theme/material_surface.dart';
import 'listen_format.dart';
import 'speech_check_screen.dart';
import '../../theme/tabler.dart';

/// Server tab > Audiobookshelf > Listening: what the player and the downloads do. The player's own sheet holds the same
/// jump and bar choices for use mid-book; these are the ones that are not for mid-book.
class ListenSettingsScreen extends StatelessWidget {
  const ListenSettingsScreen({super.key, required this.kit});

  final ListenKit kit;

  @override
  Widget build(BuildContext context) {
    final p = kit.prefs;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.listen.settings_title'))),
      body: UnderTheBar(
        builder: (context) => ListenableBuilder(
          listenable: p,
          builder: (context, _) => ListView(
            padding: PageHead.under(context),
            children: [
              _Heading(context.tr('app.listen.settings_playing')),
              _Jump(
                title: context.tr('app.listen.jump_back_time'),
                value: p.jumpBack,
                onChanged: p.setJumpBack,
              ),
              _Jump(
                title: context.tr('app.listen.jump_forward_time'),
                value: p.jumpForward,
                onChanged: p.setJumpForward,
              ),
              SwitchListTile(
                title: Text(context.tr('app.listen.auto_rewind')),
                // kept as "turned off" so a stored choice reads the same; shown as what it does when on
                value: !p.disableAutoRewind,
                onChanged: (on) => p.setDisableAutoRewind(!on),
              ),
              SwitchListTile(
                title: Text(context.tr('app.listen.fade_before_sleep')),
                value: !p.disableFade,
                onChanged: (on) => p.setDisableFade(!on),
              ),
              _Heading(context.tr('app.listen.car_heading')),
              _Choice(
                key: const ValueKey('car-back'),
                title: context.tr('app.listen.car_back'),
                value: p.carBack,
                values: ListenPrefs.carButtons,
                label: (v) => context.tr('app.listen.car_btn_$v'),
                onChanged: p.setCarBack,
              ),
              _Choice(
                key: const ValueKey('car-forward'),
                title: context.tr('app.listen.car_forward'),
                value: p.carForward,
                values: ListenPrefs.carButtons,
                label: (v) => context.tr('app.listen.car_btn_$v'),
                onChanged: p.setCarForward,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  context.tr('app.listen.car_note'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              _Choice(
                key: const ValueKey('car-seek'),
                title: context.tr('app.listen.car_seek'),
                value: p.carSeek,
                values: const ['chapter', 'book'],
                label: (v) => context.tr('app.listen.car_seek_$v'),
                onChanged: p.setCarSeek,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  context.tr('app.listen.car_seek_note'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              _Heading(context.tr('app.listen.settings_bookmarks')),
              _Window(
                title: context.tr('app.listen.window_before'),
                value: p.windowBefore,
                onChanged: p.setWindowBefore,
              ),
              _Window(
                title: context.tr('app.listen.window_after'),
                value: p.windowAfter,
                onChanged: p.setWindowAfter,
              ),
              SwitchListTile(
                title: Text(context.tr('app.listen.allow_online_speech')),
                subtitle: Text(
                  context.tr('app.listen.allow_online_speech_note'),
                ),
                value: p.allowOnlineSpeech,
                onChanged: p.setAllowOnlineSpeech,
              ),
              ListTile(
                leading: const Icon(Ti.microphone),
                title: Text(context.tr('app.speech.title')),
                subtitle: Text(context.tr('app.speech.entry_note')),
                trailing: const Icon(Ti.chevronRight),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SpeechCheckScreen(kit: kit),
                  ),
                ),
              ),
              _Heading(context.tr('app.listen.settings_widgets')),
              SwitchListTile(
                title: Text(context.tr('app.listen.widget_mono')),
                subtitle: Text(context.tr('app.listen.widget_mono_note')),
                value: p.widgetMonochrome,
                onChanged: p.setWidgetMonochrome,
              ),
              _Heading(context.tr('app.listen.settings_downloads')),
              SwitchListTile(
                title: Text(context.tr('app.listen.wifi_only')),
                subtitle: Text(context.tr('app.listen.wifi_only_note')),
                value: p.wifiOnly,
                onChanged: p.setWifiOnly,
              ),
              ListTile(
                title: Text(context.tr('app.listen.storage_limit')),
                subtitle: Text(context.tr('app.listen.storage_limit_note')),
                trailing: DropdownButton<int>(
                  icon: const Icon(Ti.chevronDown),
                  value: ListenPrefs.storageChoices.contains(p.storageGb)
                      ? p.storageGb
                      : 5,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final g in ListenPrefs.storageChoices)
                      DropdownMenuItem(
                        value: g,
                        child: Text(bytesLabel(g * 1024 * 1024 * 1024)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) p.setStorageGb(v);
                  },
                ),
              ),
              SwitchListTile(
                title: Text(context.tr('app.listen.delete_after_finishing')),
                subtitle: Text(
                  context.tr('app.listen.delete_after_finishing_note'),
                ),
                value: p.deleteAfterFinishing,
                onChanged: p.setDeleteAfterFinishing,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    required this.onChanged,
  });
  final String title, value;
  final List<String> values;
  final String Function(String) label;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    trailing: DropdownButton<String>(
      icon: const Icon(Ti.chevronDown),
      value: values.contains(value) ? value : values.first,
      underline: const SizedBox.shrink(),
      items: [
        for (final v in values)
          DropdownMenuItem(value: v, child: Text(label(v))),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
  );
}

class _Jump extends StatelessWidget {
  const _Jump({
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    trailing: DropdownButton<int>(
      icon: const Icon(Ti.chevronDown),
      value: ListenPrefs.jumpChoices.contains(value) ? value : 10,
      underline: const SizedBox.shrink(),
      items: [
        for (final s in ListenPrefs.jumpChoices)
          DropdownMenuItem(value: s, child: Text(jumpLabel(s))),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
  );
}

class _Window extends StatelessWidget {
  const _Window({
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    trailing: DropdownButton<int>(
      icon: const Icon(Ti.chevronDown),
      value: ListenPrefs.windowChoices.contains(value) ? value : 90,
      underline: const SizedBox.shrink(),
      items: [
        for (final s in ListenPrefs.windowChoices)
          DropdownMenuItem(
            value: s,
            child: Text(context.tr('app.listen.seconds_short', {'n': s})),
          ),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
  );
}
