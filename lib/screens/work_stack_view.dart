import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/cover_cache.dart';
import '../library/models.dart';
import '../library/work_stacks.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import 'library_widgets.dart';
import 'work_form_screen.dart' show workKindLabel;

/// "3 episodes" for a show, "3 parts" for a book read in parts, "4 books" for a series of books: as the badge on a
/// pile and the line on its page say it (ADR-0120).
String stackCount(BuildContext context, WorkStack s) => context.tr(
  s.kind == WorkKind.show
      ? 'app.works_view.n_episodes'
      : s.episodes
      ? 'app.works_view.n_parts'
      : 'app.works_view.n_books',
  {'n': s.works.length},
);

/// A pile of posters: two sheets turned a little behind the top work's cover, and a count in the corner.
class StackCover extends StatelessWidget {
  const StackCover({
    super.key,
    required this.stack,
    required this.width,
    required this.height,
    this.badge = true,
  });

  final WorkStack stack;
  final double width, height;

  /// Whether the count sits on the corner (the list leaves it to the text beside it).
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget sheet(double dx, double dy, double turns, Color c) =>
        Positioned.fill(
          child: Transform.translate(
            offset: Offset(dx, dy),
            child: Transform.rotate(
              angle: turns,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.outlineVariant),
                ),
              ),
            ),
          ),
        );
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          sheet(width * .06, -height * .035, .05, scheme.surfaceContainerHigh),
          sheet(
            width * .03,
            -height * .015,
            .026,
            scheme.surfaceContainerHighest,
          ),
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: WorkCover(
                work: stack.first,
                width: width,
                height: height,
                fallback: MonogramCover(
                  work: stack.first,
                  width: width,
                  height: height,
                ),
              ),
            ),
          ),
          if (badge)
            Positioned(
              right: 5,
              top: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: .88),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  child: Text(
                    stackCount(context, stack),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A stack in the wall of covers: the pile, then its name and makers.
class StackGridCell extends StatelessWidget {
  const StackGridCell({
    super.key,
    required this.stack,
    required this.width,
    required this.height,
    required this.onOpen,
  });

  final WorkStack stack;
  final double width, height;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: InkWell(
        key: ValueKey('stack-${stack.name}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StackCover(stack: stack, width: width, height: height),
            const SizedBox(height: 6),
            Text(
              stack.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge,
            ),
            if (stack.creators.isNotEmpty)
              Text(
                stack.creators,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A stack in the list, drawn as a work's row is ([WorkTile]): the pile small, the name, the makers, how many there are
/// and how many are finished, the quotes chip, the kind, and the chevron that says a tap opens it.
class StackListTile extends StatelessWidget {
  const StackListTile({
    super.key,
    required this.stack,
    required this.onOpen,
    this.quotes = 0,
    this.video = false,
  });

  final WorkStack stack;
  final VoidCallback onOpen;

  /// The quotes of all its works, and whether any of them has its video on a source: what its chips say.
  final int quotes;
  final bool video;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: SurfaceCard(
        child: InkWell(
          key: ValueKey('stack-${stack.name}'),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // the same cover width and gap as a work's row, so the names of both start on one edge; the sheets
                // behind the cover lean into the gap
                StackCover(stack: stack, width: 56, height: 80, badge: false),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stack.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (stack.creators.isNotEmpty)
                        Text(
                          stack.creators,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        stackSummary(context, stack),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      StackFormsRow(
                        kind: stack.kind,
                        forms: WorkForms(quotes: quotes, video: video),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        workKindLabel(stack.kind).toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Ti.chevronRight,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "4 books · 1 finished".
String stackSummary(BuildContext context, WorkStack s) => s.finished == 0
    ? stackCount(context, s)
    : '${stackCount(context, s)} · ${context.tr('app.works_view.n_finished', {'n': s.finished})}';

/// A stack opened: its works in series order, each as the usual tile. [tile] draws one, so the page behaves as the
/// library does (a tap opens the work, a long press does what it does there).
class WorkStackScreen extends StatelessWidget {
  const WorkStackScreen({super.key, required this.stack, required this.tile});

  final WorkStack stack;
  final Widget Function(Work work) tile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(stack.name)),
      body: UnderTheBar(
        builder: (context) => ListView(
          padding: PageHead.under(context, const EdgeInsets.only(bottom: 32)),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                [
                  if (stack.creators.isNotEmpty) stack.creators,
                  stackSummary(context, stack),
                ].join(' · '),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final w in stack.works) tile(w),
          ],
        ),
      ),
    );
  }
}
