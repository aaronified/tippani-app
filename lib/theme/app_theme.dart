import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'package:flutter/foundation.dart' show mapEquals, visibleForTesting;

import 'danger.dart';
import 'elevation.dart';
import 'icon_sizes.dart';
import 'tabler.dart';
import 'theme_choice.dart';

import '../account/preferences.dart';
import 'material_surface.dart';
import 'materials.dart';

/// The face for the words of a quote, and for the large display lines: Source Serif 4 (SIL OFL, bundled).
const String quoteFont = 'SourceSerif4';

/// The face for everything else: Inter (SIL OFL, bundled).
const String uiFont = 'Inter';

/// How wide every dialog is, where the screen leaves the room for it (ADR-0132).
const double dialogWidth = 400;

/// A text button that stands on its own line under a page's text ("Try again", "Advanced"): its words start on the
/// page's left edge, like the text above them, rather than 12 in, where a text button's own padding puts them. It
/// keeps the 48 height a finger needs.
final ButtonStyle flushTextButton = TextButton.styleFrom(
  padding: EdgeInsets.zero,
  minimumSize: const Size(48, 48),
);

/// The grey of an empty field's words: between the outline and the small-print colour, so it is read and is not taken for
/// something already filled in.
Color _hint(ColorScheme scheme) => Color.lerp(
  scheme.outline,
  scheme.onSurfaceVariant,
  // a light page needs more of the ink to stay readable (4.5:1 on a field's fill)
  scheme.brightness == Brightness.light ? 0.4 : 0.25,
)!;

