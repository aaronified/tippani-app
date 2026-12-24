import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import '../l10n/l10n.dart';
import '../screens/server_link.dart' show OfflineStrip;
import '../theme/material_surface.dart' show SurfaceCard;
import '../theme/tabler.dart';
import '../widgets/edge_fade_row.dart' show EdgeMask, VerticalEdgeFade;
import '../widgets/dialogs.dart';
import '../widgets/message_bar.dart';

/// Opens [builder]'s page as a popup: a sheet rising from the bottom on a phone, a card in the middle of the screen on a
/// wide one. The page stays on the screen it was opened from, so closing it puts the reader back where they were.
///
/// [routeName] names the route, so a screen that wants to know what is under it (the player asks whether the page beneath
/// it is already the work it would open) can tell.
Future<T?> showDetailSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  String? routeName,
}) {
  final settings = routeName == null ? null : RouteSettings(name: routeName);
  final wide = MediaQuery.sizeOf(context).width >= 700;
  if (wide) {
    return showDialog<T>(
      context: context,
      routeSettings: settings,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(24),
        // a page, not a question: it takes its own width
        constraints: ownWidthDialog,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
          ),
          child: builder(ctx),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    routeSettings: settings,
    isScrollControlled: true,
    useSafeArea: true,
    // the page draws the handle itself, inside its tinted header (ADR-0066); clipped, so that header takes the
    // sheet's rounded corners instead of squaring them off
    showDragHandle: false,
    clipBehavior: Clip.antiAlias,
    builder: (ctx) =>
        FractionallySizedBox(heightFactor: 0.94, child: builder(ctx)),
  );
}

/// The popup's body: one tinted header (the grip is part of it), then a scrolling body whose top and bottom edges fade
/// where more lies past them.
class DetailFrame extends StatefulWidget {
  const DetailFrame({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.children,
    this.onClose,
    this.bar,
    this.leading,
    this.squeezedSubtitle,
    this.itemCount = 0,
    this.itemBuilder,
    this.bigTitle,
  }) : assert(itemCount == 0 || itemBuilder != null);

  /// What the subtitle says once the header has squeezed (a work's author and year); [subtitle] while it is open.
  final String? squeezedSubtitle;

  /// A picture standing at the header's left (a cover). It is handed how far the page has scrolled, 0 at the top and 1 once
  /// the header has squeezed to its smallest, and draws itself at the size that asks for.
  final Widget Function(BuildContext context, double squeeze)? leading;

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// The page's own large title, somewhere in [children]. While it is on screen the header says nothing, so a name is
  /// not printed twice; the header fills in once it has scrolled away.
  final GlobalKey? bigTitle;

  /// The page's top: its sections, built at once.
  final List<Widget> children;

  /// The page's long tail after [children] (a work's quotes), built only as it scrolls into view: a work with five
  /// thousand quotes builds the dozen on the screen, not five thousand. [itemBuilder] is handed 0 to [itemCount] - 1.
  final int itemCount;
  final IndexedWidgetBuilder? itemBuilder;
  final VoidCallback? onClose;

  /// Stands in for the header while something has the page's attention (a selection, with its own count and actions).
  final PreferredSizeWidget? bar;

  @override
  State<DetailFrame> createState() => _DetailFrameState();
}

class _DetailFrameState extends State<DetailFrame> {
  final _scroll = ScrollController();
  final _squeeze = ValueNotifier<double>(0);

  /// Whether [DetailFrame.bigTitle] has scrolled off the top.
  final _bigTitleGone = ValueNotifier<bool>(false);

