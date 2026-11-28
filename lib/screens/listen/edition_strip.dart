import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_scope.dart';
import '../../listen/mirror/edition_store.dart';
import 'abs_book_screen.dart';

/// On a work's page: the forms of it a source holds. For now one: the audiobook on Audiobookshelf, with a button
/// that opens it. Nothing at all for a work with no edition, which is what every book was before sources.
class EditionStrip extends StatelessWidget {
  const EditionStrip({super.key, required this.workId});

  final int workId;

  @override
  Widget build(BuildContext context) {
    final scope = ListenScope.of(context);
    final kit = scope?.kit;
    final store = scope?.editions;
    if (kit == null || store == null) return const SizedBox.shrink();
    return FutureBuilder<List<Edition>>(
      future: store.editionsOf(workId),
      builder: (context, snap) {
        final audio = [
          for (final e in snap.data ?? const <Edition>[])
            if (e.type == EditionType.audio) e,
        ];
        if (audio.isEmpty) return const SizedBox.shrink();
        final e = audio.first;
        return ListenableBuilder(
          listenable: kit.abs,
          builder: (context, _) {
            final missing = e.state == EditionState.missing;
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: !kit.abs.signedIn
                  ? Text(context.tr('app.listen.edition_sign_in'))
                  : missing
                  ? Text(context.tr('app.listen.edition_missing'))
                  : FilledButton.tonalIcon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              AbsBookScreen(kit: kit, itemId: e.remoteId),
                        ),
                      ),
                      icon: const Icon(Icons.headphones),
                      label: Text(context.tr('app.listen.edition_listen')),
                    ),
            );
          },
        );
      },
    );
  }
}
