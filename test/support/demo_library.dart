// The demo library the README's pictures are taken from: public-domain books and silent films, each with a cover or
// a poster kept in test/fixtures/covers/ (who made each and where it came from is in docs/screenshots/CREDITS.md).
// A widget test cannot fetch a picture, so the covers are files here and [DemoCovers] stands in for the server.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';

/// Where the cover files are, from the repository's root (where `flutter test` runs).
const demoCoverFolder = 'test/fixtures/covers';

/// One work of the demo library. [cover] is its picture's file name in [demoCoverFolder].
typedef DemoWork = ({
  String title,
  String creator,
  int year,
  String status,
  WorkKind kind,
  String cover,
});

const demoWorks = <DemoWork>[
  (
    title: 'Walden',
    creator: 'Henry David Thoreau',
    year: 1854,
    status: 'completed',
    kind: WorkKind.book,
    cover: 'walden.jpg',
  ),
  (
    title: "Alice's Adventures in Wonderland",
    creator: 'Lewis Carroll',
    year: 1865,
    status: 'reading',
    kind: WorkKind.book,
    cover: 'alice-in-wonderland.jpg',
  ),
  (
    title: 'The Kid',
    creator: '',
    year: 1921,
    status: 'completed',
    kind: WorkKind.film,
    cover: 'the-kid.jpg',
  ),
  (
    title: 'The Great Gatsby',
    creator: 'F. Scott Fitzgerald',
    year: 1925,
    status: 'completed',
    kind: WorkKind.book,
    cover: 'the-great-gatsby.jpg',
  ),
  (
    title: 'A Tale of Two Cities',
    creator: 'Charles Dickens',
    year: 1859,
    status: '',
    kind: WorkKind.book,
    cover: 'a-tale-of-two-cities.jpg',
  ),
  (
    title: 'Dracula',
    creator: 'Bram Stoker',
    year: 1897,
    status: 'paused',
    kind: WorkKind.book,
    cover: 'dracula.jpg',
  ),
  (
    title: 'The General',
    creator: '',
    year: 1926,
    status: '',
    kind: WorkKind.film,
    cover: 'the-general.jpg',
  ),
  (
    title: 'The Wonderful Wizard of Oz',
    creator: 'L. Frank Baum',
    year: 1900,
    status: 'completed',
    kind: WorkKind.book,
    cover: 'the-wonderful-wizard-of-oz.jpg',
  ),
  (
    title: 'Don Quixote',
    creator: 'Miguel de Cervantes',
    year: 1605,
    status: 'paused',
    kind: WorkKind.book,
    cover: 'don-quixote.jpg',
  ),
  (
    title: 'The Gold Rush',
    creator: '',
    year: 1925,
    status: 'completed',
    kind: WorkKind.film,
    cover: 'the-gold-rush.jpg',
  ),
  (
    title: 'Adventures of Huckleberry Finn',
    creator: 'Mark Twain',
    year: 1884,
    status: '',
    kind: WorkKind.book,
    cover: 'huckleberry-finn.jpg',
  ),
  (
    title: 'The Tale of Peter Rabbit',
    creator: 'Beatrix Potter',
    year: 1902,
    status: 'completed',
    kind: WorkKind.book,
    cover: 'peter-rabbit.jpg',
  ),
  (
    title: 'Safety Last!',
    creator: '',
    year: 1923,
    status: '',
    kind: WorkKind.film,
    cover: 'safety-last.jpg',
  ),
  (
    title: 'The Adventures of Sherlock Holmes',
    creator: 'Arthur Conan Doyle',
    year: 1892,
    status: 'reading',
    kind: WorkKind.book,
    cover: 'sherlock-holmes.jpg',
  ),
  (
    title: 'The Call of the Wild',
    creator: 'Jack London',
    year: 1903,
    status: '',
    kind: WorkKind.book,
    cover: 'the-call-of-the-wild.jpg',
  ),
  (
    title: 'The Phantom of the Opera',
    creator: '',
    year: 1925,
    status: '',
    kind: WorkKind.film,
    cover: 'the-phantom-of-the-opera.jpg',
  ),
  (
    title: 'The Hound of the Baskervilles',
    creator: 'Arthur Conan Doyle',
    year: 1902,
    status: 'completed',
    kind: WorkKind.book,
    cover: 'the-hound-of-the-baskervilles.jpg',
  ),
  (
    title: 'The Time Machine',
    creator: 'H. G. Wells',
    year: 1895,
    status: '',
    kind: WorkKind.book,
    cover: 'the-time-machine.jpg',
  ),
  (
    title: 'Sherlock Jr.',
    creator: '',
    year: 1924,
    status: 'completed',
    kind: WorkKind.film,
    cover: 'sherlock-jr.jpg',
  ),
  (
    title: 'The War of the Worlds',
    creator: 'H. G. Wells',
    year: 1898,
    status: 'reading',
    kind: WorkKind.book,
    cover: 'the-war-of-the-worlds.jpg',
  ),
  (
    title: 'Ulysses',
    creator: 'James Joyce',
    year: 1922,
    status: '',
    kind: WorkKind.book,
    cover: 'ulysses.jpg',
  ),
  (
    title: 'Steamboat Bill, Jr.',
    creator: '',
    year: 1928,
    status: '',
    kind: WorkKind.film,
    cover: 'steamboat-bill-jr.jpg',
  ),
  (
    title: 'The Lost World',
    creator: '',
    year: 1925,
    status: '',
    kind: WorkKind.film,
    cover: 'the-lost-world.jpg',
  ),
  (
    title: 'The Thief of Bagdad',
    creator: '',
    year: 1924,
    status: 'completed',
    kind: WorkKind.film,
    cover: 'the-thief-of-bagdad.jpg',
  ),
  (
    title: 'Wings',
    creator: '',
    year: 1927,
    status: '',
    kind: WorkKind.film,
    cover: 'wings.jpg',
  ),
];

