import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../api/api_client.dart';
import '../api/capabilities.dart';
import '../app_controller.dart';
import '../lookup/check.dart' show LocalCovers;
import '../lookup/pictures.dart' show imageWidth;
import '../sync/fingerprint.dart';
import 'models.dart';
import 'poster.dart';

/// Where a work's cover picture comes from. An interface so a test can stand in for the server and the disk.
abstract class CoverSource {
  /// The picture file for the server's cover [name], fetched and kept on the phone the first time, or null when
  /// there is none to show (no cover, no server, or the server did not answer). A picture already known to be on the
  /// phone comes back as a [SynchronousFuture], so a tile can draw it in the frame it is built in.
  Future<File?> fileFor(String name);

  /// The picture [name] for a tile [pixels] wide on the screen (device pixels, [posterPixels]): a copy at least that
  /// wide when the server can make one, so a shelf does not download every cover at the size it was scanned. Never
  /// what the full-screen view or the work page show: those ask [fileFor], the original. By default the original.
  Future<File?> tileFor(String name, int pixels) => fileFor(name);

  /// The best copy of [name] already on the phone, the original or a small one, without asking the server; null when
  /// there is none. By default none.
  Future<File?> keptCopy(String name) async => null;

  /// One asker of [name] no longer needs it (a tile scrolled away before its picture came). A fetch nobody is still
  /// waiting for is not started. Nothing by default.
  void unwanted(String name) {}

  /// [unwanted] for an ask made with [tileFor] at [pixels].
  void unwantedTile(String name, int pixels) => unwanted(name);

  /// Sends [bytes] to the server as [work]'s cover and returns the new cover name, or null if that did not work
  /// (not on the server yet, or the server refused it).
  Future<String?> upload(Work work, Uint8List bytes, String fileName);
}

/// How many device pixels across to ask a small copy at for a picture filling a box [width] by [height] (cropped to
/// it) at [ratio] device pixels a point: its longer side, so a picture of another shape than the box still has pixels
/// enough across it; null when the box has no finite size (a viewer, a picture as wide as its screen), which is the
/// original's to fill.
int? boxPixels(double? width, double? height, double ratio) {
  if (width == null || height == null) return null;
  return posterPixels(max(width, height), ratio);
}

/// The picture [name] from [source] for a box [width] by [height] on a screen of [ratio] ([boxPixels]): a small copy
/// where the server makes one and the box is small, otherwise the original. The portraits, the stills, the boards'
/// and the anthologies' pictures and the avatar are kept in the same `/covers/` folder on the server, so they are
/// asked for the same way as a shelf's covers.
Future<File?> pictureFor(
  CoverSource source,
  String name,
  double? width,
  double? height,
  double ratio,
) {
  final px = boxPixels(width, height, ratio);
  return px == null ? source.fileFor(name) : source.tileFor(name, px);
}

/// The server's own cover names: sixteen hex digits and a picture extension. Anything else is never fetched, so
/// a name from the server can not point anywhere but the cover folder.
final coverName = RegExp(r'^[0-9a-f]{16}\.(jpg|png|webp|gif|svg)$');

