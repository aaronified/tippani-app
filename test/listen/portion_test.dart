import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/listen/player/bookmark_clip.dart';
import 'package:tippani/listen/portion/portion.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/screens/listen/bookmark_portion_screen.dart';
import 'package:tippani/screens/listen/listen_format.dart';

/// The mockup's book: Chapter 2 begins at 1:08:14 (4094 s).
final chapters = bookChapters([
  (title: 'An Animal of No Significance', start: 0, end: 4094),
  (title: 'The Tree of Knowledge', start: 4094, end: 9000),
]);

/// The mockup's clip: 1:07:32 to 1:09:32.
const span = ClipSpan(4052, 4172);

BookmarkClip clip({List<ClipSentence> sentences = const []}) => BookmarkClip(
  uuid: 'u',
  itemId: 'li-1',
  position: 4142.4,
  clipStart: 4052,
  clipSeconds: 120,
  transcript: 'whole clip words',
  sentences: sentences,
);

const sentences = [
  ClipSentence('That is the end of the first chapter.', 31, 42),
  ClipSentence('Chapter two. The Tree of Knowledge.', 42, 48),
  ClipSentence('Fiction has enabled us.', 48, 64),
  ClipSentence('We can weave common myths.', 64, 80),
  ClipSentence('Such myths give Sapiens the ability.', 80, 93),
  ClipSentence('Ants and bees can also work together.', 93, 120),
];

