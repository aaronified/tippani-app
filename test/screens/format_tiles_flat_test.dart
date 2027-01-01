// The tiles beside a work's status (finding A-10). A book with an EPUB on the server and two quotes on the phone
// shows two tiles: the EPUB one, which downloads on a press, stands raised as a button does; the quotes one, which
// only states that the quotes are on this phone, lies flat, and a tap on it says what it means. Setup gives the
// work a file type as the server names it.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/book_files.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/screens/listen/work_formats.dart';

void main() {
  testWidgets('a tile that acts is raised, the quotes tile is flat and says '
      'what it means on a tap', (t) async {
    final dir = Directory.systemTemp.createTempSync('format_tiles_flat');
    addTearDown(() => dir.deleteSync(recursive: true));
    final work = Work(
      id: 7,
      kind: WorkKind.book,
      title: 'Dune',
      creator: 'Frank Herbert',
      year: 1965,
      language: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      serverId: 11,
      details: WorkDetails.fromJson({
        'formats': [
          {'format': 'EPUB', 'extension': 'epub', 'source': 'grimmory'},
        ],
      }),
    );
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: null,
          editions: null,
          bookFiles: BookFiles(
            ticket: (sid, format) async => throw StateError('not asked'),
            folder: () async => dir,
            client: () => MockClient((r) async => http.Response('', 404)),
            opener: (p) async {},
          ),
          child: MaterialApp(
            home: Scaffold(
              body: Center(child: WorkFormats(work: work, quotes: 2)),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();

    List<BoxShadow> shadowOf(Finder tile) {
      final box = t
          .widgetList<Container>(
            find.descendant(of: tile, matching: find.byType(Container)),
          )
          .firstWhere((c) => c.decoration is BoxDecoration);
      return (box.decoration! as BoxDecoration).boxShadow ?? const [];
    }

    final epub = find.byTooltip('EPUB · Tap to download');
    final quotes = find.byTooltip('2 quotes · Offline');
    expect(epub, findsOneWidget);
    expect(quotes, findsOneWidget);
    expect(shadowOf(epub), isNotEmpty);
    expect(shadowOf(quotes), isEmpty);
    // the fact is said on a tap, not only on a long press
    await t.tap(quotes);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('2 quotes · Offline'), findsOneWidget);
  });
}
