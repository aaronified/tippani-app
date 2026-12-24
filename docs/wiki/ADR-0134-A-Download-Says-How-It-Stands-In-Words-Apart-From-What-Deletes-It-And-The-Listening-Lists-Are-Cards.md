# ADR-0134: A download says how it stands in words, apart from what deletes it, and the listening lists are cards

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Comes from the screenshot review in issue #332. Keeps
  [ADR-0060](ADR-0060-Anything-That-Deletes-Is-Red-And-Asks-First.md): what deletes is red and asks first.

**What was decided.**

1. **A status is text, never a button.** On an audiobook's page "Downloaded", "Downloading...", "Waiting to download" and "Waiting for Wi-Fi"
   are lines of plain words; "Delete download" or "Stop the download" is a red button of its own.
2. **Waiting for Wi-Fi is a wait, not a fault.** It is drawn like the queue's wait, with the cross that stops it. Only a download that
   failed is in the error colour.
3. **A line that names a setting or a failure carries the way on.** A failed download has "Try again"; one that names the Wi-Fi switch or
   the storage limit has "Listening settings", which opens that page at its Downloads group.
4. **Rows of the Downloads lists, the listening history and the Audiobookshelf browser are cards** (`RowCard`), and the lines over them
   start where the rows' pictures do. The two Downloads screens share one title.
5. **An audiobook's page names the book in its bar once the heading has scrolled away.** The browser's tabs stand in its bar (`FadingTabs`),
   as Import and checks holds its own.
6. **A settings group is headed in spaced capitals**, the Home heading's type, on every settings page. A choice with help shows the value
   in force first and the help on its own line under it.

**Why.** "Downloaded (942 MB). Press to delete" read as a report and deleted on a press; a normal wait in the colour of "Not enough space"
read as something broken, with a bin as the only thing to do about it.

**Consequences.** The lists are taller: each row has its card's air, and a row with something to do has a line of buttons. A new row on one
of these screens goes in a `RowCard`.
