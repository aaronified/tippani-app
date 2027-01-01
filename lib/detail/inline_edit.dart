import 'dart:math' as math;

import '../text/rich_description.dart';

import 'package:tippani/theme/icon_sizes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../theme/danger.dart';
import '../theme/tabler.dart';
import 'limit_dot.dart';
import '../text/text_direction.dart';
import '../widgets/app_field.dart';
import '../widgets/message_bar.dart';

/// Thrown by an `onSave` that refused the value (and said why): the field stays open with what was typed, so a
/// refusal does not cost the reader their words.
class KeepOpen implements Exception {
  const KeepOpen();
}

/// Tall enough for the tick and cross, so the pencil they replace takes the same room and nothing below moves.
const double _keyHeight = 40;

const int _foldedLines = 8;

/// What every empty field on a page says: one muted, italic phrase ("not said" unless [text] names the absence), in
/// the size of the text it stands in for, so a missing value never looks like a value and never looks like two
/// different things on one card.
class NotSaid extends StatelessWidget {
  const NotSaid({super.key, this.text, this.style, this.textAlign});

  final String? text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text ?? context.tr('app.detail.not_said'),
      textAlign: textAlign,
      style: (style ?? DefaultTextStyle.of(context).style).copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontStyle: FontStyle.italic,
      ),
    );
  }
}

/// Whether [words] need more than the one line a labelled row of width [rowWidth] has beside its label: such a value
/// goes under the label, across the card.
bool wrapsBesideLabel(
  BuildContext context,
  String words,
  TextStyle? style,
  double rowWidth,
) {
  final measure =
      TextPainter(
        text: TextSpan(text: words, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout(
        maxWidth: (rowWidth - 32 - 112 - _keyHeight).clamp(0, double.infinity),
      );
  final wraps = measure.didExceedMaxLines;
  measure.dispose();
  return wraps;
}

/// The pair that ends an edit: a tick that confirms and a cross that discards.
///
/// The tick takes the accent fill only when [armed], meaning the value now differs from what is stored, so a control
/// that looks ready when nothing has changed does not teach the reader to stop looking at it. The cross is always the
/// danger colour, because it is the half that throws something away; it does not wait for a change to say so.
class EditKeys extends StatelessWidget {
  const EditKeys({
    super.key,
    required this.label,
    required this.armed,
    required this.onSave,
    required this.onDiscard,
    this.saveTip,
    this.discardTip,
    this.tickKey = const ValueKey('edit-tick'),
    this.crossKey = const ValueKey('edit-cross'),
    this.count,
  });

  /// What is being edited, for the buttons' names ("Save translation").
  final String label;

  /// The buttons' names where "Save" and "Discard" with [label] would not be said.
  final String? saveTip, discardTip;
  final Key tickKey, crossKey;
  final bool armed;

  /// How many things the tick will change, worn on it while it is armed.
  final int? count;
  final VoidCallback onSave;
  final VoidCallback onDiscard;

  /// How wide the count's badge is drawn at the reader's text size: its figures and Material's padding, and never
  /// narrower than it is tall.
  double _badgeWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: '${count ?? ''}',
        style: Theme.of(context).textTheme.labelSmall,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final wide = [16.0, painter.height, painter.width + 8].reduce(math.max);
    painter.dispose();
    return wide;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // both keys are discs that grow with their glyph. A compact button takes its padding off the top and foot only, so
    // a grown glyph made the armed tick a wide pill off the cross's line: a square side and no padding keep it round
    final side = (MediaQuery.textScalerOf(context).scale(IconSizes.inline) + 12)
        .clamp(32.0, _keyHeight);
    return SizedBox(
      height: _keyHeight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Badge(
            isLabelVisible: armed && count != null,
            label: Text('${count ?? ''}'),
            // the badge grows with the text from where it starts, toward the cross: it is drawn back to end where
            // the tick does
            offset: Offset(
              Theme.of(context).badgeTheme.largeSize ?? 16,
              -4,
            ).translate(-_badgeWidth(context), 0),
            backgroundColor: scheme.inverseSurface,
            textColor: scheme.onInverseSurface,
            child: IconButton.outlined(
              key: tickKey,
              tooltip: saveTip ?? context.tr('app.detail.save_x', {'x': label}),
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                padding: EdgeInsets.zero,
                fixedSize: Size.square(side),
                backgroundColor: armed ? scheme.primary : null,
                foregroundColor: armed ? scheme.onPrimary : null,
                side: armed ? BorderSide.none : null,
                // a reader who asked for no motion sees the tick lit at once: its fill does not fade in
                animationDuration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : null,
              ),
              icon: const Icon(Ti.check, size: IconSizes.inline),
              onPressed: onSave,
            ),
          ),
          IconButton(
            key: crossKey,
            tooltip:
                discardTip ?? context.tr('app.detail.discard_x', {'x': label}),
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              padding: EdgeInsets.zero,
              fixedSize: Size.square(side),
            ),
            icon: Icon(
              Ti.x,
              size: IconSizes.inline,
              color: dangerColor(context),
            ),
            onPressed: onDiscard,
          ),
        ],
      ),
    );
  }
}

