/// WHAT BECAME OF IT (A-309): every fetch, lookup or sync the reader starts ends in one of these sentences, built
/// here and nowhere else. A screen passes in what was filled, or why it could not be done; it writes no sentence of
/// its own about it.
library;

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/server_call.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';
import '../library/models.dart';
import '../people/people_service.dart';
import 'message_bar.dart';

/// `Fetched: Born, About`, or "Nothing new found" when nothing was filled.
String fetchedWords(Iterable<String> filled) => filled.isEmpty
    ? tx('app.outcome.nothing_new')
    : tx('app.outcome.fetched', {'what': filled.join(', ')});

/// `Couldn't fetch: <why>`. [why] is a sentence for the reader, or what was thrown (see [whyWords]).
String notFetchedWords(Object why) =>
    tx('app.outcome.fetch_failed', {'why': _clause(whyWords(why))});

/// `Synced`, or with [why] `Couldn't sync: <why>`, and ", kept on this phone" where [kept] says the reader's changes
/// still wait here.
String syncedWords({Object? why, bool kept = false}) => why == null
    ? tx('app.outcome.synced')
    : tx(kept ? 'app.outcome.sync_failed_kept' : 'app.outcome.sync_failed', {
        'why': _clause(whyWords(why)),
      });

/// How a sync of this phone's ended: stopped early, told no about some things, or done.
String syncResultWords({ApiFailure? stoppedBy, int refused = 0}) => syncedWords(
  why: stoppedBy != null
      ? failureWords(stoppedBy)
      : refused > 0
      ? trn('app.outcome.refused', refused)
      : null,
  kept: true,
);

/// How long ago, in a few words ("just now", "5 min ago", "3 h ago", "2 days ago"): when a sync last ran, wherever a
/// screen says it.
String agoWords(BuildContext context, Duration since) {
  if (since.inMinutes < 1) return context.tr('app.abs_gateway.just_now');
  if (since.inHours < 1) {
    return context.tr('app.abs_gateway.minutes_ago', {'n': since.inMinutes});
  }
  if (since.inDays < 1) {
    return context.tr('app.abs_gateway.hours_ago', {'n': since.inHours});
  }
  return context.tr('app.abs_gateway.days_ago', {'n': since.inDays});
}

/// Why, in words for the reader: a sentence as it is, a [ServerException]'s own, and for anything else a plain one,
/// never an exception's text.
String whyWords(Object why) => switch (why) {
  String s => s,
  ServerException(:final message) => message,
  _ => tx('app.outcome.unknown'),
};

/// [sentence] without its full stop, to stand inside another.
String _clause(String sentence) =>
    sentence.trim().replaceFirst(RegExp(r'[.।]+$'), '');

/// Says [words] in the message bar, over whatever stood there, so the same press says it again. [notes] are further
/// lines; an empty one is left out.
void sayOutcome(
  ScaffoldMessengerState messenger,
  String words, {
  List<String> notes = const [],
  SnackBarAction? action,
}) => sayMessage(
  messenger,
  [words, ...notes.where((n) => n.isNotEmpty)].join('\n'),
  action: action,
);

/// The names of what a fetch filled on a person: what [after] has that [before] had not, or had otherwise. With
/// [newPicturesOnly] a picture counts only where there was none (this phone keeps each download under a new name, so
/// a new name is not a new picture).
List<String> filledOnPerson(
  PersonDetail? before,
  PersonDetail after, {
  bool newPicturesOnly = false,
}) {
  bool filled(String was, String is_) => is_.isNotEmpty && is_ != was;
  bool picture(String was, String is_) =>
      newPicturesOnly ? was.isEmpty && is_.isNotEmpty : filled(was, is_);
  final had = {for (final l in parseLinks(before?.links ?? '')) l.url};
  return [
    if (picture(before?.image ?? '', after.image))
      tx('app.metadata_tools.field_portrait'),
    if (filled(before?.born ?? '', after.born)) tx('common.field.born.label'),
    if (filled(before?.died ?? '', after.died)) tx('common.field.died.label'),
    if (filled(before?.bio ?? '', after.bio)) tx('app.person.about'),
    if (parseLinks(after.links).any((l) => !had.contains(l.url)))
      tx('common.field.links.label'),
    if (picture(before?.signature ?? '', after.signature))
      tx('common.field.signature.label'),
  ];
}

/// Whether [after] has a cast row or a cast picture that [before] had not.
bool castGrew(List<CastMember> before, List<CastMember> after) {
  Set<String> of(List<CastMember> rows) => {
    for (final c in rows) ...[
      '${c.character}\u0000${c.actor}',
      if (c.characterImage.isNotEmpty) '${c.character}\u0000c',
      if (c.actorImage.isNotEmpty) '${c.actor}\u0000a',
    ],
  };
  return of(after).difference(of(before)).isNotEmpty;
}

/// The names of what a lookup filled on a work.
List<String> filledOnWork(Work before, Work after) {
  final was = before.details, now = after.details;
  bool filled(Object? a, Object? b) => b != null && b != '' && b != 0 && b != a;
  final screen = after.kind == WorkKind.film || after.kind == WorkKind.show;
  return [
    if (filled(before.title, after.title)) tx('common.field.title.label'),
    if (filled(before.creator, after.creator))
      tx(screen ? 'common.field.director.label' : 'common.field.author.label'),
    if (filled(before.year, after.year)) tx('common.field.year.label'),
    if (filled(before.cover, after.cover)) tx('common.field.cover.label'),
    if (filled(was.description, now.description))
      tx('common.field.description.label'),
    if (now.genres.any((g) => !was.genres.contains(g)))
      tx('common.field.genres.label'),
    if (filled(was.series, now.series)) tx('common.field.series.label'),
    if (filled(was.publisher, now.publisher))
      tx('common.field.publisher.label'),
    if (filled(was.pages, now.pages)) tx('common.field.pages.label'),
    if (filled(was.isbn, now.isbn)) tx('common.field.isbn.label'),
    if (castGrew(was.cast, now.cast)) tx('app.metadata_tools.field_cast'),
  ];
}

/// Follows a sync the server has just been asked for until it says how it went, reading every [every] while it runs
/// and [alive] holds: a job the reader started and is watching, as a backup is. Null where it cannot be said: no run
/// since [before] was seen, the state could not be read, or it is still running after [tries].
Future<({String words, bool failed})?> syncOutcome({
  required Future<({bool running, String ranAt, bool failed, String why})>
  Function()
  read,
  required String before,
  required bool Function() alive,
  Duration every = const Duration(seconds: 2),
  int tries = 150,
}) async {
  for (var i = 0; i < tries && alive(); i++) {
    final ({bool running, String ranAt, bool failed, String why}) s;
    try {
      s = await read();
    } on Object {
      return null;
    }
    if (!s.running) {
      if (s.ranAt == before) return null;
      final why = serverWords(s.why);
      return (
        words: s.failed
            ? syncedWords(why: why.isEmpty ? tx('app.outcome.unknown') : why)
            : syncedWords(),
        failed: s.failed,
      );
    }
    await Future<void>.delayed(every);
  }
  return null;
}
