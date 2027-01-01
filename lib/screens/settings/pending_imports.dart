import 'package:flutter/material.dart';

import '../../app_controller.dart';
import '../../imports/import_service.dart';

/// How many imported quotes wait for approval, asked again when the connection changes and, through [refresh], after
/// the reader has been to look. 0 while there is no server to ask.
class PendingImports extends StatefulWidget {
  const PendingImports({
    super.key,
    required this.controller,
    required this.imports,
    required this.builder,
  });

  final AppController controller;
  final ImportService? imports;
  final Widget Function(BuildContext context, int pending, VoidCallback refresh)
  builder;

  @override
  State<PendingImports> createState() => _PendingImportsState();
}

class _PendingImportsState extends State<PendingImports> {
  int _pending = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_look);
    _look();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_look);
    super.dispose();
  }

  Future<void> _look() async {
    final s = widget.imports;
    if (s == null || !s.available) {
      if (_pending != 0 && mounted) setState(() => _pending = 0);
      return;
    }
    try {
      final n = await s.pending();
      if (mounted) setState(() => _pending = n);
    } on Object {
      // the badge is a nicety; the screen itself says what is wrong
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _pending, _look);
}
