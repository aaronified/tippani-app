import 'package:flutter/material.dart';

/// Who is signed in, and where: [together] ("aro on abs.example.org") while it fits on one line. Where it does not,
/// the account and the server each take a line of their own, and a line too long for the card breaks after a mark of
/// punctuation rather than in the middle of a word.
class AccountLine extends StatelessWidget {
  const AccountLine({
    super.key,
    required this.together,
    required this.account,
    required this.server,
    this.style,
  });

  final String together, account, server;
  final TextStyle? style;

  /// [s] with a place to break after each mark an address is built of: a zero-width space, which draws nothing.
  static String breakable(String s) =>
      s.replaceAllMapped(RegExp(r'[.@_+]'), (m) => '${m[0]}\u200B');

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(
          text: together,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout(maxWidth: constraints.maxWidth);
      final fits = !painter.didExceedMaxLines;
      painter.dispose();
      if (fits) return Text(together, style: style);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // read aloud as written, without the places to break
          Text(breakable(account), semanticsLabel: account, style: style),
          Text(breakable(server), semanticsLabel: server, style: style),
        ],
      );
    },
  );
}
