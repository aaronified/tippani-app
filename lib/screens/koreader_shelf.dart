import 'package:flutter/material.dart';

import '../api/koreader_gateway.dart';
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../tools/koreader_service.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/app_chip.dart';

/// "Shelf" on a book's page (ADR-0098, ADR-0105): the reader's shelves, one per paired KOReader or Readest and named for
/// it, each a chip that is lit while the book is on it. Pressing a chip puts the book on that shelf or takes it off at
/// once and says what happened; a book with no ebook in a library folder gets a plain sentence, not a failure. A shelf is
/// a place the book is put, which is not the same as where the reader is with it (the status, ShelfCard).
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

  // names are unique on the server now; a device made before that and still sharing one is told apart by its number
  final seen = <String>{};
  final label = <int, String>{};
  for (final d in devices) {
    final name = d.name.isEmpty ? '#${d.id}' : d.name;
    label[d.id] = seen.add(name.toLowerCase()) ? name : '$name #${d.id}';
  }

  await showModalBottomSheet<void>(
    context: anchor,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(
      builder: (context, setState) {
        Future<void> toggle(KoreaderDevice d) async {
          try {
            final outcome = onShelf[d.id]!
                ? await service.remove(d.id, bookId)
                : await service.put(d.id, bookId);
            if (!context.mounted) return;
            if (outcome != ShelfOutcome.noEbook) {
              setState(() => onShelf[d.id] = outcome == ShelfOutcome.added);
            }
            say(
              context.tr(
                switch (outcome) {
                  ShelfOutcome.added => 'app.koreader.added',
                  ShelfOutcome.removed => 'app.koreader.removed',
                  ShelfOutcome.noEbook => 'app.koreader.no_ebook',
                },
                {'device': label[d.id]!},
              ),
            );
          } on ServerException catch (e) {
            say(e.message);
          }
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Ti.bookmark,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      context.tr('common.action.shelf.label'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ChipWrap(
                  children: [
                    for (final d in devices)
                      AppChip.filter(
                        controlKey: ValueKey('shelf-device-${d.id}'),
                        avatar: const Icon(Ti.devices, size: IconSizes.inline),
                        label: Text(label[d.id]!),
                        selected: onShelf[d.id]!,
                        onSelected: (_) => toggle(d),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
