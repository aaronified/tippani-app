# ADR-0170: A box that asks for one value, and a form, end in the tick and the cross

- **Status:** Accepted and built. The owner approved it on 1 January 2027, after the second review of the app's screens (finding
  A-01). Refines rules 1 and 2 of [ADR-0132](ADR-0132-Dialogs-End-In-Words-One-Change-Is-Confirmed-Once-And-No-Pencil-Is-Drawn-Where-Nothing-Can-Change.md).
  Tested in widget tests; **not verified on a phone.**

A reader confirmed an edit in three ways: a tick beside a red cross where a value is edited in place, on the framing editor, on
Choose who and on Attach to a work; the word "Save" alone at the end of the bar on the quote, work and work details forms, with no
cross; and Cancel beside a filled, worded button in a dialog that asks for a name, a key or a link. ADR-0132 had kept the pair for
editing in place and given every dialog words.

**Decided.**

1. **A dialog that asks for one typed value ends in the pair** (`askText`, `lib/widgets/text_prompt.dart`): the tick is named for
   what it does ("Save", "Add", "Next", "Fetch"), the cross is "Cancel". The tick is lit once what is typed can be kept and differs
   from what the box opened with. A value that cannot be kept (empty where one is needed, over its limit) leaves it plain and
   pressing it does nothing; the field still says why in words.
2. **The quote form, the work form and the work details form end their bar in the pair** (`FormKeys`,
   `lib/widgets/form_keys.dart`): the tick is lit once something differs from what the form
   opened with and it can be saved, and the cross leaves as the back arrow does, through
   whatever the page asks before it closes.
3. **Both are `EditKeys`**, the pair an inline edit wears, so its size, its colours and how it grows with the text are one
   widget's.
4. **A question keeps its words.** A yes or no dialog (`confirmDialog`), a dialog that only tells, and anything that deletes
   ([ADR-0060](ADR-0060-Anything-That-Deletes-Is-Red-And-Asks-First.md)) end as ADR-0132 says: the pair confirms a change to a value, and
   "Delete" has to be read.

5. **Five more dialogs end in the pair** (`DialogKeys`, `lib/widgets/form_keys.dart`, which `askText` and `FormKeys` are built
   on; the owner approved their test lines changing on 1 January 2027). The tick keeps the words the button had as its name.

   | Dialog | The tick's name | Lit once |
   |---|---|---|
   | A cast member (`_CastRowDialog`) | Save | the character or the actor differs from the row it opened on; plain and idle with no character |
   | The IMDb link (`_ImdbDialog`) | Fetch | a link is typed |
   | A board, new or edited | Save | the name, colour, description, kind or languages differ; plain and idle with no name |
   | Changing a password (`_PasswordDialog`) | Change | each of the three boxes holds something; plain and idle while the server answers |
   | A backup's password or passphrase (`askBackupSecret`) | what the button said ("Go on", "Restore") | something is typed |
   | The date wheel (`_Picker`, `lib/widgets/date_field.dart`) | "Use" and the date in words | the wheels say a date the box does not hold |

   Where the worded button could be pressed, the plain tick still does what it did: an unchanged cast row or board closes having
   changed nothing, an empty password is still sent and refused in the server's words, and the wheel still puts the date it
   shows. Enter in a box does what it did before.

**Not done.** Other dialogs and sheets that ask for something still end in words, and this decision did not reach them: a tag's
name and its look, merging tags, works or people, an anthology and its sections, commentary, front of the book, switches and
fill, a typeface for a language, a work's context rule, an episode, a person's or character's record, names and spellings, a picture's
link, an actor, replacing a character, a signature, setting a field on many works or quotes, a saved word's note, a bookmark's
note, the sleep timer's minutes, using a found cover, the import queue's sheets (a quote, Trim, Edit fields, Locations),
Grimmory's Turn off and the filter sheet's "Show".

**Why.** One act looked like three, and the forms had no way to discard beside the way to keep. The pair also says something the
worded button could not: whether there is anything to keep.

**Rejected.** Words everywhere, with the inline edits changed to match: a row edited in place has no room for two worded buttons,
which is why ADR-0066 drew the pair. Disabling the plain tick as the worded button was disabled: the pair's tick is never greyed
anywhere else in the app, and a reader would meet two kinds of unlit tick.

**Consequences.** A test finds these controls by the name a screen reader says (`find.byTooltip('Save')`), and asks whether the
tick is lit with `tickLit` (`test/support/tick.dart`). The date wheel no longer writes the date a second time in its button: the
line over the wheels says it, and the tick's name does to a screen reader. A box that opens with a suggestion already in it (a folder's name made from
its path) shows a plain tick until the suggestion is changed, and the plain tick still accepts it.
