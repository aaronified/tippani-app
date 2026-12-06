import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/share_screen.dart';
import 'package:tippani/share/share_picture.dart';
import 'package:tippani/share/share_subject.dart';

import '../support/fake_sharer.dart';

class _Picker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;
  @override
  Future<PickedFile?> pick() async => null;
}

/// The share screen as a reader meets it: the picture first, the options under it (or beside it on a wide screen), and
/// Share, Copy and Save pinned where a scroll cannot take them away.
void main() {
  final quote = Quote(
    id: 7,
    workId: 1,
    text: 'Simplify, simplify.',
    translation: '',
    language: '',
    speaker: '',
    chapter: 'Economy',
    location: 'p. 8',
    note: '',
    color: 'blue',
    favorite: false,
    notedAt: DateTime.utc(2026, 11, 6),
    source: 'manual',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
    tags: const [],
  );
  final work = Work(
    id: 1,
    kind: WorkKind.book,
    title: 'Walden',
    creator: 'Thoreau',
    year: 1854,
    language: '',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  Future<void> open(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FakeSharer().around(
        MaterialApp(
          home: ShareScreen(
            subject: QuoteShare(quote, work),
            picker: _Picker(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('on a phone the picture comes before its options', (
    tester,
  ) async {
    await open(tester, const Size(390, 780));
    final picture = tester.getTopLeft(find.byType(SharePicture)).dy;
    final look = tester.getTopLeft(find.text('Look')).dy;
    expect(picture, lessThan(look));
  });

  testWidgets('Share, Copy and Save stay put while the options scroll', (
    tester,
  ) async {
    await open(tester, const Size(390, 640));
    final before = tester.getTopLeft(find.byTooltip('Save picture'));
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byTooltip('Save picture')), before);
    expect(find.text('Share'), findsWidgets);
    expect(find.text('Copy'), findsOneWidget);
    expect(before.dy, greaterThan(500));
  });

  testWidgets('on a wide screen the picture stands beside the options', (
    tester,
  ) async {
    await open(tester, const Size(1000, 700));
    final picture = tester.getCenter(find.byType(SharePicture));
    final look = tester.getCenter(find.text('Look'));
    expect(picture.dx, lessThan(look.dx));
  });

  testWidgets('the material is chosen from the app’s own list', (tester) async {
    await open(tester, const Size(390, 780));
    expect(
      tester.widget<SharePicture>(find.byType(SharePicture)).material,
      ShareMaterial.manuscript,
    );
    await tester.tap(find.byKey(const ValueKey('share-material')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ShareMaterial.office.label));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SharePicture>(find.byType(SharePicture)).material,
      ShareMaterial.office,
    );
  });
}
