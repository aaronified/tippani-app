import 'package:flutter/material.dart';

import '../../account/preferences.dart';
import '../../capture/photo_source.dart';
import '../../l10n/l10n.dart';
import '../../theme/tabler.dart';
import '../../theme/theme_choice.dart';
import '../../widgets/colour_swatch.dart';
import '../../widgets/toggles.dart';
import '../admin_widgets.dart' show say;
import '../materials_screen.dart';
import '../prefs_screens.dart';
import '../prefs_widgets.dart';
import '../quote_form_screen.dart' show quoteColour;
import '../theme_colours_screen.dart';
import '../widget_key_row.dart';
import 'settings_doors.dart';
import 'settings_rows.dart';

/// Settings > Look & language: the app's language, what it is made of and coloured with, how its words are set, and
/// what shows on the screen.
class LookPage extends StatelessWidget {
  const LookPage({super.key, required this.doors, this.focus});

  final SettingsDoors doors;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final h = doors.harness;
    return ListenableBuilder(
      listenable: doors.controller,
      builder: (context, _) {
        final paired = doors.controller.paired;
        final prefs = h.prefs == null ? null : PrefsScope.of(context);
        final l10n = L10nScope.of(context);
        final kit = h.listen;
        final account = h.account;
        return SettingsPage(
          title: context.tr('app.hub.look'),
          focus: focus,
          children: [
            if (prefs != null)
              PrefGroup(
                title: context.tr('app.hub.language'),
                children: [
                  Marked(
                    'language',
                    child: ChoiceTile<String>(
                      title: context.tr('app.hub.app_language'),
                      icon: Ti.language,
                      value: prefs.locale,
                      choices: [
                        Choice(
                          '',
                          context.tr('app.prefs.the_phone_s_own_language'),
                        ),
                        for (final c in l10n?.choices ?? const <LocaleChoice>[])
                          Choice(c.code, c.name),
                      ],
                      onChanged: (v) => savePrefs(context, {'locale': v}),
                    ),
                  ),
                ],
              ),
            PrefGroup(
              title: context.tr('app.hub.colours_materials'),
              children: [
                Marked('app_colours', child: _AppColours(h.themeChoice)),
                // there is no switch for it: saying so is the answer to someone looking for one
                Marked(
                  'light_dark',
                  child: SettingsNote(
                    context.tr('app.hub.light_dark'),
                    icon: Ti.eye,
                  ),
                ),
                if (prefs != null) ...[
                  Marked('material', child: MaterialSetTile(paired: paired)),
                  Marked(
                    'surfaces',
                    child: SettingsRow(
                      key: const ValueKey('open-materials'),
                      icon: Ti.layoutDashboard,
                      title: context.tr('app.hub.surfaces'),
                      subtitle: context.tr('app.hub.surfaces_note'),
                      onTap: () => SettingsDoors.push(
                        context,
                        MaterialsScreen(paired: paired),
                      ),
                    ),
                  ),
                  Marked(
                    'quote_colours',
                    child: SettingsRow(
                      icon: Ti.category,
                      title: context.tr('app.hub.quote_colours'),
                      subtitleWidget: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr('app.hub.quote_colours_note')),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final t in ServerPrefs.colourSlots)
                                if (!prefs.colourHidden(t))
                                  CircleAvatar(
                                    radius: 6,
                                    backgroundColor: quoteColour(t),
                                  ),
                            ],
                          ),
                        ],
                      ),
                      onTap: () =>
                          SettingsDoors.push(context, const ColoursScreen()),
                    ),
                  ),
                ],
              ],
            ),
            if (prefs != null) const TextSettings(),
            if (prefs != null || kit != null || (account != null && paired))
              PrefGroup(
                title: context.tr('app.hub.screen'),
                children: [
                  if (prefs != null)
                    Marked(
                      'tabs',
                      child: SettingsRow(
                        icon: Ti.carouselHorizontal,
                        title: context.tr('app.hub.tabs'),
                        subtitle: context.tr('app.hub.tabs_note'),
                        onTap: () =>
                            SettingsDoors.push(context, const SectionsScreen()),
                      ),
                    ),
                  if (kit != null)
                    Marked(
                      'widgets',
                      child: ListenableBuilder(
                        listenable: kit.prefs,
                        builder: (context, _) => AppSwitchRow(
                          secondary: const Icon(Ti.layoutGrid),
                          title: Text(context.tr('app.hub.widgets')),
                          subtitle: Text(context.tr('app.hub.widgets_note')),
                          value: kit.prefs.widgetMonochrome,
                          onChanged: kit.prefs.setWidgetMonochrome,
                        ),
                      ),
                    ),
                  if (account != null && paired)
                    Marked('widget_key', child: WidgetKeyRow(account: account)),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// The app's colours: the row opens them by name, and the dots under it choose one here.
class _AppColours extends StatefulWidget {
  const _AppColours(this.choice);

  final ThemeChoice choice;

  @override
  State<_AppColours> createState() => _AppColoursState();
}

class _AppColoursState extends State<_AppColours> {
  bool _busy = false;

  Future<void> _fromPhoto() async {
    if (_busy) return;
    setState(() => _busy = true);
    final read = await themeFromPhoto(widget.choice, DevicePhotos());
    if (!mounted) return;
    setState(() => _busy = false);
    if (!read) say(context, context.tr('app.theme.photo_failed'));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.choice,
    builder: (context, _) {
      final c = widget.choice;
      final plain = Theme.of(context).colorScheme.surfaceContainerHighest;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Ti.palette),
            title: Text(context.tr('app.theme.title')),
            trailing: const Icon(Ti.chevronRight),
            onTap: () =>
                SettingsDoors.push(context, ThemeColoursScreen(choice: c)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(prefInset - 5, 0, 8, 8),
            child: Wrap(
              children: [
                ColourSwatch(
                  key: const ValueKey('swatch-system'),
                  colour: plain,
                  icon: Ti.deviceMobile,
                  label: context.tr('app.theme.system'),
                  selected: c.source == 'system',
                  onTap: () => c.choose('system'),
                ),
                ColourSwatch(
                  key: const ValueKey('swatch-photo'),
                  colour: c.photoSeed ?? plain,
                  icon: Ti.photo,
                  label: context.tr('app.theme.photo'),
                  selected: c.source == 'photo',
                  onTap: _fromPhoto,
                ),
                for (final e in ThemeChoice.palettes.entries)
                  ColourSwatch(
                    key: ValueKey('swatch-${e.key}'),
                    colour: e.value,
                    label: context.tr('app.theme.palette_${e.key}'),
                    selected: c.source == e.key,
                    onTap: () => c.choose(e.key),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}
