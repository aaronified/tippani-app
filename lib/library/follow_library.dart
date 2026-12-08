import 'dart:async';

import 'package:flutter/widgets.dart';

import 'library_store.dart';

/// A load that never runs twice at once. Asked while it runs, it notes that and runs once more when the run ends;
/// asked ten times while it runs, it still runs once more, not ten. The future it gives completes when the library
/// has been read after the last ask.
class CoalescedLoad {
  CoalescedLoad(this._run);

  final Future<void> Function() _run;
  Future<void>? _running;
  bool _again = false;

  /// Whether another ask came in while this run was going: what it read is already out of date, and the run that
  /// follows will replace it, so a screen need not show it.
  bool get stale => _again;

  Future<void> call() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop();
  }

  Future<void> _loop() async {
    try {
      do {
        _again = false;
        await _run();
      } while (_again);
    } finally {
      _running = null;
    }
  }
}

/// A screen that shows the library and keeps up with it: it reloads when [LibraryStore.updates] fires (a change made
/// in another section, by a sync, a mirror or a fill), at most one load at a time however many notices arrive, and
/// not at all while it is out of sight (another tab, a page of the Boards tab not on screen, a page pushed over
/// it): it reloads once when it comes back into view instead.
///
/// The screen implements [library] and [loadLibrary] (ONE read of what it shows, then setState), and calls
/// [reload] wherever it would have called its load. In [loadLibrary], `if (reloadPending) return;` before setState
/// drops a read that a newer ask has already overtaken.
mixin FollowsLibrary<T extends StatefulWidget> on State<T> {
  LibraryStore get library;

  /// One read of what the screen shows. Called through [reload], never directly.
  Future<void> loadLibrary();

  late final CoalescedLoad _loader = CoalescedLoad(() async {
    if (mounted) await loadLibrary();
  });
  StreamSubscription<void>? _updates;
  bool _inView = true;
  bool _missed = false;

  /// Reads the library again (coalesced: see [CoalescedLoad]).
  Future<void> reload() => _loader();

  /// A newer [reload] is waiting: what the running one read is already out of date.
  bool get reloadPending => _loader.stale;

  @override
  void initState() {
    super.initState();
    _updates = library.updates.listen((_) {
      if (!mounted) return;
      if (_inView) {
        reload();
      } else {
        _missed = true;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inView = Visibility.of(context) && TickerMode.valuesOf(context).enabled;
    if (_inView && _missed) {
      _missed = false;
      reload();
    }
  }

  @override
  void dispose() {
    _updates?.cancel();
    super.dispose();
  }
}
