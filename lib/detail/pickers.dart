import 'package:tippani/theme/icon_sizes.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../screens/quote_form_screen.dart' show quoteColour, quoteColourName;
import '../theme/tabler.dart';
import '../widgets/combo_field.dart' show rankOptions;
import '../account/prefs_effects.dart';
import '../library/models.dart' show quoteColors;
import 'anchored_popup.dart';
import '../widgets/large_text.dart';

/// The colour categories by name, in a list floating beside the field. Choosing one closes it and returns the token.
/// A colour the reader hid in Settings is left out unless it is the one the quote already wears.
Future<String?> pickColour(BuildContext anchor, String current) =>
    showAnchoredPopup<String>(
      anchor,
      width: 260,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            _Heading(ctx.tr('app.detail.category')),
            for (final c in quoteColors)
              if (c == current || !PrefsEffects.current.colourHidden(c))
                ListTile(
                  key: ValueKey('colour-$c'),
                  dense: true,
                  selected: c == current,
                  leading: CircleAvatar(
                    radius: 10,
                    backgroundColor: quoteColour(c),
                  ),
                  title: Text(quoteColourName(c)),
                  trailing: c == current
                      ? Icon(
                          Ti.check,
                          size: IconSizes.inline,
                          color: scheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(ctx).pop(c),
                ),
          ],
        );
      },
    );

/// A searchable list that closes on a choice. An empty string is the "none" row (when [none] is given); a dismissed
/// popup returns null, which is not the same thing and changes nothing.
Future<String?> pickOne(
  BuildContext anchor, {
  required String title,
  required List<String> options,
  required String current,
  String? none,
}) => showAnchoredPopup<String>(
  anchor,
  builder: (ctx) => _Searchable(
    title: title,
    options: options,
    chosen: [if (current.isNotEmpty) current],
    multi: false,
    none: none,
    onChosen: (v) => Navigator.of(ctx).pop(v.isEmpty ? '' : v.first),
  ),
);

/// A searchable list where several can be ticked, and a name not in it can be added. Each tap reports the whole list
/// at once through [onChanged], so the row behind the popup shows the draft as it grows; the popup closes on an outside
/// tap or Escape, and nothing is stored until the row's own tick.
Future<void> pickMany(
  BuildContext anchor, {
  required String title,
  required List<String> options,
  required List<String> chosen,
  required ValueChanged<List<String>> onChanged,
  String? createLabel,
}) => showAnchoredPopup<void>(
  anchor,
  builder: (ctx) => _Searchable(
    title: title,
    options: options,
    chosen: chosen,
    multi: true,
    onChosen: onChanged,
    allowCreate: true,
    createLabel: createLabel,
  ),
);

/// Two or more short boxes in a popup, for a field made of parts (chapter and place in a book). Every keystroke is
/// reported, so the row shows the draft; there is no Done, the row's tick is the one confirm.
Future<void> editParts(
  BuildContext anchor, {
  required String title,
  required List<({String label, String hint, String value})> parts,
  required ValueChanged<List<String>> onChanged,
}) => showAnchoredPopup<void>(
  anchor,
  builder: (ctx) {
    final values = [for (final p in parts) p.value];
    final controllers = [
      for (final p in parts) TextEditingController(text: p.value),
    ];
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        _Heading(title),
        for (var i = 0; i < parts.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              key: ValueKey('part-${parts[i].label}'),
              controller: controllers[i],
              autofocus: i == 0,
              textCapitalization: TextCapitalization.none,
              decoration: InputDecoration(
                labelText: parts[i].label,
                hintText: parts[i].hint,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) {
                values[i] = v;
                onChanged(List.of(values));
              },
            ),
          ),
      ],
    );
  },
);

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        letterSpacing: 0.8,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class _Searchable extends StatefulWidget {
  const _Searchable({
    required this.title,
    required this.options,
    required this.chosen,
    required this.multi,
    required this.onChosen,
    this.none,
    this.allowCreate = false,
    this.createLabel,
  });

  final String title;
  final List<String> options;
  final List<String> chosen;
  final bool multi;
  final ValueChanged<List<String>> onChosen;
  final String? none;
  final bool allowCreate;
  final String? createLabel;

  @override
  State<_Searchable> createState() => _SearchableState();
}

class _SearchableState extends State<_Searchable> {
  final _q = TextEditingController();
  late List<String> _chosen = List.of(widget.chosen);

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  bool _has(String o) => _chosen.any((c) => c.toLowerCase() == o.toLowerCase());

  void _toggle(String o) {
    setState(() {
      _chosen = _has(o)
          ? [
              for (final c in _chosen)
                if (c.toLowerCase() != o.toLowerCase()) c,
            ]
          : [..._chosen, o];
    });
    widget.onChosen(_chosen);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final all = [
      ...widget.options,
      for (final c in _chosen)
        if (!widget.options.any((o) => o.toLowerCase() == c.toLowerCase())) c,
    ];
    final shown = rankOptions(_q.text, all);
    final typed = _q.text.trim();
    final canCreate =
        widget.allowCreate &&
        typed.isNotEmpty &&
        !all.any((o) => o.toLowerCase() == typed.toLowerCase());
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            key: const ValueKey('picker-search'),
            controller: _q,
            autofocus: true,
            textCapitalization: TextCapitalization.none,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Ti.search, size: IconSizes.inline),
              hintText: widget.title,
              hintMaxLines: hintLines(context),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              if (widget.none != null && typed.isEmpty)
                ListTile(
                  dense: true,
                  title: Text(widget.none!),
                  onTap: () => widget.onChosen(const []),
                ),
              if (canCreate)
                ListTile(
                  key: const ValueKey('picker-create'),
                  dense: true,
                  leading: const Icon(Ti.plus, size: IconSizes.inline),
                  title: Text(context.tr('app.detail.create_x', {'x': typed})),
                  onTap: () {
                    if (widget.multi) {
                      _toggle(typed);
                      _q.clear();
                    } else {
                      widget.onChosen([typed]);
                    }
                  },
                ),
              for (final o in shown)
                ListTile(
                  dense: true,
                  selected: _has(o),
                  leading: widget.multi
                      ? Icon(
                          _has(o) ? Ti.check : Ti.plus,
                          size: IconSizes.inline,
                          color: _has(o) ? scheme.primary : scheme.outline,
                        )
                      : null,
                  title: Text(o),
                  trailing: !widget.multi && _has(o)
                      ? Icon(
                          Ti.check,
                          size: IconSizes.inline,
                          color: scheme.primary,
                        )
                      : null,
                  onTap: () => widget.multi ? _toggle(o) : widget.onChosen([o]),
                ),
              if (shown.isEmpty && !canCreate)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(context.tr('app.detail.nothing_matches')),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
