import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/download_state.dart';
import '../admin_widgets.dart' show confirmDialog;
import 'listen_format.dart';

/// Deleting a downloaded book, after asking. The one place, so the book's page and the Downloads list behave alike.
Future<void> deleteDownloadAsking(
  BuildContext context,
  ListenKit kit,
  DownloadItem d,
) async {
  final yes = await confirmDialog(
    context,
    title: context.tr('app.listen.delete_download'),
    body: context.tr('app.listen.delete_download_body', {
      'title': d.title,
      'size': bytesLabel(d.bytesDone),
    }),
    yes: context.tr('app.listen.remove'),
    danger: true,
  );
  if (yes) await kit.player.deleteDownload(d.itemId);
}

/// Stopping a download that is coming, after asking: stopping removes what was fetched so far.
Future<void> stopDownloadAsking(
  BuildContext context,
  ListenKit kit,
  DownloadItem d,
) async {
  final yes = await confirmDialog(
    context,
    title: context.tr('app.listen.dl_cancel'),
    body: context.tr('app.listen.stop_download_body', {
      'title': d.title,
      'size': bytesLabel(d.bytesDone),
    }),
    yes: context.tr('app.listen.stop_download_yes'),
    danger: true,
  );
  if (yes) await kit.player.cancelDownload(d.itemId);
}
