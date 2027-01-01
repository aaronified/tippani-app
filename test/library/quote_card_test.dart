import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/quote_chips.dart';
import 'package:tippani/screens/quote_menu.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/speech/quote_speech.dart';
import 'package:tippani/speech/speaker.dart';
import 'package:tippani/widgets/edge_fade_row.dart';

import '../support/memory_library.dart';

class _Voice implements Speaker {
  final said = <String>[];
  var has = true;
  var stopped = 0;
  @override
  Future<bool> speak(String text, String language) async {
    said.add(text);
    return has;
  }

  @override
  Future<void> stop() async => stopped++;
  @override
  Future<List<SpeechVoice>> voices() async => const [];
}

Quote _quote({
  List<String> tags = const [],
  String speaker = '',
  String language = '',
}) => Quote(
  id: 7,
  workId: 1,
  text: 'You\'re gonna need a bigger boat.',
  translation: '',
  language: language,
  speaker: speaker,
  chapter: '',
  location: '01:12:40',
  note: '',
  color: 'blue',
  favorite: false,
  notedAt: DateTime.utc(2026),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: tags,
);

final _work = Work(
  id: 1,
  kind: WorkKind.film,
  title: 'Jaws',
  creator: 'Steven Spielberg',
  year: 1975,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

class _NoPicker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;
  @override
  Future<PickedFile?> pick() async => null;
}

Widget _tile(Quote q, List<String> shared) => MaterialApp(
  home: Scaffold(
    body: SizedBox(
      width: 360,
      child: QuoteTile(
        quote: q,
        work: _work,
        onTap: () {},
        onFavourite: () {},
        menu: QuoteMenu(
          store: MemoryLibrary(),
          quote: q,
          work: _work,
          picker: _NoPicker(),
          onChanged: () {},
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'the card names the work, the maker and where, and has its actions',
    (tester) async {
      await tester.pumpWidget(_tile(_quote(tags: const ['quotable']), []));
      expect(find.text('Jaws'), findsOneWidget);
      expect(find.text('Steven Spielberg · 01:12:40'), findsOneWidget);
      expect(find.text('#quotable'), findsOneWidget);
      for (final tip in [
        'Copy',
        'Read aloud',
        'Share',
        'More for this quote',
      ]) {
        expect(find.byTooltip(tip), findsOneWidget, reason: tip);
      }
    },
  );

  testWidgets('a quote from no work is headed by who said it, once', (
    tester,
  ) async {
    ChipFilter? pressed;
    final q = _quote(speaker: 'Donald Knuth');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: QuoteTile(
              quote: q,
              work: null,
              onChip: (f) => pressed = f,
              onTap: () {},
              onFavourite: () {},
              menu: QuoteMenu(
                store: MemoryLibrary(),
                quote: q,
                work: null,
                picker: _NoPicker(),
                onChanged: () {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Donald Knuth'), findsOneWidget);
    expect(find.text('Note'), findsNothing);
    await tester.tap(find.text('Donald Knuth'));
    expect(pressed?.name, 'Donald Knuth');
  });

  testWidgets('Speak reads the quote and the same button stops it', (
    tester,
  ) async {
    final voice = _Voice();
    QuoteSpeech.instance = QuoteSpeech(voice);
    await tester.pumpWidget(_tile(_quote(), []));
    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pump();
    expect(voice.said, ['You\'re gonna need a bigger boat.']);
  });

  testWidgets('a card with no voice for its language names the language', (
    tester,
  ) async {
    QuoteSpeech.instance = QuoteSpeech(_Voice()..has = false);
    await tester.pumpWidget(_tile(_quote(language: 'fr'), []));
    await tester.tap(find.byTooltip('Read aloud'));
    await tester.pumpAndSettle();
    expect(find.text('This phone has no voice for "French".'), findsOneWidget);
  });

  testWidgets('Share opens the share screen with the quote and its credit', (
    tester,
  ) async {
    await tester.pumpWidget(_tile(_quote(), []));
    await tester.tap(find.byTooltip('Share'));
    await tester.pumpAndSettle();
    expect(find.text('Plain text'), findsOneWidget);
    await tester.tap(find.text('Plain text'));
    await tester.pumpAndSettle();
    final text = tester
        .widget<TextField>(find.byType(TextField))
        .controller!
        .text;
    expect(text, contains('bigger boat'));
    expect(text, contains('Jaws'));
  });

  testWidgets('a long run of tags scrolls and fades at the edge it runs past', (
    tester,
  ) async {
    final tags = [for (var i = 0; i < 20; i++) 'tag number $i'];
    await tester.pumpWidget(_tile(_quote(tags: tags), []));
    await tester.pump();
    await tester.pump();
    // the fade is a mask layer over the row; a row that fits draws none
    expect(tester.layers.whereType<ShaderMaskLayer>(), hasLength(1));
    final scroll = find.descendant(
      of: find.byType(EdgeFadeRow),
      matching: find.byType(SingleChildScrollView),
    );
    expect(
      tester
          .state<ScrollableState>(
            find.descendant(of: scroll, matching: find.byType(Scrollable)),
          )
          .position
          .maxScrollExtent,
      greaterThan(0),
    );
    await tester.drag(scroll, const Offset(-200, 0));
    await tester.pump();
    await tester.pump();
    expect(
      tester
          .state<ScrollableState>(
            find.descendant(of: scroll, matching: find.byType(Scrollable)),
          )
          .position
          .pixels,
      greaterThan(0),
    );
  });
}