/// Tippani's look over whichever Material You colours the phone gave: shape, type, spacing and the way bars,
/// cards, inputs and dialogs sit. Colours are never chosen here, only taken from [scheme] (the owner's rule: the
/// phone's own colours, nothing else).
ThemeData buildTheme(
  ColorScheme phone, {
  MaterialLook look = MaterialLook.none,
}) {
  // The one place the danger red is settled (see [withDanger]): a dark theme's pale error is the accent's twin.
  final scheme = withDanger(phone);
  // A textured ground is painted by the page transition under every page, so the page's own scaffold lets it show.
  final ground = look.drawn('ground');
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: uiFont,
  );
  final text = _text(base.textTheme, scheme);
  // ADR-0118: every raised surface takes its elevation and shadow colour from one place.
  final b = scheme.brightness;
  final shadow = Elevation.shadow(b);
  final raised = Elevation.level(Lift.raised, b);
  final floating = Elevation.level(Lift.floating, b);
  final overlay = Elevation.level(Lift.overlay, b);
  const radius = 20.0;
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
  );
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: ground ? Colors.transparent : scheme.surface,
    shadowColor: shadow,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    // a colour is named: without one a bare Icon falls back to black, which is invisible on a dark surface
    // every icon grows with the reader's text by the same factor, so a step of the scale stays one size beside its
    // neighbours and in step with the words it sits by (ADR-0127)
    iconTheme: IconThemeData(
      size: IconSizes.standard,
      color: scheme.onSurfaceVariant,
      applyTextScaling: true,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        iconSize: IconSizes.standard,
        foregroundColor: scheme.onSurfaceVariant,
      ),
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ground
            ? GroundTransitions(
                const PredictiveBackPageTransitionsBuilder(),
                look,
                scheme.surface,
              )
            : const PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: const CupertinoPageTransitionsBuilder(),
      },
    ),
    // ADR-0119: the bar has no background of its own; the page runs under it and its controls float (ShellAppBar).
    // Its status bar icons are the theme's, named here: a clear bar would otherwise be read as a dark one, and light
    // icons put on a light page.
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: statusBarStyle(b),
      centerTitle: false,
      titleSpacing: 20,
      // a word at the end of the bar (Save, Done) keeps the side margin the title keeps, at any text size; with none,
      // large text pressed it against the edge of the screen
      actionsPadding: const EdgeInsetsDirectional.only(end: 8),
      titleTextStyle: TextStyle(
        fontFamily: uiFont,
        fontSize: 26,
        height: 1.2,
        color: scheme.onSurface,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: raised,
      shadowColor: shadow,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: shape,
      clipBehavior: Clip.antiAlias,
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      iconColor: scheme.onSurfaceVariant,
      titleTextStyle: text.titleMedium?.copyWith(color: scheme.onSurface),
      subtitleTextStyle: text.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    // A count is of things waiting (imports, checks), not a problem, so it wears the accent; a count that IS a problem
    // (sync conflicts) asks for the danger red itself.
    badgeTheme: BadgeThemeData(
      backgroundColor: scheme.primary,
      textColor: scheme.onPrimary,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withValues(alpha: 0.5),
      space: 1,
      thickness: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      // A WELL, not a patch of the page: the fill is the container above the dialog's own (a dialog is
      // surfaceContainerHigh, and a field filled with that vanished into it), with a hairline so it reads in light
      // and dark on any card.
      fillColor: scheme.surfaceContainerHighest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      // a field's help and its error are sentences: they wrap, where one line would cut them to "if you want to…"
      helperMaxLines: 4,
      errorMaxLines: 4,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.error, width: 2),
      ),
      // what an empty field says, a hint or a label resting in it, is greyer than anything typed there
      hintStyle: TextStyle(color: _hint(scheme)),
      labelStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.error)
              ? scheme.error
              : _hint(scheme),
        ),
      ),
      // once the label has risen it names the field, and is read as other small words are
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.error)
              ? scheme.error
              : states.contains(WidgetState.focused)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: WidgetStatePropertyAll(raised),
      shadowColor: WidgetStatePropertyAll(shadow),
      backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      // a hairline round it: in dark the pill and the bar it stands in are too close in tone to tell apart (A-094)
      side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
      hintStyle: WidgetStatePropertyAll(
        text.bodyLarge?.copyWith(color: _hint(scheme)),
      ),
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(Ti.arrowLeft),
      closeButtonIconBuilder: (_) => const Icon(Ti.x),
      drawerButtonIconBuilder: (_) => const Icon(Ti.menu2),
      endDrawerButtonIconBuilder: (_) => const Icon(Ti.menu2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      // Drawn by the shell surface the bar sits in (a plain one when the look has no material).
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.secondaryContainer,
      indicatorShape: const StadiumBorder(),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelMedium?.copyWith(
          fontSize: 11,
          letterSpacing: 0,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: s.contains(WidgetState.selected)
              ? scheme.onSurface
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: floating,
      focusElevation: floating,
      hoverElevation: floating,
      highlightElevation: overlay,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      // the floating tabs' hairline: a shadow alone cannot be seen on a dark page (FloatingButton casts the shadow)
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      extendedTextStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            shadowColor: shadow,
            iconSize: IconSizes.dense,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ).copyWith(
            // A button that cannot be pressed lies flat: its fill is a see-through tint, so a shadow under it
            // shows through as a cold grey slab with a blurred rim (Say a quote's Use this text, in light).
            elevation: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled) ? 0 : raised,
            ),
          ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        iconSize: IconSizes.dense,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        iconSize: IconSizes.dense,
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      // THE APP'S OWN BUTTON LOOK: an outline, as the outlined buttons and the segmented control wear. A chip on a sheet
      // is the sheet's own colour nearly, so with no outline an unchosen choice read as a plain word (the Shelf sheet).
      side: BorderSide(color: scheme.outlineVariant),
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.secondaryContainer,
      // a chip is a raised pill: it casts the same shadow as a card, chosen or not
      elevation: raised,
      pressElevation: raised,
      shadowColor: shadow,
      selectedShadowColor: shadow,
      labelStyle: text.labelLarge,
      iconTheme: const IconThemeData(size: IconSizes.inline),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      // the leading glyph's slot is as wide as the glyph: Material's is as wide as the label is tall, so a 16 dp glyph
      // stood in a box wider than itself and the word sat further from it than it sat from the chip's edge (F-057)
      // square, so a swatch or a face in the slot stays a circle; at larger text [forTextScale] grows it with the glyph
      avatarBoxConstraints: const BoxConstraints.tightFor(
        width: _chipSlot,
        height: _chipSlot,
      ),
    ),
    // a row of tabs floats on a pill under a bar's title (ADR-0119): a line under the row would cut across the pill
    tabBarTheme: const TabBarThemeData(dividerColor: Colors.transparent),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: text.labelLarge,
      ),
    ),
    dialogTheme: DialogThemeData(
      elevation: overlay,
      shadowColor: shadow,
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      // the text theme here carries weights and no sizes, so a title style taken from it drew at the fallback 14 sp,
      // smaller than the headings inside the dialog
      titleTextStyle: text.headlineSmall?.copyWith(
        color: scheme.onSurface,
        fontSize: 20,
        height: 1.3,
      ),
      // one width for every dialog, held inside the screen less its margins (ADR-0132)
      constraints: const BoxConstraints(
        minWidth: dialogWidth,
        maxWidth: dialogWidth,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      elevation: overlay,
      modalElevation: overlay,
      shadowColor: shadow,
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      // a hairline, as on the floating bars: on a dark page a sheet's shadow cannot be seen
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
    ),
    // Flutter cuts a message bar's shadow at the edge of the margin round it, so the shadow is the small one and the
    // margin under it is wide enough for it to fade out: with the floating lift's it ended in a straight grey edge.
    snackBarTheme: SnackBarThemeData(
      elevation: raised,
      insetPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: text.bodyMedium?.copyWith(
        color: scheme.onInverseSurface,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      // a menu opens below what was pressed, so it does not cover the button or the bar's title
      position: PopupMenuPosition.under,
      elevation: overlay,
      shadowColor: shadow,
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        elevation: WidgetStatePropertyAll(overlay),
        shadowColor: WidgetStatePropertyAll(shadow),
      ),
    ),
    sliderTheme: SliderThemeData(
      thumbShape: RoundSliderThumbShape(
        elevation: raised,
        pressedElevation: floating,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      circularTrackColor: Colors.transparent,
      color: scheme.primary,
    ),
  );
}

