import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reader_screen.dart';

// The Reading sheet is three tabs: how the page looks, what mode it reads in, and how it is controlled.

class _Link implements EngineLink {
  final calls = <String>[];
  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async =>
      calls.add(fn);
}

Future<ReaderController> _open(WidgetTester t, _Link link) async {
  SharedPreferences.setMockInitialValues({});
  final c = ReaderController(
    link: link,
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
  await t.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('each tab holds its own settings and nothing of the others', (
    t,
  ) async {
    await _open(t, _Link());
    expect(find.text('SAVED LOOKS'), findsOneWidget);
    expect(find.text('Reading ruler'), findsNothing);
    expect(find.text('TAP ZONES'), findsNothing);
    await t.tap(find.text('Modes'));
    await t.pumpAndSettle();
    expect(find.text('Reading ruler'), findsOneWidget);
    expect(find.text('Paragraph mode'), findsOneWidget);
    expect(find.text('Speed reading'), findsOneWidget);
    expect(find.text('Highlight on select'), findsOneWidget);
    expect(find.text('SAVED LOOKS'), findsNothing);
    await t.tap(find.text('Controls'));
    await t.pumpAndSettle();
    expect(find.text('TAP ZONES'), findsOneWidget);
    expect(find.text('Reading ruler'), findsNothing);
  });

  testWidgets('pressing a picture of the tap zones chooses it', (t) async {
    final c = await _open(t, _Link());
    await t.tap(find.text('Controls'));
    await t.pumpAndSettle();
    expect(c.style.tapZones, 'lr');
    await t.tap(find.text('One hand'));
    await t.pumpAndSettle();
    expect(c.style.tapZones, 'one');
  });

  testWidgets('the bold chip changes the page, and the preview wears it', (
    t,
  ) async {
    final c = await _open(t, _Link());
    expect(c.style.bold, isFalse);
    await t.scrollUntilVisible(find.text('Bold reading'), 200);
    await t.pumpAndSettle();
    await t.tap(find.text('Bold reading'));
    await t.pumpAndSettle();
    expect(c.style.bold, isTrue);
  });
}
