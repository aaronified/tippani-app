import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../listen/abs/abs_account.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import 'abs_screen.dart';

/// Settings > Libraries: the places the app listens to, reads from and watches. Audiobookshelf is the first.
class LibrariesScreen extends StatelessWidget {
  const LibrariesScreen({super.key, required this.abs});

  final AbsAccount abs;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('app.listen.libraries'))),
      body: ListenableBuilder(
        listenable: abs,
        builder: (context, _) => ListView(
          children: [
            ListTile(
              leading: const Icon(Ti.books),
              title: Text(context.tr('app.listen.abs_title')),
              subtitle: Text(
                abs.signedIn
                    ? context.tr('app.listen.signed_in_to', {
                        'name': abs.username ?? '',
                        'server': abs.serverUrl ?? '',
                      })
                    : context.tr('app.listen.not_signed_in'),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => AbsScreen(abs: abs)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
