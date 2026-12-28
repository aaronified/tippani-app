import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/listen_scope.dart';
import '../../listen/player/listen_prefs.dart';
import '../prefs_widgets.dart';
import '../read_aloud_settings_screen.dart';
import '../settings/clips_page.dart';
import '../settings/settings_rows.dart';
import 'book_files_section.dart';
import 'listen_format.dart';
import '../../theme/tabler.dart';
import '../../widgets/toggles.dart';

/// Settings > Listening: the player, the car, the downloads, and bookmarks and voice. The player's own sheet holds the
/// same jump and bar choices for use mid-book.
///
/// It is drawn as every other settings page is: titled groups on cards ([PrefGroup]), and a choice of a few values is a
/// [ChoiceTile] that says the value in force under its name, not a dropdown at the row's end whose width follows the
/// longest word (F-047, F-048).
class ListenSettingsScreen extends StatelessWidget {
  const ListenSettingsScreen({
    super.key,
    required this.kit,
    this.atDownloads = false,
    this.focus,
  });

  final ListenKit kit;

  /// Opened from a download that names a setting here: the page starts at the Downloads group.
  final bool atDownloads;

  /// The row asked for by name, brought into view and lit.
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final p = kit.prefs;
    String seconds(int s) => context.tr('app.listen.seconds_short', {'n': s});
    final connection = ListenScope.of(context)?.openAbsSettings;
    Widget toggle(
      String id,
      String title,
      bool value,
      ValueChanged<bool> onChanged, {
      String? note,
    }) => Marked(
      id,
      child: AppSwitchRow(
        title: Text(context.tr(title)),
        subtitle: note == null ? null : Text(context.tr(note)),
        value: value,
        onChanged: onChanged,
      ),
    );
    void push(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => SettingsPage(
        title: context.tr('app.hub.listening'),
        focus: focus,
        buildAll: atDownloads,
        children: [
          PrefGroup(
            title: context.tr('app.hub.player'),
            children: [
              Marked(
                'jump_back',
                child: _choice(
                  context,
                  title: context.tr('app.hub.jump_back'),
                  value: p.jumpBack,
                  values: ListenPrefs.jumpChoices,
                  fallback: 10,
                  label: (s) => jumpLabel(context.tr, s),
                  onChanged: p.setJumpBack,
                ),
              ),
              Marked(
                'jump_forward',
                child: _choice(
                  context,
                  title: context.tr('app.hub.jump_forward'),
                  value: p.jumpForward,
                  values: ListenPrefs.jumpChoices,
                  fallback: 10,
                  label: (s) => jumpLabel(context.tr, s),
                  onChanged: p.setJumpForward,
                ),
              ),
              // the two are kept as "turned off" so a stored choice reads the same; shown as what they do when on
              toggle(
                'step_back',
                'app.hub.step_back',
                !p.disableAutoRewind,
                (on) => p.setDisableAutoRewind(!on),
              ),
              toggle(
                'fade',
                'app.hub.fade',
                !p.disableFade,
                (on) => p.setDisableFade(!on),
              ),
              toggle('total', 'app.hub.total', p.totalTrack, p.setTotalTrack),
              toggle(
                'chapter',
                'app.hub.chapter',
                p.chapterTrack,
                p.setChapterTrack,
              ),
              toggle(
                'scale',
                'app.hub.scale',
                p.scaleBySpeed,
                p.setScaleBySpeed,
              ),
            ],
          ),
          PrefGroup(
            title: context.tr('app.hub.car'),
            footer: context.tr('app.listen.car_note'),
            children: [
              Marked(
                'car_left',
                child: _choice(
                  context,
                  key: const ValueKey('car-back'),
                  title: context.tr('app.listen.car_back'),
                  value: p.carBack,
                  values: ListenPrefs.carButtons,
                  fallback: ListenPrefs.carButtons.first,
                  label: (v) => context.tr('app.listen.car_btn_$v'),
                  onChanged: p.setCarBack,
                ),
              ),
              Marked(
                'car_right',
                child: _choice(
                  context,
                  key: const ValueKey('car-forward'),
                  title: context.tr('app.listen.car_forward'),
                  value: p.carForward,
                  values: ListenPrefs.carButtons,
                  fallback: ListenPrefs.carButtons.first,
                  label: (v) => context.tr('app.listen.car_btn_$v'),
                  onChanged: p.setCarForward,
                ),
              ),
              Marked(
                'car_seek',
                child: _choice(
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
              ),
            ],
          ),
          _atDownloads(
            BookFilesBuilder(
              builder: (context, files, _) => ListenableBuilder(
                listenable: kit.player,
                builder: (context, _) {
                  final used =
                      kit.player.downloads.fold<int>(
                        0,
                        (a, d) => a + d.bytesDone,
                      ) +
                      files.fold<int>(0, (a, f) => a + f.bytes);
                  return PrefGroup(
                    title: context.tr('app.hub.downloads'),
                    children: [
                      toggle(
                        'wifi',
                        'app.hub.wifi',
                        p.wifiOnly,
                        p.setWifiOnly,
                        note: 'app.listen.wifi_only_note',
                      ),
                      Marked(
                        'storage',
                        child: _choice(
                          context,
                          title: context.tr('app.listen.storage_limit'),
                          subtitle:
                              '${context.tr('app.listen.storage_limit_note')}\n'
                              '${context.tr('app.hub.used', {'size': bytesLabel(used)})}',
                          value: p.storageGb,
                          values: ListenPrefs.storageChoices,
                          fallback: 5,
                          label: (g) => bytesLabel(g * 1024 * 1024 * 1024),
                          onChanged: p.setStorageGb,
                        ),
                      ),
                      toggle(
                        'delete_after',
                        'app.listen.delete_after_finishing',
                        p.deleteAfterFinishing,
                        p.setDeleteAfterFinishing,
                        note: 'app.listen.delete_after_finishing_note',
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          PrefGroup(
            title: context.tr('app.hub.bookmarks_voice'),
            children: [
              Marked(
                'kept_before',
                child: _choice(
                  context,
                  title: context.tr('app.hub.kept_before'),
                  value: p.windowBefore,
                  values: ListenPrefs.windowChoices,
                  fallback: 90,
                  label: seconds,
                  onChanged: p.setWindowBefore,
                ),
              ),
              Marked(
                'kept_after',
                child: _choice(
                  context,
                  title: context.tr('app.hub.kept_after'),
                  value: p.windowAfter,
                  values: ListenPrefs.windowChoices,
                  fallback: 90,
                  label: seconds,
                  onChanged: p.setWindowAfter,
                ),
              ),
              Marked(
                'clips',
                child: SettingsRow(
                  icon: Ti.microphone,
                  title: context.tr('app.hub.clips'),
                  subtitle: context.tr('app.hub.clips_note'),
                  onTap: () => push(ClipsPage(kit: kit)),
                ),
              ),
              Marked(
                'read_aloud',
                child: SettingsRow(
                  icon: Ti.speakerphone,
                  title: context.tr('speech.play.aria'),
                  subtitle: context.tr('app.hub.aloud_note'),
                  onTap: () => push(const ReadAloudSettingsScreen()),
                ),
              ),
            ],
          ),
          if (connection != null)
            PrefGroup(
              title: context.tr('app.hub.something_missing'),
              children: [
                Marked(
                  'abs_connection',
                  child: SettingsRow(
                    icon: Ti.headphones,
                    title: context.tr('app.hub.abs_connection'),
                    subtitle: context.tr('app.hub.abs_connection_note'),
                    onTap: () => connection(context),
                  ),
                ),
              ],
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
