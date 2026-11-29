import 'dart:collection';

import 'package:flutter/widgets.dart';

/// Work a screen does behind the user's back, one job at a time, in the order it was asked for. When the queue runs
/// dry the screen's [resync] runs once, so a burst of actions costs one refresh. Nothing here ever blocks the
/// screen: a job that fails is the job's own business (it puts its rows back and says so), and the queue goes on.
///
/// This is the app's rule for every list screen: an action shows its effect at once, the server call is queued, and the
/// refresh happens quietly afterwards. Nothing is greyed out and no list is swapped for a spinner while it goes on.
class BackgroundQueue extends ChangeNotifier {
  BackgroundQueue({required this.resync});

  /// Run once each time the queue has emptied, to bring the screen back in line with the server.
  final Future<void> Function() resync;

  final _jobs = Queue<Future<void> Function()>();
  bool _running = false;
  bool _syncing = false;
  bool _disposed = false;
  int _pending = 0;
  int _finished = 0;

  /// Jobs waiting or running.
  int get pending => _pending;

  /// How many jobs have finished, in the order they were added: a job added as number n is finished when this
  /// reaches n.
  int get finished => _finished;

  /// True while a job runs or the resync does: a thin progress line may show it, nothing else should.
  bool get working => _pending > 0 || _syncing;

  void add(Future<void> Function() job) {
    _jobs.add(job);
    _pending++;
    _tell();
    _pump();
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (true) {
        while (_jobs.isNotEmpty) {
          final job = _jobs.removeFirst();
          try {
            await job();
          } on Object catch (e, s) {
            // a job reports its own trouble; one that did not must still not stop the rest
            debugPrint('background job failed: $e\n$s');
          }
          _pending--;
          _finished++;
          _tell();
        }
        _syncing = true;
        _tell();
        try {
          await resync();
        } on Object catch (e, s) {
          debugPrint('background resync failed: $e\n$s');
        }
        _syncing = false;
        _tell();
        if (_jobs.isEmpty) break;
      }
    } finally {
      _running = false;
    }
  }

  /// Completes when everything asked for has been done and the resync after it has run. For tests and for a screen
  /// that is closing.
  Future<void> idle() async {
    while (working || _running) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// For a screen that lists things the user can answer (fix, ignore, approve, delete): [act] hides the rows at once
/// and queues the server call; the rows come back, with the reason, if the call fails; and when the queue empties the
/// list is read again quietly (through [reloadQuietly], which must keep the old list on screen until the new one
/// lands). A hidden row stays hidden until a read that began after its call finished has come back, so it cannot
/// flicker back in between.
mixin QuietActions<W extends StatefulWidget> on State<W> {
  /// Rows the user has acted on and the server has not yet confirmed: key to (the job's number, where it went).
  final Map<String, ({int seq, String to})> hidden = {};
  int _seq = 0;
  int _done = 0;

  /// The screen's quiet re-read: no spinner, the old data stays up until the answer arrives.
  Future<void> Function()? reloadQuietly;

  late final BackgroundQueue queue = BackgroundQueue(resync: _resync);

  bool isHidden(String key) => hidden.containsKey(key);

  /// How many hidden rows were sent to [to] ('fixed', 'ignored', 'restored' ...), to keep counts honest.
  int hiddenTo(String to) => hidden.values.where((h) => h.to == to).length;

  Future<void> _resync() async {
    final upto = _done;
    await reloadQuietly?.call();
    if (mounted) {
      setState(() => hidden.removeWhere((_, h) => h.seq <= upto));
    }
  }

  /// Hides [keys] now, runs [job] in the background, and puts the rows back, calling [onError] with the words, when
  /// the job throws a [ServerFailure]-like error (anything it throws that [errorWords] can read).
  void act(
    List<String> keys,
    String to,
    Future<void> Function() job, {
    required String? Function(Object error) errorWords,
    required void Function(String words) onError,
  }) {
    final seq = ++_seq;
    setState(() {
      for (final k in keys) {
        hidden[k] = (seq: seq, to: to);
      }
    });
    queue.add(() async {
      try {
        await job();
      } on Object catch (e) {
        final words = errorWords(e);
        if (words == null) rethrow;
        if (mounted) {
          setState(() => hidden.removeWhere((_, h) => h.seq == seq));
          onError(words);
        }
      } finally {
        _done = seq;
      }
    });
  }

  @override
  void dispose() {
    queue.dispose();
    super.dispose();
  }
}
