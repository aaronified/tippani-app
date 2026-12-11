import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reader_screen.dart';
import 'package:tippani/reader/reader_style.dart';

// A reader who has found a look they like keeps it by name and comes back to it with one press, and can delete it.

class _Link implements EngineLink {
  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async {}
}

void main() {
  rulerTests();
  testWidgets('a look is saved by name, applied later and deleted', (t) async {
    SharedPreferences.setMockInitialValues({});
    final c = ReaderController(
      link: _Link(),
      memory: ReaderMemory(await SharedPreferences.getInstance()),
      bookKey: '1/EPUB',
    );
    final other = ReaderTheme.all.firstWhere((x) => x.id != c.style.theme).id;
    await c.setStyle(c.style.copyWith(theme: other, fontSize: 24));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Scaffold(body: ReaderStyleSheet(c: c)),
        ),
      ),
    );
    await t.pump();
    await t.tap(find.byKey(const ValueKey('preset-save')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('preset-name')), 'Night owl');
    await t.tap(find.byKey(const ValueKey('preset-name-save')));
    await t.pumpAndSettle();
    expect(find.text('Night owl'), findsOneWidget);

    await c.setStyle(const ReaderStyle());
    await t.pump();
    expect(c.style.fontSize, 18);
    await t.tap(find.byKey(const ValueKey('preset-Night owl')));
    await t.pump();
    expect(c.style.fontSize, 24);
    expect(c.style.theme, other);

    await t.tap(find.byTooltip('Delete this look'));
    await t.pumpAndSettle();
    expect(find.text('Night owl'), findsNothing);
    await t.pump(const Duration(seconds: 1));
  });
}

// The reading ruler is a switch in the settings; with it on, a handle to drag is on the page's side and the choice survives a
// restart of the reader.
void rulerTests() {
  testWidgets('the ruler switch is kept with the reader\'s look', (t) async {
    SharedPreferences.setMockInitialValues({});
    final c = ReaderController(
      link: _Link(),
      memory: ReaderMemory(await SharedPreferences.getInstance()),
      bookKey: '1/EPUB',
    );
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Scaffold(body: ReaderStyleSheet(c: c)),
        ),
      ),
    );
    await t.pump();
    expect(c.style.ruler, isFalse);
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('ruler-switch')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.byKey(const ValueKey('ruler-switch')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ruler-switch')));
    await t.pump();
    expect(c.style.ruler, isTrue);
    final back = ReaderMemory(await SharedPreferences.getInstance()).style();
    expect(back.ruler, isTrue);
    await t.pump(const Duration(seconds: 1));
  });
}
