# ADR-0068: Translate is a press on the quote, and the server does the work

- **Status:** Accepted. The owner, 7 December 2026: "On-device translation", then, after the licence and size findings: "Go with LibreTranslate and those limits. But disable libretranslate by default and make it an engine that will only run on demand, and only for the pair in question."

**Decided.** A quote with no translation, whose language the app can name, shows a Translate button under its Translation row, only when the paired server advertises the `translate` feature. Pressing it sends the words to `POST /translate` on the reader's own server (Tippani server ADR-0948) and keeps the answer as the quote's translation: stored on the phone, synced like a typed one, and editable. The target is the reader's own language, or English when the quote is already in it. Nothing is translated unless a reader presses; nothing runs in the background.

Admins get Settings > Server > Translation: one switch, `PUT /admin/translate`. It is off by default, it cannot be switched on where the server has no engine installed (the screen says what to install), and switching it refreshes the capabilities so the quote popup sees the change at once.

**Why the server.** The only on-device engine that reads Bengali well is Google's ML Kit, which the app's licence rules exclude (ADR-0002, ADR-0004), and a bundled model would add hundreds of megabytes to every install. The server already runs on the reader's own machine, loads the engine only for the request, and remembers answers.

**Instead of.** A button on every quote (an engine start per quote); translating on save or on import (background work nobody asked for); a public translation service (the reader's quotes sent to a third party).

**Costs.**

- Needs a server at API revision 19 or later, with an engine installed and switched on; otherwise there is no button.
- The first press for a language pair is slow: the server downloads that pair's models. A busy engine answers "try again shortly".
- Languages are matched from the quote's free-text language field by a short table of names and two- or three-letter codes. A language outside it gets no button.
- The real LibreTranslate was not run end to end when this was written; the tests use a stand-in server.