/// The status bar over a page in a theme of [brightness]: clear, with icons that read on the page and on the shadow at
/// its top edge (dark icons on a light page, light on a dark one).
SystemUiOverlayStyle statusBarStyle(Brightness brightness) =>
    (brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark)
        .copyWith(statusBarColor: Colors.transparent);

TextTheme _text(TextTheme t, ColorScheme scheme) {
  TextStyle? w(TextStyle? s, FontWeight weight, [double spacing = 0]) =>
      s?.copyWith(fontWeight: weight, letterSpacing: spacing);
  return t.copyWith(
    headlineLarge: w(t.headlineLarge, FontWeight.w700, -0.8),
    headlineMedium: w(t.headlineMedium, FontWeight.w700, -0.6),
    headlineSmall: w(t.headlineSmall, FontWeight.w700, -0.4),
    titleLarge: w(t.titleLarge, FontWeight.w600, -0.2),
    titleMedium: w(t.titleMedium, FontWeight.w600, 0),
    titleSmall: w(t.titleSmall, FontWeight.w600, 0.1),
    bodyLarge: t.bodyLarge?.copyWith(height: 1.45),
    bodyMedium: t.bodyMedium?.copyWith(height: 1.4),
    labelLarge: w(t.labelLarge, FontWeight.w600, 0.1),
    labelMedium: w(t.labelMedium, FontWeight.w500, 0.2),
    labelSmall: w(t.labelSmall, FontWeight.w500, 0.3),
  );
}

/// The faces the app carries, by the token the server keeps for them.
final quoteFaces = {
  'source-serif-4': 'SourceSerif4',
  'newsreader': 'Newsreader',
  'noto-serif-bengali': 'NotoSerifBengali',
  'noto-serif-devanagari': 'NotoSerifDevanagari',
};

/// The style for a quote's words: the serif, at [size], with room between the lines. What the reader set in
/// Settings applies: the size of quotes, their line height, and the face chosen for [language].
TextStyle quoteStyle(
  BuildContext context, {
  double size = 17,
  double height = 1.5,
  Color? color,
  FontStyle? style,
  FontWeight weight = FontWeight.w400,
  String language = '',
}) {
  final reading = readingOf(context);
  final leading = reading.quoteLeading;
  final token = reading.fontsByLanguage[language.trim().toLowerCase()];
  return TextStyle(
    fontFamily: quoteFaces[token] ?? quoteFont,
    fontSize: size * reading.sizeDisplay / 100,
    height: leading > 0 ? leading / 100 : height,
    fontWeight: weight,
    fontStyle: style,
    color: color ?? Theme.of(context).colorScheme.onSurface,
    letterSpacing: -0.1,
  );
}

/// The preferences that shape how a quote is read, and nothing else of the account's: equal when they would draw the same.
class ReadingPrefs {
  const ReadingPrefs(
    this.quoteLeading,
    this.quoteMeasure,
    this.sizeDisplay,
    this.fontsByLanguage,
  );

  factory ReadingPrefs.of(ServerPrefs p) => ReadingPrefs(
    p.quoteLeading,
    p.quoteMeasure,
    p.sizeDisplay,
    p.fontsByLanguage,
  );

  final int quoteLeading, quoteMeasure, sizeDisplay;
  final Map<String, String> fontsByLanguage;

  @override
  bool operator ==(Object other) =>
      other is ReadingPrefs &&
      other.quoteLeading == quoteLeading &&
      other.quoteMeasure == quoteMeasure &&
      other.sizeDisplay == sizeDisplay &&
      mapEquals(other.fontsByLanguage, fontsByLanguage);

  @override
  int get hashCode => Object.hash(
    quoteLeading,
    quoteMeasure,
    sizeDisplay,
    Object.hashAll(fontsByLanguage.entries.map((e) => '${e.key}=${e.value}')),
  );
}

/// [ReadingPrefs] handed down by value, so a card is rebuilt when how it reads changed and not when any preference did.
class ReadingScope extends InheritedWidget {
  const ReadingScope({super.key, required this.reading, required super.child});

