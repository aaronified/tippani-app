// A quote card says what the quote is from, and where, in full (finding A-13): a reader identifies the quote by those
// lines, so a long work title or a long chapter is written out and never ends in "…". The small phone is where it was
// cut. The list is the one a search's "See quotes" opens.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/filtered_quotes_screen.dart';

import '../support/memory_library.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}

void main() {
  testWidgets('a long work title and a long line under it are written whole '
      'on the card', (t) async {
    t.view.physicalSize = const Size(360, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const title =
        'The Extraordinarily Long and Winding Chronicle of a Title That Never '
        'Ends, Being a Complete and Unabridged Account With Appendices';
    const chapter =
        'Chapter the Forty-Second, in Which Nothing Whatever Is Settled and '
        'Everybody Goes Home Much Later Than They Had Intended to Go';
    SharedPreferences.setMockInitialValues({});
    final library = MemoryLibrary();
    final work = await library.addWork(
      const WorkDraft(title: title, creator: 'Anon'),
    );
    await library.addQuote(
      QuoteDraft(text: 'Short words.', workId: work.id, chapter: chapter),
    );
    await t.pumpWidget(
      MaterialApp(
        home: FilteredQuotesScreen(
          store: library,
          picker: _Picker(),
          title: 'Short',
          query: 'Short',
        ),
      ),
    );
    await t.pumpAndSettle();
    for (final words in [title, chapter]) {
      final line = t.renderObject<RenderParagraph>(
        find.textContaining(words, findRichText: true),
      );
      expect(line.maxLines, isNull, reason: words);
      expect(line.overflow, isNot(TextOverflow.ellipsis), reason: words);
    }
  });
}
