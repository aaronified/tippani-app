import 'package:flutter/widgets.dart';

/// Whether the reader has made the text larger than normal. What is drawn at normal text does not change; at large
/// text a name takes the lines it needs, where one cut short is half a name.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(14) > 14;

/// How many lines a name gets: [atNormal] at normal text, and all it needs (null) at large text.
int? nameLines(BuildContext context, int atNormal) =>
    isLargeText(context) ? null : atNormal;

/// How a name that has more than its lines ends. Given with no number of lines, an ellipsis would cut it to one.
TextOverflow? nameOverflow(BuildContext context) =>
    isLargeText(context) ? null : TextOverflow.ellipsis;

/// How many lines a search box's hint may take: the field's own one at normal text (null), and enough for the whole
/// hint at large text, where it was cut to a few words.
int? hintLines(BuildContext context) => isLargeText(context) ? 4 : null;

/// The most a bar's text grows: Material's own cap on an app bar, which every top bar of the app is held to (ADR-0142).
const double barTextScale = 1.34;

/// Whether the phone is too short for a page's top at this text size, so that the top takes the screen from the page
/// under it (ADR-0143). Past a bar's cap that is a 360x640 phone, or one on its side; near twice the normal size, any
/// phone under 850 high, where a search's hint alone runs to four lines.
bool isShortAtLargeText(BuildContext context) {
  final size = MediaQuery.textScalerOf(context).scale(14) / 14;
  return size > barTextScale &&
      MediaQuery.sizeOf(context).height < (size < 1.8 ? 700 : 850);
}

/// Whether the phone lies on its side: wider than it is high, and too low for a page's top, the mini player and the
/// tabs to stand one over another and leave the page any of the screen. The mini player then stands beside the tabs,
/// and the boards' name shares a row with the search (ADR-0149).
bool isSideways(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.height < 480 && size.width >= 560 && size.width > size.height;
}
