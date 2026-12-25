import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/screens/metadata_tools_screen.dart';
import 'package:tippani/screens/people_console_screen.dart';

import '../support/fake_console.dart';
import '../support/fake_metadata.dart';

// A name with a word that has no letter in it ("13", "&", "1984") has no direction of its own, and at large text the
// row measures each word of the name: People and characters and Details and duplicates must still draw it.

const _names = ['Apollo 13', 'Simon & Schuster', '1984'];

Future<void> _show(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(360, 2000);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(MaterialApp(home: home));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('People and characters draws them at large text', (t) async {
    final console = FakeConsole()
      ..peopleRows = [
        for (final (i, name) in _names.indexed)
          PersonRecord(id: i + 1, name: name, kinds: const ['publisher']),
      ];
    await _show(t, PeopleConsoleScreen(console: console, onFilter: (_) {}));
    expect(t.takeException(), isNull);
    for (final name in _names) {
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets('Details and duplicates draws them at large text', (t) async {
    final service = FakeMetadata()
      ..worksList = [
        for (final (i, title) in _names.indexed)
          GapWork(kind: 'book', id: i + 1, title: title, gaps: const ['Year']),
      ];
    await _show(t, MetadataToolsScreen(service: service));
    expect(t.takeException(), isNull);
    for (final title in _names) {
      expect(find.text(title), findsOneWidget);
    }
  });
}
