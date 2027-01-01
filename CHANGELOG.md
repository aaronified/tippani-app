# Changelog

All notable changes to the app are recorded here. The format is [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and the
app reads this file itself: it shows the entry for the version it has just been updated to, and the What's new screen lists every
version. Write each entry for the person using the app, in plain words. **Start each entry with a short title and a colon**
("Sync conflicts has its own place: ..."): the app shows only that title for each change, and the full words are read here, on GitHub.

## [Unreleased]

## [0.32.0] - 2027-01-01

### Changed

- A Settings row and its page share a name: pressing "Bottom tabs", "Missing details", "What it asks and when", "Quote colours", "Conflicts", "Send what is only on this phone", "Server address", "E-readers" or "This phone’s log" now opens a page with that same name at the top. Under Backup, updates and help, "The server" is now "Server backup" and "Server" is "Server updates", as their pages are called, and under Library tools "Waiting for approval" is now "Pending import".
- About and licences is the app's own page: it opens in the app's bar, paper and type, with each package on a card that opens on its licence. Before, it was a plain white page titled "Licenses".
- Keys look the same everywhere: on Book and film lookups and on Metadata sources a key is one row with Add, or Replace and Clear, at its end. The empty band in each card is gone, the server's keys can be cleared with a button that asks first, and a library folder's Remove is on its row, in red.
- Choosing a person starts with the people: the bar asks "Choose who", the name is written once and in full on the page, and your own works that name the person are short rows on one card, so the first person to choose is on the first screen.
- A page that needs a newer server shows the way on: where KOReader setup, Audiobookshelf, Grimmory or the speech models need a newer Tippani server, an admin now gets a Server updates button under the sentence. Everyone else reads the sentence as before.
- Tick and cross on forms: the forms for a quote, a work and a work's details, and the small boxes that ask for one typed value (a name, a key), end in the tick and the red cross that inline edits have. The tick lights when there is something to keep. The boxes for a cast member, the IMDb link, a board, changing your password, a backup's password and the date wheel end in the pair too. Yes-or-no questions, anything that deletes and some other boxes (a tag's name, an anthology's) still end in words.


### Fixed

- Statistics, a long name beside a face: the name of the person you favourited most no longer runs down its tile a word to a line. The face goes above a name that would take more than three lines beside it.
- Bengali headings and quiz: the quiz asks about a বই, সিনেমা or গেম and no longer an English "BOOK". Headings written in Bengali are set larger, since they have no capitals to mark them, and a name such as KOReader inside one is no longer put in capitals. "No author (1)" on Missing details reads the Bengali way round.
- Pushover Save waits for a change: on Account and alerts the Save button under the Pushover keys is off until a switch or a key differs from what is saved, and goes off again once it is saved.
- Grimmory, Turn off faster reading: the sheet has the handle, the large title and Cancel before Turn off, as other sheets do, and Turn off is red while it would also remove the database login.
- Pending import with quotes ticked: Edit fields, Locations and Move to come first in the bar, where they were off the edge behind the colours. The six operations of Locations start with a capital and are in Bengali too, and the list of works under Move to fades where it goes on.
- Server log: when the log cannot be read the page shows the app's usual problem state with Try again, where it had one red line and no way to read again.
- Paired devices: when the devices cannot be read the page shows the app's usual problem state with Try again, where it had one red line at the top of an empty page. With the devices already on screen a failure is still a line above them.
- Home: "All caught up" and the Favourites count are marked with the app's own tick and heart, where a tick and a star were typed into the words and drawn in the phone's font.
- Sign-in forms: on Audiobookshelf, Grimmory and the Pushover keys, the box beside a password box carries its label above it as the password box does, where one label lay inside its box and the next stood above.
- Work page: the quotes tile beside the status lies flat, since it only says the quotes are on this phone, while the tiles that download or open something stay raised as buttons.
- Home, Continue listening: with one book in the row, a long title is set beside the cover and uses the width of the row, where it ran down a column as narrow as the cover.
- Quote cards and the player: a long work title on a quote card, and the line under it, are written out in full, and a long author line on the player scrolls as the title over it does. They ended in "…".
- Date boxes: a space typed between the parts of a date is taken as a divider, so "7 11 1897" is 7/11/1897. The spaces were dropped and the figures ran together.
- Date boxes say what they left out: letters are still not taken, and when some are typed or pasted ("May 1897") the box now says under itself that only figures and the dividers / - . can be typed, until you type something it takes. A pasted date with its month written as a word, such as "10 November 1938", is not taken, so it cannot be saved as another month. A work's date box and its row on the work's page are called "Date", where they were called "Year" while asking for a day and a month too.
- Quotes, the filters scroll away: Favourites, Tag, Board and Group by board are now the first row of the list of quotes and leave with it, so a small phone shows quotes. Only the board's name and the search stay put. While a filter finds nothing, the filters stay in reach so it can be taken off.

## [0.31.0] - 2026-12-30

### Added

- Attach to a work: a quote you added on its own can be moved to a book, film, show or game, from its menu, its page or its edit form (the button, or a work chosen under From). What fits goes into the matching place (a page into the location, a time into the timestamp, a character into the cast name) and everything else is added to the end of the note. A work that already has the same words is named and nothing changes. It works with no server; with one, it needs the server's newest release, and a move made offline, or after unpairing, is sent when the phone reaches that server again, with what you changed or deleted in the meantime. Until then you can still correct the work: another one chosen under From takes its place, and No work puts the quote back on its own.
- Choose who is meant: when several people share a name and nothing in your library says which, you are asked instead of one being guessed. Empty copies of a well-known person's catalogue record do not count as other people. The questions are under People in Import and checks, showing your own work that names the person and, for each one, their years, picture, signature and works. Pick one, say None of these, paste a link to the right one, or leave it waiting. The phone asks the same way when it looks people up itself, and waits a moment and tries again when a source says it is busy, unless it asks for more than five seconds. A studio or a publisher is called a company, each list of works says whether it is books, games or what somebody is known for, and a book two sources list is counted once. Needs the server's newest release when you use a server.
- Not this person: a person's page now offers to ask for everybody of that name again, so a wrong portrait and biography can be put right. It says what choosing will replace, and closing it without an answer changes nothing.

### Changed

- A shared name stays blank until you choose: while a question about it waits, or after you answer None of these, nothing is looked up for that name. A fetch that leaves names for you to choose says how many.
- A speaker only TMDB knows: when Open Library and Wikidata have nobody of exactly that name and TMDB has one, their details are filled in, and when TMDB has several you are asked which. A name that is only close is left alone. Before, the first one its search gave was taken.

## [0.30.1] - 2026-12-29

### Changed

- Hints are greyer: what an empty box says, such as "Page" or "Source title", no longer looks like something already typed in it.

### Fixed

- Choose what a shared picture includes: each part of the quote can be switched on and off for Picture too, as it can for text.
- A quote on a board shares its source and date: sharing offers its source title, when it was said, the occasion, place and page, and who a letter was to, in pictures and in text.
- Photo and signature options are offered offline: sharing now uses the pictures the phone already keeps, including the small copies the person's page shows. They are also offered for a quote on a board when the person was saved only as an author or an actor.
- Cards and sheets have their edges again with wallpaper colours: with the app's colours taken from your wallpaper, every card, box and pop-up was painted the same colour as the page behind it. Pop-up sheets also have a thin border now.
- Boxes stay above the keyboard: the Status pop-up, the two pickers for a work or a name, and the pop-ups for a name's spellings, an anthology and a language's typeface now make room for it, so the box you are typing in stays in view.
- Connect says it is connecting: on the Audiobookshelf and Grimmory screens, Connect, Sign in, Disconnect, Sync now and Turn off show a spinner and say what is happening while the server answers.

## [0.30.0] - 2026-12-28

### Added

- Search in Settings: type a setting's name or what is wrong, in English or Bengali, whichever language the app is in. "Dark mode", "রং" or "wifi" each lead to the setting, and a press opens its page with the row lit. An empty search offers common problems to press, such as Not syncing and Text too small.
- Find dates for works that only have a year: Details and duplicates has a Missing dates card at the head of its list. With a paired server on 3.25 or newer, a press asks what each work is linked to for its month and day, shows how far it is, and lists what was filled, where the years disagree, what could not be fetched, what had no date and what is linked to nothing. The new days reach the phone when it ends.

### Changed

- Settings is rearranged so what you came for is in reach: your server's state stands first, then Library tools, Listening and Reading and review with their most used things one press away, then Look and language, Connections, Account and alerts, Backup, updates and help, and Server admin. Look and Materials are one page. Nothing was removed; some rows have new names.
- The Downloads tab is Listen: Browse audiobooks, Listening history and Bookmarks stand above the books saved on this phone.
- Messages name the new places: where an error used to send you to Metadata or Keys and credentials, it says Settings, Connections, Book and film lookups.
- Android Auto opens on your downloads: the car now has two tabs, Downloads and Library. Library is one list of every book, sorted by title; it says "Connecting…" until your server answers, shows books only when it has, says what is wrong when it cannot, and tries again when the network changes. A list longer than 250 books goes on in rows at its foot, such as "Books 251 to 500". The Continue, Recent and Libraries tabs, with their Authors, Series, Collections and Discovery folders, are gone from the car, and a search there finds books, not series. "Play my audiobook" and resuming work as before.

### Fixed

- Posters in Android Auto's lists: every book in Downloads and Library shows its cover. A cover the phone does not have is fetched when the car asks for it, and kept small.

## [0.29.0] - 2026-12-27

### Added

- A work can hold its month and day: the Year of a book, film, show or game takes a whole date, such as a first publication day, and says it in words on the work's page. Day and Month start on "—". Lookups and checks fill them where the source gives them, never over what you typed or cleared. They sync with a server that has them; with an older one they stay on the phone.

### Changed

- One look for each control: every text box, search box, dropdown, switch, tick box, chip, question, empty page and failed page is now drawn by one part, so a change to it reaches all of them. Where two places differed, they now match: empty pages show a picture above the words, a page that could not be read has a filled Try again button, the mirrored Audiobookshelf libraries are ticked at the start of the row, and a dropdown's arrow stands at the end of its box.
- Correcting a bookmark's words: the buttons are a tick and then a cross, as everywhere else, and the tick lights once the words differ.
- One date field everywhere: born, died, a quote's date, a work's year, reading dates and the fill by saved dates are all typed the same way, in place. It takes figures and / - . only, day first or year first, down to whatever you know: a year, a month or a day. A date that never was says why and stays open. A work's Year no longer opens a window of its own.
- Pick a date on wheels: the button in a date field opens Day, Month, Century, Decade and Year, so another century is one turn away. "—" on Day or Month keeps a coarser date. It goes before the common era, with CE, BCE and Circa there or in the field. Reading dates have no BCE or Circa, because the server cannot keep them.
- Born and died take years from 3000 BCE to 3000.
- Dates read in words: "10 November 1938" and "c. 375 BCE" in a person's lifespan, the reads of a work, quizzes, anthologies and the rest, where some showed figures like 2025-01-02.

### Fixed

- Fetching, looking up and syncing say what happened: what was filled ("Fetched: Born, About"), that nothing new was found, or why it could not be done, instead of "Fetched what the server could find". A sync says Synced or why not, and that your changes are kept on the phone; Sync now for Audiobookshelf and Grimmory says how it went once the server has run it. A cover that did not come from Audiobookshelf says why in words, where an error's own text was shown.
- KOReader Shelf needs a server: with none set up the button on a work's page is gone, where pressing it told you to pair.
- Choices follow the language: the Google Books and Amazon rows under Metadata, Sources stayed in English in the Bengali app, and some other lists of choices kept the words of the first language shown.
- Large text on an empty page: the picture's circle grows with the picture, which used to spill out of it.
- The activity calendar reads dates in words: a screen reader said each square's day as a number like 2026-12-25.
- The Google images switch is named for what it does: Sources, under an admin's settings, called it "Read Google Books pages" and said it read a book's page. It reads Google's image results, when no other source finds a picture.
- A work's shelf says nothing of a server you do not have: with none set up it asked you to pair. It now shows where you are with the work and your reads, and a work with neither has no Status button. A paired phone says a work not yet synced can be changed once it is.

## [0.28.0] - 2026-12-26

### Added

- Looking things up works with no server: adding a book, film, show or game, fetching a work's details and finding a cover ask the suppliers from the phone, when no server is paired or the paired one cannot be reached. The screen says the phone did the looking.
- People and casts are looked up with no server: a person's portrait, details, links and signature, and a film's, show's or game's cast with its pictures. What the phone finds goes to the server when it answers, and never over what you typed.
- Details and duplicates works on the phone: fill the gaps and fetch missing covers with no server. Works saved twice still need one.
- Keys and credentials: Settings, under Library, has a page for the suppliers' keys, with or without a server; an admin's are kept in step with the server's. The phone uses them when it looks something up. Films and shows need a TheTVDB or TMDB key there.
- A new work takes its details to the server: description, genres, series, publisher, pages and ISBN are no longer left on the phone at its first sync.

### Fixed

- A person's page starts at the top: the tall blank band above the name, on a person's and a character's page, is gone. The name still appears up there once you scroll past it.
- Looked up is said once: after the phone looked a person up, it said so both on the page and in a message at the bottom. The page says it.
- A work's page tells the truth with no server: it said fields were kept on your server, and asked you to pair, with none set up. Only a paired phone says so now, for a work not yet synced.
- A missing TheTVDB key is said in Bengali: a server now words it differently, and both the new and the old sentence are translated.
- Flutter's own words are in Bengali: the text selection menu, the Back button's name and the date picker were in English.
- The server's reasons are in Bengali: why a sync, a download or a check failed, and what a Grimmory sync did, were shown in English.
- Updating the server works in Bengali: a lost answer while the server restarted was shown as a refusal.
- Syncing asks the server far less: the app asked about each work's source file, one request a work; now it asks only about works whose file gave a quote its context.
- A setting changed while waiting changes are being sent is kept: it could be cleared with them and never reach the server.
- Listen gives a one-line portion the same room as the line: the portion's own button could lose its first or last sound.
- Where this is gives a long chapter room: its lines sat against the chip's edges, and at large text the outline crossed them.
- A bookmark pressed outside the app is dated in the app's language: from the notification or a widget, the month was in English.
- Catalogue titles are whole: a long title or series name is no longer cut at normal text size, in the list or on the wall of covers.
- What the web says names its sources in words: Google Books and Open Library, not google and openlibrary.
- Colour dots are called by their names: a long press and a screen reader say your name for the colour, or its own.
- Speaker is one word everywhere: sorting, grouping and editing quotes no longer say Who said it or Character.
- A work's language is edited by name: the box opens on Bengali, not bn.
- No voice for a language names it: read aloud says French, not fr.
- A new bookmark's date reads like the others: 28 November 2026, 14:05, and its box shows all of it.
- The dictionary says which language: its button reads English or Bengali, not EN or BN.
- The day under the activity calendar is a date in words: 25 December 2026.
- A deleted bookmark quote is not called pending: its bookmark says the quote is no longer in your annotations.
- A closed keyboard leaves the page whole: after adding or editing a quote, pages could stay cut off where the keyboard had been until the app was reopened.
- A phone on its side shows a book: with something playing, the player sits beside the tabs and a board's name shares a row with its search.
- The anthology search can be cleared: the clear button now shows once you type.
- The no-boards message names the right button: it says Manage boards, as the screen does.
- The add button clears Home's search box: on a small phone at large text, and on a phone held sideways, the box ends before it.
- Long words in names stay whole: in Details and duplicates and in People and characters, a row moves its picture above the words at large text.
- What the web says names each source's id: TMDB id, TheTVDB id and IGDB id.
- Grimmory's run summary groups its numbers: 1,204 books made.
- Speech models ends above the gesture bar: its last line is no longer under it.
- Games and studios stay in Statistics: Breakdown lists each on its own, as newer servers no longer count them among films and directors.
- A failed book download names the right server: it asks for the same version as the greyed rows in Settings.
- Downloads says names whole: a title and its author are no longer cut short.
- A cover's source is whole at large text: the name under each picture in Find a cover takes a second line.
- The app log is easier to read: each day is written once, with the time on each line. Copy and Share keep the full date.
- The server log's error is in your language: when the server cannot give its log, Bengali says so in Bengali.
- A change the server would not take is told: Home says which change made offline was refused and why, until you press Done.
- Long titles in Continue listening are whole: they are no longer cut in the middle of a word.
- A work the web could not be asked about says why: What the web says lists it under the changes, with the reason.
- Apply no longer covers what the web says: it has its own place at the foot of the screen.
- Which one is it? shows choices: each result is a card, with a mark where there is no cover.
- Long account names are easy to read: on an Audiobookshelf or Grimmory page the account and server break at punctuation.
- A connected server's page is in groups: one card each, ending above the bottom bar, and the note says it is about disconnecting.
- Counts on a server's page are easier to read: 1,204, and Grimmory says how many are missing only once.
- Failed and Ready look different on Speech models: red and green.
- The add button is off the quote cards: on a board that lists quotes it is at the top, beside the next-board arrow.
- A filter off the edge is hinted at: the row of filters on Quotes fades further into the last one in sight.
- A quote card's occasion has two lines: at normal text size it was cut to one.
- Names line up down the quote cards: a speaker's face is as wide as a cover and the note mark.
- The anthology search says its whole hint on a small phone.
- Tag styles are in your language: the choices under a tag's colour and style are no longer English in Bengali.
- A board with quotes can add another: Add a quote is at its top, and a name too long for the bar is printed whole under it.
- Tags offers no Sort until there is a tag: there was nothing to put in order.
- The tag you filter by comes first: on Library and Quotes each card starts its tags with it, as the tag's own page does.
- A pending quote's form says Speaker: it called the box Character, unlike every other quote's form.
- Right-to-left bars are on the right: the colour bar of a pending quote and in Where this is starts where the words do.
- Quote and work form errors stand out: they carry the same warning mark as on other screens.
- Save is within reach on a tag's colour sheet: at large text the sheet scrolls and Save stays at its foot.
- Pending import's selection bar reads at large text: Discard and Approve go under the count instead of squeezing it.
- Share options keep their words whole: at large text each label stands above its choice.
- Where this is shows the page at large text: the chapter and page stand under the top bar, whole.
- Errors in two more places carry the warning mark: a pending quote's form and Where this is.
- A person's page names its own button: the line under the quotes says Show 7 quotes, as the button does.
- The lines under a person's quotes line up: they start where the rest of the page does.
- One edited quote is spoken of as one: Accept all says "1 you edited yourself is left alone".
- The Downloads tab's total counts book files: it now agrees with the total on the Downloads screen.
- A failed audiobook download says why: the book's page gives the reason above Try the download again.
- One book is "1 book": a series or a library with a single book no longer reads "1 books".
- No connection is not a missing word: when Wiktionary cannot be reached, the dictionary sheet says so.
- Wikipedia and Fandom tabs need a server: they no longer show with none, or with one too old for the lookup.
- A downloaded dictionary is used at once: a word open in the dictionary sheet is looked up again.
- From a photo ignores a second press: while a photo is read, it no longer brings back the last photo's colours.
- Two Bengali headings are right: Preferences no longer says "reading in progress", nor Statistics "no grouping" for books.
- The shared picture's foot is whole: the Tippani mark and the letters that hang below the line are no longer cut off.
- A bookmark with no audio says only why: it no longer also says it is recording a clip.
- Words corrected just before sending reach Audiobookshelf: the older words were sent as the bookmark's title.
- An added bookmark says it is in your annotations: its screen no longer says Pending import.
- An added bookmark drops Choose words: there is nothing left to choose.
- A bookmark is added once: if the app stopped while adding it, it no longer offers to add the same quote again.
- Bengali forms explain a refusal in Bengali: a board name already taken, or a work or quote that is gone, was said in English.
- Server updates reads the publishing date out: it showed it as 2026-12-20.
- Decades before the common era read as such: grouped by decade they were headed -370s, and the first years each side shared a heading.
- Messages stay off the foot of four pages: the quiz, the picture adjuster, the image viewer and the full player move up for them.
- Bookmark added shows over the player's sheet: it was drawn behind it.
- One author is "1 author": Statistics' Breakdown no longer says "1 authors".
- A screen reader says who a search found: a director or a studio is no longer announced as Author.
- The app log's divider is in your language: the line between earlier runs and this one.
- A server log refused without a reason shows its status number: it showed the app's own name for the failure.
- Finished reads fit their sheet: where the dates, how it ended and the bin need more than one line, they take a second.
- A setting that could not be saved is told: Home lists a setting changed offline that the server refused or that changed elsewhere.
- A refused anthology change is told: Home names it and why, with a message, and keeps it until you press Done.
- A long title is whole in Continue listening's menu: the sheet no longer cuts it after two lines.
- Where this is keeps the page number: a chapter too long for the top bar stands under it, whole.
- Accept all counts the same way in Bengali: it uses টা, as the lines beside it do.
- A pending quote's missing words are pointed out: pressing Save brings the reason into view.
- People and characters names its groups in the plural: Translators, Editors, Studios and Publishers.
- The picture adjuster keeps its answers in reach: on a small phone at large text, Use this and Use as is stay at the foot.
- A one-book series merge says "1 book": the message after merging no longer reads "1 books".
- A bookmark's line is heard whole: playing one line could lose its first or last sound, and its words could miss a short first word such as "not". Words already written down are not made again.

## [0.27.4] - 2026-12-25

### Fixed

- Colour circles fit their chips at large text: in the quote form they no longer stick out above and below the chip.
- Small phones show a book: on a short screen the shelf's filters and buttons are one sliding row, and the add button clears them.
- Large text on a small phone leaves room for the list: the header and mini player text stop growing early, and the box says Search.
- Large text keeps names whole: titles and makers on a shelf wrap instead of ending in "…", with the words under the cover where needed.
- Large text keeps words unbroken: the rating choice and other joined buttons no longer split a word, nor does Dictionary on a narrow phone.
- Search boxes show their whole hint at large text: it wraps onto more lines.
- Messages stand above the mini player: play and the jumps stay in reach, and the last row and the add button clear them.
- A message with Undo goes by itself: after ten seconds, or with a screen reader on, only when you answer or swipe it.
- Synced bookmarks can be added: once its words are written, a bookmark on Audiobookshelf offers Add to annotations.
- A bookmark with no words opens: type them from Bookmarks or a work's page, even while it records or with no clip.
- Cleared bookmark words can be made again: the phone hears the clip once more, also for bookmarks left empty before.
- Words you type on a bookmark stay: the phone no longer writes over them when it finishes hearing the clip.
- The shared picture keeps its own text size: your text size and bold text no longer change the preview or the file.
- Bengali speaks Bengali in more places: roles, kinds of work, job counts, decades and months are no longer English.
- One Bengali word for a quote: উদ্ধৃতি, with উক্তি kept for quotes on their own, on their tab and boards.
- What the web says ticks empty fields in Bengali too: in Bengali they started unticked.
- The tour rings what it names: each stop shows its own page, Downloads has one, and Take the tour works from Settings.
- The tour's buttons stay put: Skip on the left, Back and Next on the right, with the stop's number beside its title.
- Find a cover online has room: the fields stand apart, Search is a button, and "No cover found" comes with a picture.
- A search with no match can be tried again: Find it online keeps the title and author for you to change.
- A button that cannot be pressed looks it: "Nothing ticked" is greyed and lies flat.
- Jobs are easier to scan: even spacing, a colour for each state, one Stop glyph, and Stop every job only on Now.
- Server backup is in plain words: "encrypted", one date form, "Restore" throughout, and buttons of one width.
- KOReader setup is numbered steps: each part is on its own card, and what the server has not heard says "Not yet".
- The server log is easier to read: local times under each day, warnings in a band, and the app's search and share.
- Folder and source actions are words: Remove, Test and Test all. Rebuild search is now on Server administration.
- Phone backups show date and size: not the file name, and the page says what a backup keeps and what it does not.
- What's new is tidier: a card for each version, an arrow that turns, dates in words and bullets that wrap neatly.
- The app log is called App log: one margin, and "Clear the log" stands at the foot, away from Share.
- Tags' search is in the bar: it stands where People and Details have theirs, and every search pill has an edge you can see in the dark.
- Source files lead with a name: a file for a work that is not on this phone is headed by its file name, and no longer counts "0 quotes".
- Emptying the Bin is said in words: the bar reads "Empty bin", and deleting one thing for good is in the row's menu, away from Restore.
- Statistics read properly: nothing draws no bar, years BCE are said so, figures and months are written out, and colours carry your names.
- Statistics use their room: the timeline stands across its card, and highlights that stand in pairs are one height.
- Tabs show their whole name: on Source files, People and Details they share the width by need.
- A number stays with its noun: "12 works" no longer splits across two lines, and one person is an "Author", not "Authors".
- Details rows are centred: the cover and the web button stand in the middle, and the filters read "No author" and "No cast".
- Finding source files is plainer: a filled folder box, "To check", "Reject all", figures with commas and even margins.
- A screen that cannot load says why: what failed, the reason, Try again, and the server's own words behind Details.
- Paired devices starts with this phone: "Unpair every device" is at the end and says this phone goes too.
- An unpaired phone says so: Home and Settings offer to pair, and what only the server can show is greyed.
- A phone the server unpaired is told plainly: the Server card says so and has Pair this phone on it.
- An old server is told one version: every greyed row names the same release to update to, and is easier to read.
- Offline is easier to see: "Offline. Showing what is saved on this phone.", with Try again, on popups too.
- Pairing is clearer: Pair waits for a code, the field shows what a code looks like, and no character count.

## [0.27.3] - 2026-12-24

### Fixed

- Settings has a title bar: the hub wears the bar the other pages have, so its cards no longer run under the status bar.
- Settings rows are even: every row on a settings card has the same room above and below, whether it runs to one line or three.
- Settings rows are short: each has one brief line, a waiting count is shown once, and "Admins only" is no longer repeated.
- The server address fits: the box is just "Port", a long host wraps instead of being cut off, and "Advanced" shows it opens.
- Read aloud speaks the player's language: speed reads 1x, a voice list that failed has Try again, and a greyed Try this voice says why.
- App colours are cards: each choice shows whether it is the one in use, and "Material You" is now "Your wallpaper".
- Materials are easier to read: larger previews with edges, the dials explained above them, and their values kept off the card's edge.
- Server administration is one list, not six separate cards.
- About and updates rows match: each has a line under it and a chevron, and the licence notes are on the licences page.
- The widget key row fits small phones: at large text its words are no longer squeezed to one word a line.
- Speech check shows its cards in the dark: they are raised as settings cards are, and a route with no model to try has no Test button.
- The bookmark tuner fits small phones: with little height, large text or the keyboard up, the whole page scrolls, so no words are squeezed out.
- Chosen sentences are one panel: in the bookmark tuner they no longer notch into each other, and the list fades where it goes on.
- A bookmark with no words says so: it offers "Type them yourself", and Add to annotations waits until there are words.
- The "Filed under" card is always full width: it no longer shrinks when the portion stays in one chapter.
- Editing in place looks right: a detail being changed has one line under it, not a box, and its words stay at the end of their row.
- Forms name the language: "Bengali" where the work and quote forms showed "bn", and a name you pick or type is kept as its code.
- Save waits for something to save: on the quote form it stays off until a new quote has words, and until a changed one differs.
- The kind of a work is one switch: on small phones and with large text it closes up, or scrolls, instead of breaking into loose chips.
- Colours have a heading: the chips on the quote form are labelled "Colour".
- Long colour names are whole: in the quote form's chips their second line is no longer cut off on a small phone.
- The date says what to type: a standalone quote's date shows the shape it takes, then reads it back, as "November 1913".
- Long text shows there is more: the words, translation and note boxes fade where they scroll.
- Speaking a quote is clearer: the box is "The words", the correction hint and "Use this text" come once there are words, and an error looks like other errors.
- Dialogs end the same way: Year and Series name have Cancel and Save like the rest, a lone OK is a button, and every dialog is one width with a title larger than its words.
- One change is confirmed once: the author is typed in its own row, and the Year dialog's Save stores the year.
- No pencil where nothing can change: details kept on your server are shown without one, the card says why once, and the status sheet says why instead of showing greyed choices.
- Password boxes have room and an eye: the fields no longer touch, and each password or key can be shown.
- A colour name that is too long says so: the dialog reads "At most 15 letters" with Save off, shows the colour you are naming, and suggests its built-in name.
- The update dialog has a title: "There is no update to install." now sits under "Updates" like any other dialog.
- Character chips stand apart: on a work with several characters the rows of chips no longer run into each other.
- People and characters fold empty details: where several are empty they stand behind "Show empty fields", as on a work's page.
- The author's pencil stays put: on a quote by many authors it stands beside their chips instead of on a line of its own.
- A new character needs a name: Add stays off until there is one, and the form says so.
- Every password and key has an eye: the Pushover token and the Audiobookshelf and Grimmory passwords can be shown, as in dialogs.
- Shelf says to sync: on a paired phone, a book that is not on the server yet asks you to sync instead of to pair.
- An empty field being edited is bare: it no longer shows "not said" where you are about to type.
- An empty board has an Add a quote button: the quote is filed on that board, and Sort, Group and "0 quotes" are left off.
- Menus open under what you pressed: the bar and its buttons stay in sight, and the chosen line has a rounded tint.
- Colours are round swatches: a chosen one gets a ring and a tick and keeps its own colour.
- A board's Group button has the shelves' grouping picture: it no longer looks like a second menu button.
- An anthology without a poster no longer says its title twice: the tall block is gone, and a title too long for the bar is printed in full under it.
- A tag's page says what it is: the heading reads like "#Love · 1 quote", and that tag stands first on each quote.
- Tags show their style as a small mark: the words "sticker", "banner" and the rest are gone from the rows.
- Reading controls are part of the bar: the text size and the switches float with the title, and the quotes pass under them instead of being cut off at a flat edge.
- A long quote folds: it shows its first lines with "Show more", so Copy, Share and Read aloud stay in reach.
- "Speaker" is one name: the quote sheet and the quote form no longer also say "Character" or "Who said it", and an empty one reads "not said".
- The quote sheet is tidier: Author stands as far above its name as Speaker does, and the note is headed once.
- A quote's work shows its picture: the From row no longer draws a book for a film.
- Right-to-left quotes turn their colour bar: it stands on the side the words start, on the sheet, on cards and in anthologies.
- "Where this is" says what each line is: "Book" or "Film" and "Author" or "Director" label the title and name.
- Line height and length are sliders: they read in words such as Tight and Narrow, and the sample stays in view while you choose.
- Share looks like the rest of the app: its chips are the usual pills, and Share, Copy and Save float in a bar like the tabs.
- Quote colour is a switch: it shows whether it is on and says what it adds to the picture.
- Share's title has room: its second line no longer sits on the edge of the bar.
- A quote with no lines around it says what to do: which file to attach, with a button to Source files.
- A name is said once: on a person's or character's page the header fills in only after the large name has scrolled away.
- A name not in your library says so first: the button under it reads "Search your quotes for this name" instead of promising quotes.
- Page buttons are even: "Choose a portrait" and the rest have their words in the middle and in the accent colour.
- Reframe needs a picture: it is offered only where there is a portrait the phone can draw.
- Work titles keep their words whole: a tile widens for a long word, and the block on "All works" is no longer off to one side.
- Roles are capitalised: "Author · Actor", and beside About it reads "applies to every work".
- A screen's name stays whole at large text: "People and characters" takes two lines beside the add button on a small phone.
- Works with one name can be told apart: Duplicates and Series rows show each work's cover, year and kind.
- The answers on Import and checks cards line up: a gap under the words, one row with the way out first, and Duplicates and Series on the same card as the other tabs. "Merge into the chosen one" is now "Merge", under a line saying to choose the one to keep.
- One quote is "1 quote": Duplicates, Move to another work and the wrong-file warning no longer say "1 quotes".
- A film's wrong file is not called a book's: the warning names the film or show.
- Stray marks counts agree: a line says how many of the waiting marks are shown, and a mark with no automatic fix says so.
- Bookmarks are cards: the title, its mark and a menu share a line, Delete is in the menu, and "Choose words" is a button.
- Editing an imported quote is in plain words: it is titled "Edit imported quote", and Cancel and Save stay at the foot of the screen.
- Tall sheets stop below the status bar: their titles and handles are no longer under the clock.
- Pending import keeps its button off the quotes: "Approve all" is in a bar under the list, and the tick boxes and words are in one column.
- Waiting for Wi-Fi is no longer an error: it reads as a wait, with a cross to stop it and a link to the setting it names.
- A failed download offers what to do: "Try again", and on a full phone "Listening settings", which opens at the storage limit.
- Downloaded is said, delete is a button: on an audiobook's page how the download stands is plain text, with "Delete download" or "Stop the download" apart from it in red.
- An audiobook's page names the book: the title fades into the top bar once the big one has scrolled away.
- The browser's tabs are in the top bar: Continue, All books and Series sit under the library's name, as on Import and checks.
- Listening lists are cards: Downloads, Listening history and the browser share one row, both Downloads screens are headed "Downloads", and history writes "14 November 2023".
- Settings headings are spaced capitals: they look like Home's, and "Seek bar" shows what is chosen first, with the note about the other choice under it.
- Straighten and crop keeps clear of the screen's edges: a corner of the frame is no longer where a swipe goes back.
- The turn slider fills from the middle: at 0° nothing is filled, and a turn fills towards its side.
- Scan a page says what will happen: a line of help stands over the language, and both buttons are the width of the screen.
- A word not found says where else to look: it names the language searched and offers your other dictionaries, Wikipedia on a paired phone, and Dictionaries.
- A looked-up word is written once: large at the top and not again over its meaning, and a long one has the full width.
- A Bengali word is looked up as Bengali: from a quote with no language, a word in its own script is no longer taken for English.
- Saved words are headed by language: "English · 5" instead of "EN · 5", and words in another script are listed apart.

## [0.27.2] - 2026-12-23

### Fixed

- A work's page is a sheet like the others: it has the same rounded corners and handle, no hard line under its header, and a very long title scrolls in its place instead of pushing the page off the screen.
- Empty details are folded away: where several of a work's details are empty they stand behind "Show empty fields".
- Delete this work is last: it is at the end of the page, after the quotes, instead of between you and them.
- Quotes are counted once: the number is on "Read 37 quotes"; the tile and the list's heading no longer repeat it.
- A favourite is a heart everywhere: quotes wear the heart that works and the web wear, and the star is for ratings.
- Long details read one way: a long list of genres, or a long chapter and page, goes under its label as a long title does.
- Sort and group say what they are: "Sort: Position" and "Group: Chapter", two chips of one height that move to two lines when the text is large.
- A page number says it is one: a bare "999" under a book's quote reads "p. 999".
- The status chip is easier to read and press: it is as tall as the chips beside it with stronger words, and a status the app does not know is written as words.
- An empty library welcomes you: Home shows how to start, with Add a quote and Import a file, in place of zero counts and an empty quiz.
- Home's headings match: Continue listening is headed and spaced like On this day and Favourites.
- One banner for waiting imports: Import and checks shows the same card as Home, and the number on its tab is written 1,234, as in the card.
- Cards without tags stay quiet: a quote with no tags no longer says "No tags".
- Empty boards match: every one says "Add one with the button below.", and Anthologies no longer sits lower than Library and Catalogue.
- Sharing a quote counts as seeing it: a quote you share, copy or save from the Share screen is now noted on your server, as it is on the web, so "Wait longer for quotes you see" applies to it; with no server it is noted when the server answers again.
- Statistics reads well at large text and in Bengali: what stands beside a section's heading moves under it instead of squeezing the heading to a letter a line, Memory and Highlights tiles share the card two to a row and widen for a long word, the timeline bars no longer run off the bottom, and colour names, counts and years are never broken in two.
- Confirm each answer now works: with the switch off, which is how every account starts, tapping an answer in the quiz answers it, with no Submit to press; turn it on in Settings, Daily review, to choose first and then press Submit. Fill in the blank and flip cards work as before.
- Quiz answers are cards in dark themes too: every answer not yet marked has an edge of its own.
- Quiz answers come first: a long quote takes only the room the answers leave, so four short answers are on the screen at once, and where they cannot all fit the page fades at the edge to say there is more.
- Settings cards have one margin: rows, sliders, fields and buttons start on the same line in Daily review, Text and quotes, Account, Read aloud and Materials.
- Daily review says it plainly: shorter descriptions, "A new quote counts as" New to you or Already known, "Wait longer for quotes you see" reads Off when it does nothing, and Statistics says the average time between reviews.
- Era bars can be read: in Filters every era name is one size and never cut, the bars stand on one line, and where they do not fit the row scrolls sideways; the button that says how many to show grows with large text.
- More books, fewer rows: a shelf's sort, group, stack and covers buttons sit on the line with the count, each ready-made filter is one line as tall as the filter buttons under it, and they all start on the same edge as the books.
- Every letter is on the A–Z strip: where a short screen cannot print them all, dots stand for the rest and a finger still reaches them; the strip climbs as the page scrolls; # is at the top for numbers and at the bottom for other scripts; and a title is listed by its first letter, not by a quote mark or a bracket in front of it.
- A search that finds nothing says where it looked: it names your words and the shelf searched, and offers the quotes that match, the other shelf, or clearing the search.
- Cards count quotes as you would say it: "1 quote" and "12 quotes", not "Quotes 1".
- Chips wrap evenly: rows of chips are now as far apart as the chips in a row.
- Filter counts stay in their circles: at large text the number on Filters and File type no longer drops out below its disc.
- Checks says location like the web app: the button on a book's proposed place reads Use this location.
- Long top tags break where you would split them: on Statistics a long one-word tag now breaks at / . - _ @ and #.
- The mini player holds its buttons at large text: the jump and play buttons grow with their glyphs and never overlap, and move to a line of their own where the title would be squeezed.
- Share stays one word: the Share button on the share screen is never broken in two; Copy and Save show their glyphs alone, or move under it, when the words do not fit.
- A bookmark's times stay whole: while tuning a bookmark a time never wraps, and Starts and Ends are drawn alike, one under the other on a narrow screen with large text.
- Stars and badges keep their place at large text: a work's rating stars no longer overlap, and the tick on a tile's corner stays inside its badge; tapping the quotes tile says what the tick means.
- Home reads well at large text: Continue listening tiles widen so a title breaks between words, and the Pending import card gives its words the whole width with Review under them.
- The tick beside a cross stays round: on Frame a picture and on details edited in place it no longer stretches into a pill at large text.
- The add button is small and round: it shows its plus alone and sits at the edge of the page, so it no longer covers Home's words or Review on the waiting imports, with or without the mini player.
- Add is in the top bar on lists: Users, Library folders, Tags, Manage boards and Characters add from the top, and nothing floats over the rows' menus.
- Messages have a soft shadow all round: the grey edge under the message at the foot of the screen is gone.
- The player holds still when something goes wrong: the cover and title no longer touch, the error is written whole with Try again, and only a small phone at large text gives up cover to make room for it.
- The player works lying down at large text: nothing is drawn smaller than your text size, and what does not fit scrolls.
- The mini player looks like the app: it wears the tab bar's surface and type, and a list fades out above it instead of being cut off.
- Swipe the mini player away to close it: it has no close button, a paused book goes with a sideways swipe, and a book that is playing only shakes its head.
- The player lines up: the chapter and how the book is playing are in the middle, the times sit clear of the slider, the lower buttons stand under the ones above, the end reads 0:00, and at very large text nothing overlaps.
- The sleep timer wears the app's colours: under the moon it says how much is left, or End of chapter.
- Player settings have a title and plain names: Show whole-book progress, Show chapter progress and Show times at the playing speed; every player sheet's title starts at the same edge.

## [0.27.1] - 2026-12-21

### Changed

- Materials are under Look: Settings → Look holds the app's colours and its materials together, and how long deleted things are kept is chosen on the Bin itself.
- Settings pages look alike: Listening settings and Read aloud are drawn in cards with the same headings as every other settings page, a choice says its value under its name, and the name above a slider reads like every other setting.
- One kind of field on a new quote: Kind is chosen in the same field as From and Board, and the voice button on the form is called Speak a quote, as it is everywhere else.
- The player names the book: the book's title is under the cover and the chapter playing sits between its two times; a cross beside the menu closes the player, and the arrow says it shrinks to the mini player.
- Times read one way: a book's length, the jump buttons and the sleep timer write an amount of time as 45 s, 5 min or 2 h 5 min, never 0 h or 0 min.
- A year set on many is exact: Set one field → Year gives every selected work that year as a known one, so a guess (shown as c.) is not left on a year the reader just typed.
- Anthology wording follows the server: the Fill chooser offers A shelf state, and Put back the quote's own words.

### Fixed

- A very long quote's picture has an end: the share picture prints about the first 1,200 letters of the quote, its translation and its note, ends with "…" and says it continues beyond the picture; the text shared and copied is still the whole quote.
- Long tags, names and addresses break where you would split them: a one-word tag, a username or a server address that runs past the edge breaks after a dot, slash, hyphen or underscore, or before an @ or #, instead of in the middle of a word.
- Icons grow with large text: at 150% text every icon is half as big again, so buttons and rows keep their glyphs in step with their words.
- A guessed year survives the Markdown export: a year marked as a guess is written with its own line in the exported file and read back as a guess, by the app and by the server.
- Bookmarks say plainly where each one is: the lines under an audiobook bookmark say what the phone is doing with it, and one still being recorded can be deleted too.
- One name for Pending import: messages that said Pending imports now say Pending import, and a file in Pending import shows its count the way All files does.
- Audiobooks and voice is one card: Audiobookshelf settings is the first row of the card, with the address it is connected through, instead of a line and a wide button above it.
- The Account page's buttons match: Save is the one filled button, and the other presses are drawn the same way.
- Nothing offers what cannot work: Speech check greys out Test for a model this version does not have, and Read aloud greys out Try this voice when the phone has no voice to try.
- A very long quote's picture folds: the share screen shows the top of a very tall picture with Show more, and says that most apps shrink such a picture until it cannot be read.
- Large text fits: at 150% text a work's chips wrap inside its card, a page title with a line under it fits the top bar, an audiobook's labels are not broken in two, and the answers on a suggested series or a pair of duplicates wrap instead of running off the card.
- Dates before the common era read the same everywhere: a person's Born and Died rows say "375 BCE" as the top of their page does, and the works offered when you put a character on a work, and the duplicate works in Details and duplicates, print "375 BCE" and "c. 1558" as the work's own page does.
- Long names fit on a person's page at large text: the name at the top stops growing past 130%, so it no longer runs down the screen beside a huge picture.
- A quote shows whole names: a long author or character name on a quote's page wraps inside its chip instead of ending in "…".
- Chips sit their icon by their word: the gap between a chip's icon and its label is no longer wider than the chip's own edge.
- Statistics has no gaps: an odd number of totals no longer leaves a hole beside the last one, and the activity calendar has a Less to More key under it.
- A work with no quotes is tidier: no empty quote tile beside the shelf, and "No quotes saved" heads where the quotes go instead of reading as a note on Delete.
- A person's About card says what it means: "the same in every work" in place of "reaches every work".

## [0.27.0] - 2026-12-20

### Changed

- One top bar: the top of every page is a single floating bar instead of separate pills; on Boards it holds the board's name, the search and, on Quotes, the filters, and the page fades out under it as it does under the tabs.
- One search for every board: the search stays put while you swipe between boards and searches whichever board is showing, and Anthologies has it too, finding anthologies by name.
- Shows stack like books: a show's episodes are one card in the Catalogue that opens them all, a book read in parts counts parts instead of episodes, and a stack shows its quotes, its kind and an arrow like every other card.

### Fixed

- The app says when the server is gone: Home and the boards show a note at the top while the phone cannot reach the server or the server answers with errors, saying that what you see is what is on the phone; you can hide it, and a message says when the server is back.
- Settings no longer says Connected when it is not: the server card says what went wrong in red, with Try again, when the server cannot be reached or its reads fail.
- Settings says which server version you need: an older server's card names the version to update to, the server settings it cannot offer are greyed out with that version, and a phone that is not paired yet says so instead of Connected; if your server needs a newer app, the card says to update the app.
- A person who is not in your library says so plainly.
- Textured cards are smooth: the count tiles on Home no longer show lines across them and a smear at their sides.

## [0.26.3] - 2026-12-19

### Fixed

- The player says what went wrong: when a book will not play or its progress will not sync, the player says why under the title, with Try again, instead of a red ring.
- Start speaking shows its microphone: the button's icon is drawn again and its label is centred.
- What's new reads plainly: a change's notes no longer show stray asterisks, backticks or link brackets.
- Quiz answers stay in view: a long quote scrolls inside its card, and after you answer the right choice is green and a wrong one red.
- A sent bookmark stays put: a clip already sent for transcription can no longer be moved, and one whose words could not be made says why.
- Straighten and crop fits the screen: the photo and all four corners fit above the controls on any phone.
- The player at large text: titles, the speed and the jump numbers are no longer cut off, and the status bar stays readable over the black player.
- Downloads tidy: the total has its own line, a queued book says it is waiting, and failures show in red.
- Statistics no longer breaks on a long title, and Library folders no longer contradicts itself.
- A page that cannot load says so in plain words with Try again, and keeps the server's own words behind Details.
- The Server row shows trouble: it turns red with a warning mark when the server cannot be reached or refuses your library.
- Room at the end of every page: the last row scrolls clear of the add button and the tabs, and the page fades out under the floating tab bar.
- Bottom tabs at large text: every tab keeps its name, and the quiz card, Home tiles, A-Z strip and form fields fit.
- One left edge: author lines, buttons and titles line up with the text around them.
- Whole words: Share, a work's kind, and the era names are never broken in the middle of a word.
- Counting order: titles, series and tags with numbers sort 2 before 10.
- Long titles and long text: a work page opens on its full title, long titles, authors and tags wrap in forms, and long descriptions and notes fold with Show more.
- Empty fields say not said in one style, a work with no status shows Status as an outline, and a year of 0 counts as no year.
- Right-to-left quotes: an Arabic or Hebrew quote reads right to left on its page, in the reader, in anthologies, on cards, in lists, on share pictures and while you edit it, with its quotation marks and full stop at the right ends.
- Danger is red: deletes, unpairing and restores are a true red in the dark theme too, and waiting counts, downloads and hearts are no longer red.

### Changed

- The top bar floats: pages scroll under it, its buttons float on a shadow, and a soft shadow falls from the top of the screen, as in Lexodle.
- Add buttons cast a shadow: Add a book, Add a quote and the other floating buttons stand off the page in dark as well as light, and the bookmark clip's cards, statistics tiles and quiz pills are raised too.
- Add a work: Save waits for a title, a work added to a series says which series it joins, and a line from a book or film asks for its work.
- Dates read naturally: dates show as 18 December 2026, and impossible ones are left out; languages, parts of speech and colours are named instead of shown as codes.
- Numbers are easier to read: big counts have a comma every three digits, with the right singular or plural everywhere.
- Bengali throughout: Home's date and greeting, the error messages and the last English labels are in Bengali, with one Bengali word for each thing.
- Shelves say what they hold: the Library counts books and the Catalogue counts titles; the tour names Boards and its four pages; Speak a quote is one feature; and the import queue is Pending import.
- Settings tidied: rows that open a page show a chevron, each icon means one place, and rows are named for the page they open.
- Approve in front: Pending import shows an Approve all button when nothing is ticked, and the import tabs fade where there are more.
- Edit quote's delete is at the foot of the form, away from Save.
- Quote cards name their kind: a quote of its own is headed Proverb or Letter instead of Note, and a quote by several authors shows one chip each.
- The quote page keeps your typeface for its words, and anthology passages use it too.
- Tags and covers: a quote's tags spread across the card and fold after twelve, and a work with no cover wears the same letter on its page as on the shelf.
- [ADR-0119](ADR-0119-The-Top-Bar-Floats-Over-The-Page-As-Lexodles-Does-And-Every-Add-Button-Stands-On-The-Floating-Shadow.md): The top bar floats over the page as Lexodle's does, and every add button stands on the floating shadow

## [0.26.2] - 2026-12-18

### Fixed

- The words on a quote's page use your quote typeface: they were set in a font name the phone might not have, so the typeface you chose in Settings, and the Bengali and Devanagari faces, were ignored there.
- A line from a book or from a film has its own form: it asks who said it, the chapter and the page, and wants a work chosen before it saves; only a quote from anywhere is a standalone quote with an occasion, date and place.
- The middle label under a bookmark's portion slider tells the truth: it showed the time you pressed, so it read wrong against the handles; it now shows the time at the middle of the slider, and the blue mark still shows the press.

### Changed

- The plus and minus on a bookmark's portion keep stepping while held: a tap is one second, and holding goes on, quicker the longer it is held, like dragging the handle.
- Raised surfaces cast shadows: cards, chips and pills, the search bar, tiles, the tab bar, the mini-player, sheets, dialogs and menus all cast one shared drop shadow, a little deeper in the dark theme so it can still be seen.
- Rows that scroll sideways fade at the edge: every sideways row of pills, chips or filters (the Library's filter buttons among them) fades on the side where there is more to scroll to, and wears no fade when everything fits, as on the web.
- [ADR-0118](ADR-0118-Raised-Surfaces-Cast-One-Shadow-And-Sideways-Rows-Fade-Where-They-Have-More.md): Raised surfaces cast one shadow, and sideways rows fade where they have more

## [0.26.1] - 2026-12-17

### Changed

- Bookmarks are in Import and checks: your audiobook bookmarks are a tab right after Imports, with their count, where the clips you have not yet added are looked over with the imports. The Bookmarks row in Audiobooks and voice is still there and opens that tab.

## [0.26.0] - 2026-12-17

### Added

- Grimmory limits shown: where your Grimmory can only hold a nearest form of a detail (a BCE year, a description too long for it), the work's page puts a small info dot beside that detail, and pressing it says why. Tippani keeps the true value and a sync does not change it.
- [ADR-0117](ADR-0117-A-Work-Page-Marks-Where-Grimmory-Holds-Only-A-Nearest-Form-Of-A-Value.md): A work page marks where Grimmory holds only a nearest form of a value
- Circa years: a work's year has a Circa switch, in the Year editor and in the work form, and reads "c. 300 BCE" or "c. 1558" on the work's page and its row on a shelf. It syncs with the server's own circa flag, both ways, so a year set as a guess on the web stays a guess on the phone.
- [ADR-0115](ADR-0115-A-Works-Year-Can-Be-Circa-As-It-Is-On-The-Server.md): A work's year can be circa, as it is on the server
- Choose any speech model: the speech settings list every model your Tippani server offers, including the ones that measure when each word starts and work in other languages than English. A downloaded model shows Word times and Speakers when its files give them.
- Update a speech model: a model downloaded before the voice files were added says so and has an Update button that fetches only the missing files, so it can name who is speaking.

## [0.25.2] - 2026-12-17

### Fixed

- Descriptions: HTML and Markdown in a work's description (bold, line breaks, lists, links, `&#8211;` and other entities) are drawn as formatting instead of printed as marks, on the work page, the book's detail and the audiobook page. Scripts are never run, and only web and mail links are tappable. Editing still shows the text as stored.
- Bookmark sentences: a transcript no longer breaks a sentence at every breath. Sentences end where the narrator stops, and a sentence the clip cut into at its start or end is marked as cut.
- A work from before the common era reads "700 BCE" on its row and its page header, not "-700".
- Cover search: Find a cover online starts with the book's own ISBN, when it has one, instead of an empty field.
- Audiobook bookmark: the player's bookmark mark stays lit across the whole bookmarked passage, also while the bookmark is still pending (not yet clipped or imported), instead of flashing for one second.

### Added

- Listen plays from the book's page: Listen on a work's page starts or resumes the audiobook and shows the player, instead of opening the Audiobookshelf page first. The audiobook icon still opens that page, now the book's details. Continue, Browse and History open the work's page for a book that has one.
- Book page from the player: a book icon beside the player's menu closes the player and opens the work the audiobook belongs to, while it keeps playing. If that page is already the one under the player, the player only closes. Shown only for a book linked to a work.
- Bookmark clips on the book's page: clips not yet added show in the card with pending imports, with their time, chapter and first words, two at a time; pressing one opens the clip screen.
- Tune a bookmark quote: a quote made from a clip still on the phone has Tune in its menu to change its words and time, with Save changes.
- Pending imports on every work: a book, film or show with imports waiting for it shows how many, with a Review button.
- Words with their times: a bookmark's transcript now keeps every word with when it starts and ends, and says which of those times were measured and which worked out. Where the speech model can tell voices apart, each sentence says which voice speaks it (S1, S2), and you can give a voice a name.
- Screenshots: the README has a hero and three animated screenshots (Library, listening, a work's quotes), made by `test/screenshots_test.dart` and `tools/readme_media`.
- Keep everything: Settings > Servers and sync has a switch, on by default, that saves every cover at full size and every work's details at the next sync, so the shelf and work pages read with no server. Off keeps shelf-sized covers a few dozen at a time.

### Changed

- Bookmarks go straight to your annotations: the clip screen ends in Add to annotations, the quote appears on the book's page at once and syncs like any other, with its time in the audiobook, and no longer waits in Pending imports.
- Eras follow your library: every century is a group, a thin stretch joins its neighbour up to Ancient (before 500), Medieval (500–1499), Early modern (1500–1799) or Modern (from 1800), and a crowded century splits into decades. "To 1949" is gone; a group is named by its years, and the four eras show theirs in brackets.

### Fixed

- Install after a download: if the update was downloaded but not installed, Settings now offers Ready to install instead of Check for updates.

## [0.25.1] - 2026-12-16

### Fixed

- The player's bars show how far in you are: the whole-book bar looked empty at chapter 18 because the played stretch was drawn with no height. The chapter bar and the mini player's bar had the same fault.

### Added

- Android Auto buttons and seek bar are your choice: Settings > Audiobookshelf > Listening > Android Auto sets the left and right buttons (Jump back, Jump forward, Speed or Bookmark; choosing the other side's swaps them) and whether the seek bar follows the chapter or the whole book.
- Series order: Sort has a Series order, which puts each series in its numbered order. A series can be merged into another from its heading, and Set one field on a selection has Series and Series #.
- Years before 1000 and BCE: the year on a work is typed as digits with CE or BCE beside them, and shown as, say, 400 BCE.

### Changed

- Series # has its own field: a work's page shows the series name and its number separately, and changing one leaves the other.

## [0.25.0] - 2026-12-15

### Added

- Add to a series from its heading: with the Library grouped by Series, each series has a +. Search your library and press a book to put it in, or, when nothing matches, search online and add the book to the library and the series together. A series waits on the phone for a book the server does not have yet, and goes up when it syncs.
- Add to a series: search the Library, long-press a book, select more, and press Add to a series… to put them all in one series, numbered after the ones already there.

### Fixed

- Search takes the keyboard: tapping a search box no longer makes the screen blink and drop the cursor. The keyboard rising was rebuilding the whole page as a new one; the page now stays put and you can type at once.

### Changed

- Status and Shelf are two things: on a book, Reading, Paused, Abandoned and Finished are now under Status. Shelf lists your KOReader and Readest devices as chips, lit when the book is on that device's shelf, and a press adds or removes it.
- Choices look like buttons: the options on the Shelf sheet (Reading, Paused, Abandoned, Finished) and every other choice chip in the app now have an outline, where an unchosen one used to read as plain text.
- The Readest choice is where you look for it: the Settings row is now KOReader and Readest, and its first control is Open books in, KOReader or Readest. It was at the bottom of a screen named only for KOReader.

## [0.24.0] - 2026-12-14

### Added

- Readest keeps your place in step: Settings > Servers and sync > KOReader has a Readest block that makes the address, username and password to type into Readest's KOReader sync settings, so Readest and KOReader share where you are in a book. It needs a server that speaks kosync, which the next server release does.
- Open books in Readest: Settings > Servers and sync > KOReader has an Open books in choice, KOReader or Readest, which every Open in button follows. Highlights you export from Readest and put in your KOReader folder come in with Import from KOReader.

## [0.23.0] - 2026-12-14

### Added

- Look up a word in a quote: a quote's screen has a Look up button that lists its words; pressing one shows its meaning, with Wikipedia and the book's Fandom wiki beside it and a star to keep the word.

### Removed

- The app's own reader is gone: a book file now opens in KOReader (set up under Settings > Servers and sync > KOReader), or in whatever else your phone offers if KOReader is not installed. Gone with it are the reader's fonts, bookmarks on the page, speed reading, reading a book page aloud and the built-in KOSync account. Your quotes and highlights are untouched. Import from KOReader still brings highlights in, and no longer moves the place, which KOReader already syncs.

## [0.22.1] - 2026-12-13

### Changed

- The reading bar and the Reading sheet are rearranged: the bar shows the chapter and how far you are, with Contents, Search, Listen (in the middle), Notes and Reading, each with its whole name. The Reading sheet shows a preview of the page over three tabs, Look, Modes and Controls, and the tap zones are drawn as little phones so you can see what a tap does before you choose. Speed reading is now under Modes.

### Fixed

- Selecting text can be cancelled: a tap on the page puts a picked passage away on the page itself, so it no longer waits for the app to have heard of it, and a passage that cannot be kept or given a menu is dropped instead of being left half picked.

## [0.22.0] - 2026-12-12

### Added

- Set up a KOReader: Settings > Servers and sync > KOReader makes a pairing code, shows the server address and where to type them in KOReader (Tools > Tippani > Pair with Tippani), ticks the steps as your server hears them, and lists your KOReader devices with when each was last seen. It needs a Tippani server that has KOReader support.
- KOReader shelves: a book's page has a KOReader button that adds the book to one of your KOReader devices' shelves, or takes it off. A book with no ebook in your library folder says so; with no server the button is greyed.
- Open in KOReader: a book file on your phone has an Open in KOReader button, on its row in Downloads and on the book's page. If KOReader is not installed it says so and offers its page.
- KOReader folder: on the KOReader screen, choose the folder your KOReader's Tippani plugin writes to and press Import from KOReader. The place you stopped at moves to where KOReader has it when that is newer, and its highlights wait in Pending imports for you to approve; nothing is read until you press.

### Fixed

- The bottom bar floats: the page runs behind the rounded bar, so no flat band sits under it covering your content. Every tab's list still scrolls its last row clear of the bar.
- A saved edit shows at once: a detail you change on a work's page (publisher, pages, series, ISBN, genres, description) is redrawn from the phone the moment you press the tick, and the server is told in the background. If the server refuses, its words are shown and the old value comes back.
- Merge suggestions: a book that one source names with its series (such as "The Bonehunters: The Malazan Book of the Fallen 6" or "Deadhouse Gates (The Malazan Book of the Fallen, #2)") is now matched with the same book under its plain title.

## [0.21.3] - 2026-12-12

### Fixed

- Downloads book files: each book shows its author under the title, as the audiobooks do.

### Changed

- Reader read-along: the sentence being read is marked with a wavy red underline instead of a coloured block, so it cannot be mistaken for a highlight you saved.
- Bottom tabs: the card now has a deeper shadow and a fine edge line so it can be seen on a dark page, and the page fades out over its last few pixels above it instead of ending in a hard line.

## [0.21.2] - 2026-12-12

### Added

- KOReader sync: the reader's settings can connect a KOReader sync server (address, username and password, checked before they are kept). The book is matched by its file as KOReader does, a place further on from another reader is offered when the book opens, and turning a page sends yours. Only the percentage reaches KOReader itself.
- Reader paragraph mode: one paragraph is lit and the rest dimmed; a tap forward or back moves the light by a paragraph and turns the page when it runs off the end. A switch in the reading settings.
- Reader read-along: while the page is read aloud, the sentence being said is painted on the page, so the eye can follow the voice.
- Reader highlight on select: a switch that saves a selected passage at once in your first colour, with no bar to press.

## [0.21.1] - 2026-12-11

### Added

- Reader speed reading: a bolt in the bottom bar shows the page one word at a time in the middle of the screen, turning the page itself, at a pace (100 to 900 words a minute) you can change while it runs.
- Reader one-hand tap zone: the thumb's side turns forward, a narrow strip back and the middle brings the bars.
- Reader text weight: a slider in the reading settings sets body text from light to black, or leaves the book's own.

### Changed

- Bookmark clip screen: the controls stay at the top and the sentences scroll beneath, moving a handle (or its one-second buttons) scrolls the words to that time, each sentence can be heard from the clip and corrected in place, and the whole portion can be listened to before it is sent.
- Audiobook bookmark mark: lit for the whole of the bookmark (its portion, else its clip) in the player and the notification, and lit again each time those lines are heard, not only in the second it was pressed.
- Reader quotes: tapping a quote on the page opens it with handles at both ends to make it longer or shorter (Save keeps the new extent), and the pencil opens the app's own edit form. A tap on a quote never turns the page.
- Reader quotes: a quote saved elsewhere is marked to its last word in the book, not only its opening words.
- Reader tap zones: they can be switched off (a tap then only shows and hides the bars), and stay on, with a message, when nothing else could turn the page.
- Bottom tabs: Home, Boards, Downloads and Settings float above the screen as a rounded card with a shadow instead of a strip along the edge.

### Fixed

- Audiobook bookmarks: Import and checks now links to the Bookmarks screen, and the Bookmarks screen links back to Import and checks; Settings uses the same Bookmarks row.
- Series suggestions: the tab no longer spins forever when the library cannot be read, and the matching reads each author's titles once instead of once per candidate name.
- Work page: when imported quotes are waiting for approval, the same card Home shows sits right above the work's quotes, with a Review button; with none waiting it is absent.
- Reader notes: the Notes list draws each quote with the same card as a work's page, minus the book's header, so edit, tag, share, favourite and delete are the app's own menu; pressing a quote still opens the book at it.
- Downloads: a book file on the phone shows the book's cover, as the audiobooks do, instead of a plain glyph.

## [0.21.0] - 2026-12-11

### Added

- Wikipedia and Fandom lookups: the Define sheet has Dictionary, Wikipedia and Fandom tabs, so a character, place or ship you select is
  explained from Wikipedia and from the book's own Fandom wiki (needs a server with the lookup).
- Reading ruler: a switch in the reading settings dims the page around three lines; drag the handle on the right edge to follow your reading.
- Go to page: a book with printed page numbers has a Go to page field in Contents, and says so when the book has no such page.
- Saved looks: the reader's settings start with your own named looks (theme, size, font, spacing); save the current one, apply it in
  one press, delete it.
- Bookmarks: the bookmark at the top of the reader marks the page, the Contents sheet lists them beside the chapters (rename or remove
  one there), and they are kept on the server for every phone and the web.
- Reading place across devices: opening a book where another phone or the web is further on offers "Continue from Tablet at 70%?"; a page you
  turn is kept on the server for the next device.
- Dictionary: select a word in a book and press Define for its meaning, pronunciation, examples and origin in the book's language, and tap any
  word in a meaning to follow it. Other languages are looked up on Wiktionary while you are online, or downloaded once (Settings > Dictionaries)
  to work offline. A star keeps a word, with its meaning, in Settings > Saved words, where you add a note of your own.
- Fonts: Libron, Atkinson Hyperlegible and Literata come with the app, and any font you add (Settings > Fonts, or on the web) is on the
  server and every phone. The reader's font list prints each name in its own typeface and names the book's own font ("Book's own · Garamond").
- Reader tap zones, bold reading and keep screen on: the reading settings choose where a tap turns the page (the sides, the sides
  reversed, or top and bottom), a heavier weight for body text, and whether the screen stays on while you read.
- Reader read aloud, translate and keep awake: Read aloud in the bottom bar speaks the page with the phone's own voice, turns the page
  and carries on until you press it again or the book ends; a selection has Read and Translate beside Note and Copy (Translate opens
  the phone's own translation app with the passage). The screen stays on while a book is open. Nothing leaves the phone except the text
  you hand to the app you pick.
- Reader notes: a Notes list in the reader shows every quote of the book, whatever it was saved from, filtered by colour. Quotes saved
  elsewhere are found in the book by their words, drawn on the page, and open the book at them.

### Changed

- Reader bottom bar: it floats above the page as a rounded card with a shadow instead of a strip along the screen edge.
- Reader: holding a word now selects it with the app's own bar (every colour category, Note, Copy, Share, Search) and draggable handles,
  instead of the phone's Translate / Copy / Select all menu. The reading settings and bars were redrawn.

### Fixed

- Downloads in the background: an update, a book file or a speech model keeps downloading with the screen off or another app in front
  (the phone shows a Downloads notification while it does). A lost connection is waited out and the download resumes where it stopped;
  it fails only after ten minutes with nothing received.
- Downloads tab: the book files on the phone are listed in the Downloads tab, with their size, to open or delete, and a phone holding only
  book files is no longer shown as empty. They had been listed on the Downloads screen only.
- Settings: the Server row's icon is centred beside its three lines of text instead of sitting level with the title.

## [0.20.1] - 2026-12-11

### Fixed

- Audiobook tile: pressing it asks the server again whether Audiobookshelf is connected before sending you to the sync settings, so a
  stale "not connected" answer no longer hides the player when settings says Connected.
- Book downloads say what happened: pressing EPUB, PDF and the other file tiles now shows a message when the file is saved, and when it
  is not, why (and a Try again button). A failed tile wears a warning mark instead of looking untouched. The Downloads screen lists
  the book files on the phone beside the audiobooks, with their size, so you can open or delete one.

## [0.20.0] - 2026-12-11

### Added

- Book files download: a book held in Grimmory shows a tile for each file type it has (EPUB, PDF, MOBI and so on) on its page. Press a
  tile to download the file straight from Grimmory, and press it again to open it with the reader app you pick. Needs the
  server's matching update.
- What the sites say: a book's page shows its Goodreads, Hardcover and other public ratings under your own stars, and the Rating
  filter has a Sites choice that reads them. They are never taken for your rating.
- An alphabet rail: the Library and the Catalogue have a strip of letters down the edge when the list is in order of title or
  author. Drag along it or tap a letter to jump there; names in other scripts and digits share one # stop.

- A reader of its own: a downloaded EPUB, MOBI, AZW3, FB2, CBZ or PDF opens inside the app. Turn pages by tapping the edges, jump by
  contents or search, and set the theme, text size, spacing, margins and font. Select a passage and press a colour to keep it as a
  quote of the book; it is drawn again whenever you open the book. Reading position is remembered for each book.

- Filters in a dropdown: File type, Status, Era and Rating each open a small menu under their button with only that filter, a Clear
  button and how many works it gives. The Filters button opens the full sheet, now with the count in large type, a chip for each
  choice and two buttons at the foot.
- More ways to group: Era and Series join Author, Decade, Status, Genre and Language, and a book with two authors is under each, split with the separators you chose in Settings.
- Series suggestions: Checks has a Series tab that finds books by one author whose titles open with the same name, and offers them as a
  series. Accept numbers them in order on the server and on the phone; nothing changes before that, and you can leave a book out,
  rename the series, or say it is not one.

### Changed

- The "Well rated, unread" chip is built on the sites' rating (4.0 and up, not started), so it finds books nobody has rated yet
  that others rate well. The "Ancient and medieval" chip is gone from the row; the Era filter still does it.

### Fixed

- A book's series now comes with every sync: a series (and its place in it, like "Arsène Lupin #4") used to appear on a
  book only after you opened its page, so a collection showed one or two books as a series and the rest as single books. The
  library now stacks the whole series without opening each book. The first sync after this update reads the whole library
  once to catch up. Needs the server's matching fix to fill the series quickly.
### Changed

- The jump buttons show the jump in seconds: the rewind and forward buttons in the notification, Android Auto and the
  widget are now a ring with the number inside, and the number follows the rewind and forward seconds you set (5, 10,
  15, 30, 60, 120 or 300, each button on its own). They replace the arc without a number, which still looked odd.
### Fixed

- Android Auto opens Downloads at once: it used to check whether your Tippani server could be reached before it listed the books
  already on the phone, and waited for that check to give up. Downloads, the resume row and a library's folders now come
  straight from the phone. Any other folder gets about two and a half seconds; if the server is slower, the car shows what the phone
  already knows (or "Loading…") and fills the list by itself when the server answers. A folder you opened before opens instantly and is
  refreshed behind. A phone with no signal makes no request at all. Browse calls to Audiobookshelf stop waiting after a few seconds.

## [0.19.2] - 2026-12-10

### Added

- **A way to close the mini player.** A small × across the top corner of the player closes it: your place is saved, the
  session ends, and the player, the lock screen controls and Android Auto's player all go. Playing a book again brings
  it back, and the book is not brought back by itself when the app opens or Android Auto connects. The "Close the
  player" item in the player's own settings now does the same; before, it only paused the book.

### Fixed

- **Every screen now ends above the mini player.** The page ends where the player starts, so a list scrolls to its last
  row clear above it and a floating button sits above it. Some lists kept their last rows under the player, because the
  page often never learned that the player had appeared.
### Changed

- **The server screens say less.** Grimmory, Audiobookshelf, the Tippani connect and pairing screens, the speech models and
  the address form lost their intro paragraphs, the help under fields and the explanations of what a button does, and what
  is left is a few words each (1,255 words on those screens became 623). Error messages that say what to do stay, and the
  server's own words are shown as it gives them.
- **Grimmory has no scale to choose.** It counts its rating out of 10, so the Not set / 5 stars / 10 points chooser, its
  heading and its two explanations are gone. The switch for sending ratings and reading state stays.

## [0.19.1] - 2026-12-10

### Fixed

- The database address no longer needs to be only a host name: Grimmory's database setup used whatever was in the
  address field as a host name, so a whole address such as `http://192.168.0.75` was looked up as a host and the setup
  said "that host name was not found". It now sends only the host (`192.168.0.75`), whether the address was guessed
  from your Grimmory's address or typed or pasted in full.
- Android Auto's small player now has rewind and bookmark: it showed rewind and forward, because Media3 gives Android Auto only the session's own button set and the car's layout had been set for the car's controller, which never reached it. The session now carries the car's layout, and the phone's notification is built from the phone layout separately. The forward jump and the speed are in Android Auto's overflow. Not tried on a head unit.
- The playing book's poster now shows on Android Auto's small player: the picture is served from a small content provider in the app, at most 512 pixels on its long side, because the small player could not open the file path or the web address it was given. Not tried on a head unit.
- The speed button's icon ("1x", "2x" and so on) is as big as the other buttons: each is scaled to fill its own box, where one size set by the widest label had left "1x" about 8 units wide in a 24-unit icon.
- The jump back and jump forward icons curl less: a 250-degree arc with a small arrowhead, in place of an arc that ran nearly all the way round and ended in a square corner.

### Changed

- Servers and sync are one group in Settings: Audiobookshelf, Grimmory and the speech models now sit with what keeps
  this phone and the server alike (sync, conflicts, paired phones), in the group that was called Sync and devices.
  Audiobooks and voice keeps only listening and reading aloud, so Grimmory is no longer under it.

## [0.19.0] - 2026-12-10

### Added

- Faster reading from Grimmory: Settings > Server > Grimmory has a new section, "Faster reading (optional)". Tippani can read your Grimmory's database directly, which is quicker and finds more, by making a database login of its own that can only read. It asks what any arr app asks for a database: the address (it starts as your Grimmory's address), the port (3306), the database name (grimmory), and a database administrator name and password, which Tippani uses once to make that login and never keeps. If the setup does not work, the screen says so in the server's words, Grimmory's own interface keeps being used, and you can try again whenever you want. Turn off can also remove the login from the database. Needs server 3.16.1 or later.
- Connect Grimmory from the app: Settings > Server > Grimmory sets up your Grimmory on your Tippani server, the same way Audiobookshelf is set up: the address, your name and password once (the password is not kept), the libraries to bring in, Sync now, and Disconnect, which keeps every book, quote and rating. Under the libraries are two settings for ratings: how many stars Grimmory counts to (Grimmory counts to 10, and your half stars map one to one onto it), and a switch that lets the server send your ratings and reading state to Grimmory, off until you turn it on. The server's own words say what each does, and why a sync stopped or sending was switched off. It needs a server that has the Grimmory sync; with an older one the row says so.
- Rate the audiobook apart from the book: A work with an audiobook has a second row of stars on its page. Where you have not rated a book or an audiobook, the page and the list show the rating Grimmory (for the book) or Audiobookshelf (for the audiobook) holds, as hollow grey stars with their source in words, until you rate it; yours are solid gold. Press and hold a rating in the list to see whose it is. A rating you set goes to the server, which keeps it and passes it on, and waits for the server when there is none. The rating filter has Any, Book and Audio, so "Audio, 4.0 and up" finds audiobooks you rate well. It needs a server that holds ratings; with an older one, ratings stay on the phone as before.
- Real file types in the Library: The File type filter lists the types of file your books come in (EPUB, PDF, CBX, MOBI and the rest) with how many of each, and the line under each title names them in place of "Book file". A book with no file at all gets a dashed "Notes only" chip. It needs a server that names the files (the Grimmory sync); with an older one the filter and chips read as before.
- Find books by what they are: The Library and the Catalogue have filters for the kind of file (audio, a book file, or notes only), where you are with it, when it was made (seven eras from ancient to 2000 on, and no year) and your rating, and the Catalogue also filters by film, show or game. A row of ready-made views at the top (Reading now, Audiobooks, Notes only, Well rated and unread, Ancient and medieval; Watching now, Not started yet and Highly rated in the Catalogue) sets them in one press. Filters open in one sheet that shows how many works each choice would give and how many you will see, the choices show as chips with a Clear all, and each screen remembers what you chose. The old row of state chips is now the state filter, and what you had chosen carries over.

### Changed

- Where you are with a work is a bar under its cover: The cover wall no longer draws a label over the picture. A bar under each cover (and in the list) is blue and filled as far as you have got while you are reading, solid green when finished, amber when paused and red when abandoned, and a plain line when not started.
- Connection forms ask the way the arr apps do: Where you connect Tippani, Audiobookshelf and Grimmory, you now fill in a host, a port that you can leave empty, and a switch for HTTPS, instead of one long address. Behind a proxy such as Caddy you type only the host. You can still paste a whole address into Host, such as `https://abs.example.net` or `http://192.168.0.75:3015`, and the port and the switch fill in for you; the form says so. The address the app sends is the same as before, so nothing changes on the server. Pairing still uses the one-time code from Tippani's web Settings.

## [0.18.4] - 2026-12-08

### Changed

- A sync brings only what changed: With a server that offers it, the app asks for what changed since its last sync instead of reading the whole library each time, so a sync with one edit on the web moves a few hundred bytes instead of megabytes. The first sync reads the library once, a page at a time; a server that was restored or has not been asked for a long time is read once more from the start, and nothing you have not synced is lost on the way. An older server is synced as before. A highlight's place in the audiobook set on the phone goes up with the next sync even when nothing else about it changed.
- Covers on the shelf come small: With a server that can make them, each tile downloads a copy of its cover at the size it is drawn (120 or 240 pixels wide) instead of the full picture, and asks for a bigger one if the tile grows. Portraits, character pictures, board and anthology pictures and your avatar come small the same way. The work page, the full-screen view and the portrait framing still use the original picture. The small copies are left out of the phone's backup.

### Fixed

- A library of ten thousand books scrolls smoothly: The list and the wall of covers draw only what is on the screen, and picking a book, folding a group or loading its forms no longer sorts the whole shelf again.
- Covers are lighter and come at once: Each cover is decoded at the size of its tile instead of the size the server keeps it, a cover already on the phone shows in the first frame instead of its letter first, only a few are downloaded at a time (the ones you stopped on first, and none for tiles you scrolled past), and a square cover's blurred bands are drawn once instead of on every frame.
- A cover that failed to download comes back by itself: A tile left on the screen tries again after two minutes instead of keeping its letter until the screen is reopened.
- Textured cards scroll more smoothly: Quote cards of nearly the same height share one drawn texture instead of each making its own, and a row of tags or a popup page that fits draws no fade at its edges.
- Every quote is shown and counted, however many you have: The Quotes board, a search, a filtered list and a board no longer stop at the newest 200, 500 or 1000; they load more as you scroll, Select all takes every one, and a work's page counts all of its quotes, chapters and favourites.
- An older quote added to an anthology shows its words: A quote added with no server connected is found however many newer quotes there are, not only when it is among the newest 200.
- A big library opens and searches faster: Home counts its tiles, favourites and this day in earlier years without reading every quote, tabs and boards are built only when you open them, all screens share one list of works, and the search box waits until you stop typing before it searches.
- A misspelt search is corrected quickly: The words the library uses are kept in an index, so "Did you mean" over fifty thousand quotes takes a moment instead of several seconds.
- Syncing and fetching a lot at once no longer stalls the screens: Many changes written together are saved in one go and the screens reload once, and the library's database writes through a log, which keeps reading and writing from waiting on each other.
- A first sync of a big library no longer freezes the app: The server's lists are read in the background, works and quotes are saved a few hundred at a time with a pause between for the screens to draw, and the library is read once a sync instead of three times.
- Works and quotes you added offline find the server's copies quickly: Matching a thousand of them against ten thousand on the server takes under a second instead of about a minute with the app frozen, and finds the same matches.
- A sync that brought changes down no longer runs a second time: What a sync writes itself is no longer taken for your edits, and the server's list of works is read once a sync, not twice.
- Mirroring a big Audiobookshelf library is quick and quiet: Its books are added a page at a time, and their covers and details are fetched in one pass, with the screens reloading once a page instead of once a book.
- A work with thousands of quotes opens and responds quickly: Its page draws only the quotes on the screen, and selecting one no longer puts them all in order again.

## [0.18.3] - 2026-12-07

### Added

- A Downloads tab: Everything downloaded to this phone sits in one list under the bottom bar, grouped by where it came from: your Audiobookshelf books, with the total, then the speech model for reading aloud. Open a book, stop one that is coming, or delete one, from there.

### Changed

- Settings and Server are one screen: The connection to your server comes first, then a few groups (Library, Sync and devices, Preferences, Audiobooks and voice, Look, Administration, About and updates) instead of one long list. The Server tab and the separate Audiobookshelf tab are gone; Audiobookshelf is under Audiobooks and voice, and the broken-link mark now sits on the Settings tab.
- The work popup's top bar is the cover and the title: They are no longer repeated in the page below, and the bar squeezes to a small cover, the title, and the author and year beneath it as you scroll.
- Editing a book that is linked to Audiobookshelf updates it there too: Changed fields only, and a cover you set. If Audiobookshelf cannot be reached, the edit still saves here and the reason is written to the log.

### Fixed

- The share screen packs a short quote: The picture, its size and the options sit together at the top instead of leaving empty screen between them.
- The full-screen cover is the real picture: A square audiobook cover is no longer drawn filled out to portrait there.
- The framing editor shows transparency: A picture with a clear background sits on a chequered ground, so a black logo on transparent is visible, and the tick and cross are the same pair as everywhere else, the tick lighting when the framing has changed.

## [0.18.2] - 2026-12-06

### Added

- Pictures open full screen: Pressing a cover, poster or portrait shows it over a checkerboard in the theme's colours, so a transparent logo is visible. Change, and Reframe for a person or character, are on it.

### Changed

- The work popup keeps each tool where it acts: Fetch metadata is beside Details, Choose a cover is on the cover, Find it online is under Links, and adding or fetching cast is behind the Cast pencil, where cast chips can also be edited or removed.
- Work links come from its ids: The pages its TMDB, IMDb, TheTVDB, Open Library, Google Books and Fandom ids address show as chips beside the links you pasted.
- The creator and the year are editable: The Author, Director or Studio has a pencil, and the year is chosen from a date picker.
- Long quotes fit more: The quote text is a little smaller and lighter, and the colour bar covers its full height.

### Fixed

- Icons are readable in the dark theme: Header and tile icons no longer draw black on dark.
- A date says Circa: The circa option on a quote's date reads "Circa".
- Character and Author pencils sit right after their chips.

## [0.18.1] - 2026-12-06

### Fixed

- The quote popup matches its design: The header is tinted, cards and captions share one left edge, Character and Author are chips under their captions, Copy, Share and Read aloud are three equal tiles with More for the rest, the note and the "Show where it comes from" door are cards, the work has a From card, and values sit at the right of their rows.
- The work popup matches its design: The page has a cover, stars and a status pill at the top, a Read N quotes button beside Add a quote, About, Details, Characters and Links as their own sections, and Fetch metadata, Choose a cover, Share and Delete this work as buttons on the page. The menu is gone.
- The person and character popups match their design: A large initials circle or portrait with the name beside it, Show N quotes, an All works strip, one inset card of rows (Name, Sort name, Born, Died, About, Also written as, Your note), Links as chips, and the tools as buttons on the page.
- The share screen matches its design: A close button and a subline naming what is shared, one options card (Look, Material, Faces and the toggles), the picture's size in the caption, and Share, Copy and Save as labelled buttons under a divider. The Include chips are on the words formats only; the picture uses the same choice.

## [0.18.0] - 2026-12-06

### Added

- Frame a portrait or a character picture: A picture chosen from your phone that would be cut by the circle opens a framing screen first, where you drag, pinch or slide to zoom, and can fill the circle or fit the whole picture. A new Reframe item in the person's and the character's menu does the same for the picture already kept. A picture chosen from a link still goes by its address.
- Kinds in the quote form: Adding or editing a quote that belongs to no work asks what kind it is (speech, letter, essay, poem, song, proverb or other) and then only the fields that kind has. What you typed for another kind stays, so changing the kind by mistake loses nothing.
- Translate a quote: When your server offers it, a quote with no translation shows a Translate button under its Translation row. The translation is made by your own server only when you press, is kept with the quote, and can be edited. Admins switch it on in Settings > Server > Translation; it is off by default and needs a translation engine installed on the server.

### Changed

- Share shows the picture first: The picture is the first thing on the share screen, with its look, material, faces and toggles in one card under it (beside it on a wide screen). Formats are a single row, and Share, Copy and Save stay at the bottom while you scroll. Material opens the app's own list.
- Links wear their site's mark: A link to IMDb, TMDB, TheTVDB, Letterboxd, IGDB, Wikipedia, Fandom, Wikidata, Wikimedia, Open Library, Google Books or Amazon shows that site's mark beside its name, on a work, a person and a character. The marks are bundled, so the app contacts no site to draw them. Any other address keeps the plain link glyph. A work's links now also show as chips under its details.
- A standalone quote has a kind and the fields that go with it: Choose Speech, Letter, Essay, Poem, Song, Proverb or Other and the quote's page shows only what that kind asks for (who it was to for a letter, the source title and page for an essay, the region for a proverb), with the date as a year, a year and month or a day and a circa pill. Every quote keeps every field, so changing the kind by mistake and back loses nothing. The kind and its fields sync with the server and travel in a backup.
- A person and a character open as popups and are edited where they are: Name, Sorts as, Born, Died, About, Links and Note each have a pencil, tick and red cross, and the actor's page opens from a character as another popup. Links still open from a row beneath the card. Edit details is gone from both menus; a refused save keeps the field open with what you typed.
- A work opens as a popup and is edited where it is: The work page is a sheet too. Its title and every detail (creator, kind, year, language, subtitle, series, publisher, pages, ISBN, genres, links and the description) has its own pencil, tick and red cross. A refused value (a page count that is not a number, or a server that says no) keeps the field open with what you typed. Details the server holds are greyed, saying why, when the phone is not paired. The Edit details item and the separate details form are gone from the work page.
- A quote opens as a popup and is edited where it is: The quote page is now a sheet over the page you came from (a card on a wide screen). Each field has its own pencil; pressing it turns the text itself into the editor, with a tick that lights once something changed and a red cross to discard. Colour, tags, who said it and the place in the work open a list beside the field. The Edit button and the separate edit screen are gone from a quote; the author shows with a greyed pencil, because it comes from the work.

## [0.17.0] - 2026-12-06

### Changed

- One search box finds everything: The Library box now also offers the people and the tags your words name, as buttons under it. The separate search page, the globe beside the box and the search icon in the top bar are gone; the search box on Home opens the Library and searches there.
- A quote on its own is headed by who said it: On the Quotes board, a quote that is from no work now shows the speaker's round portrait and name at the top, with the place and the date under it, instead of the "Note" badge. The speaker chip under the words is gone, since the name is said once; pressing the header does what the chip did. A quote with no speaker keeps the "Note" header.

- Speech check links to the microphone setting: When the online test fails because Android has not allowed speech recognition, the card offers "Open Android settings", which opens Tippani's page there.
- The widget shows the book poster: A downloaded book's poster is read from the phone, so the Now playing widget shows it instead of the app icon, with no network.
- The book you are continuing is kept on the phone: Its poster and details are saved when you play or resume it. The widget, Android Auto, the player and Continue listening all take a poster from that one place, so they show it with no network. Only the latest book is kept.
- The mini player is tinted by the poster: It floats 16 from the sides like the cards, on a plum-tinted surface with three faint glows in colours taken from the book's poster, none stronger than half. In the light theme the bar is a pale plum with dark text and light glows.
- A poster on the phone shows: Downloads, the mini player, the player and Continue listening now load a poster kept on the phone from disk. They tried to fetch it like a web address, which fails, so a downloaded book showed a plain book icon.
- A download keeps its poster and details: A book saved for offline listening now stores its poster, narrator, series, description and year, and Downloads shows the narrator beside the author. Books saved before this get them the next time Downloads opens with the server reachable. Tapping a finished download opens the player with that book loaded and paused.

### Fixed

- A typo in the Library search finds the work you meant: Searching works for "demkn" was corrected to a word that only appears in a quote, so no work matched and the screen said "Nothing matches". When the list shows works, the correction now chooses among the words of works only.
- Duplicates sees a format in the title: "Gardens of the Moon" and "Gardens of the Moon (Unabridged)" by the same author are now offered as one book. Words such as unabridged, audiobook, edition or illustrated, in brackets or after a dash, are ignored when comparing titles; "(Book 1)" and "(Book 2)" still count as different books.

## [0.16.0] - 2026-12-05

### Changed

- The Stack and Show-as buttons on the Library toolbar, and the favourite heart on a work, draw their icons in the same light colour as every other glyph instead of near-black on purple.
- Searching the Library box puts the best-matching quote first (bm25) instead of the newest; with nothing typed, the order is by date as before (ADR-0061).
- An audiobook matched to the wrong work can be unlinked from its page menu: it becomes a work of its own, the quotes stay, and a later refresh does not link it again (ADR-0063).
- Android Auto opens on the Downloads folder, whatever it holds, when there is no signal, your Tippani server does not answer, or it cannot reach Audiobookshelf. A first row says which; then your downloaded books, or "Nothing downloaded". Online and reachable, nothing changes. Kotlin was not compiled or run in the session that made this: the first CI build and a drive in airplane mode are the check.
- Checks has a Duplicates tab: works with the same title and author (typed in, imported or mirrored from Audiobookshelf), each pair with what it holds and a Merge into the one you choose (ADR-0062).
- Duplicates also finds a title spelt two ways ("Karamazov" and "Karamasov" by the same author) and never pairs volumes that differ in a number. "Not duplicates" keeps a pair off the list until another work joins it.
- Merging works in a selection now keeps the audiobook of the merged-in work and its cover when the kept one has none; before, the audiobook link was lost.
- A book you paused on this phone, when the server holds a place more than 30 seconds ahead (you listened on another device), offers "Jump to 10:00, where you stopped on another device" under Play. It never moves by itself and never interrupts a playing book.
- A search that finds nothing as typed but finds something once its slips are mended now shows two lines you can press: "Showing results for" the mended word (press it to put it in the box) and "Search instead for" what you typed (press it to see that search as typed). The Library box and the Search page both do it.
- Searching your library reads a search index (FTS5): the phone now carries its own SQLite, because Android's has no FTS5, and the first start after this update builds the index from your quotes and works. Results are the same as before, from an index, and a word of one or two letters is read from the rows as before. Your library stays where it was. Not tried on a real phone yet: watch the first start (ADR-0061).
- Everything that deletes is red and asks first: the confirming button of every delete, remove, discard, reset, unpair and forget question is now drawn in the error colour, and so are the trash icons for quotes, tags, bookmarks, the log, the bin and bulk delete. Removing the widget key, removing a work's cover and deleting a read from a book's history used to act at once; they now ask (ADR-0060). The Bengali words for the three new questions are not reviewed yet.
- The mini player floats: it is now a rounded card a little above the tabs, slightly see-through with the page softened behind it and a deep shadow, drawn over the page instead of pushing it up. Lists end above it and the Add button sits above it. Its jump buttons are now circular arrows with the number of seconds inside (anticlockwise back, clockwise forward), like other players. Not seen on a real phone yet.
- Deleting a downloaded book or stopping a download is red and asks first: on a book's page and in Downloads, the buttons are drawn in the error colour, and pressing one opens a question that says what goes (stopping removes what was fetched so far) before anything is removed. The rule for the whole app, that anything which deletes is red and asks first, is written down (ADR-0060); the other screens follow in turn. The Bengali words are not reviewed yet.

### Removed

- Signing in to Audiobookshelf on the phone is gone: the Audiobookshelf tab no longer asks for an address, username and password, and there is no browser sign-in. Audiobookshelf now works only through your Tippani server (3.12 or newer): connect it once in Settings > Server > Audiobookshelf, and the app's library, Listen button, Android Auto and bookmarks use that connection. If it is not connected, the tab says so and opens those settings. A sign-in an older version kept on the phone is deleted when the app opens. Books already downloaded still play. Not tried on a real phone or server yet (ADR-0059).

## [0.15.0] - 2026-12-04

### Added

- Bookmark quotes keep their audio time: when you send a bookmark and approve it in Pending imports, the quote on your phone holds the exact start, end and chapter of the part you chose, and sends them to your Tippani server when the server has the quote time feature; an older server is sent only the chapter and place as words, as before. A quote you edit in an older screen keeps its time. The quote page has Play from here, which starts that audiobook at that moment; if Audiobookshelf is not connected, no longer has the book or cannot be reached, it says so in words and starts nothing, unless the book is kept on the phone. If moving your Audiobookshelf bookmark to where the part starts fails, Tippani tries again quietly the next time Pending imports opens or the network comes back, and nothing waits on it. Not here yet: a waveform, playing just the part, the engine name and the Imports banner polish, words for just the chosen part (Tippani ADR-0057). Nothing was tried on a real phone or the real server. The Bengali words are not reviewed yet.
- Choose the part of a bookmark that becomes the quote: tap a bookmark in Bookmarks (the ones that have their words) to open its clip screen. The whole clip is selected to begin with. Move the two handles, or press plus and minus for one second, or, when Tippani's own model heard the clip, tap a sentence to start there and another to end. A card says which chapter and time the quote will be filed under: the chapter where your part starts, and when it reaches into the next chapter it says so and offers one tap to start at that chapter. Send puts the quote in Pending imports with only the chosen words (when the phone's own speech service heard it, the words are still the whole clip's) and its time as 1:08:20–1:09:05, and moves your Audiobookshelf bookmark to where the part starts. If Audiobookshelf cannot be reached the quote still goes and a message says the bookmark stayed. Not here yet: playing the clip, a waveform and putting words to just the chosen part (Tippani ADR-0055). Nothing was tried on a real phone. The Bengali words are not reviewed yet.
- Tippani's own speech model: the last row of Settings > Bookmarks > Speech check now works. Choose the small model (tiny.en) or the bigger one (base.en) and press Download: the phone fetches it once from your Tippani server, carries on if you leave the screen, goes on from where it stopped after a break, checks every file, and has Cancel and Remove model. If the server is too old (it needs 3.13 or newer), cannot be reached, or has not fetched the model yet (an admin must fetch it on the server), the row says so in words. Once it is on the phone, bookmark clips are put into words by it first, then by the phone's own speech service, then online if you allowed it; it reads English only, so other languages still go to the phone. Test shows what it heard, how long it took, how many sentences it timed, how long it took to load and how much memory it used. The app is bigger by about 33 MB for the speech library, and the release app now runs on 64-bit ARM phones only (the 32-bit and x86 builds are left out), and the model itself is not in the app. Not tried on a real phone yet: speed, battery and memory there are not measured (Tippani ADR-0052). The Bengali words are not reviewed yet.
- Speech check: Settings > Bookmarks > Speech check shows, on one screen, whether this phone can put words to a bookmark clip, whether it can do it online through the phone, and Tippani's own model. Each row says what it found in words, has one button to fix it (open the phone's voice settings, or allow online) and its own Test button, which runs a short saved sample of speech and shows what it heard or why it failed. The last result of each stays on the screen, and a line at the bottom says which route will be used. (Tippani ADR-0050). The Bengali words are not reviewed yet.
- Speech models can be fetched from the app: Settings > Server has a new Speech models row. It lists the two speech models your server can hold, English small (tiny.en, about 104 MB) and English larger (base.en, about 161 MB), each with a status: Not on the server, Fetching, Ready or Failed. If you are an admin, Fetch to server asks the server to download that model once (you can fetch only the small one), and Remove from server forgets it, with no question first; phones that already downloaded a model keep it. If you are not an admin you see the same states and that an admin has to fetch it, with no button. While a model is being fetched the screen checks again every few seconds by itself, nothing is greyed out, and the server's own words stay on the screen when it cannot do it (a failed checksum, offline mode). A server older than 3.13 says it is too old. There is no Stop button, because the server has no way to stop a fetch. Not tried on a real server yet. The Bengali words are not reviewed yet.

### Changed

- Listen works when Audiobookshelf is connected only through your server: the Listen button on a book, Browse and Listening history now appear when your Tippani server has Audiobookshelf connected, even if this phone has no Audiobookshelf sign-in of its own, and they update as soon as you connect or disconnect on Settings > Server > Audiobookshelf. When Audiobookshelf is not connected either way, the Audiobookshelf tab and the book's audiobook tile say so and open the server's Audiobookshelf settings; signing in on this phone is still offered underneath. Playing a book and Android Auto still use the phone's own sign-in for now. Not tried on a real phone yet (ADR-0058).
- Audiobookshelf through your Tippani server: when your server is 3.12 or newer and its Audiobookshelf connection is on (Settings > Server > Audiobookshelf), the app asks the server for your library, progress, bookmarks and play sessions instead of signing in to Audiobookshelf itself, and fetches covers and audio straight from Audiobookshelf with a short-lived pass from the server. If the server is older, not connected, or asks for your password again, the app keeps using this phone's own sign-in as before. Connecting or disconnecting takes effect without restarting. Android Auto and the player still use the phone's own sign-in for now. Not tried on a real phone yet (Tippani ADR-0053).
- The player and Android Auto can use your server for Audiobookshelf: when your Tippani server has Audiobookshelf connected (Settings > Server > Audiobookshelf) and is new enough (3.12 or newer), browsing in the car, starting a book, saving your place and bookmarks go through the server, and the sound and downloads still come straight from Audiobookshelf with a short-lived pass the server hands out. The phone keeps its own encrypted copy of the server address and this phone's token so this works with the app closed, and it is deleted at once when you unpair this phone, unpair every device, forget the server, or the server stops accepting this phone. If the server is not connected, is old, asks for your password again or cannot be reached when the app looks, everything works as before with this phone's own Audiobookshelf sign-in, and a book that is downloaded or already playing carries on if the server goes away. This phone's own sign-in is still there, and the Listen screens still need it. Not tried on a real phone or server yet (ADR-0056).
- Decision record for the speech model: the app will use Whisper tiny.en through sherpa-onnx, with base.en as a bigger download. Nothing changes in the app yet.
- Decision record for bookmark words: a clip's words, time and chapter come from the portion you select, and the app will get its own speech model. Nothing changes in the app yet.
- Decision record for Android Auto and the player: the player will keep its own encrypted copy of the server address and token so it works with the app closed. Nothing changes in the app yet.
- The app can now talk to the server about Audiobookshelf: the app has the calls to connect your Audiobookshelf through the Tippani server, choose libraries, sync, and fetch a short-lived token. Nothing uses them yet, so nothing looks different (Tippani ADR-0938).
- Audiobookshelf can be set up on your server from Settings: Settings > Server has a new Audiobookshelf row. Enter your Audiobookshelf address, username and password once and your Tippani server signs in and keeps your listening progress the same on both; your password is used once and not stored. You can choose which libraries to bring in, sync now, and disconnect (your books and progress stay). If Audiobookshelf stops accepting the saved sign-in, the screen asks for your password again, and a server older than 3.12 says it needs updating. This phone's own Audiobookshelf sign-in is not touched and keeps working (Tippani ADR-0938).
- Decision records for the icon and the speech help: the two choices from the 0.14.2 work are written down in the project's decision log. Nothing changes in the app.

### Fixed

- App icon with no patch behind it, and sharper: 0.14.2 put a cream circle behind the logo to get rid of the black one. The app now has a plain transparent logo as its icon instead of an adaptive icon (which always has a filled shape behind it), so there is nothing behind the speech bubble. The logo itself is the same, with the blur and the soft glow taken out of its edges. Some phones' launchers still draw their own plate behind icons like this, and nothing in the app can change that. The tinted icon some phones offer (Android 13 and later) is gone with the adaptive icon.

## [0.14.2] - 2026-11-30

### Added

- Speech help on the Imports tab: when a bookmark has no words because the phone has no speech model for the book's language, or can only recognise speech online, the card now has a button to allow online speech recognition (one tap, and it tries again at once) and a button that opens the phone's voice settings, where the offline model is downloaded. Before, it only named the problem and the switch was buried in the Bookmarks settings.

### Fixed

- Words for a clip when the offline model is missing: if the phone has an on-device speech service but no model for the book's language, and online speech recognition is allowed, the clip is now sent to the phone's online recogniser. Before, it stopped at "no speech model" even with the switch on.
- App icon with a black ring: the launcher icon had no background colour, so many launchers painted black around the logo. It now sits on the cream of the logo's quote marks.

## [0.14.1] - 2026-11-29

### Changed

- Icons come in five sizes: every icon in the app is now 16, 20, 24, 32 or 48 dp, where there were 16 different sizes (10, 14, 18, 19, 22, 26, 28, 30, 34, 38, 40 and more), so icons next to each other no longer look bigger or smaller than their neighbours. Icons in buttons are 20, in chips and beside small text 16, in lists and bars 24, the player's top row and controls 32, and empty states 48. In the player the bottom row (bookmark, speed, sleep, chapters) is one size and one colour, the small player's three icons are the same size, and the rating stars match the heart beside them. The menus and drop-downs draw Tabler icons too, where a few still used Android's own (the check mark on a chosen menu entry, the arrow on a drop-down, the three dots on many menus).
- Search works the same with or without a server: the Search page now always searches this phone, the way the server's search does, and no longer asks the server. Every word you type must match (the start of a word, or inside one) somewhere in the same book, film or quote, in any order, so "shaw red" finds Shawshank Redemption. Words in quotes are one exact phrase. When nothing matches, a slip in a word is corrected against the words in your own library and the page says "Showing results for ...". The Library search box reads words the same way and shows the same line. The genre and series filters now work, and the best match comes first: a word in the title before a word found only in another field.

### Added

- Search shows why a result matched: the letters you typed are marked in titles, makers and quotes, and when the match is somewhere the card does not show (a later author in a long list, a series, a note, a translation, who said it, a tag) one line under the card names that field and the part of it around the match, for example "Series Trojan Cycle". Searching works now also reads the subtitle, series, cast, genres, publisher and ISBN, not only the title and maker. While you search, books of a series are not stacked, so each match shows on its own.

### Fixed

- Icons line up with their words: the arrows on the Boards header sit on the board's name instead of 10 dp below it, and the arrow under a Stray marks finding sits on the line of text it belongs to. The cards on the Statistics page are tall enough for their number and label (they were 4.8 dp too short on a narrow phone).
- Icons sit in the middle of their space: every icon was drawn pressed to the left edge of its box (a chevron up to 8 dp, the three-dots menu 10 dp), so rows of icons looked uneven and none lined up with its neighbours or its text. The icon fonts now place each icon where it was drawn.
- Audiobook bookmarks you cannot find or finish: a bookmark waiting for its words now shows on the Imports tab of Import and checks, where before the only way in was a card that appears only when imported quotes are waiting to be okayed. A clip that has no words yet now says why (the phone's speech service cannot read saved audio, it can only work online and that is switched off, there is no speech model for the book's language, and so on) instead of one general sentence.

## [0.14.0] - 2026-11-29

### Changed

- Android Auto: the small player now shows Rewind and Bookmark, the two buttons it has room for; Fast-forward and the speed button are in the overflow. The speed button's picture is the speed itself (0.5x, 0.75x, 1x, 1.25x, 1.5x, 1.75x, 2x), so the level can be read at a glance, and the button steps through those speeds. The notification and car icons are now white, so they show on a dark car screen.
- Playback speed stops at 2x: the speed sheet no longer offers 3x and its plus stops at 2x, and nothing else (the car, the notification) can set the player above 2x or below 0.5x.
- Changes on lists no longer lock the screen: on Stray marks, Corrections, Times and places, Pending imports and Tags, a fix, ignore, approve, discard, merge, rename or delete shows its effect at once and is sent to the server in the background, in order. Nothing greys out and the list is not swapped for a spinner while the page syncs; one quiet refresh follows, and a change the server refuses comes back with the reason. Approving imports no longer opens a dialog you have to wait behind.

### Added

- Download speed: the Downloads page shows how fast each download is going, in MB/s ("Downloading... 40% · 12.4 MB/s"), from the last four seconds.
- Stacks: episodes of a show always gather into one pile in the library (a pile of posters with a count, such as "3 episodes"), and books of a series gather too while the Stack series button beside Group is on. Press a pile to open its books in series order, with how many are finished. A show with one book stays a normal tile.

### Fixed

- Player and mini player alignment: in the player the five controls (chapter back, jump back, play, jump forward, chapter forward) share one centre line, with the jump amount under its arrow, and the top row (collapse, the Direct label, the menu) is one row. The mini player is one block: the cover, title and author and the three buttons on one line, then the times and the bar, with the title no longer running under the buttons and no empty black under the bar.

## [0.13.0] - 2026-11-29

### Changed

- One icon pack for every symbol: the player, the mini player, the work page, the library and its lists, the arrows of dropdowns and expanding rows, the home-screen widgets and Android's notifications now all draw Tabler Icons, where some were Android's own. The player's jump and chapter buttons keep their places and sizes with Tabler's shapes.
- Square covers keep their whole picture: an Audiobookshelf cover in a library list, a grid or a work page is no longer cropped to the tall poster shape. It sits whole in the middle, and above and below it the cover's own top and bottom edges are mirrored outward and blurred.

### Added

- A status for the book and one for the audiobook: a book with an audiobook has a Book / Audiobook switch in the Shelf sheet, each with its own status, progress and reads ("Add a listen"). Everything you have marked Finished so far stays the book's. This needs the Tippani server with the audiobook state (the build after 3.10.1); on an older server the audiobook side is not offered.
- Audiobookshelf progress goes both ways for every audiobook, finished ones too, not only the one you are listening to: finishing or progress there lands on the audiobook side of the shelf, and Finished, a cleared status or a new percent set on the shelf goes back to Audiobookshelf. If both changed, Audiobookshelf wins. A finish from Audiobookshelf gets the day it was finished there.
- Groups fold shut: once Boards or a work's quotes are grouped, press a heading to fold its works or quotes away and press it again to open them. The arrow beside the count shows which. Changing the grouping opens them all again.

## [0.12.2] - 2026-11-29

### Changed

- The player matches the Audiobookshelf app's black theme exactly: a black screen, a square cover above the middle, the title scrolling when it is too long, the whole-book and chapter bars with their times above them, the jump icons and the bottom row at that app's sizes, and a play button in the cover's average colour. The mini player above the tabs is that app's minimised player too: the cover, the title and author, the jump and play buttons, the times and a thin bar.
- Chapter lists show where each chapter starts and how long it is, both, on the book page and in the player.
- Daily quiz and Practice are one card on Home: today's quiz on top, Practice under a rule.
- Home's Continue listening now shows the server's own list, so a book you take off it stays off in every Audiobookshelf app.

### Added

- Remove from currently playing and Reset progress, beside Resume and Play: press and hold a book on Home, or use the menu on the book page. Both are done on your Audiobookshelf server. Reset asks first, and also takes the book off currently playing.
- Listening history: Server, Audiobookshelf, Listening history lists every session your server has kept, including those from other apps and from before this one, with the day, how long you listened and where in the book it went from and to.

### Fixed

- Audiobookshelf covers no longer go blank again about two seconds after they are fetched. A sync with the Tippani server had been putting the server's "no cover" over the picture the phone had just kept.

## [0.12.1] - 2026-11-29

### Changed

- The player looks like the Audiobookshelf app's: the screen takes the cover's average colour under a fade to dark, the cover sits above the middle with the title and author under it, the bars show their times above them in a monospace face, the five controls and the bottom row use that app's icons and sizes, and the play button takes the cover's colour. It has Audiobookshelf's own greys instead of the phone's colours, and the Direct play label is in capitals. The bar has no buffered stretch yet. A title too long for one line is cut with dots where that app scrolls it.
- A work's page is more compact, for books, audiobooks, films, shows and games alike: the cover sits beside the title, the year and the author, with your stars and the heart under the author. The shelf button and the forms you have sit on one row under it. The forms are small icon tiles (audiobook, book file, video, quotes with how many), each with a tick in the corner when it is on this phone or a cloud when it needs the server; press and hold a tile for its name.
- Shelf status is one button: it says where you are ("Reading · 40%") and opens a sheet with the choices, the progress bar and your reads.
- The quotes area shows only when the work has quotes, with a count, then one row that scrolls and fades at its ends: Read quotes (the quotes as one page of text, renamed from Reader), the favourite quotes filter, Position or Saved with an arrow that turns the order round, and Group. With no quotes it says "No quotes saved". Position is the order in the work; Saved is the date you took the quote. Newest and oldest first are now the arrow.

### Added

- Stars: rate a work from half a star to five by pressing the stars and dragging left or right; lift your finger to keep it. There is no number, the stars say it. The rating is kept on this phone for now, because the server has no place for it yet.
- A heart for the whole work, beside the stars. It is the server's favourite, the same heart as on the web, so it needs the phone paired.
- Reads you can change: in the shelf sheet, tap a past read's dates to change them, change how it ended, take it out, or add a read. They are written to the server's read log.
- A floating Listen button above Add a quote on a work that has an audiobook on Audiobookshelf.
- Fetch covers and details: a button on the Server tab, under Audiobookshelf, that fetches the covers and details of your Audiobookshelf books now, says how many are left, and says what went wrong when something did.

### Fixed

- App icon: it is the speech bubble alone on a transparent background, with no cream square behind it.
- Audiobookshelf covers and details: one book that cannot be fetched no longer stops the rest.

## [0.12.0] - 2026-11-28

### Changed

- Audiobookshelf books get their pictures and details: a book the app adds from Audiobookshelf now gets its cover and its description, genres, publisher, ISBN, subtitle, series and narrator from Audiobookshelf, a few dozen at a time each time the app opens, so a large library fills in over a few openings. A cover or details that came from your Tippani server are never replaced.
- Each book, film and show in the Library says which forms you have: Audiobook where there is one on Audiobookshelf, Book file where there is one, Video on Jellyfin for a film or show whose video file is there, Quotes with how many, and Quotes only for a film or show that is only quotes.
- The Library's cards can be seen on the plain look too: a step lighter than the page with an edge. With a material chosen under Server, Materials, the card keeps that material.
- The Server tab has tabs, one per server: Tippani, and Audiobookshelf beside it. The Audiobookshelf tab holds the address and sign-in (with the browser sign-in), then opening your library, downloads, bookmarks and listening settings. It replaces Settings, Libraries, which is gone. Grimmory and Jellyfin will be tabs beside it.

## [0.11.1] - 2026-11-28

### Changed

- The Now playing widget looks like the Audiobookshelf app's: a 4x1 strip on one accent block with the cover on the left, the author and title, and jump back, play or pause and jump forward under them, with the app's small mark in the corner. It also goes on the lock screen. Ours adds the chapter next to the author and a Bookmark button. The old two-size layout is gone.
- The Bookmark widget is now 4x2 instead of 1x1: the book, one big Bookmark button, and your last bookmark (where it is, and its words once they are ready). A 1x1 Bookmark widget already on your home screen becomes this one.
- Widgets can be transparent and monochrome: Settings, Listening, Widgets, Transparent monochrome widgets. They then have no background and white marks; the cover stays in colour.

### Fixed

- The app opens again: version 0.11.0 closed the moment it opened on every phone, because the shrinking step of the release build removed a piece the transcription job needs to start. A rule now keeps it, and the release is checked for it before it is published.

## [0.11.0] - 2026-11-28

### Added

- The player asks to show its notification: the first time a book plays on Android 13 or newer, the app asks for permission to show the player on the lock screen and in the shade. Playing and Android Auto work if you say no; only the notification is hidden.
- Audiobook bookmarks become quotes: opening Pending imports puts words to the clips of your audiobook bookmarks (it waits below 15% battery and while a book plays) and queues each as its own quote on its book, ready to approve. A Bookmarks page under the Server tab's Audiobookshelf page lists them with where each has got to and lets you delete a clip and its words. Settings choose how much to keep before and after the press, and whether online speech recognition may be used when the phone cannot do it itself.
- Audiobooks join your library: on the Audiobookshelf page, tick a library and each of its books becomes a book in your library (or joins the one you already had, when the title and author match), with a Listen button on its page. Nothing is mirrored until you tick one, a run can be undone, and a book that leaves the server keeps its quotes.
- Audiobookshelf sign-in: Settings has a new Libraries page. Enter your Audiobookshelf address, check it, and sign in with your username and password or through your browser (for example with Authelia). The sign-in is kept encrypted on this phone, separately for each account, and signing out forgets it. For the browser sign-in, add `tippani://oauth/abs` to Audiobookshelf's allowed mobile redirects (Settings, Authentication).
- Listen to your audiobooks: open your Audiobookshelf library from the Server tab, under Audiobookshelf (Continue, every book with search, and series), open a book and play it. The player is laid out like the Audiobookshelf app: chapter title, a bar for the whole book or the chapter, previous and next chapter, jump back and forward, speed, a sleep timer, the chapter list, bookmarks you can name and delete, and a mini player above the tabs. A player service keeps playing with the app closed, answers headset buttons and the notification, sends your place to Audiobookshelf, and keeps bookmarks until you are online. Home shows Continue listening.
- Download books to listen offline: press Download on a book. Its audio files are saved on this phone, one book at a time, and carry on from where they stopped if the connection drops or the phone stops the transfer. Downloads wait for Wi-Fi unless you allow mobile data, refuse to go past your storage limit (5 GB to start with), and stop with a reason if the phone is full. A downloaded book plays with no connection; your place is kept on the phone and sent to Audiobookshelf the next time it can be reached. Downloaded books are left out of Android's backup. A Downloads page under the Server tab's Audiobookshelf page lists them with their size, and Listening settings choose Wi-Fi only, the storage limit and whether a book is deleted after you finish it.
- Audiobooks in Android Auto's browse list: the car now shows four tabs: Continue (books in progress), Recent (recently added), Libraries (authors, series, collections and discovery for each audiobook library) and Downloads (the books on your phone). Long lists split into letters, series books are numbered in order, covers and how far you have listened show on each row, and search and voice requests find a book. Tapping a book plays it from where Audiobookshelf says you stopped. It works with the phone locked, and with no connection the last list you saw is shown. Without a sign-in the list says "Sign in on your phone".
- Bookmarks keep a clip and its words: pressing Bookmark while listening (in the app, in Android Auto or from the notification) now saves the moment on the phone straight away, then keeps a short clip of the audio around it, 90 seconds before and 30 after by default (10 to 180 in the settings). The clip is turned into words later by the phone's own speech service, only while the phone is charging, not below 15% battery, not while a book plays and not when it is hot, and the bookmark in Audiobookshelf gets the first words as its title. Nothing is sent anywhere unless you allow the phone's online speech service, and a phone that cannot read the clip keeps it and says why. Clips and transcripts stay out of Android's backup. The screens for this come in the next updates.
- Listening widgets: add a Now playing widget to the home screen to see the book you are listening to, with its cover, the chapter and author, and buttons to play or pause, jump back, jump forward and bookmark. A small 1x1 Bookmark widget bookmarks the place you have reached with one tap and shows a filled bookmark for a moment. Both work with the app closed, follow your phone's colours on Android 12 and later, and show the last book you played when nothing is loaded. A bookmark made with no connection is sent later.

## [0.10.4] - 2026-11-28

### Added

- Edit and trim a waiting quote: on Pending imports, a quote's edit sheet now shows its words, note and translation, and a Trim button keeps a run of sentences and drops the rest. It needs a server that offers it; an older server shows the words and says they cannot be changed there.

### Fixed

- Faces sit beside the name: in the library list, a work's creator faces now lead the creator and year line, to the left of the name, instead of sitting on the line below it beside the kind label.
- Scanned pages are recorded as scanned: a quote made from a scanned page now reaches the server marked as scanned, not typed. Quotes already sent keep the mark they went with.
- Your choices follow your account: the read-aloud voice, speed and pitch, the share picture's look, each shelf's sort, grouping and layout, automatic sync on or off, and whether you have had the tour are now kept for the account this phone is paired as. Pairing as someone else shows their choices, not the last person's, and pairing again brings yours back. The first account you pair starts from the choices you made before pairing.

### Changed

- Spoken quotes are marked as spoken: a quote you dictate is now saved as spoken, and goes to a server that supports it marked that way. An older server still receives it as typed.
- One broken-link mark, no banner: when the server cannot be reached, or turns a refresh down, and a screen shows what this phone last saw, the screen no longer carries a note across its top. A broken-link icon appears instead, on the Server tab at the bottom and in the top bar of any screen opened over the tabs. Pressing the icon in a top bar says the same words as before, with the date of the copy. A single message says it once each time you open the app, and not again while it stays open.

## [0.10.3] - 2026-11-20

### Fixed

- Smoother scrolling: a card's texture is now built once, the first time it is drawn, and then reused, instead of being painted layer by layer on every frame, and a setting that does not change the look no longer redraws every card. Very large surfaces and ones that are changing size are still drawn the long way. Colours and materials synced from your account also no longer rebuild the whole app, or every card, when an unrelated setting is saved or a sync brings nothing new. The look is unchanged.
- Share will not send nothing: on an anthology's Markdown or EPUB, Share, Copy and Save stay off while the server is still making the file or has refused it, and say why, instead of sending or saving an empty file. Choosing EPUB while Markdown is still arriving fetches the EPUB, and a refusal no longer stays above the plain text.
- Undo after deleting a quote brings its tags back, and the same quote when the server has not yet been told of the delete; when it has, Undo says that the quote returns as a new one without its anthologies.

### Changed

- Screens open at once: Statistics, Tags, People and Characters, Checks, the bin, Paired devices, the metadata console, the administration lists and the Anthologies (the list, an opened anthology and the add-to-anthology choice) now show what this phone already holds straight away and ask the server behind it, instead of waiting for the server to answer or give up before showing anything. The answer replaces the copy in place. When the server cannot be reached, or answers and turns a refresh down, a note at the top says what you see is what this phone last saw and which of the two happened, and nothing on screen goes blank. A change you just made is never undone on screen by an older copy, and what you delete or rename with the server silent is gone from the list at once.
- One Share screen for everything: Share on a quote card, a quote's menu, a selection, a whole work, the library and an anthology now all open the same screen, with the formats that suit what you are sending (a quote has plain text, Markdown, WhatsApp, Reddit and a picture; several quotes the same without the picture; an anthology plain text, Markdown and EPUB), the text you are about to send, and Share, Copy and Save. An anthology's Markdown file and EPUB book are on it too, in place of its Export menu. Several quotes open on the Markdown file you can import again, and a whole work's plain text keeps its chapters, each named once.
- A quote's menu has all of it: the three-dot menu on a quote card now also has Edit, Colour, Add a tag, Take a tag off, Move to a board, Open the work, Show where it comes from and Delete, next to Open, Select and Add to anthology. It is the same menu on Home, in the library, on a work, on a board and in a list of quotes, and a search result that is on your phone has it too. Actions that need the server appear only when there is one.

## [0.10.2] - 2026-11-15

### Added

- A short tour of the app: the first time you open it on a new phone, a few quick stops point at the Add button, Home, your shelves, the Server tab, sync and Settings, one sentence each. Skip it whenever you like and it does not come back; Settings has Take the tour to play it again, and it is how you reach it if you already have the app. It is kept on this phone only, and a stop is left out when you do not have that control.

### Fixed

- TheTVDB cast asks for the id it needs: Fetch cast from TheTVDB on a title with no TheTVDB id now asks for its TheTVDB id (the number on the title's page) and fetches with it, instead of only showing the server's refusal.

## [0.10.1] - 2026-11-15

### Added

- Fetch metadata for one work: a work's menu has Fetch metadata, which asks the server's sources what they now say and lets you take each field you like, the same review Metadata tools has. Find it online links a work that has no source yet.
- Edit a work's details: description, genres, series, publisher, pages, ISBN and links, saved to the server so the web shows them too. Cover from a link and Remove cover are in the cover menu.
- Edit a work's cast: add, change or remove a row, remove only the performer, or fetch the cast from TheTVDB or IMDb.
- A name with no page can be added: a person or character the server has no record of gets Add to your library, and then the same menu as every other page.
- More for people and characters: a portrait or picture from a link, a character's picture from one of its appearances, a signature lookup you keep only if you accept it, the name a person sorts under, and putting a character on a work or taking them off one.

### Fixed

- Changes in the people list show elsewhere: merging, renaming spellings, removing and adding a character there now reach the faces on cards and pills at once.

## [0.10.0] - 2026-11-15

### Added

- A passage shows and says its own parts: What it shows now lists everything a quote has (its note, translation, language, tags, the text around it, and what its book or film and its person know), and a passage's menu has What it shows and says, where the passage can show or hide any of them for itself and say the quote, its note, its translation and the context in its own words. It changes that anthology only: the quote and any other anthology holding it stay as they were, and Put back returns the quote's own words. It works with no server and goes up later. It needs a server at 3.10.0 or newer; with an older one the controls for it are not offered.
- Textures and the texture mixer: Settings has Materials, the web's materials in the app. Pick a material set, give the background, bars, cards or covers a different texture, and change how each material catches the light. It is saved to your account, so the web wears the same look. A phone that has not reached the server yet stays plain, and so does one set to more contrast, on the phone or under Contrast on your account.

### Fixed

- Anthology screens, tidied: the title is no longer cut to a few letters (Edit and Delete are in the menu), each passage has one menu with Remove in it instead of a loose cross beside it, and text boxes read as wells in light and dark, in dialogs too.

## [0.9.0] - 2026-11-13

### Added

- Questions in the daily review: Daily review on the Server tab lets you choose which kinds of question each deck asks, Daily and Practice separately, the same setting the web has. A deck always keeps at least one kind that suits every card, and the daily deck never offers the flip card because the server cannot check an answer you mark yourself.
- Jobs for every reader: the Server tab has Jobs for a reader who is not an administrator too, showing what is running and waiting for them and the jobs they can start. The server shows each reader only their own, so nobody sees another reader's work.
- Unpair every device: the Paired devices screen has a button that signs out every phone of your account, this one included, after asking. Resetting the server's data stays on the web on purpose: it deletes every account's library and needs a safety copy kept somewhere a phone cannot check.
- More changes wait for the server instead of failing: renaming or recolouring a tag, deleting a tag, restoring something from the bin and saving a context rule now work with no signal. They show at once, go up in the order you made them when the server answers, and one the server then refuses is dropped and written to the app log. Merging tags, deleting for good and emptying the bin cannot be undone and still need the server.
- Covers, casts and details are kept on the phone: after each sync the phone downloads the cover pictures it does not hold and each work's description, genres and cast (60 requests a run, oldest first, the rest follows at the next sync, and details are read again after two weeks), so a shelf and a work page look the same with no server. A cover the server cannot serve is skipped, three works in a row that cannot be fetched end the run, and unpairing removes the pictures kept for the last account.

### Fixed

- A change that reached the server while its reply was lost is no longer made twice: every anthology, heading and passage you add, sent now or waiting, carries a key of its own, and a server on 3.9.0 or later answers the repeat with the first answer instead of making a second anthology or heading. An older server ignores the key and behaves as before.
- A cover or poster chosen with no signal shows at once and says "Change" instead of "Add": the phone keeps the picture and draws it while the upload waits. Choosing again replaces the upload that is still waiting instead of queueing a second one.

## [0.8.2] - 2026-11-13

### Added

- Anthologies work with no server: you can make an anthology, rename it, add and take out passages, write commentary, put headings in and move things, change its front matter and grouping, put a cover picture on it and set the search that fills it, all with no signal. It shows at once, and the phone sends it to your server, in the order you did it, the next time the server answers. Above the list it says how many changes are waiting and what the server did not take. Counting what a fill would find and making an EPUB need the server; a Markdown file is made from the phone's copy.
- Everything that only reads keeps its last answer: statistics, tags, the bin, people and characters, Checks, the metadata console, source files, imports waiting, devices, administration's lists and the daily quiz's cards open from the phone when the server cannot be reached, with a line saying it is the phone's copy and from when.
- A quote's context is on the phone for every synced quote: after each sync the phone fetches the context of every quote the server has one for, 150 at a time, so Show where it comes from works with no server. A wider window than the one you last opened is answered with the widest the phone holds.

- Anthologies look like a book: each has a landscape poster (one you choose, or one drawn from its title) and a description you write yourself, apart from the introduction. Both show on the anthology's page and in the list, and you set them from Cover and front. They work with no signal like the rest of an anthology, and the server must be updated to keep them.

### Changed

- Your settings on the server are on the Server tab: Account, Language, Text and quotes, Colours, Sections (and how long the bin keeps things), Daily review and Context around a quote moved there from Settings, and they show and change with no server too. A setting you change with no server is kept and sent later, unless you changed the same setting on the web meanwhile, which wins. Settings keeps the app's own: App colours (renamed from Colours, so the two are not confused), Tags, Read aloud, updates, backup, the log and the licences.

### Fixed

- Front matter changed with no signal no longer writes over what you edited on the web meanwhile: the epigraph, dedication and description each go up only if the server still holds what the phone held when you changed it.
- A change made while a sync was running is no longer forgotten when that run ends: another run starts and sends it.
- Quiz answers waiting for the server are cleared, and the waiting count updated, when you unpair.
- A change made with no signal is no longer lost when the server answers 502, 503, 504 or 429 as it comes back (a proxy restarting): it waits and is sent again. Only an answer that refuses the change drops it, and says so.
- Changes waiting for the server go up when it next answers, not only after the library changes: an anthology edited or a setting changed in airplane mode is sent when the phone is back on a network.
- Answers a phone gave to the daily quiz and the settings it kept from one account are forgotten on unpairing, so they are never shown to or sent for the next account.
- A context kept on the phone is read again after a month, so one edited on the server reaches it.
- The poster and the description are offered only when the server can keep them; a picture chosen from the gallery is brought down to 2000 pixels, so it fits in what waits for the server.
- The Account page no longer stays blank when the server cannot be reached: it shows who you are from the phone, says what is wrong, and has a Try again button.
- The administration shows when you open the app with no server: a phone paired as an admin remembers that it is one.
- Nothing waiting for the server is sent to another account: unpairing, forgetting the server or restoring a backup that points at another server discards what the phone kept of the old one.

## [0.8.1] - 2026-11-13

### Fixed

- Reading a file as a chosen format works: "Read this as…" on an import sent the format under a name the server does not know, so seven of the eight choices were refused. They are sent under the server's names now.
- Moving a quote to a board on the phone reaches the server: the sync asked the server for the quote with a request it does not answer, so a quote you filed under a board on the phone but not on the server never moved. It reads the quote the way the server offers.
- An old backup restores: a backup from before the server's 1.4.1 carries no key, and the server wants the word it asks for before it restores one. The app sends it when you press Restore.
- Approving staged quotes says how many matched a quote you already have: the count was read under the wrong name, so the line never appeared.
- Parts played show the character's picture: the server keeps it under a name the app did not read, so an actor's list of parts drew none.
- A tag counts every quote that wears it: standalone quotes are included when the server is 3.7.1 or newer.

## [0.8.0] - 2026-11-09

### Changed

- Four tabs: the bottom bar is now Home, Boards, Server and Settings. Boards holds your Library, Catalogue, Quotes and Anthologies as four boards: the header shows the board you are on, and you swipe or drag sideways (or press an arrow or a dot) to move to the next. The swipe works only there. Server has everything about your server in one place (connection, sync, devices, imports and checks, people, details, source files, administration and the server's log), and Settings has only the app's own (colours, language, text size, tags, reading aloud, updates, backup, the app log and licences).
- One search bar, on Home and on every board: it suggests tokens as you type (tag:, by:, in:) and then their values, and on a board it filters that board while a button widens the same words to the server's results. The old separate server search button is gone.
- Home has its own Add button, for every kind of quote: a line from a book, from a film, show or game, a standalone quote, a scanned page, spoken words, and a file import.

### Added

- Colours: Settings, Colours chooses where the app's colours come from: Material You (your wallpaper, as before), the colours of a photo you pick, or a palette (Tippani red, indigo, teal, forest, rose, amber, slate). The change shows at once.

- Edit fields suggest as you type: Who said it offers the characters of the work and of the rest of its series (the third book offers the second's characters) and who has spoken there before; Chapter offers the chapters already used in the work, in chapter order, and picking one by its name or its number fills in both; the credit on a work (author, director, studio) offers the people your server holds for that kind of work and the credits already in your library; Language and Tags offer what you already use. You can still type something new.
- Every text box capitalises as it should: names and titles by word, notes and descriptions by sentence, and nothing for passwords, addresses, tags, searches and numbers.

- The context viewer is a scroller: Show where it comes from on a quote opens one screen with everything the server stored around it, above and below, the top and bottom fading out, your quote highlighted in its colour, and more loading as you reach either end. The characters of the work are picked out in the text, each in a colour of its own (by name and by the other names the server knows), with a row of them above; pressing one opens a sheet with their portrait, description, other names and how often they are named, and buttons for their page and for your quotes of theirs. The chapter and page are a chip in the top bar.

- Quote cards: every quote in a list is now a card. The work is in a header with its cover, title, who made it and where in it (chapter, page or time), the quote sits beside a bar in its colour, the people on it are chips, and a footer holds its tags and four buttons: Copy, Read aloud, Share and More (Open, Select, Add to anthology). A long run of chips or tags scrolls sideways and fades at the edge where more is hidden.

- New icons: every icon in the app, the four section icons in the bottom bar included, is now from Tabler Icons (MIT licence). The back, close and menu buttons of every screen use them too. Settings names them at the bottom, and pressing that line lists the licences.

### Fixed

- Anthologies no longer opens saying "This phone is not paired" and needing Try again: it waits until the phone has read its pairing, then shows your anthologies. The bottom bar no longer wraps a tab's name onto two lines: when a name will not fit on one line, only the open tab keeps its name.
- Character pictures show on quote chips: a character's face now appears on its chip in every list, including for a work you have not opened, and for a name spoken in a book. The picture of the character in that work is used first, then the character's own, then the actor's.

## [0.7.0] - 2026-11-07

### Changed

- The last sentences that were still English-only (sync results, the Import and checks list, source files, backups, counts such as "1 quote" and
  "5 quotes") are in Bengali too, and Home shows a card when imported quotes are waiting for your approval, with a Review button.
- The whole app speaks English or Bengali, from one set of words: every label, button, message and hint is looked up by name, in the language you chose
  in Settings (or your phone's), using the same words as the web where the web has them. A correction made to the language files on your server reaches
  the phone, and a word with no Bengali yet shows in English rather than blank. Sync results, error messages and counts ("1 quote", "5 quotes") follow the
  language too.

### Added

- A work's quotes can be ordered (reading order, newest, oldest) and gathered under headings by chapter, colour, tag, who said it or the month
  you noted them, with a count on each heading. A quote with two tags or two speakers is under both.
- Library browsing: the Library and Catalogue lists can be sorted (title, author or maker, year either way, recently added), grouped under
  headings (author or maker, decade, where you are with it, genre, language), filtered by where you are with each work (in progress, not
  started, paused, finished, abandoned), and shown as a list or as a wall of covers whose size you set. The count of works shown is on top, and your
  choices are kept for next time.
- Find a cover online: on a work's page, Choose a cover now offers From my photos or Find one online. The online search starts with the work's own
  title and author (you can change them, and search a book by ISBN), shows what the catalogues and picture suppliers have with the name of each,
  lets you narrow to one supplier, and uses the one you press for the cover. Films, shows and games search for posters.
- Details and duplicates (Settings, Your library): the works that still lack a cover, an author, a year, a synopsis or a source, with filters for
  each gap. Press one (or press and hold to choose several) to have the server look them up again on the web and show what differs: fields that are
  empty are ticked for you, ones that would replace what you have are left for you to tick, you can pick which supplier's answer to take, and a
  field that changed since the check is left alone. The server can also fill every work's gaps by itself, and an admin can ask it to fetch missing
  covers. A second tab lists works saved twice, to merge into the one you keep (the others go to the Bin).
- Source files (Settings, Your library): the ebooks and subtitle files your quotes came from, which give a quote the lines around it. See what is
  attached to each work, read a file again, free the space of one you uploaded (after a preview of what stays), or remove one. Scan a folder on the
  server for files that fit your works: exact matches attach in one press, and the rest you look over, attach or turn down. Attach one by hand from
  the server's folders, or send one from the phone (up to 25 MB), for a book, a film or a show's episode.
- People and characters console (Settings, Your library): every person and character your server keeps, with search that also finds other
  spellings, filters for no photo or no links and by kind, and counts of works and quotes. Open one, edit its spellings (the first line is the
  name shown), merge two that are the same (you choose the name that stays; the Bin can undo it), remove one, make a new character, ask the
  server to fetch the photos and details that are missing, and clear out people and characters nothing uses. Press and hold to choose two to merge.
- A character's page can be edited: its details, its picture (from the phone, or taken away), its spellings (press one to make it a record of its
  own), merging it into another character, and removing it. A person's page gains the same for spellings, merging and removing.
- The shelf: on a work's page, say where you are with it: Reading (Watching, Playing), Paused, Abandoned or Finished, with a bar for how far you
  are, and how many times you have finished it. It is the same shelf the web keeps, so a change on either shows on the other; the library list
  shows each work's status and bar. Changing it needs your server (it is kept there), and a refusal comes back in the server's own words.
- Search is a page of its own, like the web's: a search button on the Library, Catalogue and Quotes screens and a search box on Home open it.
  With your server it forgives typos ("showing results for ..."), and reads names, tags and genres as well as the words; without one it
  searches what is on the phone, and it says which it did. Results come in sections (titles, people, characters, tags, genres, notes, quotes)
  with the words you typed marked, portraits beside people, and a press opens the book, the quote or the person. Narrow a search with a
  Filter (author, director, actor, character, speaker, tag, genre, colour, language, series), by pressing a suggestion that appears as you type, or
  by typing it (`tag:life`, `author:"Le Guin"`), and with the scope chips (books, films and shows, highlights, film lines, quotes).
- Select many at once: press and hold a quote or a work in a list (the Library, Catalogue, Quotes and a work's own page), then press others. The
  bar at the top then favourites them, changes their colour, adds a tag or takes one off, sets one field (who said it, the chapter, the page,
  the language), moves them to a board, adds them to an anthology or deletes them (with Undo). For works it sets the author or the year,
  merges several into one (their quotes move onto the one you keep) or deletes them. Every change is an ordinary edit, so it works with no
  server and syncs afterwards.
- Run the server from your phone (admin accounts only, in Settings): add a reader, make an account an admin or step down, and remove an account;
  watch the server's jobs as they run and wait (with Stop, Run again, each job's log, and the common jobs to start); make a backup of the server, keep
  it on the phone, and put one back, from the server's own copy or from a file on the phone, after keeping a safety copy of what is there now; see the
  server's version, choose the stable or pre-release line, and update it where it can update itself (or copy the command where it cannot); add and
  remove the folders its library is read from and tidy saved files nothing uses; test each source it asks for details and set or clear its keys.
- Quote screen: a Copy button puts the quote and its credit on the clipboard, and after you delete a quote an Undo button brings it back, with
  its note, tags, colour and place.
- The quote form suggests as you write: the characters of the work you chose (and who else was already quoted from it) under "Who said it", the
  chapters you already used, and the tags your library already has. Press one to fill it in.
- Import and checks, in Settings: bring in a file and look over what it holds before it joins your library. Choose a Kindle My Clippings file,
  a Kindle notebook page, Bookcision, Readest, Goodreads, Hardcover, IMDb or Markdown, and your server reads it (it works out the format
  itself, or you name it). The quotes wait in a queue you review: edit a quote's colour, favourite mark and where it came from, shift page
  numbers or timestamps for a whole file, move a group onto the right book or film, then approve or discard one quote, a book or everything.
  The phone pulls the approved quotes straight away. A count shows in Settings and on the tab.
- Import Markdown into this phone with no server: a file in the form the app exports comes straight back into the library, and a book or
  quote you already have is left as it is, so importing the same file twice changes nothing.
- Stray marks, Corrections, and Times and places, the server's three checks, each with a count. Stray marks finds footnote numbers, doubled
  spaces and hidden characters in your quotes, shows the fix beside the problem, and lets you fix or ignore each (and bring an ignored one
  back). Corrections offers the words from a work's own file where your quote differs, a bucket at a time. Times and places offers the time a
  subtitle file gives a line, or the chapter and place a book's file gives a highlight.
- Your settings, the same on the phone and the web: Settings now has the account's own preferences, kept on your server so a change on one
  reaches the other. Text and quotes sets the size of the app's text and of a quote, the line height and length of a quote, a typeface for each
  language, and which separators split "Pratchett & Gaiman" into two people (a book with two authors now shows a pill for each). Colours names
  and re-shades the six quote colours and hides the ones you do not use. Sections chooses which of Library, Catalogue, Quotes and Anthologies
  show at the bottom, and how long the Bin keeps things. Daily review sets cards a day, what they are drawn from, how hard the questions are
  and the schedule. They work without a server too, and go up when it is reachable.
- Bengali: the app can be read in Bengali (Settings, Language), or follow the phone's language. It uses the same Bengali as the web app, and
  any language or correction you add on the server (its Locales folder) reaches the phone. A line with no translation shows in English.
- Account: a page for your picture and name, changing your password (a wrong current password says so, and does not unpair the phone),
  Pushover notifications and the widget key (shown once when it is made).
- Context around a quote: how many lines of the book or film show before and after a quote, for everything (Settings) and for one work (its
  menu), with the choice of what to do to quotes you had already adjusted.
- A page for every person and character: press a pill on a quote, a work's author in its header, or a row of a film's cast, and their page opens
  with the portrait (press it to see it big), dates, bio, links by provider (IMDb, Wikipedia and the rest), signature, other spellings, the
  works they are credited on, the parts they played and the quotes that name them. A character's page names who played them in each adaptation
  (press an actor to open theirs). "Show their quotes" filters the library by that name, as a press on a pill used to. Where your server allows
  it you can edit a person from the page: their details, the portrait (from the gallery or looked up by the server) and the signature.
- Faces on work cards and the work page: a work's card shows round portraits of its author or director, the work's page shows them as pills
  in its header, and each row of the cast has the character's picture (or the actor's). On a work's own page the author is not named again on
  every quote.
- Home, with the Daily Quiz and Practice: the app now opens on Home. It greets you for the time of day with the date and a line to think on,
  counts what you keep (books and quotes, titles and lines), and has your Daily Quiz: the few quotes your server has set for today, each one a
  question (which book or film is this from, which quote is from this work, who said it, who wrote it, fill in the blank by typing or by choosing).
  After each answer you see where every option came from, with covers and portraits. Practice goes through your whole library for as long as you
  like and lets you skip. An answer given with no network waits on the phone and is sent later, counting for the day it was given. Under the cards
  are where you stand (remembered, forgetting, probably forgotten, unseen), a Shuffle button for one line at random, the quotes you saved on this
  day in earlier years, and your favourites, each with the portrait pills.
- Tags page: every tag with its colour, how many quotes wear it and its style, in Settings and under the Tag chip in the library ("Manage
  tags"). Rename a tag, change its colour and style, make a new one, delete it, or long-press several and merge them into one. A change is made
  on your server and on every quote on the phone together, so the next sync has nothing to settle; with no server the phone's quotes are still
  changed, and it says the server was not. Tap a tag to read the quotes that wear it.
- A fuller Statistics page: an activity calendar of the last half year (what you saved, answered in the quiz and practised, with a tap on any
  day), where your quotes stand on the forgetting curve, highlight tiles with covers and faces (most annotated, most quoted, most favourited
  person, best remembered, most forgotten), a timeline by year or decade, a breakdown of authors, books, series, films, shows, directors,
  actors, characters and speakers with portraits and a bar for how well each is remembered, and a chart of your highlight colours. A name or a
  tag opens the quotes behind it.
- Anthologies are complete: drag passages into order (or use Move up and Move down), write your commentary before a passage, add headings with words
  under them, group passages by book, person or character, and choose what each passage shows (who it is by, the book, your commentary, the colour
  edge, where in the work, the date). Give an anthology a cover, an epigraph and a dedication. Fill it from a search: everything, a book, a film, a
  tag, an author, a colour, a shelf, your favourites or a stretch of dates, with a preview first and an option to keep adding as new quotes arrive.
  Passages you take out can be put back from Taken out, and the whole anthology can be saved or sent as a Markdown file or an EPUB book.
- Boards in full: a board has its own page with its picture, what it is for and its quotes, which you can sort (newest, oldest, A to Z, who said it,
  colour, favourites first) and group (who said it, language, colour). Give a board a picture and a description, say what kind it is (proverbs,
  speeches, letters, essays) and, for proverbs, which languages. Hide a board you do not file on, and put the boards in the order you want: the
  filing lists follow that order and leave out hidden boards. Add the server's starter proverbs to a proverb board in the language you choose.
  Everything the web sets on a board now shows here after a sync.
- Practise an anthology: open an anthology's menu and choose Practise to be quizzed on only its passages.
- Copy picture: the share picture can be copied to the clipboard and pasted into a chat or a note, as well as shared or saved.
- Add to anthology from any list: a quote in the library has a button for it (and a long press does the same), not only on the quote's own page.
- Portraits on the people pills: the round pill on a quote (the author of a book, the speaker, the character with the actor under their name) now
  shows the photo your server holds for them, as on the web, in the library, on the quote and on every card. A character shows its own picture,
  or the actor's if it has none. The photos are kept on the phone, so they are there without the server.

### Fixed
- The Quotes tab is the quote board again: it showed every quote, including the ones from your books and films. It now shows only quotes that
  belong to no work (a line from a speech, a proverb, something someone said), as on the web; the quotes of a book are in that book.
- The bottom bar no longer cuts words off: "Anthologies" was clipped on narrower phones or with large text. The labels are a little smaller, and
  when the bar is crowded only the open tab keeps its label.
- Signatures on the share picture: a signature your server keeps as a drawn (vector) picture, which is how most are stored, was left off the
  picture. It is drawn now. The share picture also takes the portraits and signature from the phone's own copy, so it can be made without the
  server, and a book's character can show its picture too.

## [0.6.0] - 2026-11-07

### Added

- People on the share picture: when your server has a photo of the author, the actor or the speaker, the picture shows small round portraits
  beside the name, or (Backdrop) the photo big and faded in from the edge behind the words. Swap changes which person comes first or which side
  they sit on. A film's quote can show the actor or the character (Actor / Character), and Signature puts the credited person's signature in the
  corner beside the Tippani mark. These choices are remembered, and the options appear only when the server has the pictures.

## [0.5.0] - 2026-11-07

### Added

- Boards stay the same on the phone and on the server: the boards you make here go up, the ones on your server (the Proverbs, Speeches
  and Others it starts with, and any you made on the web) come down, and a rename, a colour or a delete on one side reaches the other. The
  board a quote is filed on goes both ways too. When you delete a board here that has quotes, the server moves them to one of its other
  boards, since it will not leave a quote without one. If you change a board on both sides before a sync, the server's version is kept.
- Context from your server: a quote that is on the server has a Context section on its screen. Show where it comes from asks the server for what it stored
  around the quote in its source file (the paragraphs before and after, or a film's subtitle lines), with Show more before and after up to what is stored,
  and a note where the chapter or scene ends. It is asked for when you press it and is not kept on the phone.
- Author, actor and character chips: a quote shows the people on it as chips, as the web app does. A book's quote shows its author and who said it; a
  film's, show's or game's shows each character with the actor who plays them under the name (from the work's cast). They are in the Library list
  and on the quote screen, and pressing one shows the library for that name.
- Sync is lighter: it runs a few seconds after you change something, and once a day (when the app opens, comes back to the front, or the phone gets a
  network again, or once a day passes while it is open). The every-few-minutes timer and the retries are gone. A change that could not be sent waits and
  goes at the next opening, network or change, even after the app is closed.

### Changed

- Statistics, the Bin, Anthologies and Paired devices follow the new look: the numbers are cards, the bin and the lists are cards, and an empty
  Sync conflicts says so with an icon instead of a bare line.
- The picture of a quote is drawn as the web app draws it: Newsreader set on a card with a paper grain and a thin border, the Tippani mark and
  "made with tippani" at the foot, the author and work in the credit and the chapter in a small line beneath, tags as pills, your note in
  handwriting, and Bengali and Devanagari in their own fonts. You can choose Light or Dark and one of the web's eight materials (Manuscript, Film
  assembly, Office, School, Atelier, Bindery, Quarry, Atrium), and switch on the quote's colour as a stripe. Your choices are remembered. The
  file is 1280 pixels wide and as tall as the quote needs.
- A new look: the whole app is redrawn with its own type and shapes. Quotes are set in a serif (Source Serif 4) and the rest in Inter, both
  built in so they look the same on every phone. Quotes and works are cards (a work with no cover gets a lettered one in a colour taken from
  its title), the filters sit in one row of chips, Settings is grouped into blocks, empty lists say what to do, and bars, buttons, fields,
  dialogs and sheets share one rounded shape. The colours are still your phone's own.
- The app is laid out as the web app is: Library, Catalogue, Quotes and Anthologies, each with the web app's own icon, then Settings. The Library
  is your books, the Catalogue your films, shows and games, Quotes your quotes with their boards, and Anthologies is the collections on your server
  (it is there once the app can reach one). Each section reloads when something changes under it, from another section or from a sync. The
  Anthologies entry in Settings is gone; it is a tab now.
- What's new shows each change by a short header, not its details, and ends with a link to the full changelog on GitHub. It is in Settings, and the
  same short list is what you see after an update.
- The server is a section of Settings: the Server tab is gone. Settings now opens with a Server section (the address and whether it answers, Check
  again, pairing, paired devices, sync and the other things that need the server), and the app's own settings come after it, under App.

## [0.4.0] - 2026-11-07

### Changed

- After a page is read, you pick the passage right on the picture. Every word Tesseract found is drawn over the page: tap a word to take it or
  leave it out, drag a box across words to take them, or use Select all and Clear. The words you chose, in reading order (a word cut at a line's
  end mended, a gap on the page kept as a paragraph break), fill the text box, which you can still correct by hand. If the words' places cannot
  be had, you get the plain text as before.
- Scanning a page now starts with Straighten and crop. The app works out how the page is tilted and where the text is, and shows both: turn the
  picture with the slider or the nudge buttons (up to 15 degrees either way), and drag the corners of the frame to keep only the text. Auto
  works it out again, Reset starts over, and Use as is skips it. The page is read after it is straightened and cropped, which reads better.
- Scanning a page and speaking a quote are now on the Add a quote screen itself, under the words: Scan a page and Speak. What you scan or say
  goes into the words (after what is already there, so a second page does not wipe the first), where you can correct it before saving. The
  separate scan and microphone buttons on the Library and on a work's page are gone.

### Added

- Boards, on the phone: shelves for standalone quotes. Make, rename, colour and delete them from the Boards button in the Library (deleting a
  board keeps its quotes). File a standalone quote on a board from its form (a quote from a work stays with its work). In the Library, filter
  by a board, or by quotes on none, and turn on Group by board to see a heading over each board's quotes. Boards are in your backups. They do
  not sync with the server yet.
- A work's page now shows what your server knows about it: the description, genres, publisher, page count, ISBN and series, and the cast of a
  film or show or the characters of a book. It is fetched when you open the page (and again after a day), and kept, so it is still there
  without the server.
- Covers: a book's cover or a film's poster from your server now shows on the work's page and beside it in the Library's list of works.
  The picture is fetched once and kept on the phone, so it shows again without the server. For a work that is on the server, the menu on its
  page has Choose a cover, which sends a picture from your gallery to the server as the cover.
- Sync now runs by itself once a server is paired: when the app opens, when you come back to it, a few seconds after you change something, and
  every few minutes while it is open. If the server cannot be reached it tries again after 30 seconds, then a minute, two, five. You can turn
  it off in Settings > Sync with server, which also shows when it last finished and has Sync now.
- Sync conflicts has its own place: Settings > Sync conflicts, and a badge on the Library's top bar. When the same quote or work was changed on
  the phone and on the server, it waits there, untouched. Settle one, some or none whenever you like; the rest of your library keeps syncing in
  the meantime.
- A book, film or quote that is on both the phone and the server is now one item after the first sync, not two. Before, a work you typed here
  that your server already had (or the other way round) came down as a second copy. Now they are joined; if they differ you see both
  versions in Sync and choose.
- Deleting now syncs both ways. A quote or work you delete here is deleted on your server too (it sits in the server's bin for a while, and
  you can bring it back from Settings > Bin), and one you delete on the server is removed here at the next sync. If you changed it here after
  it was deleted there, it is kept and sent up again. If your server suddenly lists far fewer items than the phone knows (it looks wiped or
  restored from an old copy), nothing is removed here and the sync says so.
- The app has Tippani's own icon: the rust speech bubble with quote marks, as a normal launcher icon, an adaptive icon for round and
  squircle masks, and a single-colour version for Android's themed icons.
- One Share screen replaces the three share buttons on a quote. Choose the format (Picture, Plain text, Markdown, WhatsApp or Reddit),
  switch parts on or off (quote, translation, speaker, author, work, year, chapter, location, date noted, tags, your note; location, date
  and year start off, as on the web), and see exactly what will be sent. A picture can be light or dark and can be shared or saved; text can
  be edited by hand, shared or copied.
- Read aloud has settings (Settings > Read aloud): pick the voice, the speed and the pitch, and try them. By default the app now picks the
  best installed voice for each quote's language, preferring higher quality and online voices, which sound far less robotic than the
  basic one. The voices come from Android's own speech service; install more in Android Settings > Text-to-speech.

## [0.3.0] - 2026-11-06

### Added

- Look up details (needs your server): when you add or edit a work, Look up details asks your server what the title most likely is and
  offers the matches; pick one to fill in the title, the author and the year. The app holds no keys of its own: the server does the lookup.
- Bin (needs your server): Settings > Bin lists what you deleted lately on the server, with how many quotes went with a book, and lets you
  restore it, delete it for good, or empty the bin. Statistics shows the server's own numbers: quotes, books, films, shows, favourites, tags,
  your busiest month and top tags.
- Anthologies (needs your server): Settings > Anthologies lists the collections you keep on the server. Open one to read its passages and your
  commentary, share it as text, rename it, or take a passage out. Make a new one from there. From any quote that is on the server, Add to
  anthology puts it at the end of one you choose, or of a new one.

## [0.2.0] - 2026-11-06

### Added

- Open a quote to read it in full, as a card with your note, its tags and the work it is from. From there you can favourite it, edit it,
  delete it, share it as text, share it as a picture, or save the picture to a file. The picture is the card you see.
- A work's page shows how many quotes, chapters and favourites it holds, lists its quotes under chapter headings in reading order (or
  newest first), and can show only the favourites.
- Read: a work's quotes as one document to read straight through, with a text-size slider, translations and your notes switched on or off,
  and Share all.
- Read aloud: a quote is spoken in its own language (or its work's) with the phone's own voices, and the Read screen reads a whole work
  quote by quote. Nothing is recorded or sent. If the phone has no voice for the language, it says so.
- Scan a page: photograph a page (or choose a picture) and Tesseract reads the text on the phone, in English, Hindi or both. Hyphenated
  line ends are mended and a paragraph's lines are joined. You correct the text, then the quote form opens to say where it is from.
  The quote is marked as scanned. Nothing leaves the phone. The button is on the library and on each work's page.
- Say a quote: press the microphone and speak, in English, Hindi or Bengali; the words appear as you speak and you correct them before
  saving. The app keeps no recording. Your phone's speech service does the listening, and on some phones it sends the audio to Google.
- The app keeps a library of its own on the phone, so it works with no server. Works and quotes, with tags, colours, favourites,
  your notes, translations and where in the book each came from, are stored in the app, and searched by their words, the work's
  title and author, who said them, and their tags. A server is something you can add later, not a way in.
- The app opens on your Library: every quote and work, searchable by words, people, works and tags, with a Favourites filter and a tag
  filter. Add a quote or a work, open one to change or delete it, and give a quote its own colour. Deleting a work says how many
  quotes go with it first.
- Send your library to your server: in Settings, once the phone is paired, "Send library to server" adds the works and quotes that are only
  on the phone. It only adds: nothing on the server is changed or deleted, what is already there is not sent again, and if the connection
  drops the rest waits for the next try.
- Sync with your server: in Settings, once the phone is paired, "Sync with server" brings down what is new or changed on the server,
  sends up the changes you made on the phone, and never deletes anything on either side. If the same quote or work was changed in both
  places, nothing is changed for it: you see both versions side by side and choose, for that quote or that work, to keep the phone's or
  the server's. When there are several, you can keep the phone's or the server's for all of them, after a confirmation.
- Export your quotes as Markdown, all of them or one work's, to share or to save as a file. It is the same format Tippani's server
  imports, so a library made on the phone can be moved to a server later.
- Backups now carry that library. Restoring replaces the library and the settings with the file's, after saying so. A damaged
  backup is refused whole: nothing is restored from it, not even the settings.
- Pair this phone with your server: make a code in Tippani's Settings on a computer, type it in the app, and the phone gets a key it
  can use and you can take away. No password is typed on the phone. Settings lists your paired devices, marks this phone, and
  unpairs any other; the app tells you if the server unpaired it.
- A server log, for an admin, in Settings, with a search, a time window and the levels to show, and Copy and Share. It is the
  server's own log and is kept apart from the app's log (now called App log): the two never share a screen or a file.
- The app opens, asks your Tippani server what it is, and tells you whether this app and that server can talk. It remembers the
  server's address, and warns you before it keeps a plain http address outside your own network.
- It checks for a newer version of itself when it opens. When there is one, a message offers to download it, and Android's installer
  takes it from there.
- After an update, a short list of what changed appears once. The same list, for every version, is under What's new in Settings.
- A log of what the app did, in Settings, that you can read, copy or share. It never holds the key that pairs the phone or anything
  you wrote.
- Backup and restore of the app's settings: a copy kept on the phone and one in your Downloads folder, and a restore from either or
  from any file you choose.
