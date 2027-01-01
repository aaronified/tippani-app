# ADR-0066: A detail page opens as a popup, and each field is edited where its text is

- **Status:** Accepted. The owner, 6 December 2026: "This page needs a redesign. For all quote details pages. I believe these should be a popup (the edit will be inline, not a separate screen)." and, after a first version that swapped each row for a box: "Inline means INLINE. Editing where the text is in the page."

**Decided.** A quote opens in a popup: a bottom sheet on a phone, a card in the middle of the screen from 700 px wide (`showDetailSheet`, `lib/detail/detail_frame.dart`). It has one tinted header, the grip included, and a body that fades at the top and bottom where more lies past the edge. The popup replaces the page and its Edit button. Nothing on it opens a separate form.

A person's or a character's popup draws the name large at the top of its body, so its header says nothing until that name has scrolled away (`DetailFrame.bigTitle`, issue #328: the name stood twice, one just above the other).

Every field has its own pencil. Pressing it turns the text where it stands into a text box with no box around it (`InlineText`), or opens a picker beside the field (`InlineDraft`), and puts the tick and the cross where the pencil was. The tick takes the accent fill only when the value now differs from what is stored; the cross is the danger colour always. Enter saves a one-line field, Escape discards. Nothing is stored until the tick, and each tick saves one field.

Pickers float over the popup next to their field (`showAnchoredPopup`) and close on a tap outside or Escape. There is no Done button: the row's tick is the one confirm. Colour is a list of the named categories; tags and who said it are a searchable list where several can be ticked and a new name made; position is two short boxes (chapter, and place in it).

On a quote in a work the author is shown with a greyed pencil, which says "The author comes from the work. Change it on the work." The work's page changes it.

**Why.** The server's website opens each of these in a panel and edits in it. A separate form meant leaving the quote to change one word and coming back to find what had changed. Editing in place keeps the reader where they are, and a test shows the page does not move when a pencil is pressed.

**Instead of.** Swapping each row for an input box on pressing the pencil (tried, and rejected by the owner: it is a new box, not the text). A whole-popup edit mode with one Save (rejected: a field is changed alone, and a tick that covers six fields hides what it will change).

**Costs.**

- `QuoteFormScreen` still exists for adding a quote and for the quote menu's Edit; the popup does not reach it.
- A quote on its own holds every field the server holds for one, and its kind only decides which are drawn. The kind (speech, letter, essay, poem, song, proverb, other, or not set), the date and its circa flag, region, recipient, source title, page and source author live in one JSON column (`kind_fields`, schema 10), the way audio time does; occasion and place stay in the quote's chapter and location, which is where sync already put them. A draft that carries no kind fields leaves them alone, so a screen that does not know about kinds cannot clear them. The table of which kind shows what is the website's own (`addFields.js`): a proverb shows only its region, a letter leads with who it was to, an essay with its source title and page. Changing the kind by mistake therefore loses nothing: the other fields are hidden, not cleared. The sync fingerprint leaves empty kind fields out, so the first sync after the upgrade does not mark every standalone quote changed.
- The Person and Character popups have no per-work edits of a person's or a character's fields: the server's model has none to edit. Their works rail only picks a work, to open its quotes and, on a character's popup, to take the character off it.
- The Name pencil on a person without a server record is greyed (the server keeps the record).
