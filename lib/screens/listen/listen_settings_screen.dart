import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/listen_prefs.dart';
import '../prefs_widgets.dart';
import 'listen_format.dart';
import 'speech_check_screen.dart';
import '../../theme/tabler.dart';
import '../../widgets/toggles.dart';

/// Settings > Audiobooks and voice > Listening: what the player and the downloads do. The player's own sheet holds the
/// same jump and bar choices for use mid-book; these are the ones that are not for mid-book.
///
/// It is drawn as every other settings page is: titled groups on cards ([PrefGroup]), and a choice of a few values is a
/// [ChoiceTile] that says the value in force under its name, not a dropdown at the row's end whose width follows the
/// longest word (F-047, F-048).
class ListenSettingsScreen extends StatelessWidget {
  const ListenSettingsScreen({
    super.key,
    required this.kit,
    this.atDownloads = false,
  });

  final ListenKit kit;

  /// Opened from a download that names a setting here: the page starts at the Downloads group.
  final bool atDownloads;

  @override
  Widget build(BuildContext context) {
    final p = kit.prefs;
    String seconds(int s) => context.tr('app.listen.seconds_short', {'n': s});
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => PrefPage(
        title: context.tr('app.listen.settings_title'),
        buildAll: atDownloads,
        children: [
          PrefGroup(
            title: context.tr('app.listen.settings_playing'),
            children: [
              _choice(
                context,
                title: context.tr('app.listen.jump_back_time'),
                value: p.jumpBack,
                values: ListenPrefs.jumpChoices,
                fallback: 10,
                label: (s) => jumpLabel(context.tr, s),
                onChanged: p.setJumpBack,
              ),
              _choice(
                context,
                title: context.tr('app.listen.jump_forward_time'),
                value: p.jumpForward,
                values: ListenPrefs.jumpChoices,
                fallback: 10,
                label: (s) => jumpLabel(context.tr, s),
                onChanged: p.setJumpForward,
              ),
              AppSwitchRow(
                title: Text(context.tr('app.listen.auto_rewind')),
                // kept as "turned off" so a stored choice reads the same; shown as what it does when on
                value: !p.disableAutoRewind,
                onChanged: (on) => p.setDisableAutoRewind(!on),
              ),
              AppSwitchRow(
                title: Text(context.tr('app.listen.fade_before_sleep')),
                value: !p.disableFade,
                onChanged: (on) => p.setDisableFade(!on),
              ),
            ],
          ),
          PrefGroup(
            title: context.tr('app.listen.car_heading'),
            footer: context.tr('app.listen.car_note'),
            children: [
              _choice(
                context,
                key: const ValueKey('car-back'),
                title: context.tr('app.listen.car_back'),
                value: p.carBack,
                values: ListenPrefs.carButtons,
                fallback: ListenPrefs.carButtons.first,
                label: (v) => context.tr('app.listen.car_btn_$v'),
                onChanged: p.setCarBack,
              ),
              _choice(
                context,
                key: const ValueKey('car-forward'),
                title: context.tr('app.listen.car_forward'),
                value: p.carForward,
                values: ListenPrefs.carButtons,
                fallback: ListenPrefs.carButtons.first,
                label: (v) => context.tr('app.listen.car_btn_$v'),
                onChanged: p.setCarForward,
              ),
              _choice(
                context,
                key: const ValueKey('car-seek'),
                title: context.tr('app.listen.car_seek'),
                subtitle: context.tr('app.listen.car_seek_note'),
                value: p.carSeek,
                values: const ['chapter', 'book'],
                fallback: 'chapter',
                label: (v) => context.tr('app.listen.car_seek_$v'),
                onChanged: p.setCarSeek,
              ),
            ],
          ),
          PrefGroup(
            title: context.tr('app.listen.settings_bookmarks'),
            children: [
              _choice(
                context,
                title: context.tr('app.listen.window_before'),
                value: p.windowBefore,
                values: ListenPrefs.windowChoices,
                fallback: 90,
                label: seconds,
                onChanged: p.setWindowBefore,
              ),
              _choice(
                context,
                title: context.tr('app.listen.window_after'),
                value: p.windowAfter,
                values: ListenPrefs.windowChoices,
                fallback: 90,
                label: seconds,
                onChanged: p.setWindowAfter,
              ),
              AppSwitchRow(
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
            ],
          ),
          PrefGroup(
            title: context.tr('app.listen.settings_widgets'),
            children: [
              AppSwitchRow(
                title: Text(context.tr('app.listen.widget_mono')),
                subtitle: Text(context.tr('app.listen.widget_mono_note')),
                value: p.widgetMonochrome,
                onChanged: p.setWidgetMonochrome,
              ),
            ],
          ),
          _atDownloads(
            PrefGroup(
              title: context.tr('app.listen.settings_downloads'),
              children: [
                AppSwitchRow(
                  title: Text(context.tr('app.listen.wifi_only')),
                  subtitle: Text(context.tr('app.listen.wifi_only_note')),
                  value: p.wifiOnly,
                  onChanged: p.setWifiOnly,
                ),
                _choice(
                  context,
                  title: context.tr('app.listen.storage_limit'),
                  subtitle: context.tr('app.listen.storage_limit_note'),
                  value: p.storageGb,
                  values: ListenPrefs.storageChoices,
                  fallback: 5,
                  label: (g) => bytesLabel(g * 1024 * 1024 * 1024),
                  onChanged: p.setStorageGb,
                ),
                AppSwitchRow(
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
        ],
      ),
    );
  }

  Widget _atDownloads(Widget group) =>
      atDownloads ? Revealed(child: group) : group;

  /// One of a few values, as Settings offers every such choice. A stored value no longer offered reads as [fallback].
  static Widget _choice<T>(
    BuildContext context, {
    Key? key,
    required String title,
    String? subtitle,
    required T value,
    required List<T> values,
    required T fallback,
    required String Function(T) label,
    required ValueChanged<T> onChanged,
  }) => ChoiceTile<T>(
    key: key,
    title: title,
    subtitle: subtitle,
    value: values.contains(value) ? value : fallback,
    choices: [for (final v in values) Choice(v, label(v))],
    onChanged: onChanged,
  );
}