/// A pencil's room with no pencil in it: a value the server keeps, with no server to write to, offers nothing to press
/// (ADR-0132), and keeps its place in the column of values above and below it.
const Widget noKey = SizedBox(width: _keyHeight, height: _keyHeight);

/// The one line at the top of a card with rows that cannot be changed from here, saying why.
class ServerKeptNote extends StatelessWidget {
  const ServerKeptNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SizedBox(
        width: double.infinity,
        child: Text(
          text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// The pencil beside a value. [whyNot] greys it and, when pressed, says why instead of doing nothing in silence: for a
/// value edited somewhere else (a quote's author, which is its work's).
class PencilKey extends StatelessWidget {
  const PencilKey({
    super.key,
    required this.label,
    required this.onPressed,
    this.whyNot,
  });

  final String label;
  final VoidCallback onPressed;

  /// When set the pencil is greyed and pressing it shows this as a message.
  final String? whyNot;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final off = whyNot != null;
    return SizedBox(
      height: _keyHeight,
      child: IconButton(
        tooltip: off ? whyNot : context.tr('app.detail.edit_x', {'x': label}),
        visualDensity: VisualDensity.compact,
        icon: Icon(
          Ti.pencil,
          size: IconSizes.inline,
          color: off
              ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
              : scheme.onSurfaceVariant,
        ),
        onPressed: off
            ? () => sayMessage(ScaffoldMessenger.of(context), whyNot!)
            : onPressed,
      ),
    );
  }
}

/// A field whose own text becomes the editor: the pencil turns the words where they stand into a text box with no box
/// around it, so nothing around them moves, and the tick and cross take the pencil's place. Enter saves a one-line
/// field, Escape discards, and the tick lights once the text differs.
class InlineText extends StatefulWidget {
  const InlineText({
    super.key,
    required this.label,
    required this.value,
    required this.onSave,
    this.multiline = false,
    this.stacked = false,
    this.showLabel = true,
    this.style,
    this.placeholder,
    this.hint,
    this.quoted = false,
    this.rich = false,
    this.locked = false,
    this.view,
    this.keyboard,
    this.caps = TextCapitalization.sentences,
    this.limitedWhy,
    this.shown,
    this.language = '',
  });

  /// The language the value is written in, where the library knows it (a quote's): it decides which way the words
  /// read. Without one the first letter does ([textDirectionOf]); the app around them never turns.
  final String language;

  /// Set where Grimmory holds only a nearest form of this value: a dot beside the label says why.
  final String? limitedWhy;

  /// How the value reads at rest, where that differs from what is typed (a date kept as "1913-11" reads "November
  /// 1913"); the field still opens on the value itself.
  final String Function(String value)? shown;
  final String label;
  final String value;
  final Future<void> Function(String value) onSave;

  /// A field the server keeps, with no server to write to: it is read, and draws no pencil.
  final bool locked;

  /// How a value that is there reads at rest, where it is more than words (an author's chips); the field still edits
  /// the value as typed text.
  final Widget Function(BuildContext context, String value)? view;
  final TextInputType? keyboard;
  final TextCapitalization caps;

  /// Draws the text between quotation marks, as a quote is read; the marks are not part of what is edited.
  final bool quoted;

  /// Draws the words as formatting (HTML or Markdown a provider or the reader wrote) while they are not being edited.
  /// The editor still shows the text as stored.
  final bool rich;
  final bool multiline;

  /// The label sits above the text (for long text) instead of beside it.
  final bool stacked;
  final bool showLabel;
  final TextStyle? style;

  /// What an empty field says; defaults to "not said".
  final String? placeholder;

  /// What the open editor shows before anything is typed (the shape a value takes); without it the editor is bare,
  /// since "not said" is no help to someone saying it. It is never shown as the field's value.
  final String? hint;

  @override
  State<InlineText> createState() => _InlineTextState();
}

class _InlineTextState extends State<InlineText> {
  late final _c = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  bool _editing = false;
  bool _busy = false;
  bool _unfolded = false;

  @override
  void didUpdateWidget(InlineText old) {
    super.didUpdateWidget(old);
    if (!_editing && old.value != widget.value) _c.text = widget.value;
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _begin() {
    setState(() => _editing = true);
    _c.selection = TextSelection.collapsed(offset: _c.text.length);
    _focus.requestFocus();
  }

  void _discard() {
    _c.text = widget.value;
    setState(() => _editing = false);
  }

  Future<void> _save() async {
    if (_busy) return;
    final next = _c.text.trim();
    if (next == widget.value.trim()) return _discard();
    setState(() => _busy = true);
    var keep = false;
    try {
      await widget.onSave(next);
    } on KeepOpen {
      keep = true;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (!keep) _editing = false;
        });
      }
    }
  }

