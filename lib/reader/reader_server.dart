/// A server on this phone's loopback that gives the reader's page its files: the book engine from the app's assets, and
/// the one book being read from where it is kept. A WebView cannot load an ES module or read a book file from an asset or
/// a file address, so it is asked for them over http (Tippani ADR-0089). It listens on the loopback only and a book is under
/// a path made of random letters, so another program on the phone cannot ask for it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

typedef AssetLoader = Future<ByteData> Function(String key);

class ReaderServer {
  ReaderServer({AssetLoader? assets}) : _assets = assets ?? rootBundle.load;

  final AssetLoader _assets;
  HttpServer? _server;
  final _books = <String, File>{};
  final _fonts = <String, File>{};

  /// What a file is served as. A module script served as anything but a JavaScript type is refused by the WebView.
  static const types = {
    'js': 'text/javascript',
    'mjs': 'text/javascript',
    'html': 'text/html; charset=utf-8',
    'css': 'text/css',
    'json': 'application/json',
    'bcmap': 'application/octet-stream',
    'pfb': 'application/octet-stream',
    'ttf': 'font/ttf',
    'otf': 'font/otf',
    'woff': 'font/woff',
    'woff2': 'font/woff2',
    'epub': 'application/epub+zip',
    'pdf': 'application/pdf',
    'mobi': 'application/x-mobipocket-ebook',
    'azw3': 'application/vnd.amazon.ebook',
    'fb2': 'application/x-fictionbook+xml',
    'cbz': 'application/vnd.comicbook+zip',
  };

  /// The address pages are served from, once [start]ed.
  String get origin => 'http://127.0.0.1:${_server!.port}';

  Future<void> start() async {
    if (_server != null) return;
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = s;
    unawaited(s.forEach(_handle));
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _books.clear();
  }

  static String _token() {
    final r = Random.secure();
    return base64Url
        .encode(List.generate(18, (_) => r.nextInt(256)))
        .replaceAll('=', '');
  }

  /// Makes [file] fetchable and returns its address. The name keeps the extension: the engine tells the format by it.
  String offer(File file) {
    final name = file.uri.pathSegments.last;
    final token = _token();
    _books[token] = file;
    return '$origin/book/$token/${Uri.encodeComponent(name)}';
  }

  void withdrawAll() => _books.clear();

  /// Makes the account's own fonts fetchable at `/ufont/<id>.<ext>` for the page's `@font-face` rules. Replaces the last set.
  void offerFonts(Map<String, File> byName) {
    _fonts
      ..clear()
      ..addAll(byName);
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      final path = Uri.decodeComponent(req.uri.path);
      if (path.startsWith('/book/')) {
        await _book(req, path.substring(6));
      } else if (path.startsWith('/ufont/')) {
        await _font(req, path.substring(7));
      } else {
        await _asset(req, path == '/' ? 'tippani.html' : path.substring(1));
      }
    } on Object {
      try {
        req.response.statusCode = HttpStatus.internalServerError;
      } on Object {
        // the answer had begun
      }
    } finally {
      await req.response.close();
    }
  }

  Future<void> _asset(HttpRequest req, String path) async {
    if (path.contains('..')) {
      req.response.statusCode = HttpStatus.notFound;
      return;
    }
    final ByteData data;
    try {
      data = await _assets('assets/reader/$path');
    } on Object {
      req.response.statusCode = HttpStatus.notFound;
      return;
    }
    final ext = path.contains('.') ? path.split('.').last : '';
    req.response.headers
      ..contentType = ContentType.parse(
        types[ext] ?? 'application/octet-stream',
      )
      ..set('Cache-Control', 'no-store')
      ..set('Access-Control-Allow-Origin', '*');
    req.response.add(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }

  Future<void> _font(HttpRequest req, String name) async {
    final file = _fonts[name];
    if (file == null || !await file.exists()) {
      req.response.statusCode = HttpStatus.notFound;
      return;
    }
    final ext = name.split('.').last;
    req.response.headers
      ..contentType = ContentType.parse(
        types[ext] ?? 'application/octet-stream',
      )
      ..set('Cache-Control', 'no-store')
      // the book is drawn in a frame of its own, which asks for a font as a different origin would
      ..set('Access-Control-Allow-Origin', '*');
    await req.response.addStream(file.openRead());
  }

  Future<void> _book(HttpRequest req, String rest) async {
    final token = rest.split('/').first;
    final file = _books[token];
    if (file == null || !await file.exists()) {
      req.response.statusCode = HttpStatus.notFound;
      return;
    }
    final length = await file.length();
    final ext = file.path.contains('.')
        ? file.path.split('.').last.toLowerCase()
        : '';
    req.response.headers
      ..contentType = ContentType.parse(
        types[ext] ?? 'application/octet-stream',
      )
      ..set('Accept-Ranges', 'bytes');
    var start = 0, end = length - 1;
    final range = RegExp(r'bytes=(\d*)-(\d*)')
        .firstMatch(req.headers.value('range') ?? '');
    if (range != null) {
      final a = range.group(1)!, b = range.group(2)!;
      if (a.isNotEmpty) {
        start = int.parse(a);
        if (b.isNotEmpty) end = min(int.parse(b), length - 1);
      } else if (b.isNotEmpty) {
        start = max(0, length - int.parse(b));
      }
      if (start > end || start >= length) {
        req.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        return;
      }
      req.response
        ..statusCode = HttpStatus.partialContent
        ..headers.set('Content-Range', 'bytes $start-$end/$length');
    }
    req.response.contentLength = end - start + 1;
    await req.response.addStream(file.openRead(start, end + 1));
  }
}
