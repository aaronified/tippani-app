import 'package:flutter/material.dart';

import '../../theme/danger.dart';

import '../../l10n/l10n.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/listen_kit.dart';

/// The two things a listener can do about where they are in a book, beside Resume and Play: take it off Continue
/// listening, and reset the progress (which also takes it off). Both are done on the Audiobookshelf server, so every
/// app that signs in to it agrees.
enum ProgressAction { removeFromContinue, reset }

/// Does [action] for [itemId] on the server and says so. Returns true when it was done (and false when it was
/// declined, or there was no progress to act on). Resetting asks first, and stops the player if it has this book
/// open, since its place is what is being thrown away.
Future<bool> runProgressAction(
  BuildContext context,
  ListenKit kit,
  AbsClient client,
  String itemId,
  ProgressAction action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final tr = context.tr;
  if (action == ProgressAction.reset) {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.listen.reset_progress_title')),
        content: Text(context.tr('app.listen.reset_progress_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('app.anthologies.keep_it')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.listen.reset_progress')),
          ),
        ],
      ),
    );
    if (sure != true) return false;
  }
  try {
    final me = await client.me();
    final p = me.progress.where((x) => x.itemId == itemId).firstOrNull;
    if (p == null || p.id.isEmpty) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(tr('app.listen.no_progress_to_change'))),
        );
      return false;
    }
    if (action == ProgressAction.reset) {
      await client.resetProgress(p.id);
      if (kit.player.state?.itemId == itemId) await kit.player.stop();
    } else {
      await client.removeFromContinueListening(p.id);
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            action == ProgressAction.reset
                ? tr('app.listen.progress_reset')
                : tr('app.listen.removed_from_continue'),
          ),
        ),
      );
    return true;
  } on AbsException {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(tr('app.listen.progress_change_failed'))),
      );
    return false;
  }
}
