# ADR-0166: A Settings row and the page it opens have one name

- **Status:** Accepted and built. Tested in widget tests; **not verified on a phone.**

The second review of the app's screens found a reader pressing one name and landing on another: "Bottom tabs" opened "Sections",
"Missing details" opened "Details and duplicates", "Conflicts" opened "Sync conflicts", "Send what is only on this phone" opened "Send
library to server", "Server address" opened "Your Tippani server", and "About and licences" opened the framework's own page, titled
"Licenses". The rows took their words from the Settings redesign ([ADR-0162](ADR-0162-Settings-Is-Grouped-By-What-A-Reader-Comes-About-And-Searched-In-Both-Languages.md))
and the pages kept the titles they had before it.

**Decided.**

1. **A row that opens a whole page is named by the same token as that page's title.** Where the two differed, the page took the
   row's name: the row is what the search finds and what a reader was told to press. Two rows were renamed instead, because their
   page's name says more than the row did under its heading: "The server" under Back up is "Server backup", and "Server" under
   Updates is "Server updates".
2. **A row that opens a part of a larger page keeps the part's name**, and the page keeps its own: "Duplicates" and "Checks" open tabs
   of Import and checks, and "This phone" and "Restore" open the two halves of Backup and restore.
3. **The row that connects is named for what it will do**: "Connect to your server" before an address is set and "Server address"
   after, and the page it opens says the same.
4. **About and licences is the app's own page** (`lib/screens/licences_screen.dart`): the app's bar with the row's name, what the app
   is and its licence on a card, and every package the build registered on a card that opens on its licence. It reads the framework's
   `LicenseRegistry`, so nothing is listed by hand.
5. **`test/screens/settings_names_test.dart` presses every row of every Settings page** on a paired administrator's phone and compares
   the row with the bar of what opened. The parts of rule 2 are listed in it.

**Not done, and why.** Three rows still open a page of another name: "Waiting for approval" opens "Pending import", "E-readers" opens
"KOReader and Readest", and "This phone's log" opens "App log". For each, a line of an existing test holds the row's name and another
holds the page's, so neither can move without a test line changing; the test lists them as waiting, and the owner is asked.

**Done since.** The owner approved those three lines changing on 1 January 2027. The KOReader setup page is titled "E-readers" and
the phone's log "This phone's log", each by its row's token. The third went the other way, as the two rows of rule 1 did: the row
is "Pending import", the name of the page and of its tab in Import and checks, and it says what is there where "Waiting for
approval" did not say of what. The test's waiting list is empty.

**Rejected.** Renaming the rows to the pages' older titles: the rows are the newer words, the ones the Settings search and its
synonyms were written for. A title passed in by whoever opens the page: two doors to one page could then name it twice.
Keeping `showLicensePage` with a theme around it: its bar, its two-level layout and its "Licenses" title are the framework's and
answer none of the app's type or material settings.
