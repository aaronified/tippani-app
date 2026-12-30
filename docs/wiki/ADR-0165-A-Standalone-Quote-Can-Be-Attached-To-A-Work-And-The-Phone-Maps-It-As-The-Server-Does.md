# ADR-0165: A standalone quote can be attached to a work, and the phone maps it as the server does

- **Status:** Accepted and built. Tested in widget tests, over the SQLite store and against the fake server; **not verified on a phone.** The
  server's half is its ADR-0996.

The owner: *"This is a quote from the demon haunted world. I added it in quotes, without a work. I should be able to attach it to a work later
on (the columns which can will be migrated, others will be concatenated in notes (space separated)."*

The edit form's work list could already move a standalone quote, but it dropped what a work's quote has no field for: the occasion, the date,
the recipient and the rest stayed behind, unseen.

**Decided.**

1. **"Attach to a work" stands wherever a standalone quote's Edit and Delete do**: its menu, its page and its edit form. It opens a full screen
   of every work (cover, title, maker, year and kind) with a search box, one line saying that anything that does not fit is added to the note,
   and the tick and cross. A message then names the work and opens it.
   - **Choosing a work in the edit form's "From" list is the same move**, made on Save by the same function. The form goes on showing the
     standalone quote's own fields, with the same line about the note. Where the quote cannot be moved, "From" offers no work and there is no
     "New work"; should the server turn out unable to after a work was chosen, Save keeps what was typed and says the quote was not moved.
     Changing the work of a quote that is already on one is an edit, as before.
2. **The mapping is the server's** (`planAttach`), written again in `lib/library/attach.dart` over what the phone holds. The words, note,
   colour, favourite, tags, translation, language and date noted are carried. A locator becomes a book's location, or a film's or show's
   timestamp when it reads as a time. A speaker who is a character in the work's cast, or a performer who plays exactly one part, becomes the
   line's character; a book's own author is dropped. Everything else is added to the note after what it holds, in one order: locator, speaker,
   occasion, date, place, recipient, region, source title, source author, kind, board. A source title or author that only repeats the work's is
   left out, as are the default board and the kind "other". A work that already holds the same words is named and nothing changes.
   - The phone holds no medium, category or actor for these quotes, so a performer the cast cannot turn into one part stays in the note, where
     the server would keep them as the line's actor.
3. **It applies on the phone at once.** With no server that is all. With one, a quote the server holds is moved by `POST /quotes/{id}/attach`
   through the queue of offline changes, with an `Idempotency-Key`, and the server's row then replaces the phone's mapping of it. The action is
   offered against a server only when it lists `quote-attach`; the answer is kept for a start where the server cannot be reached.
4. **The move is owed to the server until it is made.** It stays in the queue when the phone is unpaired, the server forgotten or the token
   refused, and a move made then is queued too; the rest of the queue goes with the pairing, as before. It names the account it was made for and
   waits for that account. Sent to another address, or one the phone does not know it was made for, it goes only if the standalone quote under
   that number holds the same words.
5. **While the move waits, the sync leaves both ends alone**: the moved quote is not sent as a new one, and the server's standalone row is not
   brought back down. A queued change can now be of its own kind (`QueuedChange`): this one waits for a new work to reach the server without
   holding up the changes behind it, and sends an edit not yet sent before the move.
6. **While the move waits, the work can still be put right.**
   - Another work chosen for the quote aims the move at it: the server is asked to attach the standalone quote there, under a key made from
     the first one, so what only the server holds (a medium, the review history, the sticker, the anthology places) goes to the right work.
   - The work cleared puts the standalone quote back at once, as it was and with what was changed since, and nothing is moved.
   - Where the server had made the first move before the reader chose again (the answer was lost), no route moves a line on: the server's line
     is deleted, into its bin, and the phone's quote goes up as a new one, on the work now chosen or on none, with what only the server had
     added to the note. Its review history stays with the binned line.
7. **What the reader does meanwhile is carried, not overwritten.**
   - When the server's row arrives, only the fields changed on the phone since the move are written over it. A changed note keeps the words the
     server added that the phone did not.
   - Where the two ends had both changed the quote before the move, or had never agreed on it, the phone's words stay and the sync offers the
     two as a conflict; choosing the phone's side writes its note over the server's. This is found when the server is first asked, and kept
     with the waiting move: a lost answer asks nothing of an edit the server had not itself changed against.
   - A move whose answer was lost brings the new row down as a second quote: the phone's quote takes it, with what was changed since, or both go
     where it was deleted. This holds after the server has forgotten the key.
   - Undo after a delete brings the quote back under the id it had, so the waiting move still finds it. Once the server has been told of the
     deletion, the original is in its bin and the quote comes back as a new one, as any quote does.
8. **A move the server refuses** (a duplicate, the work gone) puts the quote back on its own, keeping what was changed since (a page typed on
   the work becomes the locator, a chapter the occasion, or words in the note where there is an occasion), Home lists the refusal, and the next
   sync reads the whole library again, for what it passed over while the move waited. The quote gone from the server, the moved one is sent as
   new.

**Rejected.**

- *Asking the server only, and hiding the action without one.* The app works with no server, and so does this.
- *A queue of its own for attaches.* The queue of offline changes already keeps a change, its key and its refusal.
- *Deleting the standalone quote and adding a new one through the sync.* It would put the original in the server's bin and lose its review
  history and anthology places, which the server's move keeps.
