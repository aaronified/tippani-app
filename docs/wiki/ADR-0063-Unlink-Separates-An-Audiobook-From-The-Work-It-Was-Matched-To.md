# ADR-0063: Unlink separates an audiobook from the work it was matched to

- **Status:** Accepted. The owner, 5 December 2026: "Bm25, unlink: do these." (Plan-Listen P6 named Unlink.)

**Decided.**

1. **Where:** the menu on an audiobook's page ("Unlink from “{title}”", in the danger colour), shown only when the audiobook shares a work: its edition was matched by title or linked by hand (`matchedBy` is not `created`).
2. **What it does** (`AbsMirror.unlink`): the book becomes a new work of its own (title, author, year, language from Audiobookshelf), its edition moves to it and is marked `created`; the old work keeps every quote and loses the audiobook. It asks first.
3. **Why a new work and not just removing the link:** a later mirror run finds the book already known and skips it. With the link deleted, the run would match it by title and link it again.

**Not done.** Unlinking a book from a work it was never matched to (the mirror made that work) is refused: there is nothing to separate. Merging two works afterwards is the existing merge.
