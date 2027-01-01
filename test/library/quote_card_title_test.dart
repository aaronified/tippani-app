// The work's title on a quote card (finding A-13). A reader sees a quote from a work with a long title on a phone:
// the title takes a second line and is read whole, where one line ended in an ellipsis.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_menu.dart';
import 'package:tippani/screens/library_widgets.dart';

import '../support/memory_library.dart';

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

// the test's font is a square a letter, so this is wider than one line of the card and narrower than two
const _title = 'Kidnapped and Catriona';

void main() {
  testWidgets('a long work title takes a second line on the card', (t) async {
    final work = Work(
      id: 1,
      kind: WorkKind.book,
      title: _title,
      creator: 'R. L. Stevenson',
      year: 1886,
      language: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final q = _quote();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: QuoteTile(
              quote: q,
              work: work,
              onTap: () {},
              onFavourite: () {},
              menu: QuoteMenu(
                store: MemoryLibrary(),
                quote: q,
                work: work,
                picker: _NoPicker(),
                onChanged: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final p = t.renderObject<RenderParagraph>(
      find.text(_title, findRichText: true),
    );
    expect(p.didExceedMaxLines, isFalse, reason: 'the title is cut');
    expect(
      p
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: _title.length),
          )
          .map((b) => b.top.round())
          .toSet(),
      hasLength(2),
    );
  });
}

class _NoPicker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;
  @override
  Future<PickedFile?> pick() async => null;
}