const demoQuotes = {
  'A Tale of Two Cities': [
    'It was the best of times, it was the worst of times.',
    'It is a far, far better thing that I do, than I have ever done.',
    'There are a few things never reached by storms.',
    'A wonderful fact to reflect upon, that every human creature is constituted to be that profound secret and mystery to every other.',
    'I have been shiningly tried.',
    'Nothing that we do is done in vain.',
    'The wine was red; the stones it stained were darker.',
    'Every through street should be a lane of quiet, and Paris was no different.',
    'I see a beautiful city and a brilliant people rising from this abyss.',
    'Sydney Carton wrote his own ending on the last page of the book.',
    'Whatever is done in this world is done in the light of a thousand small choices.',
    'Hunger was shred into atomies in every farthing porringer of husky chips of potato.',
    'There is a man at the door, and he has not stopped knocking.',
    'The earth was dark with the dust of a long and weary road.',
    'It was the spring of hope, it was the winter of despair.',
  ],
  'Walden': [
    'I went to the woods because I wished to live deliberately.',
    'The mass of men lead lives of quiet desperation.',
    'Simplify, simplify.',
  ],
  "Alice's Adventures in Wonderland": ['Curiouser and curiouser!'],
  'Dracula': [
    'Listen to them, the children of the night. What music they make!',
    'I am Dracula; and I bid you welcome, Mr. Harker, to my house.',
  ],
  'The Great Gatsby': [
    'So we beat on, boats against the current, borne back ceaselessly into the past.',
  ],
  'The Wonderful Wizard of Oz': ['There is no place like home.'],
  'The Kid': ['A picture with a smile, and perhaps, a tear.'],
};

/// Puts [demoWorks], their covers and [demoQuotes] into [lib].
Future<void> seedDemoLibrary(LibraryStore lib) async {
  for (final d in demoWorks) {
    final w = await lib.addWork(
      WorkDraft(title: d.title, creator: d.creator, year: d.year, kind: d.kind),
    );
    await lib.setWorkCover(w.id, d.cover);
    if (d.status.isNotEmpty) {
      await lib.setWorkDetails(w.id, WorkDetails(status: d.status));
    }
    for (final text in demoQuotes[d.title] ?? const <String>[]) {
      await lib.addQuote(QuoteDraft(text: text, workId: w.id));
    }
  }
}

/// The covers of the demo library, read from [demoCoverFolder] by file name. Answered at once, as a cover already on
/// the phone is, so a tile draws its picture in the frame it is built in.
class DemoCovers extends CoverSource {
  @override
  Future<File?> fileFor(String name) {
    final known = demoWorks.any((w) => w.cover == name);
    return SynchronousFuture(known ? File('$demoCoverFolder/$name') : null);
  }

  @override
  Future<String?> upload(Work work, Uint8List bytes, String fileName) async =>
      null;
}
