# lib/listen

Listening to audiobooks from a self-hosted Audiobookshelf (ABS) server. The folder grows one piece at a time, each with its own tests.

- [abs/](abs/README.md): the client for one ABS server, the shapes it answers with, the sign-in and where it is kept.
- `deep_links.dart`: the `tippani://` links Android hands the app, over a channel of MainActivity's own (the manifest turns Flutter's deep-link route handling off, because that would push the link as a page nobody defined). It is how a browser sign-in comes back.

The screens are `lib/screens/libraries_screen.dart` (Settings > Libraries) and `lib/screens/abs_screen.dart` (the address, the sign-in and sign-out).

The plan is the wiki's `Plan-Listen`. Playback, Android Auto, offline audio, bookmarks and widgets come after sign-in and are not in this folder yet.
