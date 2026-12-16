import 'package:flutter/material.dart';

import '../../detail/detail_frame.dart' show showDetailSheet;
import '../../library/models.dart' show Quote;
import '../../listen/listen_scope.dart';
import '../../listen/player/bookmark_clip.dart';
import 'bookmark_portion_screen.dart';

/// The clip still on this phone that [quote] was made from, or null: a quote that holds an audio start and an item
/// id, with a clip of that book whose span holds the start (ADR-0113). Nothing is stored to link the two.
BookmarkClip? tunableClip(BuildContext context, Quote quote) {
  final a = quote.audio;
  final kit = ListenScope.of(context)?.kit;
  if (a == null || kit == null || kit.bookmarks == null) return null;
  for (final b in kit.player.bookmarks) {
    if (b.hasWords && b.holdsAudio(a.itemId, a.start)) return b;
  }
  return null;
}

/// Opens the tuning screen for [quote] as a sheet (a dialog on a wide screen), in edit mode: its button says Save
/// changes and changes this quote instead of adding another.
Future<void> tuneBookmarkQuote(BuildContext context, Quote quote) async {
  final kit = ListenScope.of(context)?.kit;
  final clip = tunableClip(context, quote);
  if (kit == null || clip == null) return;
  await showDetailSheet<bool>(
    context,
    (_) => BookmarkPortionScreen(kit: kit, uuid: clip.uuid, quote: quote),
  );
}
