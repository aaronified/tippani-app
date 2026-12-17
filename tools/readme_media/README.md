# readme_media

Makes the README's pictures. `make.mjs` takes the frames `test/screenshots_test.dart` writes to `build/frames/<name>/` and makes:

- `docs/screenshots/{library,listen,quotes}.gif`: each frame dressed in a Samsung Galaxy S25 Ultra with
  [appscreen](https://github.com/yuzu-hub/appscreen) (a web page, driven headless on 127.0.0.1), joined with ffmpeg.
- `docs/screenshots/hero.jpg`: a still. `hand.jpg` (a phone held in a hand, CC0) with `build/frames/hero/00.png` laid over the phone's screen through
  the perspective its four corners give, the words beside it. appscreen has no hand to hold its phone, so this one is not appscreen's.

What the frames already carry when they arrive, since appscreen adds neither:

- Android's status bar and gesture handle, drawn over every screen by `test/support/system_bars.dart` (the test tells the app how much room they take).
- Covers and posters: the demo library (`test/support/demo_library.dart`) is public-domain books and silent films, their pictures in
  `test/fixtures/covers/`. A new one is a 320-pixel-wide JPEG there, a line in `demoWorks`, and a row in `docs/screenshots/CREDITS.md` with its maker,
  licence (public domain or CC0 only) and source; `test/demo_covers_test.dart` fails on a cover with no credit.

To use another photograph for the hero, replace `hand.jpg` and give `photo.screen` in `make.mjs` the corners of the phone's display in it, and take
the hero frame at that display's shape (`test/screenshots_test.dart`, "the hero still").

The steps are at the top of `make.mjs`. `JOB=hero` (or `library`, `listen`, `quotes`) makes one picture only.
