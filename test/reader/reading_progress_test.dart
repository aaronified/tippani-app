import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reader_style.dart';
import 'package:tippani/reader/reading_progress.dart';

// A reader moves between phones: opening a book where another device is further on offers to continue from there, staying
// puts nothing back, and a page the reader turns is the place the server keeps. Opening the book on its own saved place keeps
// nothing, or a phone that opened a book would overwrite the place of the one that read it.

class _Link implements EngineLink {
  final ran = <String>[];
  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async =>
      ran.add('$fn ${a.isEmpty ? '' : a.first}');
}

class _Server implements ProgressRemote {
  RemotePlace? held;
  Duration slow = Duration.zero;
  final puts = <RemotePlace>[];
  @override
  Future<RemotePlace?> get(int workId, String format) async {
    await Future<void>.delayed(slow);
    return held;
  }

  @override
  Future<void> put(int workId, String format, RemotePlace p) async {
    puts.add(p);
    held = p;
  }
}

String _at(String cfi, double f) =>
    jsonEncode({'type': 'relocate', 'cfi': cfi, 'fraction': f});

Future<(ReaderController, _Link, _Server)> _open({
  RemotePlace? held,
  String? savedCfi,
  DateTime? savedAt,
  Duration slow = Duration.zero,
}) async {
  SharedPreferences.setMockInitialValues({});
  final memory = ReaderMemory(await SharedPreferences.getInstance());
  if (savedCfi != null) {
    await memory.savePosition(
      '5/EPUB',
      ReaderPlace(fraction: 0.2, cfi: savedCfi),
      at: savedAt,
    );
  }
  final server = _Server()
    ..held = held
    ..slow = slow;
  final link = _Link();
  final c = ReaderController(
    link: link,
    memory: memory,
    bookKey: '5/EPUB',
    workId: 5,
    progress: server,
    deviceName: 'Pixel',
  );
  await c.open(url: 'u', name: 'n');
  c.onMessage(jsonEncode({'type': 'ready', 'title': 'T'}));
  await Future<void>.delayed(const Duration(milliseconds: 20) + slow * 0);
  return (c, link, server);
}

void main() {
  final tablet = RemotePlace(
    cfi: 'epubcfi(/6/40)',
    fraction: 0.7,
    device: 'Tablet',
    at: DateTime.utc(2026, 12, 10),
  );

  test(
    'a place further on, on another device, is offered and continued from',
    () async {
      final (c, link, _) = await _open(
        held: tablet,
        savedCfi: 'epubcfi(/6/8)',
        savedAt: DateTime.utc(2026, 12, 1),
      );
      expect(c.offer?.device, 'Tablet');
      await c.answerOffer(go: true);
      expect(c.offer, isNull);
      expect(link.ran, contains('goTo epubcfi(/6/40)'));
    },
  );

  test('staying leaves the reader where they are', () async {
    final (c, link, _) = await _open(
      held: tablet,
      savedCfi: 'epubcfi(/6/8)',
      savedAt: DateTime.utc(2026, 12, 1),
    );
    await c.answerOffer(go: false);
    expect(c.offer, isNull);
    expect(link.ran.where((r) => r.startsWith('goTo')), isEmpty);
  });

  test('a place older than this phone\'s own is not offered', () async {
    final (c, _, _) = await _open(
      held: tablet,
      savedCfi: 'epubcfi(/6/8)',
      savedAt: DateTime.utc(2026, 12, 11),
    );
    expect(c.offer, isNull);
  });

  test(
    'turning a page keeps the place on the server; opening the book does not',
    () async {
      final (c, _, server) = await _open(savedCfi: 'epubcfi(/6/8)');
      c.onMessage(_at('epubcfi(/6/8)', 0.2));
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(server.puts, isEmpty);
      c.onMessage(_at('epubcfi(/6/10)', 0.25));
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(server.puts.single.cfi, 'epubcfi(/6/10)');
      expect(server.puts.single.device, 'Pixel');
    },
  );

  test('while an offer waits, nothing the phone reads overwrites the server\'s place', () async {
    final (c, _, server) = await _open(held: tablet);
    expect(c.offer, isNotNull);
    c.onMessage(_at('epubcfi(/6/2)', 0.01));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect(server.puts, isEmpty);
  });

  test('a move made before the server has answered is not sent', () async {
    final (c, _, server) = await _open(
      savedCfi: 'epubcfi(/6/8)',
      slow: const Duration(milliseconds: 900),
    );
    c.onMessage(_at('epubcfi(/6/10)', 0.25));
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(server.puts, isEmpty);
  });
}
