# ADR-0145: A connected server's page is a card a group, Apply has a bar of its own, and a result reads as a choice

- **Status:** Accepted and built. A screenshot review of the lookup and server settings screens (issue #358). Changes, for What the web
  says alone, where [ADR-0128](ADR-0128-The-Add-Button-Is-A-Small-Round-One-And-A-List-With-Row-Menus-Adds-From-Its-Top-Bar.md) puts a
  button with words.

## Decision

1. **A connected Audiobookshelf or Grimmory page is one card a group**: the connection with its buttons, the libraries, the ratings and
   faster reading. The page ends clear of the gesture bar, and the line under the buttons begins with the button it is about, Disconnect.
2. **The account and the server take a line each when the two do not fit on one**, and a line too long for the card breaks after a mark
   of punctuation.
3. **Each figure is said once, grouped** ("1,204"). Grimmory's summary of a run is shown without its count of missing books, which the
   line above it already gives for the whole library.
4. **On What the web says, Apply stands in a bar of its own** under the list. A work that could not be checked is listed under the
   changes, with the server's reason.
5. **A result under Which one is it? is a card** with its cover, or a book or film mark in its place, and a chevron. At large text the
   chevron goes, so the words keep the room.
6. **A speech model's Failed is the danger red and Ready the app's green**, as on the Jobs screen.

## Why not

- **Leave Apply floating with room under the list.** The room is only reached by scrolling to the end; until then it lies on a value.
- **Always put the account and the server on two lines.** Where both fit, one line says it, and the card stays short.
- **Hide Grimmory's summary, as Audiobookshelf's is.** It also says why sending was switched off.

## Consequences

The list on What the web says is shorter by the bar's height. The app reads the summary's words to take the missing count out: a server
that words it differently shows its summary whole.
