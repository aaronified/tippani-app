# lib/settings

Settings the app keeps and the rules around them. This README lists only the file added with ADR-0078; the folder's other files are not described here yet.

- `address_parts.dart`: `AddressParts`, a service address as the connection forms ask for it (host, optional port, HTTPS, URL base). `parse` splits a typed, pasted or stored address into those parts; `address` joins them back into the address the app has always sent. An empty port adds nothing, so behind a proxy the address is `https://host`. Pure Dart, tested in `test/settings/address_parts_test.dart`.
