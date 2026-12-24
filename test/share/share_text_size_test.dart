import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_card.dart' show captureCard;
import 'package:tippani/screens/share_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/share/share_people.dart';
import 'package:tippani/share/share_picture.dart';
import 'package:tippani/share/share_subject.dart';

// THE SHARE PICTURE IS A FILE, SO IT IS THE SAME FILE ON EVERY PHONE: the reader's text size and bold-text settings
// grow and thicken the app's screens, and leave the picture (the one shown and the one written) as it was.

/// A 1x1 PNG, so a face has real bytes.
final Uint8List _face = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// The phone's text sizes, and past them: the app's own size setting multiplies on top.
const _scales = [1.0, 1.5, 2.0, 3.0];

final _long = List.filled(
  6,
  'The lamp stayed lit long after the last page was turned.',
).join(' ');

Quote _quote(String text) => Quote(
  id: 7,
  workId: 1,
  text: text,
  translation: 'শেষ পাতা ওল্টানোর পরেও বাতিটি জ্বলছিল।',
  language: 'en',
  speaker: '',
  chapter: 'Chapter One',
  location: 'p. 8',
  note: 'my margin',
  color: 'blue',
  favorite: false,
  notedAt: DateTime.utc(2026, 11, 6),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const ['life', 'reading'],
);

final _work = Work(
  id: 1,
  kind: WorkKind.book,
  title: 'A Sample Book',
  creator: 'Sample Author',
  year: 1999,
  language: 'en',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

class _Picker implements BackupPicker {
  Uint8List? saved;
  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    saved = bytes;
    return true;
  }

  @override
  Future<PickedFile?> pick() async => null;
}

/// The width and height a PNG's header states.
(int, int) _pngSize(Uint8List png) {
  final b = ByteData.sublistView(png);
  return (b.getUint32(16), b.getUint32(20));
}

/// [app] on a phone set to [scale] text, with or without bold text.
Widget _phone(Widget home, double scale, {bool bold = false}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(scale), boldText: bold),
    child: child!,
  ),
  home: home,
);

void _tallView(WidgetTester t, {double width = 800}) {
  t.view.physicalSize = Size(width, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  final faces = [ShareFace('Sample Author', _face)];
  // every shape the picture takes that puts words in a different place
  final shapes = <String, SharePicture Function()>{
    'a short quote': () => SharePicture(
      quote: _quote('Simplify, simplify.'),
      work: _work,
      on: const {'quote', 'author', 'work'},
    ),
    'a long quote with every part': () => SharePicture(
      quote: _quote(_long),
      work: _work,
      on: const {
        'quote',
        'translation',
        'author',
        'work',
        'year',
        'chapter',
        'location',
        'note',
        'tags',
      },
      dark: true,
      tint: true,
    ),
    'portraits beside the credit and a signature': () => SharePicture(
      quote: _quote(_long),
      work: _work,
      on: const {'quote', 'author', 'work', 'chapter'},
      faces: faces,
      signature: faces.single,
    ),
    'portraits in the small line': () => SharePicture(
      quote: _quote('Simplify, simplify.'),
      work: _work,
      on: const {'quote', 'chapter', 'tags'},
      faces: faces,
      facesInMeta: true,
    ),
    'a portrait backdrop': () => SharePicture(
      quote: _quote(_long),
      work: _work,
      on: const {'quote', 'author', 'work', 'note', 'tags'},
      faces: faces,
      backdrop: true,
    ),
  };

  for (final MapEntry(key: name, value: shape) in shapes.entries) {
    testWidgets(
      'the share picture of $name is laid out the same at every text size, '
      'and with bold text',
      (t) async {
        _tallView(t);

        // the picture's own size, then where each run of words stands in it and how heavy it is
        Future<List<Object?>> laidOut(double scale, {bool bold = false}) async {
          await t.pumpWidget(const SizedBox());
          await t.pumpWidget(
            _phone(
              Scaffold(body: SingleChildScrollView(child: shape())),
              scale,
              bold: bold,
            ),
          );
          await t.pumpAndSettle();
          final words = find.descendant(
            of: find.byType(SharePicture),
            matching: find.byType(RichText),
          );
          final origin = t.getTopLeft(find.byType(SharePicture));
          return [
            t.getSize(find.byType(SharePicture)),
            for (var i = 0; i < words.evaluate().length; i++) ...[
              t.getRect(words.at(i)).shift(-origin),
              t.widget<RichText>(words.at(i)).text.style?.fontWeight,
            ],
          ];
        }

        final normal = await laidOut(1);
        expect(normal.length, greaterThan(5));
        for (final scale in _scales.skip(1)) {
          expect(await laidOut(scale), normal, reason: '${scale}x text');
        }
        expect(await laidOut(1, bold: true), normal, reason: 'bold text');
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'the PNG saved from the share screen is the same at every text size, while '
    'the screen’s own words grow',
    (t) async {
      // the one material with no grain, so no picture is taken before its tile has been read
      SharedPreferences.setMockInitialValues({
        PreferenceScope.instance.key(PrefKeys.shareMaterial): 'atrium',
      });
      // wide enough that the options beside the picture still fit their row at three times the size, in the test
      // font, whose every letter is a full em wide
      _tallView(t, width: 1600);

      Future<({Uint8List png, double label})> save(double scale) async {
        final picker = _Picker();
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          _phone(
            ShareScreen(
              subject: QuoteShare(_quote(_long), _work),
              picker: picker,
            ),
            scale,
          ),
        );
        await t.pumpAndSettle();
        final label = t.getSize(find.text('Look')).height;
        // the button's own word, or its glyph where three words do not fit
        final word = find.widgetWithText(FilledButton, 'Save');
        final button = word.evaluate().isEmpty ? find.byTooltip('Save') : word;
        await t.runAsync(() async {
          await t.tap(button);
          for (var i = 0; i < 200 && picker.saved == null; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        });
        await t.pumpAndSettle();
        return (png: picker.saved!, label: label);
      }

      final normal = await save(1);
      for (final scale in _scales.skip(1)) {
        final bigger = await save(scale);
        expect(
          bigger.label,
          greaterThan(normal.label),
          reason: 'the screen follows ${scale}x text',
        );
        expect(
          _pngSize(bigger.png),
          _pngSize(normal.png),
          reason: '${scale}x text',
        );
        expect(
          listEquals(bigger.png, normal.png),
          isTrue,
          reason: 'the file at ${scale}x text is not the file at 1x',
        );
      }
    },
  );

  testWidgets('the capture of a share picture is the same at every text size', (
    t,
  ) async {
    _tallView(t);
    final key = GlobalKey();

    Future<Uint8List> capture(double scale) async {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        _phone(
          Scaffold(
            body: SingleChildScrollView(
              child: RepaintBoundary(
                key: key,
                child: SharePicture(
                  quote: _quote(_long),
                  work: _work,
                  on: const {'quote', 'author', 'work', 'tags'},
                  material: ShareMaterial.atrium,
                ),
              ),
            ),
          ),
          scale,
        ),
      );
      await t.pumpAndSettle();
      return (await t.runAsync(() => captureCard(key, width: 1280)))!;
    }

    final normal = await capture(1);
    for (final scale in _scales.skip(1)) {
      expect(
        listEquals(await capture(scale), normal),
        isTrue,
        reason: '${scale}x text',
      );
    }
  });
}