/// Covers fetched from the paired server and kept in the app's own storage. The server names a cover file
/// once and never reuses the name, so a cover fetched is good for good and a changed cover is a new name.
///
/// Two kinds of file are kept (ADR-0073). The ORIGINAL, in `covers/`, is the picture as the server holds it: what the
/// full-screen view and the work page draw, and what [fileFor] answers. A SMALL COPY, in `cover_thumbs/<width>/`, is the
/// server's copy at 120, 240 or 480 pixels wide (`?w=`, from a server that lists `cover-thumbnails`), for a tile
/// ([tileFor]); it is never answered for the original, it goes when its cover goes, and Android's backup leaves its
/// folder out (it is made again on request).
class CoverCache implements CoverSource, LocalCovers {
  CoverCache(
    this._controller, {
    this._folder,
    this._thumbFolder,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppController _controller;
  Directory? _folder;

  /// Where the small copies are kept: `cover_thumbs` beside the covers folder unless given.
  Directory? _thumbFolder;

  /// The widths the server makes small copies at, narrowest first.
  static const thumbWidths = [120, 240, 480];

  /// The width of small copy a tile [pixels] wide is drawn from: the narrowest that covers it, or null when none does
  /// (the original is then the only picture wide enough).
  static int? thumbWidthFor(int pixels) {
    for (final w in thumbWidths) {
      if (w >= pixels) return w;
    }
    return null;
  }

  /// The small copies known to be on the phone: cover name to the widths kept.
  final _knownThumbs = <String, Map<int, File>>{};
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

  Future<Directory>? _thumbsReady;

  /// The folder of the small copies, made once.
  Future<Directory> _thumbDir() => _thumbsReady ??=
      () async {
        var d = _thumbFolder;
        if (d == null) {
          d = Directory('${(await _dir()).parent.path}/cover_thumbs');
          _thumbFolder = d;
        }
        await d.create(recursive: true);
        return d;
      }().catchError((Object e) {
        _thumbsReady = null;
        throw e;
      });

  /// The picture kinds a cover's small copy may come as, by the media type the server sends it with. A copy keeps the
  /// cover's own name with the extension of what it IS: the server makes a GIF's copy as a PNG, and a file whose name
  /// says GIF and whose bytes are PNG is a file every reader that goes by the name reads wrong.
  static const _kinds = {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
    'image/gif': 'gif',
    'image/svg+xml': 'svg',
  };

  static String _stem(String name) => name.substring(0, name.lastIndexOf('.'));

  /// The file of [name]'s small copy at [width], as a picture of kind [ext] (the cover's own by default).
  Future<File> _thumbFile(String name, int width, [String? ext]) async => File(
    '${(await _thumbDir()).path}/$width/${_stem(name)}.${ext ?? name.substring(name.lastIndexOf('.') + 1)}',
  );

  /// [name]'s small copy at [width] if one is on the disk, of whichever kind it came as.
  Future<File?> _thumbOnDisk(String name, int width) async {
    for (final ext in _kinds.values) {
      final f = await _thumbFile(name, width, ext);
      if (await f.exists()) return f;
    }
    return null;
  }

  @override
  Future<int> widthOfKept(String name) async {
    if (!coverName.hasMatch(name)) return 0;
    final file = File('${(await _dir()).path}/$name');
    return await file.exists() ? imageWidth(await file.readAsBytes()) : 0;
  }

  /// Keeps [bytes], a picture chosen on the phone, under a name of the server's own shape and returns that
  /// name, so a screen draws it at once while the upload waits for the server. The server names the picture
  /// again when it takes it, and the screens follow that name.
  @override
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

  /// Removes the picture named [name] from the phone, if it is there, and every small copy of it.
  Future<void> discard(String name) async {
    if (!coverName.hasMatch(name)) return;
    _known.remove(name);
    _knownThumbs.remove(name);
    final file = File('${(await _dir()).path}/$name');
    if (await file.exists()) await file.delete();
    for (final w in thumbWidths) {
      final thumb = await _thumbOnDisk(name, w);
      if (thumb != null) await thumb.delete();
    }
  }

  /// Removes every picture kept, and every small copy: the phone was unpaired, and what it kept is the last account's.
  Future<void> clear() async {
    _known.clear();
    _knownThumbs.clear();
    final dir = await _dir();
    await for (final f in dir.list()) {
      if (f is! File) continue;
      try {
        await f.delete();
      } on FileSystemException {
        // a picture that was being written as this ran: the next clear takes it
      }
    }
    final thumbs = await _thumbDir();
    await for (final f in thumbs.list(recursive: true)) {
      if (f is! File) continue;
      try {
        await f.delete();
      } on FileSystemException {
        // as above
      }
    }
    _failedAt.clear();
  }

  /// Removes the small copies of every cover not in [names] (the covers the library still uses): a cover replaced or
  /// cleared leaves its copies behind otherwise. Returns how many files went.
  Future<int> dropThumbsExcept(Set<String> names) async {
    var gone = 0;
    _knownThumbs.removeWhere((name, _) => !names.contains(name));
    // a copy is known by its cover's name without the extension: it may have come as another kind of picture
    final stems = {
      for (final n in names)
        if (coverName.hasMatch(n)) _stem(n),
    };
    final thumbs = await _thumbDir();
    await for (final f in thumbs.list(recursive: true)) {
      if (f is! File) continue;
      final file = f.uri.pathSegments.last;
      final dot = file.indexOf('.');
      if (dot > 0 &&
          stems.contains(file.substring(0, dot)) &&
          !file.endsWith('.part')) {
        continue;
      }
      try {
        await f.delete();
        gone++;
      } on FileSystemException {
        // being written: the next pass takes it
      }
    }
    return gone;
  }

  @override
  Future<File?> keptCopy(String name) async {
    if (!coverName.hasMatch(name)) return null;
    final original = File('${(await _dir()).path}/$name');
    if (await original.exists()) return original;
    for (final w in thumbWidths.reversed) {
      final thumb = await _thumbOnDisk(name, w);
      if (thumb != null) return thumb;
    }
    return null;
  }

  /// Whether a picture of [name] is already on the phone: the original, or a small copy of it.
  Future<bool> kept(String name) async {
    if (!coverName.hasMatch(name)) return false;
    if (_known.containsKey(name) || (_knownThumbs[name]?.isNotEmpty ?? false)) {
      return true;
    }
    if (await File('${(await _dir()).path}/$name').exists()) return true;
    for (final w in thumbWidths) {
      if (await _thumbOnDisk(name, w) != null) return true;
    }
    return false;
  }

  /// Whether the original of [name] (not a small copy) is on the phone.
  Future<bool> keptOriginal(String name) async =>
      coverName.hasMatch(name) &&
      (_known.containsKey(name) ||
          await File('${(await _dir()).path}/$name').exists());

  /// A picture on the phone good for a tile needing [width]: the original, or the narrowest small copy at least that
  /// wide. Null when there is none in memory.
  File? _keptFor(String name, int width) {
    final original = _known[name];
    if (original != null) return original;
    final thumbs = _knownThumbs[name];
    if (thumbs == null) return null;
    for (final w in thumbWidths) {
      if (w >= width && thumbs[w] != null) return thumbs[w];
    }
    return null;
  }

  @override
  Future<File?> tileFor(String name, int pixels) {
    if (!coverName.hasMatch(name)) return Future.value(null);
    final width = thumbWidthFor(pixels);
    // a tile wider than the widest copy, or a server that cannot make copies (it would send the original anyway)
    if (width == null ||
        !serverHasCoverThumbnails(_controller.check?.capabilities)) {
      return fileFor(name);
    }
    final kept = _keptFor(name, width);
    if (kept != null) return SynchronousFuture(kept);
    final key = '$name?w=$width';
    _wanted[key] = (_wanted[key] ?? 0) + 1;
    return _inFlight[key] ??= _fetchThumb(name, width).whenComplete(() {
      _inFlight.remove(key);
      _wanted.remove(key);
    });
  }

  @override
  void unwantedTile(String name, int pixels) {
    final width = thumbWidthFor(pixels);
    if (width == null ||
        !serverHasCoverThumbnails(_controller.check?.capabilities)) {
      return unwanted(name);
    }
    unwanted('$name?w=$width');
  }

  Future<File?> _fetchThumb(String name, int width) async {
    // what the disk already holds, the original first: it is the best picture there is
    final original = File('${(await _dir()).path}/$name');
    if (await original.exists()) return _known[name] = original;
    for (final w in thumbWidths) {
      if (w < width) continue;
      final f = await _thumbOnDisk(name, w);
      if (f != null) return (_knownThumbs[name] ??= {})[w] = f;
    }
    final key = '$name?w=$width';
    final failed = _failedAt[key];
    if (failed != null && _clock().difference(failed) < retryAfter) return null;
    if (!await _turn(key)) return null;
    try {
      final got = await _controller.withClient(
        (c) => c.getTypedBytes('/covers/$name?w=$width'),
      );
      final bytes = got?.bytes;
      if (bytes == null || bytes.isEmpty) return null;
      // kept as the kind of picture it is: a GIF's copy comes as a PNG
      final file = await _thumbFile(name, width, _kinds[got!.type]);
      await file.parent.create(recursive: true);
      // written whole or not at all, as the originals are
      final tmp = File('${file.path}.part');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(file.path);
      _failedAt.remove(key);
      return (_knownThumbs[name] ??= {})[width] = file;
    } on ApiException {
      _failedAt[key] = _clock();
      return null;
    } on FileSystemException {
      _failedAt[key] = _clock();
      return null;
    } finally {
      _done();
    }
  }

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
///
/// A tile asks for a small copy wide enough for it at the screen's density ([CoverSource.tileFor]), and asks again for a
/// wider one if it grows. [original] asks for the picture as the server holds it, as the work page's own cover does.
class WorkCover extends StatefulWidget {
  const WorkCover({
    super.key,
    required this.work,
    this.width = 56,
    this.height = 80,
    required this.fallback,
    this.original = false,
  });

  final Work work;
  final double width, height;
  final Widget fallback;
  final bool original;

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

  /// The pixels across the last ask was for (null: the original).
  int? _px;

  void _letGo() {
    _retry?.cancel();
    _retry = null;
    _asks++;
    if (_waiting) {
      final px = _px;
      if (px == null) {
        _source?.unwanted(_name);
      } else {
        _source?.unwantedTile(_name, px);
      }
    }
    _waiting = false;
  }

  /// How many pixels across the tile is drawn at, or null for the original.
  int? _pixels() => widget.original
      ? null
      : posterPixels(
          widget.width,
          MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0,
        );

  void _look() {
    final source = CoverScope.of(context);
    final px = _pixels();
    final same = source == _source && widget.work.cover == _name;
    // a tile that needs more pixels than it asked for (it grew, or became the original) asks again, and keeps the
    // picture it has until the wider one comes; one that needs fewer keeps what it has
    final wider = _px != null && (px == null || px > _px!);
    if (same && !wider) return;
    _letGo();
    _source = source;
    _name = widget.work.cover;
    _px = px;
    if (!same) _file = null;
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
        // a wider picture that could not be had leaves the one already drawn
        if (_file != null) return;
      }
      if (building) {
        _file = file;
      } else if (mounted && file != _file) {
        setState(() => _file = file);
      }
    }

    _waiting = true;
    final px = _px;
    (px == null ? source.fileFor(_name) : source.tileFor(_name, px)).then(
      answer,
      onError: (Object _) => answer(null),
    );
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
