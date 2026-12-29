import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../detail/detail_frame.dart';
import '../detail/image_viewer.dart';
import '../detail/inline_edit.dart';
import '../detail/link_chips.dart';
import '../l10n/l10n.dart';
import '../people/picture.dart';
import '../theme/danger.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../widgets/edge_fade_row.dart';
import 'library_widgets.dart' show MonogramCover;
import '../theme/elevation.dart';
import '../widgets/app_field.dart';

/// The same name always gets the same colour, so a face with no picture is still recognisable from one visit to the next.
Color faceColor(String name, {required bool dark}) {
  var h = 0;
  for (final u in name.codeUnits) {
    h = (h * 31 + u) % 360;
  }
  return HSLColor.fromAHSL(1, h.toDouble(), 0.32, dark ? 0.32 : 0.40).toColor();
}

/// The letters a face with no picture shows: the first letter of the first two words that start with one.
String initialsOf(String name) {
  final letters = RegExp(r'^[A-Za-z]');
  final out = [
    for (final w in name.trim().split(RegExp(r'\s+')))
      if (w.isNotEmpty && letters.hasMatch(w)) w[0],
  ];
  if (out.isEmpty) return name.trim().isEmpty ? '?' : name.trim()[0];
  return out.take(2).join().toUpperCase();
}

/// A face with no picture: the name's letters in a circle of the name's own colour.
class NameDisc extends StatelessWidget {
  const NameDisc(
    this.name, {
    super.key,
    required this.size,
    this.style,
    this.textScaler = TextScaler.noScaling,
  });

  final String name;
  final double size;
  final TextStyle? style;

