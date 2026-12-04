# ADR-0054: An admin fetches the speech models to the server from a settings screen

- **Status:** Accepted. The owner, 4 December 2026, on the mockup of Settings > Server > Speech models: "Looks right, build it (Recommended)". It follows the server's decision that the server holds the models and an admin fetches them ([Tippani ADR-0941](https://github.com/aaronified/tippani/blob/main/docs/wiki/ADR-0941-The-Server-Holds-The-Speech-Models-And-Phones-Download-Them-From-It.md)) and the phone's own download in [ADR-0052](ADR-0052-Tippanis-Own-Model-Is-Downloaded-From-The-Server-And-Run-By-sherpa-onnx.md).

**Decided.**

1. **A Speech models row in Settings > Server**, next to Audiobookshelf, opens `lib/screens/speech_models_admin_screen.dart`. It shows one card per model the server lists (`GET /models/speech`, through the existing `SpeechModelsApi`): English small (tiny.en) and English larger (base.en), each with a pill (Not on the server, Fetching, Ready, Failed), its size and a one-line note.
2. **An admin has the buttons.** Fetch to server (`POST /admin/models/speech/{id}/fetch`) on a model that is not there or failed, and Remove from server (`DELETE /admin/models/speech/{id}`) on a ready one, with no question first: phones that already have a model keep it, and it can be fetched again. Whether the account is an admin is `AppController.isAdmin` (from `/auth/me`), as for the other administration screens. A reader who is not an admin sees the same states and the words "An admin has to fetch it", and no button.
3. **Per model, not both at once.** An admin can fetch the small model only and save the disk of the larger one. The screen says both together use about 265 MB of the server's disk and are left out of backups.
4. **Nothing locks.** A button press changes the card at once (Fetching, or Not on the server), the request goes out, and the list is read again quietly; a second press on a model whose request is still running is ignored. No button is greyed ([ADR-0041](ADR-0041-List-Actions-Never-Lock-The-Screen.md)).
5. **Fetching is watched, quietly.** While any model is Fetching the list is read again every four seconds; when none is, nothing is read. A failed quiet read keeps what is shown.
6. **Messages stay, in the server's words.** A refused action puts the server's own text under its card and it stays until the next action on that model: offline mode (503), not an admin (403), being fetched (409 on remove). A model that failed shows the server's reason (a failed checksum, for one). If the server gives a 503 with no words the screen says it is in offline mode; a 403 with none says only an admin can do this.
7. **The `speech-models` feature gates the screen.** A server without it gets "Your Tippani server is too old for this. Update it to 3.13 or newer", and the app makes no call.
8. **Stop and View job are left out.** The server has no route to stop a fetch (the job can be stopped from the server's own Jobs list), and the model list does not carry the job's id, so the screen cannot open its job. The fetch is still a job on the server with a log.

**Why.** A model reaches a phone only after an admin has fetched it, and until now that needed the server's web page. An admin with the phone in hand can do it where the phones are asked to download from, and a reader who finds Download says "an admin must fetch it" can see the same state and who has to act.

**Rejected.** A confirmation before Remove: it costs a tap and undoes nothing that matters, because the phones keep their copy. A Stop button that cancels the server's job through the general jobs route: the id is not known here, and guessing the newest `models.fetch` job would stop the wrong thing sooner or later. A progress percentage: the list carries only a state and a message.

**Costs.**

- The progress bar while Fetching has no figure, and the card shows whatever message the server gives. There is no way to stop a fetch from this screen.
- The disk figure (265 MB) and the two names are written into the app, so a third model the server learns to list shows its id and its own size but no note, and the 265 MB is then wrong.
- The Bengali strings (`app.speech_admin.*`) are not yet reviewed by a Bengali reader.
- A fetch started on another device shows here only on the next read, up to four seconds late once any model is Fetching, and not until the screen is opened otherwise.
- Not tried against a real server or on a device: the tests use a stand-in for the routes.
