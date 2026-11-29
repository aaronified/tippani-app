# ADR-0037: Works are rated in half stars, and hearted as a whole

- **Status:** Accepted, not built. The owner, 29 November 2026: "we also need a star system, like letterboxd.com", and a favourites button on the work.

**Decided.** A work can be rated from half a star to five stars, the way Letterboxd does it, and can be marked as a favourite (a heart) apart from its quotes' hearts. Both sit on the work's page, under the title. Both are optional: a work with no rating shows empty stars, not zero.

**What this changes.** The product spec the web app was built from says there are no ratings, hearts only. That line is withdrawn for works. Quotes keep hearts only; a quote is not rated. The server's work records have no rating or favourite field, so this is a server change first (a rating from 0 to 10 in halves of a star, a favourite flag, both carried by sync), then the app. The app does not keep a rating the server cannot hold.

**Why half stars.** Letterboxd, StoryGraph and Goodreads rate in stars; Letterboxd and StoryGraph take halves. Storing ten steps keeps every one of them exact and lets a five-star service round without losing the half.

**Open.** Whether a re-read gets its own rating (Letterboxd rates the film, not each watch). The default is one rating per work, and each read in the history keeps its own dates only.

See [Plan: connected services](Plan-Integrations.md) for what reads and writes these.
