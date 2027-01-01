# Decisions

Source of truth: this wiki page (`docs/wiki/ADR-Index.md`).

Each decision is a page, `ADR-NNNN-Title.md`, in the order it was made. A page is never renumbered and is never rewritten to say something else:
a decision that changes gets a new page that says which it refines, and the old page's status says so.

## How a decision is made

1. **Decide it in words**, with the reason and the alternative that was not taken. The owner decides what is theirs to decide (licence, order of
   work, what must work alone, what is released); say which, and when.
2. **Write the page** from the template below, numbered after the last, and add it to this index in the same pull request that acts on it.
3. **A decision that corrects the plan** says what the plan said and what was found; the plan is then edited to agree.
4. **Mutation-check the rule it makes**, where it makes one a test can hold: break the code the way the decision forbids and see a named test fail.

## Template

```
# ADR-NNNN: <the decision, as a sentence>

- **Status:** Accepted. <who decided it and when, or what it refines>

**Decided.** <what, in a few sentences>

**Why.** <the reason, and the alternative not taken>

**Consequences.** <what it forces, what it costs, what to check before changing it>
```

## The decisions

- [ADR-0001](ADR-0001-Android-Only.md): Android only; no unbuildable ios/ directory ships
- [ADR-0002](ADR-0002-Licence-Is-GPL-3.0-And-Nothing-Proprietary.md): The licence is GPL-3.0, and nothing proprietary is linked
- [ADR-0003](ADR-0003-The-App-Works-On-Its-Own.md): The app works on its own, with no server
- [ADR-0004](ADR-0004-OCR-Is-Tesseract-Not-ML-Kit.md): Text recognition is Tesseract, not ML Kit
- [ADR-0005](ADR-0005-Material-You-Only.md): The look is Material You only
- [ADR-0006](ADR-0006-Pairing-Is-A-Typed-Code.md): Pairing is a typed code, not a QR
- [ADR-0007](ADR-0007-The-Harness-Is-The-Base-Every-Screen-Stands-On.md): The harness is the base every screen stands on
- [ADR-0008](ADR-0008-Releases-Are-app-v-Tags.md): A release is an app-vX.Y.Z tag with a tippani-app-vX.Y.Z.apk
- [ADR-0009](ADR-0009-A-Backup-Is-Checked-Whole-Before-Any-Of-It-Is-Written.md): A backup is checked whole before any of it is written, and never holds the token
- [ADR-0010](ADR-0010-401-And-403-Are-Different.md): 401 means unpair; 403 means not allowed
- [ADR-0011](ADR-0011-The-Server-Log-Is-Kept-Apart-From-The-App-Log.md): The server log is kept apart from the app log
- [ADR-0012](ADR-0012-Functions-Before-New-Features.md): All the functions come before the new features
- [ADR-0013](ADR-0013-The-Release-Is-Cut-By-A-Workflow.md): A release is cut by a workflow, signed with a key that is never in the repository
- [ADR-0014](ADR-0014-Export-Is-Tippani-s-Own-Markdown.md): Export is Tippani's own Markdown, written to the server's format
- [ADR-0015](ADR-0015-Sync-Starts-As-A-Push-That-Only-Adds.md): Sync starts as a push that only adds
- [ADR-0016](ADR-0016-Conflicts-Are-Chosen-Per-Item-Never-By-A-Rule.md): Conflicts are chosen per quote and per work, never by a rule
- [ADR-0017](ADR-0017-Deletes-Travel-Both-Ways-With-A-Wipe-Guard.md): Deletes travel both ways, with a guard against a wiped server
- [ADR-0018](ADR-0018-Sync-Runs-By-Itself-And-Never-Stops-For-A-Conflict.md): Sync runs by itself and never stops for a conflict
- [ADR-0019](ADR-0019-Sync-On-Every-Change-And-Once-A-Day-Nothing-In-Between.md): Sync on every change and once a day, with nothing in between
- [ADR-0020](ADR-0020-The-Colours-Are-Chosen-In-Settings.md): The colours are chosen in Settings
- [ADR-0021](ADR-0021-Four-Tabs-And-The-Boards-Tab.md): Four tabs, and the Boards tab
- [ADR-0022](ADR-0022-Everything-Reads-Offline-And-Changes-Wait-For-The-Server.md): Everything reads offline, and a change made offline waits for the server
- [ADR-0023](ADR-0023-Which-Server-Settings-The-Phone-Offers.md): Which server settings the phone offers
- [ADR-0024](ADR-0024-The-App-Wears-The-Accounts-Materials-Over-Material-You.md): The app wears the account's materials over Material You
- [ADR-0025](ADR-0025-A-Passage-Shows-And-Says-Its-Own-Parts-In-Its-Anthology.md): A passage shows and says its own parts in its anthology
- [ADR-0026](ADR-0026-The-App-Fetches-And-Edits-Metadata-Where-The-Web-Does.md): The app fetches and edits metadata where the web does
- [ADR-0027](ADR-0027-The-App-Offers-Its-Own-Tour-And-Keeps-Whether-It-Was-Seen-On-The-Phone.md): The app offers its own tour, and keeps whether it was seen on the phone
- [ADR-0028](ADR-0028-A-Material-Is-Composed-Once-And-Drawn-As-One-Image.md): A material is composed once and drawn as one image
- [ADR-0030](ADR-0030-Anthologies-Draw-From-The-Phone-First-And-Ask-The-Server-Behind-It.md): Anthologies draw from the phone first and ask the server behind it
- [ADR-0029](ADR-0029-A-Quotes-Menu-Holds-Every-Action-Its-Card-Does-Not-Show.md): A quote's menu holds every action its card does not show, and one function builds it
- [ADR-0031](ADR-0031-Every-Share-Is-One-Screen-With-A-Subject.md): Every share is one screen, with a subject
- [ADR-0032](ADR-0032-Every-Server-Screen-Draws-The-Phones-Copy-First.md): Every screen that shows what the server holds draws the phone's copy first
- [ADR-0033](ADR-0033-The-Broken-Link-Is-One-Mark-And-One-Toast.md): The broken link is one mark and one toast, not a note on every screen
- [ADR-0034](ADR-0034-The-Apps-Own-Preferences-Belong-To-The-Account-It-Is-Paired-As.md): The app's own preferences belong to the account the phone is paired as
- [ADR-0035](ADR-0035-A-Waiting-Quotes-Words-Are-Edited-On-Its-Own-Door-And-A-Bookmark-Is-Queued-As-One-File.md): A waiting quote's words are edited on their own door, a bookmark is queued as one file, and dictated quotes say so
- [ADR-0036](ADR-0036-Listening-Is-Native-And-The-Audiobookshelf-Sign-In-Lives-In-The-Keystore-Vault.md): Listening is native, and the Audiobookshelf sign-in lives in the Keystore vault
- [ADR-0037](ADR-0037-Works-Are-Rated-In-Half-Stars-And-Hearted-As-A-Whole.md): Works are rated in half stars, and hearted as a whole
- [ADR-0038](ADR-0038-Every-Symbol-Comes-From-Tabler-Icons.md): Every symbol comes from Tabler Icons
- [ADR-0039](ADR-0039-A-Book-Keeps-One-Status-For-The-Book-And-One-For-The-Audiobook.md): A book keeps one status for the book and one for the audiobook
- [ADR-0040](ADR-0040-Episodes-Always-Stack-And-Series-Stack-On-A-Toggle.md): Episodes always stack, and series stack on a toggle
- [ADR-0041](ADR-0041-List-Actions-Never-Lock-The-Screen.md): A list action never locks the screen
- [ADR-0042](ADR-0042-A-Search-Result-Shows-Why-It-Matched.md): A search result shows why it matched
- [ADR-0043](ADR-0043-The-Phone-Search-Does-What-The-Servers-Does.md): The phone search does what the server's does, so the phone never asks the server to search
- [ADR-0044](ADR-0044-The-App-Icon-Has-No-Shape-Behind-The-Logo.md): The app icon has no shape behind the logo
- [ADR-0045](ADR-0045-A-Bookmark-Without-Words-Says-What-To-Do-And-Can-Try-Online.md): A bookmark without words says what to do, and can try online speech once
- [ADR-0046](ADR-0046-The-Server-Holds-The-Audiobookshelf-Sign-In-And-Is-Set-Up-From-A-Settings-Screen.md): The server holds the Audiobookshelf sign-in, and is set up from a settings screen
- [ADR-0047](ADR-0047-The-Player-Keeps-Its-Own-Encrypted-Copy-Of-The-Server-Address-And-Token.md): The player keeps its own encrypted copy of the server address and device token
- [ADR-0048](ADR-0048-The-Phones-Own-Audiobookshelf-Sign-In-Is-Removed-When-The-Switch-Is-Done.md): The phone's own Audiobookshelf sign-in is removed when the switch is done
- [ADR-0049](ADR-0049-A-Bookmark-Clip-Gets-Words-Time-And-Chapter-From-The-Selected-Portion.md): A bookmark clip gets its words, time and chapter from the selected portion
- [ADR-0050](ADR-0050-The-Speech-Check-Screen-Tests-Each-Route-With-A-Saved-Sample.md): The Speech check screen tests each route for words with a saved sample, and keeps what it found
- [ADR-0051](ADR-0051-Tippanis-Own-Speech-Model-Is-Whisper-Through-Sherpa-Onnx-Tiny-First.md): Tippani's own speech model is Whisper through sherpa-onnx, tiny.en first
- [ADR-0052](ADR-0052-Tippanis-Own-Model-Is-Downloaded-From-The-Server-And-Run-By-sherpa-onnx.md): Tippani's own model is downloaded from the server, run by sherpa-onnx, and tried first
- [ADR-0053](ADR-0053-Control-Calls-Go-Through-The-Server-When-It-Is-Connected-And-The-Direct-Path-Stays-The-Fallback.md): Control calls go through the server when it is connected, and the direct path stays the fallback
- [ADR-0054](ADR-0054-An-Admin-Fetches-The-Speech-Models-To-The-Server-From-A-Settings-Screen.md): An admin fetches the speech models to the server from a settings screen
- [ADR-0055](ADR-0055-The-Portion-Screen-Files-A-Bookmark-Quote-By-Where-The-Portion-Starts.md): The portion screen files a bookmark quote by where the portion starts
- [ADR-0057](ADR-0057-A-Bookmark-Quote-Keeps-Its-Audio-Time-On-The-Phone-And-Plays-From-Here.md): A bookmark quote keeps its audio time on the phone, sends it to the server, and plays from here
- [ADR-0056](ADR-0056-The-Player-And-Android-Auto-Use-The-Servers-Gateway-When-It-Is-Connected.md): The player and Android Auto use the server's gateway when it is connected
- [ADR-0058](ADR-0058-Audiobookshelf-Is-Available-Through-The-Server-Or-A-Direct-Sign-In.md): Audiobookshelf is available through the server or a direct sign-in, and every screen asks one question
- [ADR-0059](ADR-0059-The-Phones-Own-Audiobookshelf-Sign-In-Is-Removed.md): The phone's own Audiobookshelf sign-in is removed
- [ADR-0060](ADR-0060-Anything-That-Deletes-Is-Red-And-Asks-First.md): Anything that deletes or discards is drawn in the error colour and asks first
- [ADR-0061](ADR-0061-The-Phones-Search-Reads-An-FTS5-Index-In-A-SQLite-Bundled-With-The-App.md): The phone's search reads an FTS5 index, in a SQLite bundled with the app
- [ADR-0063](ADR-0063-Unlink-Separates-An-Audiobook-From-The-Work-It-Was-Matched-To.md): Unlink separates an audiobook from the work it was matched to
- [ADR-0062](ADR-0062-Checks-Lists-Duplicate-Works-And-A-Merge-Carries-The-Editions.md): Checks lists duplicate works, and a merge carries the editions
- [ADR-0064](ADR-0064-One-Search-Box-Finds-Everything.md): One search box finds everything, and the separate search page is gone
- [ADR-0065](ADR-0065-One-Place-Answers-Where-A-Poster-Is-On-The-Phone.md): One place answers where a poster is on the phone
- [ADR-0066](ADR-0066-Details-Open-As-Popups-And-Edit-Where-The-Text-Is.md): A detail page opens as a popup, and each field is edited where its text is
- [ADR-0067](ADR-0067-A-Link-Wears-Its-Providers-Bundled-Mark.md): A link wears its provider's mark, and the mark ships with the app
- [ADR-0068](ADR-0068-Translate-Is-A-Press-On-The-Quote-And-The-Server-Does-The-Work.md): Translate is a press on the quote, and the server does the work
- [ADR-0069](ADR-0069-The-Share-Screen-Shows-The-Picture-First-And-Pins-Its-Actions.md): The share screen shows the picture first and pins its actions
- [ADR-0070](ADR-0070-A-Face-Is-Framed-On-The-Phone-Before-It-Is-Sent.md): A face is framed on the phone before it is sent
- [ADR-0071](ADR-0071-Settings-And-Server-Are-One-Screen-And-Downloads-Has-A-Tab.md): Settings and Server are one screen, and Downloads has a tab
- [ADR-0072](ADR-0072-A-Library-Of-Ten-Thousand-Works-Is-Read-Once-And-Written-In-Pages.md): A library of ten thousand works is read once and written in pages
- [ADR-0073](ADR-0073-A-Sync-Reads-What-Changed-Since-The-Last-One.md): A sync reads what changed since the last one, and a shelf draws a small copy of each cover
- [ADR-0074](ADR-0074-Library-And-Catalogue-Filter-By-Form-State-Era-And-Rating.md): The Library and the Catalogue filter by form, state, era and rating
- [ADR-0075](ADR-0075-A-Work-Has-One-Rating-Of-The-Readers-Own-For-The-Book-And-The-Audiobook-And-Real-File-Types.md): A work has one rating of the reader's own for the book and one for the audiobook, with Grimmory's and Audiobookshelf's inherited, and the real file types
- [ADR-0076](ADR-0076-The-Phone-Sets-Up-The-Servers-Grimmory-In-Settings-Server-With-The-Rating-Scale-And-A-Switch-For-Sending.md): The phone sets up the server's Grimmory in Settings, Server, Grimmory, with the rating scale and a switch for sending
- [ADR-0077](ADR-0077-The-Phone-Sets-Up-Reading-Grimmorys-Database-With-Only-The-Administrator-Login-To-Type.md): The phone sets up reading Grimmory's database, and asks the questions an arr app asks
- [ADR-0078](ADR-0078-The-Connection-Forms-Ask-For-A-Host-An-Optional-Port-And-HTTPS-Like-The-Arr-Apps.md): The connection forms ask for a host, an optional port and HTTPS, like the arr apps
- [ADR-0079](ADR-0079-The-Servers-And-The-Sync-Are-One-Group-In-Settings.md): The servers and the sync are one group in Settings
- [ADR-0080](ADR-0080-Android-Autos-Small-Player-Gets-Rewind-And-Bookmark-And-A-Poster-And-The-Speed-And-Jump-Icons-Are-Redrawn.md): Android Auto's small player gets rewind and bookmark and a poster, and the speed and jump icons are redrawn
- [ADR-0081](ADR-0081-The-Mini-Player-Can-Be-Closed-And-Every-Page-Ends-Above-It.md): The mini player can be closed, and every page ends above it
- [ADR-0082](ADR-0082-The-Server-Screens-Are-Short-And-Grimmory-Counts-Out-Of-Ten.md): The server screens are short, and Grimmory counts out of ten
- [ADR-0083](ADR-0083-The-Jump-Buttons-Are-A-Ring-With-The-Jump-In-Seconds-Inside.md): The jump buttons are a ring with the jump in seconds inside
- [ADR-0084](ADR-0084-Android-Autos-Folders-Answer-Within-A-Few-Seconds-And-Keep-Loading-Behind.md): Android Auto's folders answer within a few seconds, and keep loading behind
- [ADR-0085](ADR-0085-A-Books-Series-Comes-With-The-Sync-So-A-Collection-Stacks-Without-Opening-Each-Book.md): A book's series comes with the sync, so a collection stacks without opening each book
- [ADR-0086](ADR-0086-The-Sites-Rating-Of-A-Book-Is-Shown-And-Filtered-Apart-From-The-Readers-Own-And-The-Suggested-Chip-Is-Built-On-It.md): The sites' rating of a book is shown and filtered apart from the reader's own, and the Suggested chip is built on it
- [ADR-0087](ADR-0087-A-Books-File-Types-Are-Tiles-On-Its-Page-And-A-Tile-Downloads-The-File-From-Grimmory.md): A book's file types are tiles on its page, and a tile downloads the file from Grimmory
- [ADR-0088](ADR-0088-The-Library-Has-An-Alphabet-Rail-Where-The-List-Is-In-Alphabetical-Order.md): The Library and the Catalogue have an alphabet rail where the list is in alphabetical order