  /// The letters stay the size the circle holds, unless the circle grows with the text.
  final TextScaler textScaler;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: faceColor(name, dark: theme.brightness == Brightness.dark),
      ),
      alignment: Alignment.center,
      child: Text(
        initialsOf(name),
        textScaler: textScaler,
        style: (style ?? theme.textTheme.titleMedium)?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The largest text scale a person's or character's name is drawn at in [PersonHero], however large the reader's
/// text is.
const headingMostScale = 1.3;

/// The popup's head: a large round picture (initials on the name's own colour when there is none) and, beside it, the
/// name and what follows it, both centred on the picture's height.
class PersonHero extends StatelessWidget {
  const PersonHero({
    super.key,
    required this.image,
    required this.name,
    required this.lines,
    this.viewerActions = const [],
    this.nameKey,
  });

  /// Marks the large name, so the sheet's header can wait until it has scrolled away before saying it again.
  final Key? nameKey;

  final String image, name;
  final List<String> lines;

  /// What the full-screen picture offers (change it, frame it); empty when the reader cannot edit.
  final List<ViewerAction> viewerActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // THE HEADING STOPS GROWING AT 1.3 TIMES, as Material holds its large titles and Android's own scaling grows big
    // type less than small (F-036). At 150% the picture took a third of the row and a long name ran nine lines down
    // the screen beside it; the name is already the largest text on the page, so growing it further bought no
    // reading and cost the page. The lines under it keep the reader's full size.
    final heading = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: headingMostScale);
    final size = heading.scale(88);
    final fallback = NameDisc(
      name,
      size: size,
      textScaler: heading,
      style: theme.textTheme.headlineSmall,
    );
    Widget face = fallback;
    if (image.isNotEmpty) {
      face = Semantics(
        button: true,
        label: context.tr('app.person.show_the_picture_of_name', {
          'name': name,
        }),
        child: GestureDetector(
          onTap: () => showImageViewer(
            context,
            title: name,
            actions: viewerActions,
            image: StoredPicture(
              name: image,
              fit: BoxFit.contain,
              radius: 20,
              fallback: const SizedBox.shrink(),
            ),
          ),
          child: StoredPicture(
            name: image,
            width: size,
            height: size,
            circle: true,
            fallback: fallback,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          face,
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  key: nameKey,
                  textScaler: heading,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final l in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      l,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One work on the strip: its cover (or the library's own glyph for "All works"), its title and a line under it.
class RailTile {
  const RailTile({
    required this.title,
    required this.line,
    this.cover = '',
    this.all = false,
  });

  final String title, line, cover;
  final bool all;
}

/// "All works" and then one tile per work, side by side, the chosen one outlined in the accent. Pressing a work picks it.
class WorksRail extends StatelessWidget {
  const WorksRail({
    super.key,
    required this.tiles,
    required this.selected,
    required this.onSelect,
  });

  /// The first tile is "All works".
  final List<RailTile> tiles;

  /// Index into [tiles].
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scale = MediaQuery.textScalerOf(context);
    final base = scale.scale(105);
    final titleStyle = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.2,
    );
    final lineStyle = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    // A TILE IS AS WIDE AS ITS LONGEST WORD NEEDS, so words are not cut in the middle. It stops at 1.6 times the
    // usual width: a word longer than that still breaks, as there is nowhere else for it to go.
    double widthOf(RailTile t) {
      var word = 0.0;
      for (final (text, style) in [
        // a title that runs past its two lines ends in a mark, which needs room after its last word
        (
          t.title.split(RegExp(r'\s+')).map((w) => '$w\u00a0…').join(' '),
          titleStyle,
        ),
        (t.line, lineStyle),
      ]) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: scale,
        )..layout();
        word = math.max(word, painter.minIntrinsicWidth);
        painter.dispose();
      }
      // the tile's own 8 each side
      return (word.ceilToDouble() + 16).clamp(base, base * 1.6);
    }

    return EdgeFade(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++)
                Padding(
                  padding: EdgeInsets.only(
                    right: i == tiles.length - 1 ? 0 : 6,
                  ),
                  child: SizedBox(
                    width: widthOf(tiles[i]),
                    child: Semantics(
                      button: true,
                      selected: i == selected,
                      child: Material(
                        elevation: Elevation.of(context),
                        shadowColor: Elevation.shadowOf(context),
                        color: i == selected
                            ? Color.alphaBlend(
                                scheme.primaryContainer.withValues(alpha: 0.45),
                                scheme.surfaceContainerHigh,
                              )
                            : scheme.surfaceContainerHigh,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            width: 2,
                            color: i == selected
                                ? scheme.primary
                                : Colors.transparent,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => onSelect(i),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _cover(context, tiles[i]),
                                const SizedBox(height: 4),
                                Text(
                                  tiles[i].title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: titleStyle,
                                ),
                                if (tiles[i].line.isNotEmpty)
                                  Text(tiles[i].line, style: lineStyle),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cover(BuildContext context, RailTile t) {
    final scheme = Theme.of(context).colorScheme;
    final s = MediaQuery.textScalerOf(context);
    final w = s.scale(51), h = s.scale(77);
    if (t.all) {
      // the whole tile's width: at a cover's width it read as a pale block pushed to one side
      return Container(
        width: double.infinity,
        height: h,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Icon(Ti.books, size: s.scale(26), color: scheme.onSurface),
      );
    }
    return StoredPicture(
      name: t.cover,
      width: w,
      height: h,
      radius: 5,
      // the work's own monogram, the same one its shelf and its page draw
      fallback: MonogramCover.titled(title: t.title, width: w, height: h),
    );
  }
}

/// An outlined pill under the page: a tool the reader reaches for now and then. [danger] draws it red, for the one
/// that deletes.
class ToolPill extends StatelessWidget {
  const ToolPill({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.danger = false,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // no colour of its own: the words wear the accent, as every other outlined button's do
    final color = danger ? dangerColor(context) : null;
    final style = OutlinedButton.styleFrom(
      foregroundColor: color,
      shape: const StadiumBorder(),
      side: BorderSide(color: color ?? scheme.outlineVariant),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    );
    // a pill with no icon leaves no room for one, or its words sit off to the right
    if (icon == null) {
      return OutlinedButton(
        onPressed: onPressed,
        style: style,
        child: Text(label),
      );
    }
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: IconSizes.inline),
      label: Text(label),
      style: style,
    );
  }
}

/// The tools row: pills that wrap, on the popup's side inset.
class ToolStrip extends StatelessWidget {
  const ToolStrip({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Wrap(spacing: 8, runSpacing: 8, children: children),
  );
}

/// The links as chips under their own caption, with a pencil on the caption that turns them into the stored text to edit.
class LinksSection extends StatefulWidget {
  const LinksSection({
    super.key,
    required this.value,
    required this.onSave,
    this.locked = false,
  });

  final String value;
  final Future<void> Function(String value) onSave;

  /// Kept on the server with no server to write to: the links are read, and draw no pencil.
  final bool locked;

  @override
  State<LinksSection> createState() => _LinksSectionState();
}

class _LinksSectionState extends State<LinksSection> {
  late final _c = TextEditingController(text: widget.value);
  bool _editing = false;

  @override
  void didUpdateWidget(LinksSection old) {
    super.didUpdateWidget(old);
    if (!_editing && old.value != widget.value) _c.text = widget.value;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final next = _c.text.trim();
    if (next == widget.value.trim()) {
      setState(() => _editing = false);
      return;
    }
    try {
      await widget.onSave(next);
    } on KeepOpen {
      return;
    }
    if (mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = context.tr('app.person.links');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailLabel(
          label,
          trailing: _editing
              ? ListenableBuilder(
                  listenable: _c,
                  builder: (_, _) => EditKeys(
                    label: label,
                    armed: _c.text.trim() != widget.value.trim(),
                    onSave: _save,
                    onDiscard: () => setState(() {
                      _c.text = widget.value;
                      _editing = false;
                    }),
                  ),
                )
              : widget.locked
              ? null
              : PencilKey(
                  label: label,
                  onPressed: () => setState(() => _editing = true),
                ),
        ),
        if (_editing)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AppTextField(
              controller: _c,
              autofocus: true,
              minLines: 2,
              maxLines: 6,
              keyboardType: TextInputType.url,
              textCapitalization: TextCapitalization.none,
            ),
          )
        else if (widget.value.trim().isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: NotSaid(style: theme.textTheme.bodyMedium),
          )
        else
          LinkChips(widget.value),
      ],
    );
  }
}

/// Alias list as the stored row shows it, and back: commas or lines separate names.
String joinAliases(List<String> a) => a.join(', ');

List<String> splitAliases(String text) {
  final out = <String>[];
  for (final p in text.split(RegExp(r'[,\n]'))) {
    final t = p.trim();
    if (t.isNotEmpty && !out.contains(t)) out.add(t);
  }
  return out;
}
