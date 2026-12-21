/// The one scale every icon in the app is drawn at. Nothing else is used, so neighbouring icons never look like
/// different sizes (test/theme/icon_scale_test.dart checks what is drawn).
///
/// These are the sizes at the reader's normal text. Every icon grows with the text it is drawn among, by the same
/// factor as the words (the theme's `applyTextScaling`, ADR-0127): at 150% text each step is half as big again, so
/// the steps stay one set of sizes beside each other and a glyph keeps its weight beside its label.
///
/// - [inline] 16: inside chips and beside small text (12 to 13 sp).
/// - [dense] 20: icons in buttons, and in dense list or card action rows.
/// - [standard] 24: the default. App bar, list leading and trailing, navigation, the bottom row of the player.
/// - [feature] 32: the player's transport and top row, and feature headers.
/// - [empty] 48: empty states.
abstract final class IconSizes {
  static const double inline = 16;
  static const double dense = 20;
  static const double standard = 24;
  static const double feature = 32;
  static const double empty = 48;

  /// Every size an icon may be drawn at.
  static const List<double> all = [inline, dense, standard, feature, empty];
}
