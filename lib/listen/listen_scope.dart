import 'package:flutter/widgets.dart';

import 'listen_kit.dart';
import 'mirror/edition_store.dart';

/// Gives the work page the listening player and the editions without every screen that opens a work taking them.
class ListenScope extends InheritedWidget {
  const ListenScope({
    super.key,
    required this.kit,
    required this.editions,
    this.openAbsSettings,
    required super.child,
  });

  final ListenKit? kit;
  final EditionStore? editions;

  /// Opens Settings > Server > Audiobookshelf (the server route, ADR-0046) from a screen that finds Audiobookshelf
  /// not available ([AbsAccount.available]); null where the app has no such screen to open.
  final void Function(BuildContext context)? openAbsSettings;

  static ListenScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ListenScope>();

  @override
  bool updateShouldNotify(ListenScope old) =>
      old.kit != kit ||
      old.editions != editions ||
      (old.openAbsSettings == null) != (openAbsSettings == null);
}
