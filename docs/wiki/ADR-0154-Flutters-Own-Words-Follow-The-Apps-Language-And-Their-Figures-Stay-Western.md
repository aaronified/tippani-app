# ADR-0154: Flutter's own words follow the app's language, and their figures stay Western

- **Status:** Accepted and built (issue #398). The owner, 26 December 2026: *"Add flutter's tranlsation pack."*
  Checked in tests and rendered pictures. **Not verified on a phone.**

## Decision

1. **The app loads `flutter_localizations`** and tells `MaterialApp` the app's language, not the phone's, so the text selection menu, the Back
   button's tooltip, the date picker and what a screen reader hears from Flutter's widgets are in the language of the rest of the screen. The
   app's own words are unaffected: they are `L10n`'s.
2. **A language Flutter has no words for keeps them English.** A server may hold a language the pack lacks.
3. **So does a language written right to left.** The interface is not mirrored, and giving Flutter such a locale would turn the whole app round
   with only its own words translated.
4. **The figures in those words are Western, in Bengali too**, which is how the app writes every number. Left alone, the pack numbers the date
   picker's days in Bengali digits and refuses a date typed in Western ones. `lib/l10n/flutter_words.dart` builds Flutter's own Material words
   over number and date formats that use 0 to 9.

## Why not

- **Writing Bengali for the handful of widgets in the app's own files.** The selection menu and the date picker are Flutter's; each would need
  replacing, and the next Flutter widget would arrive in English.
- **The pack's own Bengali digits.** A page would then mix two number systems: the date picker's days against the dates the app writes beside it.

## Consequences

The APK carries Flutter's translations and the `intl` package. A screen that asks `MaterialLocalizations` for a word now gets it in the app's
language; the app still writes its own dates and numbers itself.