  final ReadingPrefs reading;

  @override
  bool updateShouldNotify(ReadingScope old) => reading != old.reading;
}

/// How quotes read for [context]: the [ReadingScope] the app provides, else the preferences themselves.
ReadingPrefs readingOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<ReadingScope>()?.reading ??
    ReadingPrefs.of(PrefsScope.of(context));

/// Reads the account's preferences once and hands what surfaces and quotes draw with down by value, so a screen below is
/// rebuilt when its own look changed and not when any preference did. Where the app puts it is the only place the two
/// scopes are made; a screen shown without it reads the preferences itself.
class DerivedPrefsScopes extends StatelessWidget {
  const DerivedPrefsScopes({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final prefs = PrefsScope.of(context);
    return LookScope(
      look: MaterialLook.fromPrefs(prefs),
      child: ReadingScope(reading: ReadingPrefs.of(prefs), child: child),
    );
  }
}

/// The app's two themes, built again only when something they are made of changed. Rebuilding is not free (a colour scheme
/// is a few milliseconds of colour science, twice, plus the theme) and the app asks on every preference that arrives.
class ThemeMemo {
  Object? _key;
  (ThemeData, ThemeData)? _themes;

  /// How many times the themes were actually built, for the cost tests.
  @visibleForTesting
  int builds = 0;

  (ThemeData, ThemeData) resolve(
    ThemeChoice choice,
    ColorScheme? lightDynamic,
    ColorScheme? darkDynamic,
    MaterialLook look,
  ) {
    final key = (
      choice.source,
      choice.seed?.toARGB32(),
      lightDynamic,
      darkDynamic,
      look,
    );
    final have = _themes;
    if (have != null && _key == key) return have;
    final (light, dark) = choice.schemes(lightDynamic, darkDynamic);
    builds++;
    _key = key;
    return _themes = (
      buildTheme(light, look: look),
      buildTheme(dark, look: look),
    );
  }
}

/// Keeps a quote's lines to the length the reader chose (45 to 80 characters), or the full width.
Widget quoteMeasure(BuildContext context, double size, Widget child) {
  final m = readingOf(context).quoteMeasure;
  if (m <= 0) return child;
  return Align(
    alignment: Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: m * size * 0.52),
      child: child,
    ),
  );
}

/// Paints the ground material under every page, then lets the page's transition run over it. Each page brings its own
/// opaque ground, so the page underneath never shows through while one is pushed.
class GroundTransitions extends PageTransitionsBuilder {
  const GroundTransitions(this.inner, this.look, this.colour);

  final PageTransitionsBuilder inner;
  final MaterialLook look;
  final Color colour;

  // Equal when it would draw the same, so a rebuild of the theme for an unrelated reason is not a new theme (an unequal
  // one animates the whole app's theme for 200 ms).
  @override
  bool operator ==(Object other) =>
      other is GroundTransitions &&
      other.inner == inner &&
      other.look == look &&
      other.colour == colour;

  @override
  int get hashCode => Object.hash(inner, look, colour);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => inner.buildTransitions<T>(
    route,
    context,
    animation,
    secondaryAnimation,
    Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: MaterialSurface(
            slot: 'ground',
            color: colour,
            look: look,
            child: const SizedBox.expand(),
          ),
        ),
        child,
      ],
    ),
  );
}

/// A chip's leading slot at normal text: the inline glyph and a little air each side.
const _chipSlot = IconSizes.inline + 6;

/// [theme] as drawn at the reader's text scale [scaler]. Icons grow with the words (ADR-0127), so a chip's leading slot
/// grows with them, keeping the same air each side of the glyph: a slot of fixed size let a grown glyph spill onto the
/// chip's edge. Its width grows in full; its height stops at the chip's row, 32 dp or the label's line where that is
/// more. A slot with no avatar in it (the checkmark's, and every plain chip's) fills the height it is let, and Material
/// asserts that it is no taller than the row (issue #355).
ThemeData forTextScale(ThemeData theme, TextScaler scaler) {
  final slot = scaler.scale(IconSizes.inline) + (_chipSlot - IconSizes.inline);
  if (slot <= _chipSlot) return theme;
  // the line is measured, not worked out: it depends on the face
  final label = TextPainter(
    text: TextSpan(style: theme.chipTheme.labelStyle),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  );
  // 32 is the least row Material gives a chip
  final row = math.max(32.0, label.preferredLineHeight);
  label.dispose();
  return theme.copyWith(
    chipTheme: theme.chipTheme.copyWith(
      avatarBoxConstraints: BoxConstraints(
        minWidth: slot,
        maxWidth: slot,
        minHeight: _chipSlot,
        maxHeight: math.min(slot, row),
      ),
    ),
  );
}
