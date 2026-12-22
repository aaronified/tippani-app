import 'package:flutter/widgets.dart';

/// The room a scrolling page leaves under its last row, so that row can be scrolled clear of everything that floats
/// over the foot of the page: the phone's gesture bar, the app's floating tabs (which reach a page as its
/// [MediaQuery] bottom padding) and the page's own floating add button. One rule, so no page guesses its own number.
abstract final class PageFoot {
  /// What an extended floating action button takes from the foot of its page: Material's 16 margin under it, its own
  /// 56, and 16 above it so the last row's actions do not sit flush against it.
  static const double button = 16 + 56 + 16;

  /// The air under the last row of a page with nothing floating over it.
  static const double air = 24;

  /// The room to leave under the last row of a page: its bottom padding, and [button] where the page shows a floating
  /// action button (say so with [withButton]: the page's own build context is above its [Scaffold], so it cannot be
  /// asked), else [air].
  static double of(BuildContext context, {bool withButton = false}) =>
      MediaQuery.paddingOf(context).bottom + (withButton ? button : air);
}