  /// A long quote, note, description or About is read a few lines at a time on a page that has more below it: past
  /// [_foldedLines] lines it folds, with Show more, so what follows the field is not pushed out of reach.
  Widget _fold(
    BuildContext context,
    TextStyle style,
    Widget Function(int? maxLines) view,
  ) {
    if (!widget.multiline ||
        !(widget.stacked || widget.quoted) ||
        widget.value.trim().isEmpty) {
      return view(null);
    }
    return LayoutBuilder(
      builder: (context, box) {
        final words = widget.rich ? plainText(widget.value) : widget.value;
        final measure = TextPainter(
          text: TextSpan(text: words, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: _foldedLines,
        )..layout(maxWidth: box.maxWidth);
        final long = measure.didExceedMaxLines;
        measure.dispose();
        if (!long) return view(null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            view(_unfolded ? null : _foldedLines),
            TextButton(
              onPressed: () => setState(() => _unfolded = !_unfolded),
              child: Text(
                _unfolded
                    ? context.tr('common.action.show-less.label')
                    : context.tr('context.more'),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // a labelled value too long for one line beside its label goes under it, across the card, rather than wrapping
    // a word at a time in the narrow column at the end of the row
    if (widget.stacked ||
        !widget.showLabel ||
        widget.rich ||
        widget.value.trim().isEmpty) {
      return _layout(context, widget.stacked);
    }
    return LayoutBuilder(
      builder: (context, box) => _layout(
        context,
        wrapsBesideLabel(
          context,
          widget.quoted
              ? inQuoteMarks(widget.value, _direction(widget.value))
              : widget.value,
          widget.style ?? Theme.of(context).textTheme.bodyLarge,
          box.maxWidth,
        ),
      ),
    );
  }

  TextDirection? _direction(String words) =>
      textDirectionOf(words, language: widget.language);

  Widget _layout(BuildContext context, bool stacked) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = widget.style ?? theme.textTheme.bodyLarge!;
    final empty = widget.value.trim().isEmpty;
    final dir = empty ? null : _direction(widget.value);
    final startAligned = stacked || !widget.showLabel;
    // a value at the end of a labelled row keeps to the row's end whichever way its words read
    final rowEnd = Directionality.of(context) == TextDirection.ltr
        ? TextAlign.right
        : TextAlign.left;
    final text = _editing
        ? Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: scheme.primary, width: 2),
                ),
              ),
              child: Focus(
                onKeyEvent: (_, e) {
                  if (e.logicalKey.keyLabel == 'Escape' && e is KeyDownEvent) {
                    _discard();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: TypedDirection(
                  controller: _c,
                  language: widget.language,
                  builder: (context, typed) => AppTextField(
                    controller: _c,
                    focusNode: _focus,
                    look: AppFieldLook.bare,
                    hint: widget.hint,
                    // the words turn as they are typed: the first Arabic letter sets an empty field right to left
                    textDirection: typed,
                    // where the value stood: at the row's end beside its label, at the start under it
                    textAlign: startAligned ? TextAlign.start : rowEnd,
                    textCapitalization: widget.caps,
                    keyboardType: widget.keyboard,
                    style: style,
                    strutStyle: StrutStyle.fromTextStyle(
                      style,
                      forceStrutHeight: true,
                    ),
                    maxLines: widget.multiline ? null : 1,
                    minLines: 1,
                    cursorColor: scheme.primary,
                    textInputAction: widget.multiline
                        ? TextInputAction.newline
                        : TextInputAction.done,
                    onSubmitted: widget.multiline ? null : (_) => _save(),
                  ),
                ),
              ),
            ),
          )
        : widget.view != null && !empty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: widget.view!(context, widget.value),
          )
        : _fold(
            context,
            style,
            (maxLines) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: OwnDirection(
                direction: startAligned ? dir : null,
                child: widget.rich && !empty
                    ? RichDescription(
                        widget.value,
                        style: style,
                        maxLines: maxLines,
                        overflow: maxLines == null
                            ? null
                            : TextOverflow.ellipsis,
                        textDirection: dir,
                        textAlign: startAligned
                            ? TextAlign.start
                            : dir == null
                            ? TextAlign.end
                            : rowEnd,
                      )
                    : Text(
                        maxLines: maxLines,
                        overflow: maxLines == null
                            ? null
                            : TextOverflow.ellipsis,
                        textDirection: dir,
                        textAlign: startAligned
                            ? TextAlign.start
                            : dir == null
                            ? TextAlign.end
                            : rowEnd,
                        empty
                            ? (widget.placeholder ??
                                  context.tr('app.detail.not_said'))
                            : widget.quoted
                            ? inQuoteMarks(widget.value, dir)
                            : widget.shown?.call(widget.value) ?? widget.value,
                        strutStyle: StrutStyle.fromTextStyle(
                          style,
                          forceStrutHeight: true,
                        ),
                        style: empty
                            ? style.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                              )
                            : style,
                      ),
              ),
            ),
          );
    final shown = _editing && widget.quoted
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('“', style: style),
              Expanded(child: text),
              Text('”', style: style),
            ],
          )
        : text;
    final keys = _editing
        ? ListenableBuilder(
            listenable: _c,
            builder: (_, _) => EditKeys(
              label: widget.label,
              armed: _c.text.trim() != widget.value.trim(),
              onSave: _save,
              onDiscard: _discard,
            ),
          )
        : widget.locked
        ? noKey
        : PencilKey(label: widget.label, onPressed: _begin);
    final label = widget.showLabel
        ? LimitedLabel(
            label: widget.label,
            why: widget.limitedWhy,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        : null;
    if (stacked || widget.showLabel == false) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (label != null)
              Row(
                children: [
                  Expanded(child: label),
                  keys,
                ],
              )
            else
              const SizedBox.shrink(),
            if (label != null)
              text
            else
              Row(
                // a chip stands by itself, so its pencil follows it and stands level with it
                crossAxisAlignment: widget.view == null
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  (_editing || widget.view == null
                      ? Expanded.new
                      : Flexible.new)(child: text),
                  keys,
                ],
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 112, child: label),
          Expanded(
            child: _editing
                ? shown
                : Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: shown,
                  ),
          ),
          keys,
        ],
      ),
    );
  }
}

