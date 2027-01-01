import 'package:flutter/material.dart';

import '../capture/photo_source.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/theme_choice.dart';
import 'prefs_widgets.dart';
import '../widgets/problem_note.dart';

/// Takes the app's colours from a picture the reader chooses. False where its colours could not be read; choosing none
/// changes nothing.
Future<bool> themeFromPhoto(ThemeChoice choice, PhotoSource photos) async {
  try {
    final path = await photos.choose();
    if (path != null) await choice.usePhoto(path);
    return true;
  } on Object {
    return false;
  }
}

/// Chooses where the app's colours come from: the phone's own (Material You, which follows the wallpaper), the colours of a
/// photo, or one of the app's palettes. The change shows at once, and stays on this phone.
class ThemeColoursScreen extends StatefulWidget {
  const ThemeColoursScreen({super.key, required this.choice, this.photos});

  final ThemeChoice choice;

  /// Where a photo comes from; null uses the phone's gallery.
  final PhotoSource? photos;

  @override
  State<ThemeColoursScreen> createState() => _ThemeColoursScreenState();
}

class _ThemeColoursScreenState extends State<ThemeColoursScreen> {
  late final PhotoSource _photos = widget.photos ?? DevicePhotos();
  bool _busy = false;
  String? _problem;

  Future<void> _fromPhoto() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final read = await themeFromPhoto(widget.choice, _photos);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!read) _problem = context.tr('app.theme.photo_failed');
    });
  }

  /// A strip of three colours that stand for a seed.
  Widget _swatch(Color seed) {
    final s = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Theme.of(context).brightness,
    );
    Widget dot(Color c) => Container(width: 18, height: 28, color: c);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [dot(s.primary), dot(s.secondaryContainer), dot(s.tertiary)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.choice,
      builder: (context, _) {
        final c = widget.choice;
        Widget tile({
          required String id,
          required String title,
          required String note,
          required Widget lead,
          VoidCallback? onTap,
          bool busy = false,
        }) {
          final chosen = c.source == id;
          // every row says whether it is the one in force, so a row not chosen does not read as a plain link
          return Semantics(
            inMutuallyExclusiveGroup: true,
            checked: chosen,
            child: ListTile(
              key: ValueKey('theme-$id'),
              leading: lead,
              title: Text(title),
              subtitle: note.isEmpty ? null : Text(note),
              trailing: Icon(
                chosen ? Ti.circleCheckFilled : Ti.circle,
                color: chosen ? scheme.primary : scheme.outline,
              ),
              onTap: busy ? null : onTap ?? () => c.choose(id),
            ),
          );
        }

        // drawn as every settings page is: groups on cards under the one heading style
        return PrefPage(
          title: context.tr('app.theme.title'),
          children: [
            PrefGroup(
              children: [
                tile(
                  id: 'system',
                  title: context.tr('app.theme.system'),
                  note: context.tr('app.theme.system_note'),
                  lead: const SizedBox(width: 54, child: Icon(Ti.palette)),
                ),
                tile(
                  id: 'photo',
                  title: context.tr('app.theme.photo'),
                  note: _busy
                      ? context.tr('app.theme.reading_photo')
                      : context.tr('app.theme.photo_note'),
                  lead: c.photoSeed == null
                      ? const SizedBox(width: 54, child: Icon(Ti.photo))
                      : _swatch(c.photoSeed!),
                  onTap: _fromPhoto,
                  // a second press while the picture is read does nothing, not even bring back the last photo's colours
                  busy: _busy,
                ),
                if (_problem != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      prefInset,
                      0,
                      prefInset,
                      12,
                    ),
                    child: ErrorLine(_problem!),
                  ),
              ],
            ),
            PrefGroup(
              title: context.tr('app.theme.palettes'),
              children: [
                for (final e in ThemeChoice.palettes.entries)
                  tile(
                    id: e.key,
                    title: context.tr('app.theme.palette_${e.key}'),
                    note: '',
                    lead: _swatch(e.value),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
