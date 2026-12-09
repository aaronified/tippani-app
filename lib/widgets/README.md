# lib/widgets

Widgets shared by more than one screen. This README lists only the file added with ADR-0078; the folder's other files are not described here yet.

- `address_fields.dart`: `AddressFields` and its `AddressFieldsController`, the arr-style address questions (Host, Port (optional), Use HTTPS, and under Advanced the URL base) with the line that says a whole address can be pasted. Used by the Tippani connect screen, the Audiobookshelf screen and the Grimmory screen. Pasting a whole address into Host fills the other fields.
