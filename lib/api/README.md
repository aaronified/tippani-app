# lib/api

How the app talks to the Tippani server.

- `api_client.dart`: `ApiClient`, the signed-in HTTP client (`getJson`, `getJsonLive`, `postJson`, `putJson`, `delete`) and `relay` (any method; the answer is JSON, or null when it is empty or not JSON, for the Audiobookshelf gateway) and `ApiException`, which carries the server's own words.
- `capabilities.dart`: the version handshake. `Capabilities.has('feature')` is how a screen learns whether the server can do something; `hasRatings` is the `ratings` feature (the reader's ratings of a book and its audiobook, ADR-0075).
- `grimmory_gateway.dart`: the server's routes for the reader's Grimmory: connect, disconnect, choose libraries, sync now, and the two ratings settings (how many stars Grimmory counts to, and whether the server sends to it), with the server's own words for both (ADR-0076).
- `abs_gateway.dart`: the server's routes for the reader's Audiobookshelf: connect, disconnect, choose libraries, sync now, and a short-lived token for the audio, downloads and covers that still go straight to Audiobookshelf (Tippani ADR-0938, ADR-0939). Never cached. `lib/screens/abs_gateway_screen.dart` (Settings > Server > Audiobookshelf) is the one screen that connects, chooses libraries, syncs and disconnects through it.
- `cached_read.dart`: the one way a screen loads what the server holds: the phone's copy first, then the server's answer.
- `offline_cache.dart`: the phone's kept copy of server answers.
- `offline_writes.dart`: writes queued while the server cannot be reached, sent when it can. `hasPending(path)` says whether a change to a path still waits, which the sync asks before it takes the server's rating of a book (ADR-0075).
- `server_call.dart`: turns a failed server call into words for the reader (`ServerException`).
- `speech_models.dart`: the server's routes for Tippani's own speech models (`GET /models/speech`, and the files with `Range`), the `speech-models` capability and the model ids. Never cached ([ADR-0052](../../docs/wiki/ADR-0052-Tippanis-Own-Model-Is-Downloaded-From-The-Server-And-Run-By-sherpa-onnx.md)). `ApiClient.getStream` is its way of reading a file too big for memory. The admin-only `adminFetch` (`POST /admin/models/speech/{id}/fetch`) and `adminRemove` (`DELETE /admin/models/speech/{id}`) are used by `lib/screens/speech_models_admin_screen.dart` (Settings > Server > Speech models, [ADR-0054](../../docs/wiki/ADR-0054-An-Admin-Fetches-The-Speech-Models-To-The-Server-From-A-Settings-Screen.md)).
