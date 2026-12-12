import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reader_platform.dart';
import 'package:tippani/speech/speaker.dart';

/// A book of pages: asking the engine for the page text answers with the page in view, and turning moves on.
class _Book implements EngineLink {
  _Book(this.pages);
  final List<String> pages;
  int at = 0;
  late ReaderController c;

  /// What the page was told to paint as the sentence being read, in order ('' for cleared).
  final along = <String>[];

  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async {
    if (fn == 'along') along.add(a.first as String);
    if (fn == 'alongClear') along.add('');
    if (fn == 'next' && at < pages.length - 1) at++;
    if (fn == 'pageText') {
      c.onMessage(jsonEncode({'type': 'page-text', 'text': pages[at]}));
    }
  }
}

class _Voice implements Speaker {
  final said = <String>[];
  bool has = true;
  int stops = 0;
  @override
  Future<bool> speak(String text, String language) async {
    if (!has) return false;
    said.add(text);
    return true;
  }

  @override
  Future<void> stop() async => stops++;
  @override
  Future<List<SpeechVoice>> voices() async => const [];
}

class _Phone implements ReaderPlatform {
  final translated = <String>[];
  final awake = <bool>[];
  @override
  Future<bool> translate(String text) async {
    translated.add(text);
    return true;
  }

  @override
  Future<void> keepAwake(bool on) async => awake.add(on);
}

Future<(ReaderController, _Book, _Voice, _Phone)> _open(
  List<String> pages,
) async {
  SharedPreferences.setMockInitialValues({});
  final book = _Book(pages);
  final voice = _Voice();
  final phone = _Phone();
  final c = ReaderController(
    link: book,
    memory: ReaderMemory(await SharedPreferences.getInstance()),
    bookKey: '1/EPUB',
    speaker: voice,
    platform: phone,
    pageTurnPause: Duration.zero,
  );
  book.c = c;
  c.onMessage(
    jsonEncode({'type': 'ready', 'title': 'Harbour Lamps', 'language': 'en'}),
  );
  return (c, book, voice, phone);
}

void main() {
  test('reading aloud says each page in turn and stops at the last', () async {
    final (c, book, voice, _) = await _open(['One.', 'Two.', 'Three.']);
    expect(await c.readAloud(), isTrue);
    expect(voice.said, ['One.', 'Two.', 'Three.']);
    expect(book.at, 2);
    expect(c.readingAloud, isFalse);
  });

  test('pressing it again stops the voice and the page turning', () async {
    final (c, _, voice, _) = await _open(['One.', 'Two.', 'Three.']);
    final run = c.readAloud();
    await Future<void>.delayed(Duration.zero);
    expect(c.readingAloud, isTrue);
    await c.readAloud();
    await run;
    expect(c.readingAloud, isFalse);
    expect(voice.stops, greaterThan(0));
    expect(voice.said.length, lessThan(3));
  });

  test(
    'a phone with no voice for the language says nothing and tells',
    () async {
      final (c, _, voice, _) = await _open(['One.']);
      voice.has = false;
      expect(await c.readAloud(), isFalse);
      expect(voice.said, isEmpty);
      expect(c.readingAloud, isFalse);
    },
  );

  test(
    'a selection is spoken alone and translating hands it to the phone',
    () async {
      final (c, _, voice, phone) = await _open(['One.']);
      await c.speakSelection('the lamps were lit');
      expect(voice.said, ['the lamps were lit']);
      expect(await c.translate('the lamps were lit'), isTrue);
      expect(phone.translated, ['the lamps were lit']);
    },
  );

  test('the screen stays on while the book is open and not after', () async {
    final (c, _, _, phone) = await _open(['One.']);
    expect(phone.awake, [true]);
    c.dispose();
    expect(phone.awake, [true, false]);
  });

  test('a page is read a sentence at a time, each one painted on the page as it is said, and cleared at the end', () async {
    final (c, book, voice, _) = await _open([
      'The lamps were lit at dusk. Rain fell on the quay.\nA new paragraph begins here. Mr. Brown nodded.',
    ]);
    await c.readAloud();
    expect(voice.said, [
      'The lamps were lit at dusk.',
      'Rain fell on the quay.',
      'A new paragraph begins here.',
      'Mr. Brown nodded.',
    ]);
    expect(book.along.where((x) => x.isNotEmpty), voice.said);
    expect(book.along.last, '', reason: 'the page is left unpainted');
  });

  test('stopping clears the sentence on the page', () async {
    final (c, book, _, _) = await _open([
      'One sentence here. Two sentences here.',
    ]);
    final run = c.readAloud();
    await Future<void>.delayed(Duration.zero);
    await c.stopReadingAloud();
    await run;
    expect(book.along.last, '');
  });
}
