import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../account/preferences.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/section_heading.dart';

/// Saves [patch] to the account's preferences and tells the reader when the server refused it, in its words.
Future<void> savePrefs(BuildContext context, Map<String, Object?> patch) async {
  final source = PrefsScope.sourceOf(context);
  if (source == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final refusal = await source.save(patch);
  if (refusal != null) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(refusal)));
  }
}

/// The style a setting's name is drawn in, wherever it stands: a row's title, or the name above a slider, so the two
/// do not read as two kinds of thing on one card (F-048).
TextStyle? settingTitleStyle(BuildContext context) =>
    ListTileTheme.of(context).titleTextStyle ??
    Theme.of(context).listTileTheme.titleTextStyle ??
    Theme.of(context).textTheme.titleMedium;

/// The inner margin of a settings card: a list tile's own (the theme's `listTileTheme`), which every row built by hand
/// keeps too, so the words, fields, chips and slider tracks of a card start on one line.
const prefInset = 20.0;

/// The room above and below the words of a row on a settings card.
const prefRowPadding = 16.0;

/// The rows of a settings card: each keeps the same room above and below, however many lines it runs to, where a
/// list tile left to itself crowds a long row against the card's edges and floats a short one (#335).
class CardRows extends StatelessWidget {
  const CardRows({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ListTileTheme.merge(minVerticalPadding: prefRowPadding, child: child);
}

/// Sliders on a settings card: the track ends [prefInset] in from the card's edges, under the words above it, where
/// Material's own stops 24 in. The row keeps its 48 of height for the finger.
class CardSliders extends StatelessWidget {
  const CardSliders({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SliderTheme(
    data: SliderTheme.of(context).copyWith(overlayShape: const _CardOverlay()),
    child: child,
  );
}

/// Material insets a slider's track by half the width it says its halo takes: said here as the card's margin.
class _CardOverlay extends RoundSliderOverlayShape {
  const _CardOverlay() : super(overlayRadius: prefInset + 2);

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size(prefInset * 2, 48);
}

/// A titled group of settings in a rounded card, the way Settings draws its own.
class PrefGroup extends StatelessWidget {
  const PrefGroup({super.key, this.title, this.footer, required this.children});

  final String? title;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 16, 16, 8),
              // spaced capitals, as the headings on Home are: one heading style (#332)
              child: Text(title!.toUpperCase(), style: headingStyle(context)),
            ),
          SurfaceCard(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            clipBehavior: Clip.antiAlias,
            // every row starts at the card's edge, a row that is not a list tile too
            child: CardRows(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 8, 24, 0),
              child: Text(
                footer!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One option in [ChoiceTile].
class Choice<T> {
  const Choice(this.value, this.label, [this.hint]);

  final T value;
  final String label;
  final String? hint;
}

/// A setting with a few named values: shows the one in force, and a sheet to pick another.
class ChoiceTile<T> extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    required this.value,
    required this.choices,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final T value;
  final List<Choice<T>> choices;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = choices.where((c) => c.value == value).firstOrNull;
    return ListTile(
      leading: icon == null ? null : Icon(icon),
      title: Text(title),
      // the value in force first, on a line of its own; what helps choose stands apart under it, smaller
      subtitle: current == null || subtitle == null
          ? Text(current?.label ?? subtitle ?? '')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(current.label),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
      trailing: const Icon(Ti.chevronDown),
      onTap: () async {
        final picked = await showModalBottomSheet<T>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (ctx) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  RadioGroup<T>(
                    groupValue: value,
                    onChanged: (v) {
                      if (v != null) Navigator.of(ctx).pop(v);
                    },
                    child: Column(
                      children: [
                        for (final c in choices)
                          RadioListTile<T>(
                            value: c.value,
                            title: Text(c.label),
                            subtitle: c.hint == null ? null : Text(c.hint!),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        if (picked != null && picked != value) onChanged(picked);
      },
    );
  }
}

/// A dial that moves through fixed steps: percentages (75, 100, 125...), or values named by [words].
class StepTile extends StatelessWidget {
  const StepTile({
    super.key,
    required this.title,
    this.icon,
    required this.steps,
    required this.value,
    required this.onChanged,
    this.words,
  });

  final String title;
  final IconData? icon;
  final List<int> steps;
  final int value;
  final ValueChanged<int> onChanged;

  /// What a step is called; null draws it as a percentage.
  final String Function(int step)? words;

  @override
  Widget build(BuildContext context) {
    final i = steps.contains(value) ? steps.indexOf(value) : steps.indexOf(100);
    String named(int step) => words?.call(step) ?? '$step%';
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: prefInset),
            child: Row(
              children: [
                if (icon != null) ...[Icon(icon), const SizedBox(width: 16)],
                Expanded(child: Text(title, style: settingTitleStyle(context))),
                Text(
                  named(steps[i]),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
          ),
          CardSliders(
            child: Slider(
              value: i.toDouble(),
              min: 0,
              max: (steps.length - 1).toDouble(),
              divisions: steps.length - 1,
              label: named(steps[i]),
              semanticFormatterCallback: (_) => named(steps[i]),
              onChanged: (v) {
                final next = steps[v.round()];
                if (next != steps[i]) onChanged(next);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A heading and body shown when something cannot be done (no server, say).
class PrefNote extends StatelessWidget {
  const PrefNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// A page of settings: the title, and the children in a list that keeps clear of the system bars.
class PrefPage extends StatelessWidget {
  const PrefPage({
    super.key,
    required this.title,
    required this.children,
    this.buildAll = false,
  });

  final String title;
  final List<Widget> children;

  /// Lays out the whole page at once, so a group far down can be brought into view as the page opens ([Revealed]).
  final bool buildAll;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: ShellAppBar(title: Text(title)),
    body: UnderTheBar(
      builder: (context) => ListView(
        padding: PageHead.under(
          context,
          const EdgeInsets.only(top: 4, bottom: 32),
        ),
        scrollCacheExtent: buildAll
            ? const ScrollCacheExtent.pixels(10000)
            : null,
        children: children,
      ),
    ),
  );
}

/// [child] scrolled into view as its page opens: where a link leads to one group of a long page.
class Revealed extends StatefulWidget {
  const Revealed({super.key, required this.child});

  final Widget child;

  @override
  State<Revealed> createState() => _RevealedState();
}

class _RevealedState extends State<Revealed> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // a little down from the top, clear of the bar over the page
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.2);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// How a language switch reads in the pickers ("English", "বাংলা").
String languageLabel(BuildContext context, String code) {
  final l = L10nScope.of(context);
  if (code.isEmpty) return context.tr('app.prefs.the_phone_s_own_language');
  final hit = l?.choices.where((c) => c.code == code).firstOrNull;
  return hit?.name ?? code;
}

/// Asks for one line of text. The dialog owns its field, so it can close without the field being used after. Past
/// [maxLength] (counted as the server counts, by code point) the field says so and Save is off. An empty field is
/// an answer too: it is what puts a built-in name back.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  String? helper,
  int? maxLength,
  Widget? leading,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextDialog(
    title: title,
    initial: initial,
    hint: hint,
    helper: helper,
    maxLength: maxLength,
    leading: leading,
  ),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.initial,
    this.hint,
    this.helper,
    this.maxLength,
    this.leading,
  });

  final String title, initial;
  final String? hint, helper;
  final int? maxLength;

  /// Drawn before the title: what is being named (a colour's own swatch).
  final Widget? leading;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  int get _length => _c.text.trim().runes.length;
  bool get _tooLong => widget.maxLength != null && _length > widget.maxLength!;

  void _done() {
    if (!_tooLong) Navigator.pop(context, _c.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: widget.leading == null
        ? Text(widget.title)
        : Row(
            spacing: 12,
            children: [
              widget.leading!,
              Expanded(child: Text(widget.title)),
            ],
          ),
    content: TextField(
      textCapitalization: TextCapitalization.words,
      controller: _c,
      autofocus: true,
      decoration: InputDecoration(
        hintText: widget.hint,
        helperText: widget.helper,
        helperMaxLines: 3,
        // past the limit the field says it in words, and the count gives its room to them
        counterText: widget.maxLength == null || _tooLong
            ? null
            : '$_length/${widget.maxLength}',
        errorText: _tooLong
            ? context.tr('app.prefs.at_most_n_letters', {'n': widget.maxLength})
            : null,
        errorMaxLines: 3,
      ),
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('common.action.cancel.label')),
      ),
      FilledButton(
        onPressed: _tooLong ? null : _done,
        child: Text(context.tr('common.action.save.label')),
      ),
    ],
  );
}
