# readme_media

Makes the README's GIFs. `make.mjs` takes the frames `test/screenshots_test.dart` writes to `build/frames/<name>/`, dresses each in a
Samsung Galaxy S25 Ultra with [appscreen](https://github.com/yuzu-hub/appscreen) (a web page, driven headless on 127.0.0.1) and joins
them with ffmpeg into `docs/screenshots/<name>.gif`. The steps are at the top of `make.mjs`.
