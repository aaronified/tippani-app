# ADR-0155: The suppliers' keys are kept on the phone, and an admin's are kept in step with the server's

- **Status:** Accepted and built (first stage of issue #434): the storage, the screen and the sync. The lookups that use the keys for works and
  covers are [ADR-0156](ADR-0156-The-Phone-Looks-Up-Works-And-Covers-Itself-When-No-Server-Can.md); people, characters and cast are still to come.
  Not verified on a phone, nor against a server that has the values route.

The owner, 26 December 2026, on the app looking things up itself: *"Everything possible."* And on the keys: *"When syncing with server, get the
creds. And allow the users to enter the creds on phone as well and then sync with the server. Same for all creds."* This replaces the line in
[Plan](Plan.md) that the app holds no supplier key.

## Decision

1. **The keys are those of Metadata sources:** TMDB, TheTVDB and its PIN, IGDB's client id and secret, Google Books, the Amazon cookie and
   domain, and the opt-in to reading Google's image results. **Settings, Library, Keys and credentials** holds them, with or without a server.
2. **Everyone may type keys.** Without a paired admin account they stay on the phone, and the page says so. A phone that is not an admin's never
   asks the server for keys or writes them.
3. **For a paired admin they are the server's.** Each sync sends what was changed on the phone, only those fields, then reads the saved values and
   the defaults from `GET /admin/metadata-keys/values`, which only a server naming `metadata-key-values` among its features is asked for. A change
   made with no server waits. Otherwise the server's value wins. A server without that route is not an error.
4. **What was typed before pairing goes up only into fields the server has empty**, once for each account, after the server has been read. A
   TheTVDB PIN goes only beside the key it was typed with, and half of IGDB's id and secret only where the server's other half is empty or the
   same. The Google images switch is not sent this way: it is not a key, and the server's setting stands.
5. **A default is never written to the server.** It is kept apart from the saved value and is in effect only while nothing is saved.
6. **What came from the server leaves with the account:** signing out, forgetting the server, the server unpairing the phone, pairing as someone
   else, or losing admin rights removes the server's values, defaults and unsent changes. What the reader typed while not a paired admin stays.
7. **They are secrets.** They are kept in Android's secure storage, in a file of their own that Android's backup and device transfer leave out; the
   values route is never kept in the offline copy; they are not in the app's backup, its sync, or its log; a saved secret reads Saved and can be
   replaced or cleared, not read. A change the server refuses is listed on Home without the server's words, which could quote the key.
8. **Lookup code reads one interface**, `SupplierKeyValues` (`lib/metadata/supplier_keys.dart`): the value in effect for a field, the saved one,
   else the default. A TheTVDB PIN is in effect only with a saved TheTVDB key, never with the built-in one, and IGDB's id and secret only when
   both are there.

## Why not

- **One account's keys for every account on the phone.** The server's keys are one admin's to see; the next person to pair must not inherit them.
- **The phone's values winning on pairing.** A key typed months earlier would replace the one every account on the server is using.
- **Writing the whole form on each change.** It would overwrite a field changed on the web since the phone last looked.
- **The plain preferences, with the other settings.** They go into Android's backup and are readable in a copy of the app's data.

## Consequences

An admin's phone now holds the server's keys, defaults among them. A reader who is not an admin, or has no server, gets no default: the server
gives them only to admins. A key saved from the Metadata sources page is taken into the phone's copy at once.
