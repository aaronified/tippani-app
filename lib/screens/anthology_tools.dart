import 'dart:io';

import 'package:flutter/material.dart';

import '../anthologies/anthologies.dart';
import '../capture/photo_source.dart';
import '../library/cover_cache.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import 'library_widgets.dart' show EmptyState;
import 'prefs_widgets.dart' show Choice, ChoiceTile;
import '../theme/material_surface.dart';
import '../text/text_direction.dart';

/// A cover picture of an anthology, or [fallback] while there is none (and while it loads).
class AnthologyCover extends StatelessWidget {
  const AnthologyCover({
    super.key,
    required this.name,
    required this.width,
    required this.height,
    required this.fallback,
  });

  final String name;
  final double width, height;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final source = CoverScope.of(context);
    if (name.isEmpty || source == null) return fallback;
    Widget picture(double w, double h) => FutureBuilder<File?>(
      future: pictureFor(
        source,
        name,
        w,
        h,
        MediaQuery.devicePixelRatioOf(context),
      ),
      builder: (context, snap) {
        final f = snap.data;
        if (f == null) return fallback;
        return Image.file(
          f,
          width: width,
          height: height,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallback,
        );
      },
    );
    if (width.isFinite && height.isFinite) return picture(width, height);
    // a cover told to fill what it is given (a poster) asks for a picture the size of that
    return LayoutBuilder(
      builder: (context, box) => picture(
        width.isFinite ? width : box.maxWidth,
        height.isFinite ? height : box.maxHeight,
      ),
    );
  }
}

/// What an anthology is called on the screen: its title, or "Untitled anthology" when it has none, so a row, a bar
/// and a poster never stand blank.
String anthologyName(BuildContext context, String title) =>
    title.trim().isEmpty ? context.tr('app.anthologies.untitled') : title;

/// An anthology's landscape poster: the picture the reader gave it, or one drawn from its title while there is
/// none, so every anthology looks like a book on a shelf. [aspect] is width over height.
class AnthologyPoster extends StatelessWidget {
  const AnthologyPoster({
    super.key,
    required this.name,
    required this.title,
    this.aspect = 16 / 9,
    this.compact = false,
  });

  final String name, title;
  final double aspect;

  /// A thumbnail in a row: the title is left to the row beside it.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wash = BoxDecoration(
      gradient: LinearGradient(
        colors: [scheme.primaryContainer, scheme.secondaryContainer],
      ),
    );
    final words = Text(
      anthologyName(context, title),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        color: scheme.onPrimaryContainer,
        fontWeight: FontWeight.w600,
      ),
    );
    if (!compact && name.isEmpty) {
      // no picture: the poster is where the name is read, so it is the poster's shape at least and grows to hold the
      // whole name rather than cutting it
      return Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(aspectRatio: aspect),
          Positioned.fill(child: DecoratedBox(decoration: wash)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(width: double.infinity, child: words),
          ),
        ],
      );
    }
    final drawn = Container(
      alignment: Alignment.center,
      padding: EdgeInsets.all(compact ? 4 : 16),
      decoration: wash,
      child: compact
          ? Icon(Ti.books, color: scheme.onPrimaryContainer)
          : DefaultTextStyle.merge(
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              child: words,
            ),
    );
    return AspectRatio(
      aspectRatio: aspect,
      child: AnthologyCover(
        name: name,
        width: double.infinity,
        height: double.infinity,
        fallback: SizedBox.expand(child: drawn),
      ),
    );
  }
}

