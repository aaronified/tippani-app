import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/share/share_picture.dart';

// The shared picture's footer clips what falls below it, so the credit and the mark are measured against the edge
// that clips them: the box of the footer's own stack (A-232). The test names that stack, since a clipped picture
// and a whole one differ only in pixels.
void main() {
  testWidgets('the whole footer of a shared picture is inside what clips it', (
    t,
  ) async {
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SharePicture(
                quote: Quote(
                  id: 1,
                  workId: null,
                  text: 'Simplify, simplify.',
                  translation: '',
                  language: 'en',
                  speaker: '',
                  chapter: '',
                  location: '',
                  note: '',
                  color: 'yellow',
                  favorite: false,
                  notedAt: DateTime.utc(2026),
                  source: 'manual',
                  createdAt: DateTime.utc(2026),
                  updatedAt: DateTime.utc(2026),
                  tags: const [],
                ),
                work: null,
                on: const {'quote'},
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();

    final wordmark = find.text('tippani');
    final footer = find.ancestor(of: wordmark, matching: find.byType(Stack));
    final edge = t.getRect(footer.first).bottom;

    for (final part in [
      find.text('made with'),
      wordmark,
      find.text('টিপ্পনী'),
      find.descendant(of: footer.first, matching: find.byType(CustomPaint)),
    ]) {
      expect(part, findsOneWidget);
      expect(t.getRect(part).bottom, lessThanOrEqualTo(edge), reason: '$part');
    }
  });
}
