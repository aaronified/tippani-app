# ADR-0169: The Audiobookshelf page and the Grimmory page share how a connection is run

- **Status:** Accepted and built. A refactor: no screen, word, order or request changed. Checked by the two pages' existing tests
  and by comparing the review gallery's pictures before and after; **not verified on a phone.**

Settings > Server > Audiobookshelf ([ADR-0046](ADR-0046-The-Server-Holds-The-Audiobookshelf-Sign-In-And-Is-Set-Up-From-A-Settings-Screen.md))
and Settings > Server > Grimmory ([ADR-0076](ADR-0076-The-Phone-Sets-Up-The-Servers-Grimmory-In-Settings-Server-With-The-Rating-Scale-And-A-Switch-For-Sending.md))
do the same things with a connection the server holds: read it, sign in, choose libraries, start a sync and say how it went. The
second page was written from the first, so reading, signing in, the library ticks and the following of a sync were there twice,
about two hundred lines word for word, and a change to one (what a press of Sync now says while it waits, say) had to be
remembered on the other.

**Decided.**

1. **`GatewayPage` (`lib/screens/gateway_page.dart`) is that part, once**: a mixin on the page's state that holds the sign-in
   boxes, the connection, the libraries and the messages, and runs load, connect, the library ticks, Sync now and the following
   of it. A page gives it its calls (`readStatus`, `sendConnect`, ...) and its own two sentences, and may hear of a connection
   read or made (`statusRead`, `connected`).
2. **`GatewayConnection` (`lib/api/gateway_connection.dart`) is what it reads of a connection**; `AbsConnection` and
   `GrimmoryConnection` implement it. A library to choose was one class already.
3. **Each page still draws itself and keeps what only it has**: its words, Disconnect (Grimmory's says what it left in the
   database), and Grimmory's ratings and database setup.

**Rejected.** One page widget with the other server's parts switched on by parameters: the two pages draw different cards in
different words, and the shared part is what they do, not what they show. A class both states extend: a mixin leaves `State`
as the only class either extends. Building the tokens from a prefix (`'app.$name.refused'`): `test/l10n/tokens_test.dart` reads
tokens as written, so each page says its own sentence.