/// Asks for a heading and the words under it. Null if the reader backs out.
Future<({String title, String prose})?> askSection(
  BuildContext context, {
  String title = '',
  String prose = '',
  required String heading,
}) {
  final t = TextEditingController(text: title);
  final p = TextEditingController(text: prose);
  return showDialog<({String title, String prose})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(heading),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                textCapitalization: TextCapitalization.words,
                controller: t,
                autofocus: true,
                maxLength: 200,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: context.tr('anthologies.section.heading.label'),
                ),
              ),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: p,
                minLines: 2,
                maxLines: 6,
                decoration: InputDecoration(
                  labelText: context.tr(
                    'app.anthology_tools.words_under_it_optional',
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            onPressed: t.text.trim().isEmpty
                ? null
                : () =>
                      Navigator.of(context)
                          .pop((title: t.text.trim(), prose: p.text.trim())),
            child: Text(context.tr('common.action.save.label')),
          ),
        ],
      ),
    ),
  );
}

/// Asks for the reader's commentary on one passage. Null if the reader backs out; '' clears it.
Future<String?> askCommentary(BuildContext context, String note) {
  final c = TextEditingController(text: note);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('app.anthologies.commentary')),
      content: TextField(
        controller: c,
        autofocus: true,
        minLines: 3,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: context.tr(
            'app.anthology_tools.your_words_for_this_passage_shown',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(c.text.trim()),
          child: Text(context.tr('common.action.save.label')),
        ),
      ],
    ),
  );
}

/// How passages are grouped under headings.
Future<String?> askGrouping(BuildContext context, String current) =>
    showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.tr('app.anthology_tools.group_passages_by')),
        children: [
          RadioGroup<String>(
            groupValue: current,
            onChanged: (v) => Navigator.of(context).pop(v ?? ''),
            child: Column(
              children: [
                for (final (value, label) in [
                  ('', context.tr('anthologies.group.none')),
                  ('work', context.tr('app.anthology_tools.book_or_film')),
                  ('person', context.tr('bin.kind.person.label')),
                  ('character', context.tr('common.field.character.label')),
                ])
                  RadioListTile<String>(value: value, title: Text(label)),
              ],
            ),
          ),
        ],
      ),
    );

/// The heading of each group of switches, in the order the dialog draws them.
String _partTitle(BuildContext context, String part) =>
    context.tr(switch (part) {
      'quote' => 'anthologies.form.fields.quote.label',
      'work' => 'anthologies.form.fields.work.label',
      'person' => 'anthologies.form.fields.person.label',
      _ => 'anthologies.form.fields.label',
    });

