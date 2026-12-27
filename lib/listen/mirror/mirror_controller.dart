import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../settings/preference_scope.dart';
import '../abs/abs_account.dart';
import '../../library/models.dart';
import '../abs/abs_client.dart';
import '../abs/abs_models.dart';
import 'abs_mirror.dart';
import 'edition_store.dart';

/// Which Audiobookshelf libraries are mirrored into the library, for the account in use, and the runs.
///
/// Nothing is mirrored until the person ticks a library. A run happens on events only (a library ticked, the app
/// opening, the Refresh press), never on a timer.
class MirrorController extends ChangeNotifier {
  MirrorController({
    required this.abs,
    required this.mirror,
    required this.editions,
    this.keepPicture,
    this._prefs,
    PreferenceScope? scope,
  }) : _scope = scope ?? PreferenceScope.instance;

  final AbsAccount abs;
  final AbsMirror mirror;
  final EditionStore editions;

  /// Keeps a cover on the phone and names it; with none, covers are not fetched.
  final Future<String> Function(Uint8List bytes, String fileName)? keepPicture;

  SharedPreferences? _prefs;
  final PreferenceScope _scope;

  List<String> _chosen = const [];
  bool _running = false;
  int _seen = 0;
  MirrorReport? _last;
  Object? _error;

  /// The ids of the libraries to mirror.
  List<String> get chosen => _chosen;
  bool get running => _running;

  /// How many books the running run has gone through.
  int get seen => _seen;

  /// What the last run in this session did.
  MirrorReport? get lastReport => _last;
  Object? get error => _error;

  String get _key => _scope.key(PrefKeys.listen('mirror_libraries'));

  Future<void> load() async {
    final p = _prefs ??= await SharedPreferences.getInstance();
    _chosen = p.getStringList(_key) ?? const [];
    notifyListeners();
  }

  Future<void> choose(String libraryId, bool on) async {
    final next = [..._chosen.where((i) => i != libraryId), if (on) libraryId];
    _chosen = next;
    final p = _prefs ??= await SharedPreferences.getInstance();
    await p.setStringList(_key, next);
    notifyListeners();
  }

  /// The last run that has not been undone, for the Undo button.
  /// The edition of [itemId] when it is linked to a work the book shares (matched by title or by hand).
  Future<Edition?> sharedEdition(String itemId) async {
    final e = await editions.byRemote(mirror.sourceId, itemId);
    return e == null || e.matchedBy == 'created' ? null : e;
  }

  Future<Work?> workOf(Edition e) => mirror.library.work(e.workId);

  Future<Work?> unlink(AbsBook b) => mirror.unlink(b);

  Future<MirrorBatch?> lastBatch() => editions.lastBatch(mirror.sourceId);

  /// Mirrors the chosen libraries now. Quiet when none is chosen or the person is not signed in; a run already
  /// going is not started twice. True when a run was made, however it went ([error] says).
  Future<bool> run() async {
    if (_running || _chosen.isEmpty) return false;
    final client = abs.client();
    if (client == null) return false;
    _running = true;
    _seen = 0;
    _error = null;
    notifyListeners();
    try {
      _last = await mirror.run(
        client,
        _chosen,
        onProgress: (n) {
          _seen = n;
          notifyListeners();
        },
      );
      // what the books are called, who wrote them and what they look like comes after the list, so the list is there
      // first; a call takes the next few dozen, and the next opening takes the rest
      await _fill(client);
    } on AbsException catch (e) {
      _error = e;
    } finally {
      client.close();
      _running = false;
      notifyListeners();
    }
    return true;
  }

  Future<void> _fill(AbsClient client) async {
    final keep = keepPicture;
    if (keep == null) return;
    _filling = true;
    notifyListeners();
    try {
      // one pass over what needs a look, a page at a time; what is past the run's share waits for the next opening
      _toFetch = await mirror.fillMetadata(
        client,
        keepPicture: keep,
        limit: fillPerRun,
        onLeft: (n) {
          _toFetch = n;
          notifyListeners();
        },
      );
      notifyListeners();
    } finally {
      _filling = false;
    }
  }

  /// How many books one run fills at most (the twenty calls of forty it was), so opening the app does not spend
  /// minutes on a large library.
  static const fillPerRun = 800;

  bool _filling = false;
  int _toFetch = 0;

  /// Whether covers and details are being fetched.
  bool get filling => _filling;

  /// How many books still wait for their cover or details, as of the last round.
  int get toFetch => _toFetch;

  /// How many fetches failed this session, and what the last failure said (empty when none).
  int get fetchFailed => mirror.failed;
  Object? get fetchError => mirror.lastError;
  int get fetched => mirror.filled;

  /// Fetches the covers and details of the mirrored books now, every one again, whatever was tried this session.
  /// True when a fetch was made, however it went ([error], [fetched] and [fetchFailed] say).
  Future<bool> fetchMetadata() async {
    if (_running || _filling) return false;
    final client = abs.client();
    if (client == null) return false;
    mirror.forgetTried();
    _error = null;
    try {
      await _fill(client);
    } on AbsException catch (e) {
      _error = e;
    } finally {
      client.close();
      notifyListeners();
    }
    return true;
  }

  /// Takes back the last run; returns the titles it left because the reader had touched them.
  Future<List<String>> undoLast() async {
    final b = await lastBatch();
    if (b == null) return const [];
    final left = await mirror.undo(b.id);
    _last = null;
    notifyListeners();
    return left;
  }
}
