# lib/screens

The app's screens and the widgets they share. This list covers only the files for the Library and Catalogue works view; the other files have not been described here yet and should be added as they are touched.

| File | What it holds |
|---|---|
| `settings_screen.dart` | The Settings tab: the server's card, the three cards of tiles, the other sections and the search. ADR-0162. |
| `settings/` | The pages under it, the doors to the screens a row opens (`settings_doors.dart`), the search's list of where each setting is (`catalogue.dart`) and the row it lights (`settings_rows.dart`, `Marked`). |
| `library_screen.dart` | The Library, Catalogue and Quotes screens (one widget, by section). |
| `works_view.dart` | The works of a section: sort, group, list or cover wall, the lenses, dock and strip of filters (one row on a short page, ADR-0143), and the saved choices. |
| `work_filter_ui.dart` | The parts of the filters: lens row, dock, chip strip and the one sheet with every filter. ADR-0074. |
| `koreader_setup_screen.dart` | Settings > Connections > E-readers: the server address, Make a pairing code, the KOReader menu path, the steps ticked as the server hears them (read on open, Check again and pull-down, never on a timer) and the devices. `koreader_shelf.dart` is the book page's "Add to a KOReader shelf" list. ADR-0098. |
| `grimmory_gateway_screen.dart` | Settings > Connections > Grimmory: connect, libraries, Sync now, Disconnect, the sending switch, and the optional database setup ("Faster reading", ADR-0077), in the server's own words. ADR-0076. |
| `rating_marks.dart` | The ratings in a work's line (a star for the book, a headphone for the audiobook; solid gold is the reader's own, hollow grey is inherited) and the words that say whose they are. ADR-0075. |
| `rating_stars.dart` | The five half-star control; drawn hollow and grey when the rating shown is inherited. |
| `status_bar.dart` | The strip under a cover that shows where the reader is with a work, and the colour of each state. |
| `library_widgets.dart` | Quote and work tiles, and the chips under a work's title: the file types the server names, Notes only, and the ratings. |
| `refused_changes.dart` | Home's note of the changes made offline that the server would not take, and the message that says so as it happens. ADR-0146. |
| `shelf_row.dart` | A shelf card's cover, words and arrow; the words go under the cover where large text leaves them no room beside it. |
| `shelf_card.dart` | Where the reader is with a work, on the work's page. |
