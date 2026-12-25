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
