# ADR-0078: The connection forms ask for a host, an optional port and HTTPS, like the arr apps

- **Status:** Accepted. The owner, 9 December 2026, in this order:
  - "The app should ask the same questions that the arr does. For mariadb, tippani, and abs."
  - Asked whether the Tippani server and Audiobookshelf keep one address field or take the arr form: "Same".
  - "if i use the caddy https path, there is NO PORT". Then, on being shown a version that hid the port with HTTPS on: "People cannot have https with port?"
  - On the first mockup's note: "Today this is one field where you type http://192.168.0.75:3015. A pasted full address still works: pasting it into Host fills the port and the switch for you. This should be written in the form itself".
  - On pairing, asked which form the app should have: "Host, port, HTTPS switch and the code (Recommended)".
  - "The mockup is fine to build".

## Decided

1. **One address form for every web service.** A reusable `AddressFields` asks for **Host**, **Port (optional)** and **Use HTTPS**, and, under **Advanced**, an optional **URL base** for a service that lives under a path such as `/abs`. It is on the Tippani server's connect screen (Settings > Server > Your Tippani server), on the Audiobookshelf screen and on the Grimmory screen. The database setup in the Grimmory screen ([ADR-0077](ADR-0077-The-Phone-Sets-Up-Reading-Grimmorys-Database-With-Only-The-Administrator-Login-To-Type.md)) already asks for an address and a port, and has no HTTPS switch because a database has no web address.
2. **The port is always there and always optional.** An empty port adds nothing to the address: behind Caddy the reader types the host and leaves the port empty, and the address is `https://abs.example.net`. A reader whose HTTPS is on a port types it (`https://nas:8443`). A port that is the one the scheme already means (443 with HTTPS, 80 without) is dropped from the address, which is the same address. No default is shown or assumed. A first version hid the port when HTTPS was on; the owner's question showed that it would have locked out anyone running HTTPS on a port, so it was dropped.
3. **A whole address can be pasted, and the form says so.** The line under the fields reads: "You can paste a whole address here, such as https://abs.example.net or http://192.168.0.75:3015. The port and the switch fill in for you." Pasting (or typing a scheme into) Host splits it at once into the host, port, switch and path. Text with only a colon or a path in it waits until the field is left, so typing a port after the host does not jump to the Port field. Whatever is still in Host when the reader presses Connect is split then, so the address is right either way. A user name or password written into a pasted address is dropped.
4. **The address sent is the same as before.** The app joins the parts into the address string it always sent (`https://host`, `http://host:port`, with the path if any), so the server routes and the server's address rules ([Tippani ADR-0937](https://github.com/aaronified/tippani/blob/main/docs/wiki/ADR-0937-The-Server-Handles-The-Readers-Audiobookshelf-Itself.md), which allows plain `http` only to this machine and private networks) are unchanged and **no server release is needed**. A saved connection is split from what is stored and shown in the new form. The splitting and joining is pure Dart (`lib/settings/address_parts.dart`), tested with many address shapes both ways and round trips.
5. **Pairing keeps the code.** The phone pairs with a one-time code made in Tippani's web Settings, so no password reaches the phone and an account that signs in through Authelia (or any other OpenID provider) works. The owner chose "Host, port, HTTPS switch and the code": the address form is the connect screen and the code is the pairing screen after it, as they were. The mockup's first version showed a user name and password for Tippani on the owner's word that Tippani has them; that would have worked against the code pairing, and the owner then chose the code.
6. **Mistakes are said on the form and nothing is sent.** A host that cannot be one says "That is not a host", and a port that is not a number from 1 to 65535 says so under the port. The messages stay until the reader changes the field.
7. **The web page is unchanged.** The owner asked about the app; the web cards keep their single address field.

## What it costs

- The connect screen has two more controls than before, for readers who only ever typed `192.168.1.20:8124`. They can still paste exactly that into Host.
- Plain `http` is chosen by the switch, so a reader who pastes `192.168.1.20:8124` with no scheme gets the switch they had (on by default, as the old single field also took `https://` for a bare host). The screen's existing warning about plain `http` across the internet is unchanged.
- The new strings are in English and Bengali. The Bengali is the assistant's and has not been reviewed.
- The `lib/settings/` and `lib/widgets/` folders had no README; the new ones list only the files this decision added.

**It changes** the address fields of the connect screen, the Audiobookshelf screen and the Grimmory screen ([ADR-0076](ADR-0076-The-Phone-Sets-Up-The-Servers-Grimmory-In-Settings-Server-With-The-Rating-Scale-And-A-Switch-For-Sending.md)).