  /// How far the page scrolls before the header has finished squeezing.
  static const _distance = 90.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients) {
        _squeeze.value = (_scroll.offset / _distance).clamp(0.0, 1.0);
        _lookForBigTitle();
      }
    });
  }

  void _lookForBigTitle() {
    final key = widget.bigTitle;
    if (key == null) return;
    final box = key.currentContext?.findRenderObject();
    // the list drops what is far off screen, so a title that is not there was scrolled past
    if (box is! RenderBox || !box.hasSize) {
      _bigTitleGone.value = _scroll.offset > 0;
      return;
    }
    final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
    _bigTitleGone.value = _scroll.offset >= top + box.size.height;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _squeeze.dispose();
    _bigTitleGone.dispose();
    super.dispose();
  }

  Widget _header(
    BuildContext context,
    double t,
    double titleRoom, {
    required bool titled,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final leading = widget.leading;
    final subtitle = t > 0.5 && widget.squeezedSubtitle != null
        ? widget.squeezedSubtitle
        : widget.subtitle;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 8),
      child: Row(
        crossAxisAlignment: leading == null
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[
            leading(context, t),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: leading == null ? 0 : 4 * (1 - t)),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: titleRoom),
                // kept in the layout while unsaid, so the header does not change height as it fills in
                child: Visibility(
                  visible: titled,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (leading == null || t > 0.5)
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _titleStyle(theme),
                        )
                      else
                        // open, a work's page says its whole name, however long
                        Flexible(
                          child: _WholeTitle(widget.title, _titleStyle(theme)),
                        ),
                      if (subtitle != null && subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ...widget.actions,
          IconButton(
            tooltip: context.tr('common.action.close.label'),
            icon: const Icon(Ti.x),
            onPressed: widget.onClose ?? () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }

  TextStyle? _titleStyle(ThemeData theme) => widget.leading == null
      ? theme.textTheme.titleMedium
      : theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sheet = theme.bottomSheetTheme;
    final bar = widget.bar;
    // the mockup's header is the accent tint at 28% over the sheet, so it reads as one block with the grip
    final tint = Color.alphaBlend(
      scheme.primaryContainer.withValues(alpha: 0.28),
      sheet.backgroundColor ?? scheme.surfaceContainerLow,
    );
    final grip = sheet.dragHandleSize ?? const Size(32, 4);
    // A Scaffold, not a bare Material: a message shown from inside the popup (a play error, "Copied") has to land in the
    // popup, and the page behind it would draw it underneath.
    return Scaffold(
      // the sheet's own ground, or the card's on a wide screen, as every other sheet's content stands on
      backgroundColor: Colors.transparent,
      body: AboveTheMessage(
        child: LayoutBuilder(
          builder: (context, box) => Column(
            children: [
              if (bar != null)
                bar
              else
                ColoredBox(
                  color: tint,
                  child: Column(
                    children: [
                      // the size, colour and place of the handle every other sheet draws
                      Padding(
                        padding: EdgeInsets.only(top: 24 - grip.height / 2),
                        child: Container(
                          key: const ValueKey('sheet-grip'),
                          width: grip.width,
                          height: grip.height,
                          decoration: BoxDecoration(
                            color:
                                sheet.dragHandleColor ??
                                scheme.onSurfaceVariant,
                            borderRadius: BorderRadius.circular(
                              grip.height / 2,
                            ),
                          ),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: Listenable.merge([_squeeze, _bigTitleGone]),
                        builder: (context, _) => _header(
                          context,
                          _squeeze.value,
                          box.maxHeight * 0.45,
                          titled:
                              widget.bigTitle == null || _bigTitleGone.value,
                        ),
                      ),
                    ],
                  ),
                ),
              // a popup covers the page's offline note, so it says it itself (ADR-0138)
              const OfflineStrip(),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // a page that shrinks, or a window that grows, moves the list without scrolling it
                    NotificationListener<ScrollMetricsNotification>(
                      onNotification: (_) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && _scroll.hasClients) _lookForBigTitle();
                        });
                        return false;
                      },
                      child: _FadedList(
                        controller: _scroll,
                        itemCount: widget.itemCount,
                        itemBuilder: widget.itemBuilder,
                        children: widget.children,
                      ),
                    ),
                    // the header's tint runs out into the page, so the two meet without a hard line
                    if (bar == null)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 16,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [tint, tint.withValues(alpha: 0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A title said in full. One too long for the room the header leaves it scrolls there, under a fade, instead of
/// pushing the page off the screen. One that fits is plain words, with nothing to scroll.
class _WholeTitle extends StatelessWidget {
  const _WholeTitle(this.title, this.style);

  final String title;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(
          text: title,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: box.maxWidth);
      final fits = painter.height <= box.maxHeight;
      painter.dispose();
      final words = Text(title, style: style);
      return fits
          ? words
          : VerticalEdgeFade(
              share: 0.12,
              child: SingleChildScrollView(child: words),
            );
    },
  );
}

class _FadedList extends StatefulWidget {
  const _FadedList({
    required this.children,
    required this.controller,
    this.itemCount = 0,
    this.itemBuilder,
  });
  final ScrollController controller;
  final List<Widget> children;
  final int itemCount;
  final IndexedWidgetBuilder? itemBuilder;

  @override
  State<_FadedList> createState() => _FadedListState();
}

class _FadedListState extends State<_FadedList> {
  bool _top = false;
  bool _bottom = false;

  bool _measure(ScrollMetrics m) {
    final top = m.extentBefore > 1, bottom = m.extentAfter > 1;
    if (top != _top || bottom != _bottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _top = top;
            _bottom = bottom;
          });
        }
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _measure(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => _measure(n.metrics),
        // no layer while the list fits: a sheet of a few rows is drawn as it is
        child: EdgeMask(
          axis: Axis.vertical,
          before: _top,
          after: _bottom,
          share: 0.05,
          // built as it scrolls: the sections first, then the long tail, each only once it nears the screen
          child: ListView.builder(
            controller: widget.controller,
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            itemCount: widget.children.length + widget.itemCount,
            itemBuilder: (context, i) {
              final top = widget.children;
              return i < top.length
                  ? top[i]
                  : widget.itemBuilder!(context, i - top.length);
            },
          ),
        ),
      ),
    );
  }
}

/// A section's caption over its card: small, spaced capitals, on the popup's own side inset.
class DetailLabel extends StatelessWidget {
  const DetailLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 0.8,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A grouped card in a popup. It stands in from the popup's edges by the same 16 the text uses, so a card and the
/// lines above it share one left edge.
class DetailCard extends StatelessWidget {
  const DetailCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}
