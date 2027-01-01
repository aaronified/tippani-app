import 'package:flutter/material.dart';

/// What a bottom sheet holds stands above the keyboard. A sheet does not move for it by itself, so without this its
/// foot, and the field being typed in there, stay underneath.
class AboveKeyboard extends StatelessWidget {
  const AboveKeyboard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    // the room is made here, once: nothing below makes it again
    child: MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: child,
    ),
  );
}