/// A field whose value is chosen from a picker rather than typed. The pencil opens the picker straight away; what is
/// chosen shows in the row at once, with the tick and cross beside it, and nothing is stored until the tick. Touching
/// the value reopens the picker. A picker that saves by itself ([pickerSaves]) has no tick or cross.
///
/// [open] gets the anchor to float the picker beside, the current draft, and a function that records a new one, so a
/// picker that chooses as you tap (tags) and one that closes on a choice (colour) both fit.
class InlineDraft<T> extends StatefulWidget {
  const InlineDraft({
    super.key,
    required this.label,
    required this.saved,
    required this.view,
    required this.open,
    required this.onSave,
    this.same,
    this.showLabel = true,
    this.limitedWhy,
    this.locked = false,
    this.pickerSaves = false,
    this.stacked = false,
    this.words,
  });

  /// Set where Grimmory holds only a nearest form of this value: a dot beside the label says why.
  final String? limitedWhy;
  final String label;

  /// As [InlineText.locked]: read only, with no pencil.
  final bool locked;

  /// The picker is a dialog with a Save of its own: what it gives back is stored then, and the row shows no tick and
  /// cross of its own, which would ask for the same change twice (ADR-0132).
  final bool pickerSaves;

  /// The label and its pencil sit on a line of their own and the value takes the card's whole width under them, for a
  /// value that runs to several lines (a set of chips), as [InlineText.stacked] does for long text.
  final bool stacked;