void main() {
  group('the stretch played for a line (#435)', () {
    test('has room before and after the line', () {
      final w = lineWindow(const PortionSentence('Not to.', 4100, 4110), span);
      expect(w.start, closeTo(4099.65, 1e-9));
      expect(w.end, closeTo(4110.3, 1e-9));
    });
    test('stays inside the clip', () {
      final w = lineWindow(const PortionSentence('All.', 4052, 4172), span);
      expect(w, span.whole);
    });
  });

  group('the chapter of a time', () {
    test('a chapter holds its start and not its end', () {
      expect(chapterOf(chapters, 4093.9)!.index, 0);
      expect(chapterOf(chapters, 4094)!.index, 1);
    });
    test('before the first and past the last', () {
      expect(chapterOf(chapters, -5)!.index, 0);
      expect(chapterOf(chapters, 99999)!.index, 1);
    });
    test('a book with no chapters has none', () {
      expect(chapterOf(const [], 10), isNull);
      expect(filingOf(const Portion(0, 5), const []).start, isNull);
      expect(snapTarget(const Portion(0, 5), const []), isNull);
    });
    test('an unnamed chapter is called by its number', () {
      expect(
        bookChapters([(title: '', start: 0, end: 5)]).single.label,
        'Chapter 1',
      );
    });
  });

  group('where a portion is filed', () {
    test('the whole clip starts in chapter 1 and ends in chapter 2', () {
      final f = filingOf(span.whole, chapters);
      expect(f.start!.label, 'An Animal of No Significance');
      expect(f.end!.label, 'The Tree of Knowledge');
      expect(f.crosses, isTrue);
      expect(f.intoStartChapter, 4052);
    });

    test('a portion inside chapter 2 is filed there and does not cross', () {
      final f = filingOf(const Portion(4100, 4145), chapters);
      expect(f.start!.index, 1);
      expect(f.end, isNull);
      expect(f.intoStartChapter, 6);
    });

    test('a portion that stops on the chapter line has not reached it', () {
      final f = filingOf(const Portion(4060, 4094), chapters);
      expect(f.start!.index, 0);
      expect(f.end, isNull);
    });

    test('the start decides the chapter, not the press or the end', () {
      expect(filingOf(const Portion(4090, 4130), chapters).start!.index, 0);
      expect(filingOf(const Portion(4094, 4130), chapters).start!.index, 1);
    });
  });

  group('the crossing warning and its snap', () {
    test('offers the chapter the portion ends in, at its line', () {
      final t = snapTarget(span.whole, chapters)!;
      expect(t.chapter.label, 'The Tree of Knowledge');
      expect(t.start, 4094);
    });

    test('no warning inside one chapter', () {
      expect(snapTarget(const Portion(4100, 4145), chapters), isNull);
    });

    test('snapping moves only the start and clears the warning', () {
      final s = snapped(span.whole, chapters, span);
      expect(s, const Portion(4094, 4172));
      expect(snapTarget(s, chapters), isNull);
      expect(filingOf(s, chapters).start!.index, 1);
    });

    test('a portion squeezed against the clip end keeps a second', () {
      final tight = clampPortion(const Portion(4172, 4172), span);
      expect(tight.length, greaterThanOrEqualTo(minPortionSeconds));
      expect(tight.end, lessThanOrEqualTo(span.end));
    });
  });

  group('the handles', () {
    test('stay inside the clip', () {
      expect(clampPortion(const Portion(0, 99999), span), span.whole);
    });
    test('never cross and keep at least a second', () {
      final a = nudge(const Portion(4100, 4102), span, start: true, delta: 5);
      expect(a.start, 4101);
      final b = nudge(const Portion(4100, 4102), span, start: false, delta: -5);
      expect(b.end, 4101);
    });
    test('a nudge is one second', () {
      expect(
        nudge(const Portion(4100, 4150), span, start: true, delta: -1).start,
        4099,
      );
      expect(
        nudge(const Portion(4100, 4150), span, start: false, delta: 1).end,
        4151,
      );
    });
    test('at the clip edge a nudge stays put', () {
      expect(nudge(span.whole, span, start: true, delta: -1), span.whole);
      expect(nudge(span.whole, span, start: false, delta: 1), span.whole);
    });
  });

  group('choosing by sentences', () {
    final all = sentencesOf(clip(sentences: sentences));

    test('sentence times become book time with the clip start', () {
      expect(all[2].start, 4100);
      expect(all[5].end, 4172);
    });

    test('the mockup: sentences three to five give 1:08:20-1:09:05', () {
      final p = portionFromSentences(all, 2, 4);
      expect(portionRange(p, clock), '1:08:20–1:09:05');
    });

    test('the order of the two taps does not matter', () {
      expect(portionFromSentences(all, 4, 2), portionFromSentences(all, 2, 4));
    });

    test('the last sentence ends where it ends', () {
      expect(portionFromSentences(all, 5, 5).end, 4172);
    });

    test('the words are only the selected sentences', () {
      final p = portionFromSentences(all, 2, 4);
      expect(
        wordsIn(p, all),
        'Fiction has enabled us. We can weave common myths. '
        'Such myths give Sapiens the ability.',
      );
    });

    test('no sentence times means the whole clip words', () {
      expect(wordsIn(span.whole, const []), isNull);
      expect(sentencesOf(clip()), isEmpty);
    });

    test('the covered range follows the handles', () {
      final r = coveredRange(const Portion(4100, 4145), all)!;
      expect((r.first, r.last), (2, 4));
      expect(coveredRange(const Portion(5000, 5001), all), isNull);
    });
  });

  group('the clip a row describes', () {
    test('a row from before the portion screen has no span', () {
      expect(ClipSpan.of(const BookmarkClip(uuid: 'u', itemId: 'i')), isNull);
      expect(ClipSpan.of(clip())!.end, 4172);
    });
    test('a row is read with its bounds, sentences and portion', () {
      final b = BookmarkClip.fromMap({
        'uuid': 'u',
        'clipStartSeconds': 4052.0,
        'clipSeconds': 120.0,
        'sentences': [
          {'text': 'One.', 'start': 1.5, 'end': 3},
          {'text': 'broken'},
        ],
        'portionStart': 4100.0,
        'portionEnd': 4150.0,
        'transcript': 'One.',
      })!;
      expect(b.canChoosePortion, isTrue);
      expect(b.sentences, hasLength(1));
      expect(b.portionStart, 4100);
      expect(
        BookmarkClip.fromMap({'uuid': 'x', 'transcript': 'a'})!
            .canChoosePortion,
        isFalse,
      );
    });
  });

  group('the clip a row describes, without words', () {
    test('a clip with no words can still be opened for typing', () {
      final b = BookmarkClip.fromMap({
        'uuid': 'u',
        'clipStartSeconds': 4052.0,
        'clipSeconds': 120.0,
      })!;
      expect(b.hasWords, isFalse);
      expect(b.canChoosePortion, isTrue);
    });
  });

  group('the words and the voices of a row', () {
    Map<String, Object?> spoken({Object? names}) => {
      'uuid': 'u',
      'clipStartSeconds': 100.0,
      'clipSeconds': 60.0,
      'transcript': 'Call me. So was I.',
      'sentences': [
        {
          'text': 'Call me.',
          'start': 1.0,
          'end': 2.0,
          'speaker': 'S1',
          'cutStart': true,
          'cutEnd': false,
          'words': [
            {
              'text': 'Call',
              'start': 1.0,
              'end': 1.4,
              'estimated': false,
              'speaker': 'S1',
            },
            {
              'text': 'me.',
              'start': 1.5,
              'end': 2,
              'estimated': true,
              'speaker': null,
            },
            {'text': 'no times'},
          ],
        },
        {'text': 'So was I.', 'start': 3.0, 'end': 4.0, 'speaker': 'S2'},
      ],
      'speakerNames': ?names,
    };

    test('every word is read with its times, whether they were measured, '
        'and who says it', () {
      final b = BookmarkClip.fromMap(spoken())!;
      final first = b.sentences.first;
      expect(first.words.map((w) => w.text), ['Call', 'me.']);
      expect(first.words[0].start, 1.0);
      expect(first.words[0].end, 1.4);
      expect(first.words[0].estimated, isFalse);
      expect(first.words[0].speaker, 'S1');
      expect(first.words[1].end, 2.0);
      expect(first.words[1].estimated, isTrue);
      expect(first.words[1].speaker, isNull);
      expect(first.speaker, 'S1');
      expect(first.cutStart, isTrue);
      expect(first.cutEnd, isFalse);
      expect(b.sentences[1].words, isEmpty);
      expect(b.speakers, ['S1', 'S2']);
    });

    test('a voice is called by its id until the reader names it', () {
      final plain = BookmarkClip.fromMap(spoken())!;
      expect(plain.speakerLabel('S1'), 'S1');
      expect(plain.speakerLabel(null), isNull);
      expect(sentencesOf(plain).map((s) => s.speaker), ['S1', 'S2']);
      final named = BookmarkClip.fromMap(
        spoken(names: {'S2': 'Queequeg', 'S1': ' ', 7: 'junk'}),
      )!;
      expect(named.speakerLabel('S2'), 'Queequeg');
      expect(named.speakerLabel('S1'), 'S1');
      expect(sentencesOf(named).map((s) => s.speaker), ['S1', 'Queequeg']);
    });

    test('a row from before words were kept has sentences, no words and '
        'no voices', () {
      final b = BookmarkClip.fromMap({
        'uuid': 'u',
        'clipStartSeconds': 100.0,
        'clipSeconds': 60.0,
        'transcript': 'One.',
        'sentences': [
          {'text': 'One.', 'start': 1.5, 'end': 3},
        ],
      })!;
      expect(b.sentences.single.words, isEmpty);
      expect(b.sentences.single.speaker, isNull);
      expect(b.sentences.single.cutStart, isFalse);
      expect(b.speakerNames, isEmpty);
      expect(b.speakers, isEmpty);
      expect(sentencesOf(b).single.speaker, isNull);
    });
  });

  group('how a gap reads', () {
    test('seconds under two minutes, a clock after', () {
      final en = L10n(deviceLanguage: 'en');
      expect(gapLabel(en.tr, 42), '42 s');
      expect(gapLabel(en.tr, 0), '0 s');
      expect(gapLabel(en.tr, 90), '90 s');
      expect(gapLabel(en.tr, 125), '2:05');
    });
  });

  group('the audio fields of a quote', () {
    test('the start chapter, and the end chapter only when it differs', () {
      final a = QuoteAudio.of(span.whole, chapters, 'li_abc');
      expect(a.toJson(), {
        'start': 4052.0,
        'end': 4172.0,
        'item_id': 'li_abc',
        'chapter': {'index': 0, 'title': 'An Animal of No Significance'},
        'end_chapter': {'index': 1, 'title': 'The Tree of Knowledge'},
      });
      final inside = QuoteAudio.of(
        const Portion(4100, 4145),
        chapters,
        'li_abc',
      );
      expect(inside.toJson().containsKey('end_chapter'), isFalse);
      expect(inside.toJson()['chapter'], {
        'index': 1,
        'title': 'The Tree of Knowledge',
      });
    });

    test('only the start is required', () {
      expect(const QuoteAudio(start: 3.5).toJson(), {'start': 3.5});
      expect(QuoteAudio.fromJson({'start': 3}), isNotNull);
      expect(QuoteAudio.fromJson({'end': 3}), isNull);
      expect(QuoteAudio.fromJson(null), isNull);
    });

    test('what the server sends is read back', () {
      final a = QuoteAudio.fromJson({
        'start': 3723.5,
        'end': 3790.25,
        'item_id': 'li_abc',
        'chapter': {'index': 4, 'title': 'Chapter 5'},
        'end_chapter': {'index': 5, 'title': 'Chapter 6'},
      })!;
      expect(a.end, 3790.25);
      expect(a.chapter, const AudioChapterRef(4, 'Chapter 5'));
      expect(a.endChapter!.index, 5);
      expect(QuoteAudio.fromJson(a.toJson())!.toJson(), a.toJson());
    });

    test('clearing is its own value', () {
      expect(QuoteAudio.clearJson(), {'clear': true});
    });

    test('an old server gets the text-only body and a new one the audio', () {
      final audio = QuoteAudio.of(span.whole, chapters, 'li_abc');
      const old = Capabilities(
        version: '3.0',
        apiRevision: 9,
        minClientRevision: 1,
        features: {},
      );
      const current = Capabilities(
        version: '3.15',
        apiRevision: 9,
        minClientRevision: 1,
        features: {quoteAudioFeature},
      );
      final body = {'text': 'x', 'chapter': 'One'};
      expect(QuoteAudio.withAudio(body, audio, old), body);
      expect(QuoteAudio.withAudio(body, audio, null), body);
      expect(QuoteAudio.withAudio(body, null, current), body);
      expect(
        QuoteAudio.withAudio(body, audio, current)['audio'],
        audio.toJson(),
      );
      expect(quoteAudioFeature, 'quote-audio-time');
    });
  });
}
