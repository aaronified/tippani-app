# ADR-0044: The app icon has no shape behind the logo

- **Status:** Accepted. The owner, 30 November 2026: the icon "still has a black background around the tippani logo"; then "Why did you still make the logos with these circular background patches? I told you not to use those and instead be transparent"; after a redraw, "you think these are the same logo?"; and "ok, go ahead" on the cleaned version.

**Decided.** The launcher icon is the owner's own logo on a transparent background, with no plate, circle or fill behind it.

1. **No adaptive icon.** An Android adaptive icon always draws a filled shape behind the logo, and a transparent background is rendered black by many launchers. So `mipmap-anydpi-v26/ic_launcher.xml`, the background colour and the foreground layers are removed, and the plain `ic_launcher.png` in each density is used. The widgets keep using `@mipmap/ic_launcher` and `@mipmap/ic_launcher_monochrome`.
2. **The logo is traced, not redrawn.** `tool/clean_icon.py` takes the biggest copy of the owner's logo (432 px, in git history at 0.14.2), cuts out its three colours, blurs and cuts each at its middle to round off the jitter, draws them flat at four times the size and shrinks them. The shapes are the owner's; only the wobble and blur in the edges are taken out. The five densities are 48, 72, 96, 144 and 192 px.

**Why.** The first fix (0.14.2) gave the adaptive icon a cream background, which is the patch the owner did not want. Redrawing the logo as a vector produced a different logo, which the owner rejected, so the cleanup works from their image.

**Costs and limits.** Without an adaptive icon, a launcher that insists on its own shape may still put a plate behind the icon; nothing in the app can prevent that. The straight sides of the original wobble slightly and the trace keeps some of it. Not every Android 13 launcher applies a themed icon to a plain PNG.

See also [ADR-0038](ADR-0038-Every-Symbol-Comes-From-Tabler-Icons.md), which covers the app's in-app symbols, not the launcher icon.
