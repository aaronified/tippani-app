import 'package:flutter/material.dart';

import '../api/koreader_gateway.dart';
import '../api/server_call.dart';
import '../detail/pickers.dart';
import '../l10n/l10n.dart';
import '../tools/koreader_service.dart';

/// "Add to a KOReader shelf" on a book's page (ADR-0098): one list of the reader's KOReader devices, each saying what
/// pressing it does (add this book to its shelf, or take it off), in the app's own popup. Choosing one does it at once and
/// says what happened; a book with no ebook in a library folder gets a plain sentence, not a failure.
///
/// [bookId] is the book's id on the server.
Future<void> offerKoreaderShelf(
  BuildContext anchor,
  KoreaderService service, {
  required int bookId,
}) async {
  final messenger = ScaffoldMessenger.of(anchor);
  void say(String words) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(words)));

  final List<KoreaderDevice> devices;
  final Map<int, bool> onShelf = {};
  try {
    devices = await service.devices();
    for (final d in devices) {
      onShelf[d.id] = (await service.shelf(d.id))
          .any((b) => b.bookId == bookId);
    }
  } on ServerException catch (e) {
    say(e.message);
    return;
  }
  if (!anchor.mounted) return;
  if (devices.isEmpty) {
    say(anchor.tr('app.koreader.no_device'));
    return;
  }

  // two e-readers can carry one name: the later is told apart by its number, so a row is never ambiguous
  final seen = <String>{};
  final label = <int, String>{};
  for (final d in devices) {
    final name = d.name.isEmpty ? '#${d.id}' : d.name;
    final own = seen.add(name) ? name : '$name #${d.id}';
    label[d.id] = anchor.tr(
      onShelf[d.id]! ? 'app.koreader.remove_from' : 'app.koreader.add_to',
      {'device': own},
    );
  }
  final picked = await pickOne(
    anchor,
    title: anchor.tr('app.koreader.add_to_shelf'),
    options: [for (final d in devices) label[d.id]!],
    current: '',
  );
  if (picked == null || picked.isEmpty || !anchor.mounted) return;
  final device = devices.firstWhere((d) => label[d.id] == picked);
  final name = device.name.isEmpty ? '#${device.id}' : device.name;
  try {
    final outcome = onShelf[device.id]!
        ? await service.remove(device.id, bookId)
        : await service.put(device.id, bookId);
    if (!anchor.mounted) return;
    say(
      anchor.tr(
        switch (outcome) {
          ShelfOutcome.added => 'app.koreader.added',
          ShelfOutcome.removed => 'app.koreader.removed',
          ShelfOutcome.noEbook => 'app.koreader.no_ebook',
        },
        {'device': name},
      ),
    );
  } on ServerException catch (e) {
    say(e.message);
  }
}