See also: [Home](Home.md) · [Plan](Plan.md) · [Developing](Developing.md) · [Releasing](Releasing.md)
- [ADR-0089](ADR-0089-The-App-Has-Its-Own-Ebook-Reader-And-A-Highlight-Is-A-Quote.md): The app has its own ebook reader, and a highlight is a quote
- [ADR-0090](ADR-0090-Each-Filter-Button-Opens-Its-Own-Dropdown-And-Works-Can-Be-Stacked-By-More.md): Each filter button opens its own dropdown, the Filters sheet is redrawn, and a shelf can be stacked by more
- [ADR-0091](ADR-0091-Checks-Suggests-A-Series-From-An-Authors-Books-That-Open-With-One-Name.md): Checks suggests a series from an author's books that open with one name
- [ADR-0092](ADR-0092-Downloads-Go-On-In-The-Background-And-Wait-Out-A-Lost-Connection.md): Downloads go on in the background and wait out a lost connection
- [ADR-0093](ADR-0093-The-Readers-Fonts-Are-The-Same-On-The-Server-And-Every-Phone.md): The reader's fonts are the same on the server and every phone
- [ADR-0094](ADR-0094-The-Reader-Has-A-Dictionary-And-Keeps-The-Words-You-Save.md): The reader has a dictionary and keeps the words you save
- [ADR-0095](ADR-0095-The-Reader-Offers-To-Continue-Where-Another-Device-Left-Off.md): The reader offers to continue where another device left off
- [ADR-0096](ADR-0096-The-Reader-Keeps-Bookmarks-On-The-Server-And-Every-Phone.md): The reader keeps bookmarks on the server and every phone
- [ADR-0097](ADR-0097-The-Lookup-Sheet-Has-Wikipedia-And-Fandom-Beside-The-Dictionary.md): The lookup sheet has Wikipedia and Fandom beside the dictionary
- [ADR-0098](ADR-0098-A-KOReader-Is-Set-Up-And-Given-Its-Books-From-The-Phone.md): A KOReader is set up, and given its books, from the phone
- [ADR-0099](ADR-0099-A-Book-Opens-In-KOReader-And-A-KOReader-Folder-Is-Read-On-A-Press.md): A book opens in KOReader, and a KOReader folder is read on a press
- [ADR-0100](ADR-0100-The-Reader-Bar-Has-Five-Actions-And-The-Reading-Sheet-Has-Three-Tabs.md): The reader's bar has five actions with Listen in the middle, and the Reading sheet has three tabs
- [ADR-0101](ADR-0101-The-App-Has-No-Reader-Of-Its-Own-And-KOReader-Reads.md): The app has no reader of its own, and KOReader reads
- [ADR-0102](ADR-0102-A-Quote-Has-A-Look-Up-That-Opens-The-Dictionary.md): A quote has a Look up, and it opens the dictionary
- [ADR-0103](ADR-0103-A-Book-Can-Open-In-Readest-And-Its-Exported-Highlights-Are-Read-From-The-Folder.md): A book can open in Readest, and its exported highlights are read from the folder
- [ADR-0104](ADR-0104-Readest-Keeps-Its-Place-In-Step-Through-The-Servers-Kosync.md): Readest keeps its place in step through the server's kosync
- [ADR-0105](ADR-0105-A-Books-Status-And-Its-Shelf-Are-Two-Things.md): A book's status and its shelf are two things
- [ADR-0106](ADR-0106-Books-Found-By-A-Search-Can-Be-Put-In-A-Series-Together.md): Books found by a search can be put in a series together
- [ADR-0107](ADR-0107-A-Series-Has-A-Plus-That-Searches-The-Library-Then-Online.md): A series has a + that searches the library, then online
- [ADR-0108](ADR-0108-Series-Order-Merge-Its-Own-Number-And-Years-Before-1000.md): Series order, merge, a number of its own, and years before 1000
- [ADR-0109](ADR-0109-The-Android-Auto-Buttons-And-Seek-Bar-Are-The-Readers-Choice.md): The Android Auto buttons and seek bar are the reader's choice
- [ADR-0110](ADR-0110-Eras-Follow-The-Library-Centuries-Joined-Up-To-Four-Eras-And-Split-To-Decades.md): Eras follow the library: centuries, joined up to four eras, split to decades
- [ADR-0111](ADR-0111-Every-Cover-And-Detail-Is-Kept-On-The-Phone-Unless-The-Reader-Turns-It-Off.md): Every cover and detail is kept on the phone unless the reader turns it off
- [ADR-0114](ADR-0114-An-Audiobook-Has-One-Home-Its-Works-Page.md): An audiobook has one home, its work's page
- [ADR-0112](ADR-0112-A-Bookmarks-Words-Carry-Their-Times-And-Voices-And-Sentences-End-Where-The-Narrator-Stops.md): A bookmark's words carry their times and voices, and sentences end where the narrator stops
- [ADR-0113](ADR-0113-A-Bookmark-Is-Added-To-The-Annotations-On-The-Phone-And-Tuned-Again-From-Its-Quote.md): A bookmark is added to the annotations on the phone, and tuned again from its quote
- [ADR-0115](ADR-0115-The-Speech-Models-Offered-Are-The-Ones-The-Server-Lists-And-Each-Says-What-Its-Files-Give.md): The speech models offered are the ones the server lists, and each says what its files give
- [ADR-0116](ADR-0116-A-Works-Year-Can-Be-Circa-As-It-Is-On-The-Server.md): A work's year can be circa, as it is on the server
- [ADR-0117](ADR-0117-A-Work-Page-Marks-Where-Grimmory-Holds-Only-A-Nearest-Form-Of-A-Value.md): A work page marks where Grimmory holds only a nearest form of a value
- [ADR-0118](ADR-0118-Raised-Surfaces-Cast-One-Shadow-And-Sideways-Rows-Fade-Where-They-Have-More.md): Raised surfaces cast one shadow, and sideways rows fade where they have more
- [ADR-0119](ADR-0119-The-Top-Bar-Floats-Over-The-Page-As-Lexodles-Does-And-Every-Add-Button-Stands-On-The-Floating-Shadow.md): The top bar floats over the page as Lexodle's does, and every add button stands on the floating shadow
- [ADR-0120](ADR-0120-A-Shows-Episodes-Stack-As-A-Books-Parts-Do-And-A-Pile-Reads-As-A-Works-Card.md): A show's episodes stack as a book's parts do, and a pile reads as a work's card
- [ADR-0121](ADR-0121-The-Top-Of-A-Page-Is-One-Floating-Surface-And-The-Boards-Share-One-Search.md): The top of a page is one floating surface, and the boards share one search
- [ADR-0122](ADR-0122-A-Lost-Server-Is-A-Strip-At-The-Top-And-Its-Return-Is-One-Toast.md): A lost server is a strip at the top, and its return is one toast
- [ADR-0123](ADR-0123-Where-The-Phone-Stands-With-Its-Server-Is-Answered-In-One-Place.md): Where the phone stands with its server is answered in one place
- [ADR-0124](ADR-0124-The-Player-Names-The-Book-And-Closes-From-Its-Own-Row-And-An-Amount-Of-Time-Is-Written-One-Way.md): The player names the book and closes from its own row, and an amount of time is written one way
- [ADR-0125](ADR-0125-A-Share-Picture-Prints-About-1200-Letters-Of-A-Passage-And-Says-It-Continues.md): A share picture prints about 1,200 letters of a passage and says it continues
- [ADR-0126](ADR-0126-A-Long-Unbroken-Word-Breaks-At-Its-Separators-On-Screen-Only.md): A long unbroken word breaks at its separators, on screen only
- [ADR-0127](ADR-0127-Icons-Grow-With-The-Readers-Text-By-The-Same-Factor.md): Icons grow with the reader's text, by the same factor
- [ADR-0128](ADR-0128-The-Add-Button-Is-A-Small-Round-One-And-A-List-With-Row-Menus-Adds-From-Its-Top-Bar.md): The add button is a small round one, and a list with row menus adds from its top bar
- [ADR-0129](ADR-0129-A-Shelfs-Arranging-Buttons-Sit-With-The-Count-And-The-Rail-Says-What-The-List-Does.md): A shelf's arranging buttons sit with the count, and the A–Z rail says what the list does
- [ADR-0130](ADR-0130-The-Mini-Player-Wears-The-Tab-Bars-Surface-And-The-Player-Holds-Still.md): The mini player wears the tab bar's surface, and the player holds still
- [ADR-0131](ADR-0131-A-Works-Page-Folds-Its-Empty-Details-Counts-Once-And-Ends-With-Delete.md): A work's page folds its empty details, counts once and ends with Delete
- [ADR-0132](ADR-0132-Dialogs-End-In-Words-One-Change-Is-Confirmed-Once-And-No-Pencil-Is-Drawn-Where-Nothing-Can-Change.md): Dialogs end in words, one change is confirmed once, and no pencil is drawn where nothing can change
- [ADR-0133](ADR-0133-Pending-Imports-Bars-Stand-Under-The-List-And-A-Long-Sheets-Answers-Stay-At-Its-Foot.md): Pending import's bars stand under the list, and a long sheet's answers stay at its foot
- [ADR-0134](ADR-0134-A-Download-Says-How-It-Stands-In-Words-Apart-From-What-Deletes-It-And-The-Listening-Lists-Are-Cards.md): A download says how it stands in words, apart from what deletes it, and the listening lists are cards
- [ADR-0135](ADR-0135-A-Word-Not-Found-Says-Where-Else-To-Look-And-Its-Script-Can-Say-Its-Language.md): A word not found says where else to look, and its script can say its language
- [ADR-0136](ADR-0136-A-Settings-Row-Is-One-Short-Line-With-The-Same-Room-Round-It-On-A-Card.md): A settings row is one short line, with the same room round it, on a card
- [ADR-0137](ADR-0137-A-Lists-Search-Stands-In-The-Bar-Its-Tabs-Share-The-Width-By-Need-And-Deleting-For-Good-Is-In-The-Rows-Menu.md): A list's search stands in the bar, its tabs share the width by need, and deleting for good is in the row's menu
- [ADR-0138](ADR-0138-Pairing-Offline-And-An-Old-Server-Are-Each-Said-Once-With-What-To-Do.md): Pairing, offline and an old server are each said once, with what to do
- [ADR-0139](ADR-0139-The-Servers-Pages-Say-Their-Actions-In-Words-And-Write-Dates-And-States-For-A-Person.md): The server's pages say their actions in words, and write dates and states for a person
- [ADR-0140](ADR-0140-A-Tour-Stop-Rings-What-Its-Words-Name-And-A-Search-That-Finds-Nothing-Keeps-Its-Words.md): A tour stop rings what its words name, and a search that finds nothing keeps its words to change
- [ADR-0141](ADR-0141-A-Message-Stands-Above-The-Mini-Player-The-Page-Ends-Above-It-And-One-With-A-Button-Goes-In-Time.md): A message stands above the mini player, the page ends above it, and one with a button goes in time
- [ADR-0142](ADR-0142-At-Large-Text-A-Name-Is-Said-Whole-And-A-Word-Is-Not-Broken.md): At large text a name is said whole and a word is not broken
- [ADR-0143](ADR-0143-A-Short-Page-Shows-A-Book-Its-Controls-Are-One-Row.md): A short page shows a book: the controls over its shelf are one row
- [ADR-0144](ADR-0144-A-List-Of-Quote-Cards-Adds-From-Its-Top.md): A list of quote cards adds from its top
- [ADR-0145](ADR-0145-A-Connected-Servers-Page-Is-A-Card-A-Group-Apply-Has-A-Bar-And-A-Result-Reads-As-A-Choice.md): A connected server's page is a card a group, Apply has a bar of its own, and a result reads as a choice
- [ADR-0146](ADR-0146-A-Refused-Offline-Change-Is-Listed-On-Home-And-A-Continue-Listening-Title-Is-Said-Whole.md): A change the server turns down is listed on Home, and a Continue listening title is said whole
- [ADR-0147](ADR-0147-At-Large-Text-A-Row-Takes-A-Second-Line-And-A-Sheets-Save-Stays.md): At large text a row takes a second line, and a sheet's Save stays at its foot
- [ADR-0148](ADR-0148-Downloads-And-Find-A-Cover-Say-Names-Whole-And-The-Apps-Log-Reads-Like-The-Servers.md): Downloads and Find a cover say names whole, and the app's log reads like the server's
- [ADR-0149](ADR-0149-A-Phone-On-Its-Side-Puts-The-Player-Beside-The-Tabs-And-A-Row-Stacks-Rather-Than-Split-A-Word.md): A phone on its side puts the player beside the tabs, and a row stacks rather than split a word
- [ADR-0150](ADR-0150-A-Dropped-Setting-Or-Anthology-Change-Is-Listed-On-Home-And-The-Picture-Adjusters-Answers-Stay-At-Its-Foot.md): A dropped setting or anthology change is listed on Home, and the picture adjuster's answers stay at its foot
- [ADR-0151](ADR-0151-The-Catalogues-Titles-Are-Whole-At-Any-Text-Size-And-A-Clip-Is-Said-To-Be-In-Pending-Import-Only-Where-It-Was-Sent-There.md): The Catalogue's titles are whole at any text size, and a clip is said to be in Pending import only where it was sent there
- [ADR-0152](ADR-0152-The-Native-Side-Is-Handed-The-Month-Names-And-The-Portions-Listen-Gives-A-Lines-End-Its-Room.md): The native side is handed the month names, and the portion's Listen gives a line's end its room
- [ADR-0153](ADR-0153-The-Servers-Own-Sentences-Are-Said-In-The-Readers-Language-By-Matching-Their-Words.md): The server's own sentences are said in the reader's language by matching their words
- [ADR-0154](ADR-0154-Flutters-Own-Words-Follow-The-Apps-Language-And-Their-Figures-Stay-Western.md): Flutter's own words follow the app's language, and their figures stay Western
- [ADR-0155](ADR-0155-The-Suppliers-Keys-Are-Kept-On-The-Phone-And-An-Admins-Are-Kept-In-Step-With-The-Servers.md): The suppliers' keys are kept on the phone, and an admin's are kept in step with the server's
- [ADR-0156](ADR-0156-The-Phone-Looks-Up-Works-And-Covers-Itself-When-No-Server-Can.md): The phone looks up works and covers itself when no server can
- [ADR-0157](ADR-0157-The-Phone-Looks-Up-People-And-Casts-Itself-When-No-Server-Can.md): The phone looks up people and casts itself when no server can
- [ADR-0158](ADR-0158-One-Template-Per-Kind-Of-Field-And-A-Date-Is-Taken-By-One.md): One template per kind of field, and a date is taken by one
- [ADR-0159](ADR-0159-A-Fetch-A-Lookup-And-A-Sync-Say-What-Came-Of-Them-In-One-Set-Of-Words.md): A fetch, a lookup and a sync say what came of them, in one set of words
- [ADR-0160](ADR-0160-Find-Dates-Is-Started-From-The-Phone-And-Its-Days-Are-Pulled-When-It-Ends.md): Find dates is started from the phone, and its days are pulled when it ends
- [ADR-0161](ADR-0161-The-Car-Has-Two-Tabs-Downloads-And-One-List-Of-The-Library-With-A-Poster-On-Every-Book.md): The car has two tabs, Downloads and one list of the Library, with a poster on every book
- [ADR-0162](ADR-0162-Settings-Is-Grouped-By-What-A-Reader-Comes-About-And-Searched-In-Both-Languages.md): Settings is grouped by what a reader comes about, and searched in both languages
- [ADR-0163](ADR-0163-Wallpaper-Colours-Are-Given-Their-Surface-Roles-And-Hints-Are-Greyer.md): Wallpaper colours are given their surface roles, and hints are greyer
- [ADR-0164](ADR-0164-The-Reader-Says-Which-Person-A-Shared-Name-Means.md): The reader says which person a shared name means
- [ADR-0165](ADR-0165-A-Standalone-Quote-Can-Be-Attached-To-A-Work-And-The-Phone-Maps-It-As-The-Server-Does.md): A standalone quote can be attached to a work, and the phone maps it as the server does
- [ADR-0166](ADR-0166-A-Settings-Row-And-The-Page-It-Opens-Have-One-Name.md): A Settings row and the page it opens have one name
- [ADR-0167](ADR-0167-A-Row-With-Worded-Actions-Is-One-Widget-And-A-Key-Is-One-Row.md): A row with worded actions is one widget, and a key is one row
- [ADR-0168](ADR-0168-A-Message-That-Takes-The-Place-Of-The-Last-Is-Raised-In-One-Place.md): A message that takes the place of the last is raised in one place
- [ADR-0169](ADR-0169-The-Audiobookshelf-Page-And-The-Grimmory-Page-Share-How-A-Connection-Is-Run.md): The Audiobookshelf page and the Grimmory page share how a connection is run
- [ADR-0170](ADR-0170-A-Box-That-Asks-For-One-Value-And-A-Form-End-In-The-Tick-And-The-Cross.md): A box that asks for one value, and a form, end in the tick and the cross
- [ADR-0171](ADR-0171-On-Quotes-The-Filters-Are-The-Lists-First-Row-And-Only-The-Name-And-The-Search-Stay.md): On Quotes the filters are the list's first row, and only the name and the search stay
