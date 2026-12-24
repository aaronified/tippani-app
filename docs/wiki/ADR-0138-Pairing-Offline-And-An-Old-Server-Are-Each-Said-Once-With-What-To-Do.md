# ADR-0138: Pairing, offline and an old server are each said once, with what to do

- **Status:** Accepted and built. Amends [ADR-0122](ADR-0122-A-Lost-Server-Is-A-Strip-At-The-Top-And-Its-Return-Is-One-Toast.md) (the
  offline note's words, size, button and reach) and [ADR-0123](ADR-0123-Where-The-Phone-Stands-With-Its-Server-Is-Answered-In-One-Place.md)
  (which version a greyed row names, and the unpaired and unpaired-by-the-server words). A review of the pairing, offline and old-server
  states (issue #337) found bare error lines, an unpaired phone told its library needed pairing while Home showed 93 books, faint rows
  naming four different versions, and a small offline note with no way to try again.

## Decision

1. **A page that cannot be read uses the empty state's layout** (`ProblemState` in `lib/widgets/problem_note.dart`): what could not be read,
   the plain cause, Try again, and the server's words behind Details. Speech models, Audiobookshelf, Grimmory, KOReader and Readest,
   Translation, and a person's or character's page.
2. **Paired devices** lists this phone first. Unpair every device follows the list and says this phone is unpaired too.
3. **An unpaired phone with a server is told what pairing does, where it matters.** Home carries a card with Pair this phone. Servers and
   sync has the button above Forget this server. Audiobooks asks to pair and shows nothing of the server's Audiobookshelf, whatever the app
   was last told. In Library, the rows only the server answers (Jobs, Source files, People and characters, Details and duplicates,
   Statistics, Bin) are greyed with "Pair this phone with your server to use this." A phone with no server gets no Home card.
4. **A phone the server unpaired** is told so on the Server card ("This phone is no longer paired."), with Pair this phone as the card's
   button, and no Try again, Check again or second pairing row. A refused sign-in to the question "what are you" is "The server refused the
   sign-in.", without the server's raw words.
5. **One version to update to.** Every "Update your Tippani server to {version} or newer." names `serverVersionNeeded`, the version the
   card names. The speech check does too. A book file's failed download still names the release that brought book files: it explains a
   failure rather than asking for an update. The subtitle of a greyed row keeps the ordinary subtitle colour.
6. **The offline note** says "Offline. Showing what is saved on this phone." (or that the server answers with errors), in body text, with
   Try again, and the popups (a quote, a work, a person) carry it too, since they cover the page's own.
7. **The pairing form** keeps Pair unlit until a code is typed, shows the form of a code under the field, and counts no characters.

## Why not

- **Hiding what needs pairing.** As ADR-0123 has it for an old server: a row that disappears teaches nothing.
- **A version per feature.** The owner of an old server updates once; four numbers read as four updates.
- **A Pair button with no `onPressed` until typed.** It would read the field as of the last frame. The button is drawn and announced as
  unavailable, and the press reads the field itself.
