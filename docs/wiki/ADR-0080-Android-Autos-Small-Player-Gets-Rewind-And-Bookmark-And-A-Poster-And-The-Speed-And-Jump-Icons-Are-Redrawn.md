# ADR-0080: Android Auto's small player gets rewind and bookmark and a poster, and the speed and jump icons are redrawn

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a head unit**: Android Auto is not available on the build machine, so the owner checks it in the car after the release. The owner, 10 December 2026, checking 0.19.0 on their Android Auto, said these had been reported before and were not fixed:
  - "The speed button (1x, 2x etc) is very small compared to the others."
  - "The forward and backward buttons curl a little too much."
  - "The small screen doesn't have the bookmark, but the back and forward only (the forward was supposed to be replaced by bookmark)."
  - "New: the small screen (not the full screen android auto) doesn't show the poster."

**What was found.** Read from the Media3 1.8.0 sources (the version the app uses), not from a running car.

1. **The bookmark.** `ListenService` set a car layout (rewind and bookmark in the two slots) for each controller it recognised as a car, and the phone layout for the session as a whole. Media3 gives a **legacy** controller, which Android Auto is (it connects through the old media-browser service), only the **session-wide** button preferences, through the platform session's playback state. A set made for one controller never reaches it. So Android Auto always got the phone layout: rewind and forward. Media3 also ties the platform session to the notification controller: setting preferences for the notification controller replaces the session's. The two cannot differ through the session.
2. **The poster.** The now-playing item pointed at the cover by `file://` path (a downloaded book) or by the server's web address. Android Auto runs in another app and cannot open a file in this app's private folder, and the web path is not guaranteed to be readable by it. Media3 also loads the picture at full size and passes it on, and Audiobookshelf's covers can be several megabytes, which the small player has no room for. The full-screen player showed a poster from a different route.
3. **The speed icon.** The generator used one scale for all seven icons, set by the widest label ("1.75x" in 23 units), so "1x" was about 8 units wide and 6 tall in a 24-unit icon, a third the size of Tabler's. This is why it looked small.
4. **The jump icons.** They were Tabler's `rotate` and `rotate-clockwise`, whose arc runs about 330 degrees and ends in a square corner.

**What was decided.**

1. **The session carries the car's layout.** `ButtonPlan` (pure, tested) places the four buttons: for the car, rewind in the back slot and bookmark in the forward slot, the forward jump and the speed in the overflow; for the phone, the two jumps in their slots and the speed and bookmark in the overflow. The session-wide preferences, and so what Android Auto reads, are the car's. The phone's notification is built by `PhoneLayoutNotificationProvider`, which wraps Media3's provider and gives it the phone layout whatever the session carries, so the notification keeps rewind and forward.
2. **The one cost.** Android 13 and later draw the lock screen and quick-settings media controls from the platform session's state, which is now the car's layout. So those controls show rewind and bookmark, not rewind and forward. The notification itself is unchanged. If the owner would rather have the forward jump there, the layout is one line in `ButtonPlan.sessionWide()` and the small player goes back to rewind and forward.
3. **A poster Android Auto can open.** `ArtworkProvider` is a read-only content provider (`content://<app>.artwork/cover/<book id>`) that serves the poster the app already keeps (a downloaded book's, or the one kept for continuing), made at most 512 pixels on the long side as a JPEG in the cache folder. The chapter items point at it. It is exported because Android Auto is another app; it serves covers only, by a book id made of letters, digits, underscore and dash, and nothing else. The poster of the book that is playing is fetched from the server if it is not on the phone yet; another book's is served only if it is already kept, because fetching one replaces the one kept for continuing. A book with no cover has no artwork, as before.
4. **The speed icons fill their own box.** Each is scaled so the text fills up to 21 units wide and 15 tall, set 12 percent narrower than Inter draws it so the long labels can be taller. "1x" and "2x" are now about 17 by 15, as big as Tabler's; "0.75x", "1.25x" and "1.75x" are about 20 wide and 7 tall, nearly three times their old height. The generator prints each icon's measured size.
5. **The jump icons curl less.** A 250-degree arc with a gap at the top and a small open arrowhead, in Tabler's outline style (2 wide, round caps, 24-unit viewport, radius 8), made by `tool/gen_jump_icons.py` for the notification and the widget.

**What could not be verified, and what to look for in the car.**

- **The small player:** rewind and bookmark, and no forward. Pressing the bookmark should add one and fill the icon. The forward jump and the speed should be in the overflow (the three dots) of the full-screen player.
- **The poster:** it should show on the small player and on the full-screen player, for a downloaded book and for a streamed one. A streamed book's poster arrives a second or two after the book starts, because it is fetched first.
- **The speed button:** it should be as big as the others and readable.
- **The jump arrows:** they should have a clear gap at the top.
- **The phone:** the notification should still have rewind and forward in its slots. The lock screen on Android 13 and later will show rewind and bookmark (decision 2).
- **Media3's slot rules differ between Android Auto versions.** If the small player still shows the old buttons, the reservation extras `EXTRAS_KEY_SLOT_RESERVATION_SEEK_TO_PREV` and `_NEXT` are the next thing to look at.

**Tests.** `ButtonPlanTest` (the placement for car and phone, every button once, the session-wide layout is the car's) and `PosterSizeTest` (decode size, fitting to 512 pixels with the shape kept and never enlarged, and which ids are poster addresses). The icons are checked by measuring their generated size.

**Changes.** The speed and jump icons from [ADR-0038](ADR-0038-Every-Symbol-Comes-From-Tabler-Icons.md) (the custom buttons keep their own pictures) are redrawn; the session's button layout from the Android Auto work in [ADR-0036](ADR-0036-Listening-Is-Native-And-The-Audiobookshelf-Sign-In-Lives-In-The-Keystore-Vault.md) is corrected.
