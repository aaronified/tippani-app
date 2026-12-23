# lib/widgets

Widgets shared by more than one screen. This README lists only the file added with ADR-0078; the folder's other files are not described here yet.

- `address_fields.dart`: `AddressFields` and its `AddressFieldsController`, the arr-style address questions (Host, Port (optional), Use HTTPS, and under Advanced the URL base) with the line that says a whole address can be pasted. Used by the Tippani connect screen, the Audiobookshelf screen and the Grimmory screen. Pasting a whole address into Host fills the other fields.
- `problem_note.dart`: `ProblemNote`, how a screen says something could not be done or read: a plain sentence in the danger colour, the server's own words behind Details, and Try again. `serverWordsOf` takes those words from an `ApiException` or a `ServerException`.
- `floating_button.dart`: `FloatingButton`, the page's add button ("Add a book", "Add a quote"), a small round one with its words as its tooltip, standing on the floating box shadow and the hairline the tab bar wears (ADR-0119, ADR-0128). A page's Scaffold places it with `FloatingButton.location`; a list whose rows carry buttons at their end puts Add in its top bar instead. `FloatingButton.worded` keeps the words on the button. `test/widgets/floating_button_rule_test.dart` fails on a `FloatingActionButton` anywhere else.
