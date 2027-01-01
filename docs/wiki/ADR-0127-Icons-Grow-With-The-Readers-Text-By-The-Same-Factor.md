# ADR-0127: Icons grow with the reader's text, by the same factor

- **Status:** Accepted and built. Amends the single icon scale (`lib/theme/icon_sizes.dart`, checked by
  `test/theme/icon_scale_test.dart`). Review finding F-038 (issue #271: at 150% text "icons and button glyphs do not scale with text").
  The owner delegated the choice between this and keeping the icons fixed.

## Decision

1. **Every icon is a step of the one scale times the text scale it is drawn among.** The theme's icon theme sets Flutter's
   `applyTextScaling`, so at 150% text a 24 dp icon is drawn at 36, a 16 dp chip icon at 24, and every neighbour grows by the same
   factor: the scale is still one set of sizes on any screen, and a glyph keeps its weight beside its label instead of shrinking to a dot
   next to large words. Buttons, chips and list rows grow around their glyph as they already do around their words.
2. **The tab bar's icons follow its words.** Material holds the tab bar's labels to 130% (`_barLabelMostScale`), and the bar's icons are
   drawn at that same 130%, so within the bar a glyph and its label stay in step.
3. **A chip's glyph slot grows with its glyph.** The theme held a chip's leading slot at 22 dp, so a grown glyph spilled onto the
   chip's edge. `forTextScale` (`lib/theme/app_theme.dart`), applied where the app sets the reader's text scale, widens the slot to the
   grown glyph plus the same air (30 dp at 150%), so `chip_look_test`'s rule (the glyph close by its word, not crowding the edge) holds
   at 150% unchanged. The width grows in full; the height stops at the chip's row, 32 dp or the label's line where that is more, because
   a slot with no avatar in it fills the height it is let and Material asserts that it is no taller than the row (issue #355). The share
   screen's own tick slot grows the same way.
4. **The rule and its test change together.** `icon_scale_test.dart` now reads, for each icon, the text scale where it is drawn and
   accepts only a step of `IconSizes` times that factor; it gained a run of the library, a work page and Settings at 150% text, which
   fails while icons stay at their normal-text size.

## Rejected

- **Fixed icons with larger touch boxes**: the complaint was what the glyph looks like beside large words, which a bigger box around
  the same small glyph does not change.
- **A separate capped factor for icons**: Flutter scales an icon by the same text scaler the words use, so a cap would mean a second
  size helper at every one of the hundred icon sites, and two factors on one screen is the mismatch the single scale exists to prevent.
- **Scaling only some icons** (buttons but not list rows): neighbours would be drawn at different sizes, which the single scale forbids.

## Costs

At very large text (the app's own 200% on top of the phone's largest font) icons grow as large as the words do, so a top bar of
actions fits fewer of them before they move into the menu.
