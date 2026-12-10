# listen/widget

The home-screen widgets for audiobooks. Classic `AppWidgetProvider` and `RemoteViews`, no Glance or Compose. They draw from local data (the engine's snapshot when the service runs, the native store when it does not), so they work with the app closed.

| File | What it holds |
|---|---|
| `WidgetModel.kt` | The pure parts, with no Android types so a JVM test covers them: `WidgetText` (title and subtitle truncation, the clock for the toast), `WidgetStateFactory` (what to show: a loaded book, the last book, nothing, signed out), `WidgetAction` and `ActionRouter` (a button to engine calls, through the `WidgetEngine` interface), `UpdateThrottle` and `CoverSizing`. |
| `WidgetUpdater.kt` | Builds the `RemoteViews` and draws both widgets. Throttled, deduplicated, main thread only. |
| `WidgetCovers.kt` | Loads a cover off the main thread (file or http address), scales it to at most 256 px, rounds it and keeps it in `cacheDir/widget_covers` (20 files). |
| `WidgetProviders.kt` | `NowPlayingWidgetProvider`, `BookmarkWidgetProvider`, `WidgetActionReceiver` and `EngineAdapter` (wraps `ListenEngine` as a `WidgetEngine`). |

## The widgets

- **Now playing** (4x1, resizable sideways, on the home screen and the lock screen). It follows the Audiobookshelf app's widget (`MediaPlayerWidget` and `media_player_widget.xml` in advplyr/audiobookshelf-app, GPL-3.0 like this app): one accent block, the cover on the left, the author line over the title, jump back, play or pause and jump forward under them, and the app's small mark in the corner. Ours adds the chapter on the author line ("Chapter 3 · J. R. R. Tolkien") and a Bookmark button. The cover is the book's, or the app icon when there is none (as Audiobookshelf does).
  - Nothing loaded: the last book from the store with Play. Play restores it paused, then plays, as the `resume` call of `ListenChannel` does.
  - No account: "Open Tippani to sign in". Signed in with no book: "Nothing playing".
  - Tapping the cover, the text, the corner mark or the empty space opens `MainActivity`.
- **Bookmark** (4x2, resizable). The book (cover, "chapter · author", title), one big Bookmark button, and under it the last bookmark made on this phone: "3:42:10 · Chapter 14: “words”", the words once the clip has been put into words (`WidgetText.lastBookmark`, read from the clip store, so it shows with the app closed). It replaced a 1x1 button; a 1x1 already on a home screen becomes this one. Pressing the button The bookmark is made by `ListenEngine.addBookmark`, the same call as the Android Auto Bookmark action: the row is written to the local queue first, a second press in the same second replaces the first, and an offline press is sent later. The button's icon becomes a filled bookmark for about two seconds and a Toast says "Bookmarked at 4:07". It never starts the service: with none running the Toast says nothing is playing.

## The two looks

Settings, Listening, Widgets, "Transparent monochrome widgets" (`widgetMonochrome`, sent with `setSettings`, which redraws the widgets). Off: the accent block (`widget_strip_background`) with the colour of `widget_strip_on`. On: no background (`widget_transparent`) and white marks that carry a faint shadow so they read on any wallpaper. The cover is never tinted. The look is set in `WidgetUpdater.style` (background, text colours, `setColorFilter` on the icons), not in the layouts, so both looks use one path.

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

`res/values/widget_colors.xml` holds fixed fallbacks, `values-night` the dark ones. `values-v31` and `values-night-v31` point the same names at the system's dynamic palette (`@android:color/system_*`), so Android 12 and later follow the wallpaper. The strip and the Bookmark widget sit on `drawable/widget_strip_background.xml` (16 dp corners) and `drawable-v31/widget_strip_background.xml` (`@android:dimen/system_app_widget_background_radius`), coloured `widget_strip_bg` with `widget_strip_on` marks. The icons are Android vector drawables, `ic_widget_play`, `pause`, `replay`, `forward` (a ring with the jump length inside, one for each length the settings offer, `ic_widget_replay_<n>` and `ic_widget_forward_<n>`, chosen by `JumpIcons` from the stored setting each time the widget draws), `bookmark` and `bookmark_filled`; they are Tabler Icons (MIT), made from its SVGs: the `filled` and `outline` sets, same names as in the app. Strings are `widget_*` in `res/values` and `res/values-bn`.

The picker preview is a `previewLayout` (Android 12 and later) and a static `previewImage` (a vector drawable) in `res/xml/widget_*_info.xml`.

## Limits

- A widget cannot clip its cover to a rounded shape, so the corners are drawn into the bitmap.
- The pending intents do not change with the jump amounts: the labels say "Jump back" and "Jump forward", not the seconds.
- The widgets were built and unit-tested, not run on a device. See the PR for the checks the owner runs.
