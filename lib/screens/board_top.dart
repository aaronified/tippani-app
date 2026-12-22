import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../widgets/token_search.dart';

/// What a board puts in the top of the page beside the search every board shares (ADR-0121): the box's hint, what it
/// suggests after `tag:`, `by:` and `in:`, what a press of the keyboard's search key does, a button at the box's end,
/// and the rows under it (what the words found, a board's filters, a selection's actions).
///
/// The search is the same box on every board, so it does not move when the boards are swiped; only what a board adds
/// to it changes.
class BoardTopPart {
  const BoardTopPart({
    required this.hint,
    this.sources,
    this.onSubmitted,
    this.trailing,
    this.under = const [],
  });

  final String hint;
  final SearchSources Function()? sources;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;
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

/// The search of a page's top: the shared box, in a board's [part]. One widget for the boards' header and a shelf
/// shown on its own, so the two boxes are one.
class TopBarSearch extends StatelessWidget {
  const TopBarSearch({super.key, required this.controller, this.part});

  final TextEditingController controller;
  final BoardTopPart? part;

  static SearchSources _none() => const SearchSources();

  @override
  Widget build(BuildContext context) {
    final p = part;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: TokenSearchField(
        controller: controller,
        hintText: p?.hint ?? '',
        sources: p?.sources ?? _none,
        onSubmitted: p?.onSubmitted,
        trailing: p?.trailing,
      ),
    );
  }
}
