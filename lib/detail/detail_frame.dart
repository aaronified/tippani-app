import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/material_surface.dart' show SurfaceCard;
import '../theme/tabler.dart';

/// Opens [builder]'s page as a popup: a sheet rising from the bottom on a phone, a card in the middle of the screen on a
/// wide one. The page stays on the screen it was opened from, so closing it puts the reader back where they were.
Future<T?> showDetailSheet<T>(BuildContext context, WidgetBuilder builder) {
  final wide = MediaQuery.sizeOf(context).width >= 700;
  if (wide) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(24),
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
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    builder: (ctx) =>
        FractionallySizedBox(heightFactor: 0.94, child: builder(ctx)),
  );
}

/// The popup's body: one tinted header (the grip is part of it), then a scrolling body whose top and bottom edges fade
/// where more lies past them.
class DetailFrame extends StatelessWidget {
  const DetailFrame({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.children,
    this.onClose,
    this.bar,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget> children;
  final VoidCallback? onClose;

  /// Stands in for the header while something has the page's attention (a selection, with its own count and actions).
  final PreferredSizeWidget? bar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // A Scaffold, not a bare Material: a message shown from inside the popup (a play error, "Copied") has to land in the
    // popup, and the page behind it would draw it underneath.
    return Scaffold(
      backgroundColor: scheme.surface,
      body: Column(
        children: [
          if (bar != null)
            bar!
          else
            ColoredBox(
              // the mockup's header is the accent tint at 28% over the sheet, so it reads as one block with the grip
              color: Color.alphaBlend(
                scheme.primaryContainer.withValues(alpha: 0.28),
                scheme.surface,
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 4, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: theme.textTheme.titleMedium),
                              if (subtitle != null && subtitle!.isNotEmpty)
                                Text(
                                  subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        ...actions,
                        IconButton(
                          tooltip: context.tr('common.action.close.label'),
                          icon: const Icon(Ti.x),
                          onPressed:
                              onClose ?? () => Navigator.of(context).maybePop(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: _FadedList(children: children)),
        ],
      ),
    );
  }
}

class _FadedList extends StatefulWidget {
  const _FadedList({required this.children});
  final List<Widget> children;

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
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _top ? Colors.transparent : Colors.black,
              Colors.black,
              Colors.black,
              _bottom ? Colors.transparent : Colors.black,
            ],
            stops: const [0, 0.05, 0.95, 1],
          ).createShader(r),
          child: ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: widget.children,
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
