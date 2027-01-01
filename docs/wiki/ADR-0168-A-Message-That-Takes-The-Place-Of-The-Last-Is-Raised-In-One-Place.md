# ADR-0168: A message that takes the place of the last is raised in one place

- **Status:** Accepted and built. A refactor: no screen, word or order changed. Checked by the existing tests and by comparing
  the review gallery's pictures before and after; **not verified on a phone.**

A press says what it did in the message bar, over whatever stood there, so that pressing again says it again rather than
queueing behind the last answer. That was written out at each place that says something: `messenger..clearSnackBars()
..showSnackBar(SnackBar(content: Text(words)))`, 57 times in 31 files, seven of them private `_say` helpers that were copies of
each other, beside `sayOutcome` ([ADR-0159](ADR-0159-A-Fetch-A-Lookup-And-A-Sync-Say-What-Came-Of-Them-In-One-Set-Of-Words.md)) and the admin
pages' `say`, which did the same. A change to how a message is raised (its life, its look, what it clears) had to be made at
every one, and the place that was missed would have gone on looking right.

**Decided.**

1. **`sayMessage(messenger, words, {action})` in `lib/widgets/message_bar.dart` raises it**, beside `AppMessenger`, which times
   and places every message ([ADR-0141](ADR-0141-A-Message-Stands-Above-The-Mini-Player-The-Page-Ends-Above-It-And-One-With-A-Button-Goes-In-Time.md)).
   It takes the messenger, not a context, because most callers hold the messenger from before an `await`.
2. **`sayOutcome` and the admin pages' `say` call it**, and so does every screen that cleared and showed by hand. The sentences
   stay where they were: `lib/widgets/outcome.dart` still words what a fetch, a lookup or a sync came to.
3. **A message that queues is still `showSnackBar`.** The places that show without clearing are left as they are: whether each of
   them should take the place of the last message is a change a reader can see, and not this decision's.

**Rejected.** A method on `BuildContext` (`context.say(words)`): most of these are raised after an `await`, where the context may
be gone and the messenger taken beforehand is what is safe to hold. Moving every message into `outcome.dart`: that file is the
one place that words an outcome, and "Copied" is not one. Making the queued messages clear too, for one behaviour everywhere:
that changes what the reader sees.