  /// The value as one line of words, where it is drawn as words: one too long to stand beside its label then goes
  /// under it, as [InlineText]'s does.
  final String Function(T value)? words;

  /// False where the value says what it is by itself (a person's chip under its own caption): no label column, and the
  /// value starts at the edge.
  final bool showLabel;
  final T saved;
  final Widget Function(BuildContext context, T value, bool editing) view;
  final Future<void> Function(BuildContext anchor, T draft, ValueChanged<T> set)
  open;
  final Future<void> Function(T value) onSave;

  /// Whether two values are the same one; defaults to `==`.
  final bool Function(T a, T b)? same;

  @override
  State<InlineDraft<T>> createState() => _InlineDraftState<T>();
}

class _InlineDraftState<T> extends State<InlineDraft<T>> {
  T? _draft;
  bool _editing = false;
  bool _busy = false;
  final _anchor = GlobalKey();

  bool _same(T a, T b) => (widget.same ?? (x, y) => x == y)(a, b);
  T get _value => _editing ? _draft as T : widget.saved;

  Future<void> _open() async {
    final at = _anchor.currentContext;
    if (at == null) return;
    await widget.open(at, _value, (v) {
      if (!mounted) return;
      if (!widget.pickerSaves) return setState(() => _draft = v);
      if (!_same(v, widget.saved)) _store(v);
    });
  }

  void _begin() {
    if (widget.pickerSaves) {
      _open();
      return;
    }
    setState(() {
      _editing = true;
      _draft = widget.saved;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _open();
    });
  }

  void _discard() => setState(() => _editing = false);

  Future<void> _save() async {
    if (_same(_value, widget.saved)) return _discard();
    await _store(_value);
  }

  Future<void> _store(T value) async {
    if (_busy) return;
    setState(() => _busy = true);
    var keep = false;
    try {
      await widget.onSave(value);
    } on KeepOpen {
      keep = true;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (!keep) _editing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.words;
    if (words == null || widget.stacked || !widget.showLabel) {
      return _row(context, widget.stacked && widget.showLabel);
    }
    // measured on what is stored, so the row does not move under the reader while they are choosing
    return LayoutBuilder(
      builder: (context, box) => _row(
        context,
        wrapsBesideLabel(
          context,
          words(widget.saved),
          Theme.of(context).textTheme.bodyLarge,
          box.maxWidth,
        ),
      ),
    );
  }

  Widget _row(BuildContext context, bool stacked) {
    final theme = Theme.of(context);
    final view = widget.view(context, _value, _editing);
    final label = LimitedLabel(
      label: widget.label,
      why: widget.limitedWhy,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final keys = _editing
        ? EditKeys(
            label: widget.label,
            armed: !_same(_value, widget.saved),
            onSave: _save,
            onDiscard: _discard,
          )
        : widget.locked
        ? noKey
        : PencilKey(label: widget.label, onPressed: _begin);
    final value = KeyedSubtree(
      key: _anchor,
      child: _editing
          ? InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _open,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: DefaultTextStyle.merge(
                  style: theme.textTheme.bodyLarge!.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                  child: view,
                ),
              ),
            )
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              // the same size as a typed field's value, so a card of both reads as one list
              child: DefaultTextStyle.merge(
                style: theme.textTheme.bodyLarge,
                child: widget.showLabel && !stacked
                    ? Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: view,
                      )
                    : view,
              ),
            ),
    );
    if (stacked) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: label),
                keys,
              ],
            ),
            value,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          if (widget.showLabel) SizedBox(width: 112, child: label),
          // a chip stands by itself, so its pencil follows it; a labelled row's value takes the room and ends at the edge
          (widget.showLabel ? Expanded.new : Flexible.new)(child: value),
          keys,
        ],
      ),
    );
  }
}
