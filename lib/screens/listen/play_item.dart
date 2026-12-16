import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/abs/abs_models.dart';
import '../../listen/abs/abs_problem.dart';
import '../../listen/listen_kit.dart';
import '../../listen/listen_scope.dart';
import 'abs_book_screen.dart';
import 'player_screen.dart';

/// Starts, or goes on with, the audiobook [itemId] and shows the full-screen player. The one function the work page's
/// Listen button, the Audiobookshelf page, Continue and a chapter or bookmark all call, so the book starts the same way
/// from each.
///
/// A book already loaded is left alone (and resumed when paused) unless [from] says where to start. [known] is what the
/// caller already has of the book, so nothing is asked of the server for its title; otherwise it is asked once. When it
/// cannot be, the reason is said in a snack bar and nothing starts.
Future<void> playItem(
  BuildContext context,
  ListenKit kit,
  String itemId, {
  double? from,
  AbsBook? known,
}) async {
  final player = kit.player;
  if (player.state?.itemId != itemId || from != null) {
    final c = kit.abs.client();
    if (c == null) return;
    try {
      final b = known ?? (await c.book(itemId)).book;
      await player.play(
        itemId: b.id,
        title: b.title,
        author: b.author,
        coverUrl: c.coverUri(b.id, width: 600, stamp: b.updatedAt).toString(),
        startSeconds: from,
      );
    } on AbsException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(context.tr(absProblemToken(e)))),
          );
      }
      return;
    } finally {
      c.close();
    }
  } else if (!player.playing) {
    await player.resume();
  }
  if (!context.mounted) return;
  await openPlayer(context, kit);
}

/// Opens the audiobook a list shows: the work's page when the audiobook is linked to one (ADR-0114), else the Audiobookshelf
/// page.
Future<void> openBook(BuildContext context, ListenKit kit, AbsBook book) =>
    _open(context, kit, book.id, known: book);

/// [openBook] for an item the list knows only by id (a history row).
Future<void> openBookById(BuildContext context, ListenKit kit, String itemId) =>
    _open(context, kit, itemId);

Future<void> _open(
  BuildContext context,
  ListenKit kit,
  String itemId, {
  AbsBook? known,
}) async {
  final scope = ListenScope.of(context);
  final open = scope?.openWork;
  final edition = open == null
      ? null
      : await scope!.editions?.byRemote('abs', itemId);
  if (!context.mounted) return;
  if (edition != null && open != null) {
    open(context, edition.workId);
    return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => AbsBookScreen(kit: kit, itemId: itemId, known: known),
    ),
  );
}
