# ADR-0132: Dialogs end in words, one change is confirmed once, and no pencil is drawn where nothing can change

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Comes from the screenshot review in issue #323. Refined by
  [ADR-0170](ADR-0170-A-Box-That-Asks-For-One-Value-And-A-Form-End-In-The-Tick-And-The-Cross.md): a dialog that asks for one typed value, and the
  quote, work and work details forms, end in the tick and the cross.

**What was decided.**

1. **A dialog ends in words.** The way out is a text button on the left (Cancel, Keep it, Later, Close). The action is a filled
   button on the right that names what it does, red where it deletes ([ADR-0060](ADR-0060-Anything-That-Deletes-Is-Red-And-Asks-First.md)).
   A dialog that only tells has one filled OK. A value the app can tell is unacceptable while it is typed (a year out of range, a
   name over its limit) leaves the filled button off, and the field says why in words.
2. **The tick and the cross belong to editing in place** ([ADR-0066](ADR-0066-Details-Open-As-Popups-And-Edit-Where-The-Text-Is.md))
   and to the framing editor ([ADR-0070](ADR-0070-A-Face-Is-Framed-On-The-Phone-Before-It-Is-Sent.md)), which is a full editor and not a
   question.
3. **One change is confirmed once.** What is typed is typed in the row, the author's name included. Where a row needs a dialog (the
   year, with its era and Circa), the dialog's Save stores it and the row shows no tick or cross. A list of choices closes on the
   press and has no buttons.
4. **Every dialog is one width**, 400 where the screen has the room and the screen less its margins where it does not. A date
   picker, a page opened as a card on a wide screen and the framing editor keep their own.
5. **Stacked fields stand 16 apart**, and a password or key field has an eye that shows it.
6. **No pencil is drawn for a value that cannot be changed from here.** A value the server keeps, with no server to write to, is
   read, and the card says so once at its top; the shelf sheet says so first and draws no choices. A quote's author, which is
   edited on its work and not on the server alone, keeps its greyed pencil.
7. **A value edited in place gets the line under it and no box**, and stays at the end of its row.

**Why.** The same task ended in glyphs in one dialog and words in the next, the author asked for confirmation twice, and most of an
unpaired page's pencils led to the same message.

**Consequences.** ADR-0066's greyed Name pencil on a person without a server record is gone: there is no pencil. A greyed pencil no
longer tells a reader which values pairing would open; the line at the top of the card does.
