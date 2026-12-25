import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../l10n/l10n.dart';
import '../theme/app_theme.dart';
import '../theme/top_bar.dart';
import '../widgets/large_text.dart';
import '../widgets/token_search.dart';

/// What a board puts in the top of the page beside the search every board shares (ADR-0121): the box's hint, what it
/// suggests after `tag:`, `by:` and `in:`, what a press of the keyboard's search key does, a button at the box's end,
/// its add button where that stands in the top (ADR-0144), and the rows under it (what the words found, a board's
/// filters, a selection's actions).
///
/// The search is the same box on every board, so it does not move when the boards are swiped; only what a board adds
/// to it changes.
class BoardTopPart {
  const BoardTopPart({
    required this.hint,
    this.sources,
    this.onSubmitted,
    this.trailing,
    this.add,
    this.under = const [],
  });

  final String hint;
  final SearchSources Function()? sources;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;
  final Widget? add;
  final List<Widget> under;
}

/// A board's place in the Boards tab's one header: the board says what it shows there and when that has changed, and
/// the header draws the part of the board on screen.
class BoardTopSlot extends ChangeNotifier {
  BoardTopPart Function(BuildContext context)? _part;
  bool _gone = false;

  /// The board's part, drawn in [context]; null before the board has said.
  BoardTopPart? partIn(BuildContext context) => _part?.call(context);

  /// What the board shows in the header, read each time the header is drawn.
  set part(BoardTopPart Function(BuildContext context)? part) {
    _part = part;
    changed();
  }

  /// The board's part has changed: the header draws it again. Asked while a frame is being built (a board's first
  /// build), it waits for the end of that frame, as a widget may not be marked for building while others are built.
  void changed() {
    if (_gone) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_gone) notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// A top with a search in it: the boards' header and a shelf's own. On a short phone at large text its words are held
/// as every other bar's are ([barTextScale]), so the page under it keeps some of the screen (ADR-0143).
class SearchTop extends StatelessWidget {
  const SearchTop({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final short = isShortAtLargeText(context);
    // always wrapped, so the search box keeps its place in the tree (and its cursor) whatever the screen
    return _ShortTop(
      short: short,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: short ? barTextScale : double.infinity,
        child: Builder(
          // a chip's glyph slot goes by the text it is drawn at, or a filter here is drawn for letters it does not have
          builder: (context) => Theme(
            data: forTextScale(
              Theme.of(context),
              MediaQuery.textScalerOf(context),
            ),
            child: TopBarUnit(children: children),
          ),
        ),
      ),
    );
  }
}

/// What [SearchTop] found, for what stands in it: under its hold the text size no longer says.
class _ShortTop extends InheritedWidget {
  const _ShortTop({required this.short, required super.child});

  final bool short;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShortTop>()?.short ?? false;

  @override
  bool updateShouldNotify(_ShortTop old) => short != old.short;
}

/// The search of a page's top: the shared box, in a board's [part]. One widget for the boards' header and a shelf
/// shown on its own, so the two boxes are one.
class TopBarSearch extends StatelessWidget {
  const TopBarSearch({
    super.key,
    required this.controller,
    this.part,
    this.beside = false,
  });

  final TextEditingController controller;
  final BoardTopPart? part;

  /// Whether the box stands beside the board's name and not under it (ADR-0149): then it has the same little room
  /// over it as under it, and the row is no taller than the name.
  final bool beside;

  static SearchSources _none() => const SearchSources();

  @override
  Widget build(BuildContext context) {
    final p = part;
    return Padding(
      padding: beside
          ? const EdgeInsets.fromLTRB(8, 2, 8, 2)
          : const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: TokenSearchField(
        controller: controller,
        // on a short phone at large text the board's hint takes two or three lines; its name is over the box, so
        // the one word says enough
        hintText: _ShortTop.of(context)
            ? context.tr('search.box.aria')
            : p?.hint ?? '',
        sources: p?.sources ?? _none,
        onSubmitted: p?.onSubmitted,
        trailing: p?.trailing,
      ),
    );
  }
}
