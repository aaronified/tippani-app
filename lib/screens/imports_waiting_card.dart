import 'package:flutter/material.dart';

import '../imports/import_service.dart';
import '../l10n/l10n.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';

/// The card that says imported quotes wait for approval, with the button that opens them. ONE card for Home and for a
/// work's page, so the two say it the same way.
class ImportsWaitingCard extends StatelessWidget {
  const ImportsWaitingCard({
    super.key,
    required this.count,
    required this.onReview,
  });

  final int count;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SurfaceCard(
        color: scheme.secondaryContainer,
        child: ListTile(
          leading: Icon(Ti.archive, color: scheme.onSecondaryContainer),
          title: Text(
            trn('app.dashboard.imports_waiting', count),
            style: TextStyle(color: scheme.onSecondaryContainer),
          ),
          trailing: TextButton(
            onPressed: onReview,
            child: Text(context.tr('app.dashboard.review')),
          ),
        ),
      ),
    );
  }
}

/// Where the app's pending imports are asked for and opened from, for the screens that sit far from the harness.
class ImportsScope extends InheritedWidget {
  const ImportsScope({
    super.key,
    required this.service,
    required this.open,
    required super.child,
  });

  final ImportService? service;
  final void Function(BuildContext context) open;

  static ImportsScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ImportsScope>();

  @override
  bool updateShouldNotify(ImportsScope old) => old.service != service;
}

/// [ImportsWaitingCard] when the queue holds anything, and nothing at all when it does not (or the server is not
/// there to ask).
class ImportsWaiting extends StatefulWidget {
  const ImportsWaiting({super.key});

  @override
  State<ImportsWaiting> createState() => _ImportsWaitingState();
}

class _ImportsWaitingState extends State<ImportsWaiting> {
  int _n = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ask();
  }

  Future<void> _ask() async {
    final s = ImportsScope.of(context)?.service;
    if (s == null || !s.available) return;
    try {
      final n = await s.pending();
      if (mounted && n != _n) setState(() => _n = n);
    } on Object {
      // the card is a nicety; the Import screen says what is wrong
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = ImportsScope.of(context);
    if (_n == 0 || scope == null) return const SizedBox.shrink();
    return ImportsWaitingCard(count: _n, onReview: () => scope.open(context));
  }
}
