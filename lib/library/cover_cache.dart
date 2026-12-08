import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../api/api_client.dart';
import '../app_controller.dart';
import '../sync/fingerprint.dart';
import 'models.dart';
import 'poster.dart';

/// Where a work's cover picture comes from. An interface so a test can stand in for the server and the disk.
abstract class CoverSource {
  /// The picture file for the server's cover [name], fetched and kept on the phone the first time, or null when
  /// there is none to show (no cover, no server, or the server did not answer). A picture already known to be on the
  /// phone comes back as a [SynchronousFuture], so a tile can draw it in the frame it is built in.
  Future<File?> fileFor(String name);

  /// One asker of [name] no longer needs it (a tile scrolled away before its picture came). A fetch nobody is still
  /// waiting for is not started. Nothing by default.
  void unwanted(String name) {}

  /// Sends [bytes] to the server as [work]'s cover and returns the new cover name, or null if that did not work
  /// (not on the server yet, or the server refused it).
  Future<String?> upload(Work work, Uint8List bytes, String fileName);
}

/// The server's own cover names: sixteen hex digits and a picture extension. Anything else is never fetched, so
/// a name from the server can not point anywhere but the cover folder.
final coverName = RegExp(r'^[0-9a-f]{16}\.(jpg|png|webp|gif|svg)$');

