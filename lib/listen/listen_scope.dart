import 'package:flutter/widgets.dart';

import '../library/book_files.dart';
import '../library/models.dart' show Work;
import 'listen_kit.dart';
import 'mirror/edition_store.dart';

/// Gives the work page the listening player and the editions without every screen that opens a work taking them.
class ListenScope extends InheritedWidget {
  const ListenScope({
    super.key,
    required this.kit,
    required this.editions,
    this.openAbsSettings,
    this.bookFiles,
    this.openBook,
    required super.child,
  });

  final ListenKit? kit;
  final EditionStore? editions;

  /// A book's files on this phone (Grimmory's EPUB, PDF and so on) and the downloads of them; null where the app has none.
  final BookFiles? bookFiles;

  /// Reads a book file that is on the phone inside the app (ADR-0089); null where the app has no reader.
  final void Function(
    BuildContext context,
    Work work,
    String format,
    String path,
  )?
  openBook;

  /// Opens Settings > Server > Audiobookshelf (the server route, ADR-0046) from a screen that finds Audiobookshelf
  /// not available ([AbsAccount.available]); null where the app has no such screen to open.
  final void Function(BuildContext context)? openAbsSettings;

  static ListenScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ListenScope>();

  @override
  bool updateShouldNotify(ListenScope old) =>
      old.kit != kit ||
      old.editions != editions ||
      old.bookFiles != bookFiles ||
      (old.openBook == null) != (openBook == null) ||
      (old.openAbsSettings == null) != (openAbsSettings == null);
}