/// Which parts of each passage the anthology shows. Null if the reader backs out. The answer is keyed the way the
/// server stores it (`hide_credit`, `translation`, ...), with every switch present.
Future<Map<String, bool>?> askSwitches(
  BuildContext context,
  Anthology a, {
  bool quoteParts = true,
}) {
  // on = shown; the server stores a "hide" switch the other way up
  final shown = {
    for (final s in anthologySwitches)
      s.key: s.stored
          ? a.shows(s.key)
          : s.hide
          ? !a.flag(s.key)
          : a.flag(s.key),
  };
  return showModalBottomSheet<Map<String, bool>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    context.tr('app.anthology_tools.what_it_shows'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final part in [
                      'passage',
                      if (quoteParts) 'quote',
                      'work',
                      'person',
                    ]) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                        child: Text(
                          _partTitle(context, part),
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                        ),
                      ),
                      for (final s in anthologySwitches.where(
                        (x) => x.part == part,
                      ))
                        SwitchListTile(
                          key: ValueKey('switch-${s.key}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 24,
                          ),
                          title: Text(s.label),
                          value: shown[s.key]!,
                          onChanged: (v) => setState(() => shown[s.key] = v),
                        ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(context.tr('common.action.cancel.label')),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop({
                        for (final s in anthologySwitches)
                          s.key: s.stored || !s.hide
                              ? shown[s.key]!
                              : !shown[s.key]!,
                      }),
                      child: Text(context.tr('common.action.save.label')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// What one passage shows and says in this anthology only. Null if the reader backs out; otherwise the changes, in the
/// form [AnthologyService.setEntryDisplay] takes: a null value puts that key back to the anthology's choice, or to the
/// quote's own words. A text equal to the quote's own is not a restatement and is sent as "put back".
Future<({Map<String, bool?> fields, Map<String, String?> edits})?>
askEntryDisplay(BuildContext context, Anthology a, AnthologyEntry e) {
  // 0 inherit, 1 show, 2 hide, per registry key
  int modeOf(String name) => switch (e.fields[name]) {
    true => 1,
    false => 2,
    null => 0,
  };
  final start = {for (final s in anthologySwitches) s.name: modeOf(s.name)};
  final mode = {...start};
  final texts = <String, TextEditingController>{
    'quote': TextEditingController(text: e.quote),
    'note': TextEditingController(text: e.quoteNote),
    'translation': TextEditingController(text: e.translation),
    'context_before': TextEditingController(text: e.contextBefore),
    'context_after': TextEditingController(text: e.contextAfter),
  };
  final labels = {
    'quote': context.tr('anthologies.display.text.quote'),
    'note': context.tr('anthologies.display.text.note'),
    'translation': context.tr('anthologies.display.text.translation'),
    'context_before': context.tr('anthologies.display.text.context-before'),
    'context_after': context.tr('anthologies.display.text.context-after'),
  };
  String original(String key) =>
      e.originals[key] ??
      switch (key) {
        'quote' => e.quote,
        'note' => e.quoteNote,
        'translation' => e.translation,
        'context_before' => e.contextBefore,
        _ => e.contextAfter,
      };
  String current(String key) => switch (key) {
    'quote' => e.quote,
    'note' => e.quoteNote,
    'translation' => e.translation,
    'context_before' => e.contextBefore,
    _ => e.contextAfter,
  };
  return showModalBottomSheet<
    ({Map<String, bool?> fields, Map<String, String?> edits})
  >(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.9,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      context.tr('anthologies.display.title'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                    context.tr('anthologies.display.body'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    children: [
                      Text(
                        context.tr('anthologies.display.shows.label'),
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      for (final s in anthologySwitches.where(
                        (x) => x.appliesTo(e.kind),
                      ))
                        ChoiceTile<int>(
                          key: ValueKey('display-${s.name}'),
                          title: s.label,
                          value: mode[s.name]!,
                          choices: [
                            Choice(
                              0,
                              context.tr(
                                a.shows(s.name)
                                    ? 'anthologies.display.inherit.shown'
                                    : 'anthologies.display.inherit.hidden',
                              ),
                            ),
                            Choice(
                              1,
                              context.tr('anthologies.display.show.label'),
                            ),
                            Choice(
                              2,
                              context.tr('anthologies.display.hide.label'),
                            ),
                          ],
                          onChanged: (v) => setState(() => mode[s.name] = v),
                        ),
                      const SizedBox(height: 12),
                      Text(
                        context.tr('anthologies.display.says.label'),
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      for (final entry in texts.entries) ...[
                        const SizedBox(height: 8),
                        TextField(
                          key: ValueKey('say-${entry.key}'),
                          controller: entry.value,
                          textCapitalization: TextCapitalization.sentences,
                          minLines: 1,
                          maxLines: 6,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: labels[entry.key],
                            suffixIcon: entry.value.text == original(entry.key)
                                ? null
                                : IconButton(
                                    key: ValueKey('put-back-${entry.key}'),
                                    tooltip: context.tr(
                                      'anthologies.display.put-back.label',
                                    ),
                                    icon: const Icon(Ti.history),
                                    onPressed: () => setState(
                                      () => entry.value.text = original(
                                        entry.key,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(context.tr('common.action.cancel.label')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          final fields = <String, bool?>{
                            for (final s in anthologySwitches)
                              if (mode[s.name] != start[s.name])
                                s.name: switch (mode[s.name]) {
                                  1 => true,
                                  2 => false,
                                  _ => null,
                                },
                          };
                          final edits = <String, String?>{
                            for (final t in texts.entries)
                              if (t.value.text != current(t.key))
                                t.key: t.value.text == original(t.key)
                                    ? null
                                    : t.value.text,
                          };
                          Navigator.of(context)
                              .pop((fields: fields, edits: edits));
                        },
                        child: Text(context.tr('common.action.save.label')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// The epigraph, the dedication and the cover. The cover is changed at once; the words when the reader saves.
/// True when anything changed.
Future<bool> editFrontMatter(
  BuildContext context,
  AnthologyService service,
  Anthology a, {
  PhotoSource? photos,
}) async {
  final epigraph = TextEditingController(text: a.epigraph);
  final dedication = TextEditingController(text: a.dedication);
  final description = TextEditingController(text: a.description);
  var cover = a.coverPath;
  var poster = a.posterPath;
  var changed = false;
  String? problem;
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(context.tr('app.anthology_tools.front_of_the_book')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: AnthologyCover(
                      name: cover,
                      width: 64,
                      height: 88,
                      fallback: Container(
                        width: 64,
                        height: 88,
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHigh,
                        child: const Icon(Ti.photo),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () async {
                            try {
                              final path = await (photos ?? DevicePhotos())
                                  .choose();
                              if (path == null) return;
                              final bytes = await File(path).readAsBytes();
                              final name = path.split(RegExp(r'[\\/]')).last;
                              final made = await service.setCover(
                                a.id,
                                bytes,
                                name,
                              );
                              setState(() {
                                cover = made;
                                changed = true;
                                problem = null;
                              });
                            } on AnthologyException catch (e) {
                              setState(() => problem = e.message);
                            }
                          },
                          child: Text(
                            cover.isEmpty
                                ? context.tr('app.anthology_tools.add_a_cover')
                                : context.tr(
                                    'app.anthology_tools.change_cover',
                                  ),
                          ),
                        ),
                        if (cover.isNotEmpty)
                          TextButton(
                            onPressed: () async {
                              try {
                                await service.removeCover(a.id);
                                setState(() {
                                  cover = '';
                                  changed = true;
                                  problem = null;
                                });
                              } on AnthologyException catch (e) {
                                setState(() => problem = e.message);
                              }
                            },
                            child: Text(
                              context.tr('app.anthology_tools.remove_cover'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (service.hasPoster) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AnthologyPoster(name: poster, title: a.title),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () async {
                        try {
                          final path = await (photos ?? DevicePhotos())
                              .choose();
                          if (path == null) return;
                          final bytes = await File(path).readAsBytes();
                          final name = path.split(RegExp(r'[\\/]')).last;
                          final made = await service.setPoster(
                            a.id,
                            bytes,
                            name,
                          );
                          setState(() {
                            poster = made;
                            changed = true;
                            problem = null;
                          });
                        } on AnthologyException catch (e) {
                          setState(() => problem = e.message);
                        }
                      },
                      child: Text(
                        poster.isEmpty
                            ? context.tr('app.anthology_tools.add_a_poster')
                            : context.tr('app.anthology_tools.change_poster'),
                      ),
                    ),
                    if (poster.isNotEmpty)
                      TextButton(
                        onPressed: () async {
                          try {
                            await service.removePoster(a.id);
                            setState(() {
                              poster = '';
                              changed = true;
                              problem = null;
                            });
                          } on AnthologyException catch (e) {
                            setState(() => problem = e.message);
                          }
                        },
                        child: Text(
                          context.tr('app.anthology_tools.remove_poster'),
                        ),
                      ),
                  ],
                ),
              ],
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    problem!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              if (service.hasPoster)
                TextField(
                  textCapitalization: TextCapitalization.sentences,
                  controller: description,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 4000,
                  decoration: InputDecoration(
                    labelText: context.tr('app.anthology_tools.description'),
                  ),
                ),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: epigraph,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: context.tr('anthologies.front.epigraph.label'),
                ),
              ),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: dedication,
                minLines: 1,
                maxLines: 3,
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: context.tr('anthologies.front.dedication.label'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('common.action.close.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('common.action.save.label')),
          ),
        ],
      ),
    ),
  );
  if (saved == true &&
      (epigraph.text.trim() != a.epigraph ||
          dedication.text.trim() != a.dedication ||
          (service.hasPoster && description.text.trim() != a.description))) {
    try {
      await service.setFront(
        a.id,
        epigraph.text.trim(),
        dedication.text.trim(),
        // named only when the reader changed it, so a copy older than a description written on the web
        // does not send that description back empty
        description:
            service.hasPoster && description.text.trim() != a.description
            ? description.text.trim()
            : null,
      );
      changed = true;
    } on AnthologyException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
  return changed;
}

/// The passages the reader took out, each with a button to put it back where it was.
class RemovedScreen extends StatefulWidget {
  const RemovedScreen({super.key, required this.service, required this.id});

  final AnthologyService service;
  final int id;

  @override
  State<RemovedScreen> createState() => _RemovedScreenState();
}

class _RemovedScreenState extends State<RemovedScreen> {
  List<RemovedPassage>? _all;
  String? _problem;
  bool _restored = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await widget.service.removed(widget.id);
      if (mounted) {
        setState(() {
          _all = r;
          _problem = null;
        });
      }
    } on AnthologyException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _put(RemovedPassage p) async {
    try {
      await widget.service.restore(widget.id, p.kind, p.itemId);
      _restored = true;
      await _load();
    } on AnthologyException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_restored);
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: ShellAppBar(
          title: Text(context.tr('app.anthology_tools.taken_out')),
        ),
        body: UnderTheBar(
          builder: (context) => _problem != null
              ? Center(child: Text(_problem!))
              : all == null
              ? const Center(child: CircularProgressIndicator())
              : all.isEmpty
              ? EmptyState(
                  icon: Ti.books,
                  title: context.tr(
                    'app.anthology_tools.nothing_was_taken_out_of_this',
                  ),
                )
              : ListView(
                  padding: PageHead.under(
                    context,
                    const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        context.tr(
                          'app.anthology_tools.a_passage_you_take_out_stays',
                        ),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    for (final p in all)
                      SurfaceCard(
                        child: ListTile(
                          title: LibraryText(
                            p.quote.trim(),
                            marks: (t) =>
                                context.tr('app.anthologies.trim', {'trim': t}),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              p.credit,
                              p.source,
                            ].where((s) => s.trim().isNotEmpty).join(', '),
                          ),
                          trailing: TextButton(
                            onPressed: () => _put(p),
                            child: Text(
                              context.tr('app.anthology_tools.put_back'),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Chooses a search that fills the anthology, shows what it would take, and fills it. Pops true after a fill.
class FillScreen extends StatefulWidget {
  const FillScreen({super.key, required this.service, required this.anthology});

  final AnthologyService service;
  final Anthology anthology;

  @override
  State<FillScreen> createState() => _FillScreenState();
}

class _FillScreenState extends State<FillScreen> {
  FillVocabulary _vocab = const FillVocabulary();
  FillSource _source = FillSource.all;
  String _value = '';
  String _from = '', _to = '';
  bool _auto = false;
  bool _busy = false;
  String? _problem;
  FillResult? _preview;
  bool _filled = false;

  @override
  void initState() {
    super.initState();
    _auto = widget.anthology.ruleAuto;
    widget.service.vocabulary().then(
      (v) {
        if (mounted) setState(() => _vocab = v);
      },
      onError: (_) {
        // the lists are a convenience; "everything", favourites and dates still work without them
      },
    );
  }

  String get _rule => fillRule(_source, value: _value, from: _from, to: _to);

  List<({String key, String name})> get _options => switch (_source) {
    FillSource.book => _vocab.books,
    FillSource.movie => _vocab.movies,
    FillSource.colour => _vocab.colours,
    FillSource.tag => [for (final t in _vocab.tags) (key: t, name: t)],
    FillSource.author => [for (final t in _vocab.authors) (key: t, name: t)],
    FillSource.shelf => [for (final t in _vocab.shelves) (key: t, name: t)],
    _ => const [],
  };

  Future<void> _run({required bool preview}) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final r = await widget.service.fill(
        widget.anthology.id,
        _rule,
        preview: preview,
        auto: _auto,
      );
      if (!mounted) return;
      if (preview) {
        setState(() => _preview = r);
      } else {
        _filled = true;
        Navigator.of(context).pop(r);
      }
    } on AnthologyException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
      initialDate: now,
    );
    if (d == null) return;
    final s =
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    setState(() {
      if (from) {
        _from = s;
      } else {
        _to = s;
      }
      _preview = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = _options;
    final ready = _rule.isNotEmpty;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: ShellAppBar(
          title: Text(context.tr('app.anthology_tools.fill_from')),
        ),
        body: UnderTheBar(
          builder: (context) => ListView(
            padding: PageHead.under(
              context,
              const EdgeInsets.fromLTRB(16, 8, 16, 32),
            ),
            children: [
              Text(
                context.tr(
                  'app.anthology_tools.choose_where_the_passages_come_from',
                ),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final s in FillSource.values)
                    ChoiceChip(
                      label: Text(context.tr(s.label)),
                      selected: _source == s,
                      onSelected: (_) => setState(() {
                        _source = s;
                        _value = '';
                        _preview = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (_source.field != null)
                DropdownMenu<String>(
                  trailingIcon: const Icon(Ti.chevronDown),
                  selectedTrailingIcon: const Icon(Ti.chevronUp),
                  key: ValueKey(_source),
                  expandedInsets: EdgeInsets.zero,
                  enableFilter: true,
                  requestFocusOnTap: true,
                  label: Text(context.tr(_source.label)),
                  dropdownMenuEntries: [
                    for (final o in options)
                      DropdownMenuEntry(value: o.key, label: o.name),
                  ],
                  onSelected: (v) => setState(() {
                    _value = v ?? '';
                    _preview = null;
                  }),
                ),
              if (_source == FillSource.dates)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickDate(true),
                        child: Text(
                          _from.isEmpty
                              ? context.tr('anthologies.fill.from.label')
                              : context.tr('app.anthology_tools.from_from', {
                                  'from': _from,
                                }),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickDate(false),
                        child: Text(
                          _to.isEmpty
                              ? 'To'
                              : context.tr('app.anthology_tools.to_to', {
                                  'to': _to,
                                }),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.tr(
                    'app.anthology_tools.keep_adding_as_new_quotes_arrive',
                  ),
                ),
                value: _auto,
                onChanged: (v) => setState(() {
                  _auto = v;
                  _preview = null;
                }),
              ),
              if (_problem != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _problem!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              if (_preview != null) ...[
                const SizedBox(height: 8),
                Text(
                  _preview!.matched == 0
                      ? context.tr('app.search.nothing_matches')
                      : context.tr(
                          _preview!.matched == 1
                              ? tx('app.anthology_tools.preview_one')
                              : tx('app.anthology_tools.preview_many'),
                          {
                            'n': _preview!.matched,
                            'add': _preview!.matched - _preview!.skipped,
                          },
                        ),
                  style: theme.textTheme.titleSmall,
                ),
                for (final e in _preview!.items.take(5))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: LibraryText(
                      e.quote.trim(),
                      marks: (t) =>
                          context.tr('app.anthologies.trim', {'trim': t}),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: ready && !_busy
                          ? () => _run(preview: true)
                          : null,
                      child: Text(context.tr('app.anthology_tools.preview')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: ready && !_busy
                          ? () => _run(preview: false)
                          : null,
                      child: _busy && !_filled
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(context.tr('app.anthology_tools.fill_now')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
