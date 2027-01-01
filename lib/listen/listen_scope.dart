import 'package:flutter/widgets.dart';

import '../app_controller.dart';
import '../library/book_files.dart';
import 'listen_kit.dart';
import 'mirror/edition_store.dart';

/// Gives the work page the listening player and the editions without every screen that opens a work taking them.
class ListenScope extends InheritedWidget {
  const ListenScope({
    super.key,
    required this.kit,
    required this.editions,
    this.openAbsSettings,
    this.openWork,
    this.openBookmarks,
    this.bookFiles,
    this.controller,
    required super.child,
  });

  final ListenKit? kit;
  final EditionStore? editions;

  /// A book's files on this phone (Grimmory's EPUB, PDF and so on) and the downloads of them; null where the app has none.
  final BookFiles? bookFiles;

  /// The connection, for the server's part of the listening pages; null where the app has none (a test).
  final AppController? controller;

  /// Opens Settings > Server > Audiobookshelf (the server route, ADR-0046) from a screen that finds Audiobookshelf
  /// not available ([AbsAccount.available]); null where the app has no such screen to open.
  final void Function(BuildContext context)? openAbsSettings;

  /// Opens Import and checks on its Bookmarks tab, with the screen's services; null where the app has no such screen
  /// (the Bookmarks row then opens a bare one).
  final void Function(BuildContext context)? openBookmarks;

  /// Opens a work's page over what [context] (a navigator's own) is showing; null where the app has no library to open
  /// it from. The full-screen player asks it for the book's page.
  final void Function(BuildContext context, int workId)? openWork;

  static ListenScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ListenScope>();

  @override
  bool updateShouldNotify(ListenScope old) =>
      old.kit != kit ||
      old.editions != editions ||
      old.bookFiles != bookFiles ||
      old.controller != controller ||
      (old.openAbsSettings == null) != (openAbsSettings == null) ||
      (old.openBookmarks == null) != (openBookmarks == null) ||
      (old.openWork == null) != (openWork == null);
}
