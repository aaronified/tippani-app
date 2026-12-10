# ADR-0079: The servers and the sync are one group in Settings

- **Status:** Accepted. The owner, 10 December 2026, on the Grimmory settings sitting under Audiobooks and voice: "this is a weird place to keep the grimmory settings". Asked where they belong: "All servers should be in the same place." Shown a mockup with a Servers group beside Sync and devices: "Servers and sync should be one option. Do that and build."

**Decided.**

- Settings has one group, **Servers and sync**, where Sync and devices was (right after Library). Its page has two cards. The first holds the servers this phone reaches through the Tippani server: Audiobookshelf, Grimmory and Speech models. The second holds what Sync and devices held, unchanged: sync with the server, sync conflicts, send library to server, paired devices, unpair this phone, forget this server.
- **Audiobooks and voice** keeps only listening and the voice: Open your library, Listening history, Downloads, Bookmarks, Listening settings and Read aloud. Its note says "Listening and reading aloud".
- The Tippani server itself stays where ADR-0071 put it: the connection card at the top of Settings (address, status, Check again, Pair this phone). It is the first thing on the screen and the first thing to break, so it was not moved into the group. This differs from the mockup, which showed a Tippani row in the group; it would have shown the same address twice.
- The three server rows show when the phone is paired, as before. An unpaired phone that knows a server shows only the second card, which is what Sync and devices showed it. Speech models stays visible to everyone and opens its own screen, which says what only an admin can do.
- Every screen the rows open is the same screen, so the prompts that say Audiobookshelf is not available (ADR-0058) and the other deep links need no change.
- The group's name and note use the existing string keys (`app.settings.cat_sync`, `app.settings.cat_sync_note`) with new words; the Bengali is written and unreviewed.

**Why.** Grimmory is about books, and it sat between Audiobookshelf and read-aloud. Three services the Tippani server connects to had been put where they were first built, not where a reader would look. One group means a reader who wants to change a server, or see whether it has synced, opens one page.

**Instead of.** A separate Servers group beside Sync and devices (the first mockup): two groups for one idea, which the owner rejected. A Tippani row inside the group: a second copy of the connection card at the top.

**What it costs.** The group is longer than the old Sync and devices page: three rows more. Nothing else changed.
