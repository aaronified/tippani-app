# lib/widgets

Widgets shared by more than one screen. This README lists only the file added with ADR-0078; the folder's other files are not described here yet.

- `address_fields.dart`: `AddressFields` and its `AddressFieldsController`, the arr-style address questions (Host, Port (optional), Use HTTPS, and under Advanced the URL base) with the line that says a whole address can be pasted. Used by the Tippani connect screen, the Audiobookshelf screen and the Grimmory screen. Pasting a whole address into Host fills the other fields.
- `problem_note.dart`: `ProblemNote`, how a screen says something could not be done or read: a plain sentence in the danger colour, the server's own words behind Details, and Try again. `serverWordsOf` takes those words from an `ApiException` or a `ServerException`.
- `check_item.dart`: `CheckItem`, one line of a popup menu that picks a value: a tick and a rounded tint on the chosen one. Give its menu no `initialValue`.
- `colour_swatch.dart`: `ColourSwatch`, a colour to choose: a round dot, with a ring and a tick when chosen. Used by the board form, the staged quote and a tag's colour and style.
- `tag_mark.dart`: `TagMark`, a tag's colour in the shape of its style (sticker, banner, flyout, tape, reel), a plain dot with no style. A screen reader hears the style's name.
- `floating_button.dart`: `FloatingButton`, the page's add button ("Add a book", "Add a quote"), a small round one with its words as its tooltip, standing on the floating box shadow and the hairline the tab bar wears (ADR-0119, ADR-0128). A page's Scaffold places it with `FloatingButton.location`; a list whose rows carry buttons at their end puts Add in its top bar instead. `FloatingButton.worded` keeps the words on the button. `test/widgets/floating_button_rule_test.dart` fails on a `FloatingActionButton` anywhere else.
- `section_heading.dart`: `SectionHeading`, the heading over a section of Home (Continue listening, On this day, Favourites): small capitals in the accent colour, a count at the far end where there is one, and the same room above and below. `headingStyle` is the same type for the headings inside Home's cards.
