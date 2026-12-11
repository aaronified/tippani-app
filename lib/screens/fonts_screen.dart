import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../reader/font_library.dart';
import '../reader/reader_style.dart';
import '../theme/tabler.dart';
import 'admin_widgets.dart' show confirmDialog;
import 'prefs_widgets.dart';

typedef FontPicker = Future<({String name, Uint8List bytes})?> Function();

Future<({String name, Uint8List bytes})?> _pickFontFile() async {
  final f = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['ttf', 'otf', 'woff', 'woff2'],
  );
  if (f == null) return null;
  return (name: f.name, bytes: await f.readAsBytes());
}

/// Settings > Fonts: the faces that come with the app, and the reader's own. A font added here is kept on the server, so
/// it is on the web and on every phone signed in to it, and the reader offers it in its font list.
class FontsScreen extends StatefulWidget {
  const FontsScreen({super.key, this.library, this.pick});

  final FontLibrary? library;
  final FontPicker? pick;

  @override
  State<FontsScreen> createState() => _FontsScreenState();
}

class _FontsScreenState extends State<FontsScreen> {
  FontLibrary get lib => widget.library ?? FontLibrary.instance;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    lib.addListener(_changed);
    lib.refresh();
  }

  @override
  void dispose() {
    lib.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    final picked = await (widget.pick ?? _pickFontFile)();
    if (picked == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await lib.add(picked.bytes, picked.name);
    } on Object catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove(UserFont f) async {
    final ok = await confirmDialog(
      context,
      title: context.tr('app.fonts.remove_title', {'family': f.family}),
      body: context.tr('app.fonts.remove_body'),
      yes: context.tr('app.fonts.remove'),
      danger: true,
    );
    if (!ok) return;
    setState(() => _error = null);
    try {
      await lib.remove(f);
    } on Object catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() {});
  }

  String _face(UserFont f) {
    final w = switch (f.weight) {
      >= 700 => 'Bold',
      <= 300 => 'Light',
      _ => 'Regular',
    };
    return f.style == 'italic' ? '$w italic' : w;
  }

  @override
  Widget build(BuildContext context) {
    return PrefPage(
      title: context.tr('app.fonts.title'),
      children: [
        PrefGroup(
          title: context.tr('app.reader.fonts_built_in'),
          footer: context.tr('app.fonts.built_in_footer'),
          children: [
            for (final e in readerBuiltInFonts.entries)
              ListTile(
                title: Text(
                  e.value,
                  style: TextStyle(fontFamily: e.value, fontSize: 18),
                ),
                subtitle: Text(context.tr('app.fonts.built_in_${e.key}')),
              ),
          ],
        ),
        PrefGroup(
          title: context.tr('app.reader.fonts_yours'),
          footer: context.tr('app.fonts.yours_footer'),
          children: [
            if (lib.fonts.isEmpty)
              ListTile(title: Text(context.tr('app.reader.fonts_none'))),
            for (final f in lib.fonts)
              ListTile(
                key: ValueKey('font-file-${f.id}'),
                title: Text(
                  f.family,
                  style: TextStyle(fontFamily: f.flutterFamily, fontSize: 18),
                ),
                subtitle: Text('${_face(f)} · ${f.format.toUpperCase()}'),
                trailing: IconButton(
                  tooltip: context.tr('app.fonts.remove'),
                  icon: const Icon(Ti.trash),
                  onPressed: () => _remove(f),
                ),
              ),
            if (_error != null)
              ListTile(
                title: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ListTile(
              key: const ValueKey('add-font'),
              leading: _busy
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Ti.plus),
              title: Text(context.tr('app.fonts.add')),
              subtitle: Text(context.tr('app.fonts.add_sub')),
              onTap: _busy ? null : _add,
            ),
          ],
        ),
      ],
    );
  }
}
