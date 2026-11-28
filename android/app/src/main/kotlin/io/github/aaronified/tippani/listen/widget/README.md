# listen/widget

The home-screen widgets for audiobooks. Classic `AppWidgetProvider` and `RemoteViews`, no Glance or Compose. They draw from local data (the engine's snapshot when the service runs, the native store when it does not), so they work with the app closed.

| File | What it holds |
|---|---|
| `WidgetModel.kt` | The pure parts, with no Android types so a JVM test covers them: `WidgetSizing` (wide or compact layout from the size), `WidgetText` (title and subtitle truncation, the clock for the toast), `WidgetStateFactory` (what to show: a loaded book, the last book, nothing, signed out), `WidgetAction` and `ActionRouter` (a button to engine calls, through the `WidgetEngine` interface), `UpdateThrottle` and `CoverSizing`. |
| `WidgetUpdater.kt` | Builds the `RemoteViews` and draws both widgets. Throttled, deduplicated, main thread only. |
| `WidgetCovers.kt` | Loads a cover off the main thread (file or http address), scales it to at most 256 px, rounds it and keeps it in `cacheDir/widget_covers` (20 files). |
| `WidgetProviders.kt` | `NowPlayingWidgetProvider`, `BookmarkWidgetProvider`, `WidgetActionReceiver` and `EngineAdapter` (wraps `ListenEngine` as a `WidgetEngine`). |

## The widgets

- **Now playing** (4x2 by default, resizable). Cover, title, "chapter · author", jump back, play or pause, jump forward and Bookmark. Below 200 x 90 dp (about 2x2) the compact layout is used: cover, play or pause, title and Bookmark. The choice is made on every redraw from `OPTION_APPWIDGET_MIN_WIDTH` and `MIN_HEIGHT`, and `onAppWidgetOptionsChanged` triggers one.
  - Nothing loaded: the last book from the store with Play. Play restores it paused, then plays, as the `resume` call of `ListenChannel` does.
  - No account: "Open Tippani to sign in". Signed in with no book: "Nothing playing".
  - Tapping the cover, the title or the empty space opens `MainActivity`.
- **Bookmark** (1x1). One button. The bookmark is made by `ListenEngine.addBookmark`, the same call as the Android Auto Bookmark action: the row is written to the local queue first, a second press in the same second replaces the first, and an offline press is sent later. The icon becomes a filled bookmark for about two seconds and a Toast says "Bookmarked at 4:07". It never starts the service: with none running the Toast says nothing is playing.

## How a tap is handled

Each button is an explicit, immutable `PendingIntent.getBroadcast` to `WidgetActionReceiver` (not exported). The receiver calls `ListenHub.withEngine`, which runs the action on the engine or starts `ListenService` first. A tap on a widget lets the app start its service from the background on Android 12 and later; if the system refuses anyway (an exception from the start), the receiver opens the app instead. Play, jump back and jump forward with nothing loaded and nothing to restore also open the app.

## When it redraws

No timers poll and the playing position is not shown. A redraw happens:

- when `ListenService`'s emitter reports a change in what the widget shows (book, chapter, playing, bookmarked). The emitter fires every second while playing; `WidgetUpdater.onSnapshot` compares the state and ignores a repeat.
- when the service is destroyed (the widget falls back to the last book);
- on `ACTION_APPWIDGET_UPDATE` and on a resize;
- when a cover has finished loading;
- twice per bookmark confirmation: at once, and about two seconds later to show the outline again. The second one is a single delayed call. If the process is gone by then, the icon returns to normal at the next redraw.

Redraws are limited to one a second. One that arrives sooner is held for the rest of the second and drawn once (a single wait, not a retry loop).

The hooks outside this folder are in `ListenService`: the emitter line and a refresh in `onDestroy`.

## Colours, icons and strings

`res/values/widget_colors.xml` holds fixed fallbacks, `values-night` the dark ones. `values-v31` and `values-night-v31` point the same names at the system's dynamic palette (`@android:color/system_*`), so Android 12 and later follow the wallpaper. The background is `drawable/widget_background.xml` (16 dp corners) and `drawable-v31/widget_background.xml` (`@android:dimen/system_app_widget_background_radius`). The icons are Android vector drawables, `ic_widget_play`, `pause`, `replay`, `forward`, `bookmark`, `bookmark_filled` and `book`; they are not Tabler. Strings are `widget_*` in `res/values` and `res/values-bn`.

The picker preview is a `previewLayout` (Android 12 and later) and a static `previewImage` (a vector drawable) in `res/xml/widget_*_info.xml`.

## Limits

- A widget cannot clip its cover to a rounded shape, so the corners are drawn into the bitmap.
- The pending intents do not change with the jump amounts: the labels say "Jump back" and "Jump forward", not the seconds.
- The widgets were built and unit-tested, not run on a device. See the PR for the checks the owner runs.