/// Covers fetched from the paired server and kept in the app's own storage. The server names a cover file
/// once and never reuses the name, so a cover fetched is good for good and a changed cover is a new name.
class CoverCache implements CoverSource {
  CoverCache(this._controller, {this._folder, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppController _controller;
  Directory? _folder;
  final DateTime Function() _clock;
  final _failedAt = <String, DateTime>{};
  final _inFlight = <String, Future<File?>>{};

  /// The pictures known to be on the phone, by name: asked of the disk once, then answered from here with no wait.
  final _known = <String, File>{};

  /// How many tiles are waiting for each picture being fetched; a fetch whose count falls to nought before it starts
  /// is dropped.
  final _wanted = <String, int>{};

  /// Fetches waiting for one of the [maxFetches] turns, the most recently asked last: a fling past a hundred covers
  /// fetches the ones it stopped on first.
  final _queue = <String, Completer<bool>>{};
  int _running = 0;

  /// How many covers are fetched from the server at once.
  static const maxFetches = 4;

  /// How long a cover that could not be fetched is left alone before it is tried again.
  static const retryAfter = Duration(minutes: 2);

  Future<Directory>? _ready;

  /// The cover folder, made once. Asking the disk whether it exists before every picture was a second wait per tile.
  Future<Directory> _dir() => _ready ??=
      () async {
        var d = _folder;
        if (d == null) {
          final base = await getApplicationSupportDirectory();
          d = Directory('${base.path}/covers');
          _folder = d;
        }
        await d.create(recursive: true);
        return d;
      }().catchError((Object e) {
        _ready = null;
        throw e;
      });

  /// Keeps [bytes], a picture chosen on the phone, under a name of the server's own shape and returns that
  /// name, so a screen draws it at once while the upload waits for the server. The server names the picture
  /// again when it takes it, and the screens follow that name.
  Future<String> keepLocal(Uint8List bytes, String fileName) async {
    final dot = fileName.lastIndexOf('.');
    final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    final kind = const ['jpg', 'png', 'webp', 'gif'].contains(ext)
        ? ext
        : 'jpg';
    final random = Random.secure();
    final stem = List.generate(
      16,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    final name = '$stem.$kind';
    final file = File('${(await _dir()).path}/$name');
    final tmp = File('${file.path}.part');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
    _known[name] = file;
    return name;
  }

  /// Removes the picture named [name] from the phone, if it is there.
  Future<void> discard(String name) async {
    if (!coverName.hasMatch(name)) return;
    _known.remove(name);
    final file = File('${(await _dir()).path}/$name');
    if (await file.exists()) await file.delete();
  }

  /// Removes every picture kept: the phone was unpaired, and what it kept is the last account's.
  Future<void> clear() async {
    _known.clear();
    final dir = await _dir();
    await for (final f in dir.list()) {
      if (f is! File) continue;
      try {
        await f.delete();
      } on FileSystemException {
        // a picture that was being written as this ran: the next clear takes it
      }
    }
    _failedAt.clear();
  }

  /// Whether the picture named [name] is already on the phone.
  Future<bool> kept(String name) async =>
      coverName.hasMatch(name) &&
      (_known.containsKey(name) ||
          await File('${(await _dir()).path}/$name').exists());

  @override
  Future<File?> fileFor(String name) {
    if (!coverName.hasMatch(name)) return Future.value(null);
    final known = _known[name];
    if (known != null) return SynchronousFuture(known);
    _wanted[name] = (_wanted[name] ?? 0) + 1;
    // The callback must not return the future it removes: whenComplete waits for a returned future, and this one
    // would be waiting for itself.
    return _inFlight[name] ??= _fetch(name).whenComplete(() {
      _inFlight.remove(name);
      _wanted.remove(name);
    });
  }

  @override
  void unwanted(String name) {
    final n = _wanted[name];
    if (n == null) return;
    if (n > 1) {
      _wanted[name] = n - 1;
      return;
    }
    _wanted.remove(name);
    // not started yet: let it go; one already on the wire is finished and kept
    _queue.remove(name)?.complete(false);
  }

  /// Waits for one of the [maxFetches] turns. False when every asker went away first.
  Future<bool> _turn(String name) {
    if (_running < maxFetches) {
      _running++;
      return SynchronousFuture(true);
    }
    final c = Completer<bool>();
    _queue[name] = c;
    return c.future;
  }

  void _done() {
    if (_queue.isEmpty) {
      _running--;
      return;
    }
    // the turn passes straight on, to the most recent asker
    final name = _queue.keys.last;
    _queue.remove(name)!.complete(true);
  }

  Future<File?> _fetch(String name) async {
    final file = File('${(await _dir()).path}/$name');
    if (await file.exists()) return _known[name] = file;
    final failed = _failedAt[name];
    if (failed != null && _clock().difference(failed) < retryAfter) return null;
    if (!await _turn(name)) return null;
    try {
      final bytes = await _controller.withClient(
        (c) => c.getBytes('/covers/$name'),
      );
      if (bytes == null || bytes.isEmpty) return null;
      // written whole or not at all, so a half-written picture is never shown
      final tmp = File('${file.path}.part');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(file.path);
      _failedAt.remove(name);
      return _known[name] = file;
    } on ApiException {
      _failedAt[name] = _clock();
      return null;
    } on FileSystemException {
      _failedAt[name] = _clock();
      return null;
    } finally {
      _done();
    }
  }

  @override
  Future<String?> upload(Work work, Uint8List bytes, String fileName) async {
    final id = work.serverId;
    if (id == null) return null;
    final route = workRoute(realmOfKind(work.kind));
    try {
      return await _controller.withClient<String?>((c) async {
        await c.postFile('$route/$id/cover', 'file', bytes, fileName);
        final row = await c.getJson('$route/$id');
        final name = row is Map
            ? (row[work.kind == WorkKind.book || work.kind == WorkKind.other
                  ? 'cover_path'
                  : 'poster_path'])
            : null;
        return name is String ? name : null;
      });
    } on ApiException {
      return null;
    }
  }
}

/// Gives the screens below it the [CoverSource], so a cover picture can be shown without every screen taking one.
class CoverScope extends InheritedWidget {
  const CoverScope({super.key, required this.source, required super.child});

  final CoverSource? source;

  static CoverSource? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CoverScope>()?.source;

  @override
  bool updateShouldNotify(CoverScope old) => old.source != source;
}

/// A work's cover as a picture of [width] by [height], or [fallback] while there is none (and while it loads).
class WorkCover extends StatefulWidget {
  const WorkCover({
    super.key,
    required this.work,
    this.width = 56,
    this.height = 80,
    required this.fallback,
  });

  final Work work;
  final double width, height;
  final Widget fallback;

  @override
  State<WorkCover> createState() => _WorkCoverState();
}

class _WorkCoverState extends State<WorkCover> {
  CoverSource? _source;
  String _name = '';
  File? _file;

  /// Whether an ask is out and not answered; a tile that goes away while it is says so, so a fetch nobody will see
  /// is not made.
  bool _waiting = false;
  int _asks = 0;
  Timer? _retry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(WorkCover old) {
    super.didUpdateWidget(old);
    _look();
  }

  @override
  void dispose() {
    _letGo();
    super.dispose();
  }

  void _letGo() {
    _retry?.cancel();
    _retry = null;
    _asks++;
    if (_waiting) _source?.unwanted(_name);
    _waiting = false;
  }

  void _look() {
    final source = CoverScope.of(context);
    if (source == _source && widget.work.cover == _name) return;
    _letGo();
    _source = source;
    _name = widget.work.cover;
    _file = null;
    _ask();
  }

  /// Asks for the picture. One already on the phone is answered in this same frame, so a tile scrolled back to draws
  /// its cover at once rather than its monogram first. A picture that could not be had is asked for again after
  /// [CoverCache.retryAfter], for as long as the tile is on the screen.
  void _ask() {
    final source = _source;
    if (source == null || _name.isEmpty) return;
    final ask = ++_asks;
    var building = true;
    void answer(File? file) {
      if (ask != _asks) return;
      _waiting = false;
      if (file == null) {
        _retry = Timer(CoverCache.retryAfter, () {
          _retry = null;
          if (mounted) _ask();
        });
      }
      if (building) {
        _file = file;
      } else if (mounted && file != _file) {
        setState(() => _file = file);
      }
    }

    _waiting = true;
    source.fileFor(_name).then(answer, onError: (Object _) => answer(null));
    building = false;
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file == null) return widget.fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Poster(
        file: file,
        width: widget.width,
        height: widget.height,
        fallback: widget.fallback,
      ),
    );
  }
}

/// The cover exactly as it was kept, uncropped and with nothing drawn round it (the shelf's poster fills a square
/// cover out to portrait; the full-screen view shows the real picture).
class OriginalCover extends StatelessWidget {
  const OriginalCover({super.key, required this.work, required this.fallback});

  final Work work;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final source = CoverScope.of(context);
    if (source == null || work.cover.isEmpty) return fallback;
    return FutureBuilder<File?>(
      future: source.fileFor(work.cover),
      builder: (context, snap) {
        final file = snap.data;
        if (file == null) return fallback;
        return Image.file(
          file,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => fallback,
        );
      },
    );
  }
}
