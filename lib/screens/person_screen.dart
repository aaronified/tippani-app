import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/danger.dart';

import 'package:url_launcher/url_launcher.dart';

import '../api/server_call.dart';
import '../capture/photo_source.dart';
import '../library/quote_chips.dart';
import '../people/people_console.dart';
import '../people/people_directory.dart';
import '../people/people_service.dart';
import '../people/picture.dart';
import '../theme/app_theme.dart';
import 'people_console_actions.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';

/// Opens the page of whoever a pill names: a person's, or (for a character in a film, show or game) the character's.
/// A name the server holds no record of still gets a page (their picture, the quotes), with a note saying so.
/// Pressing "Show their quotes" there calls [onFilter] after the page has closed.
Future<void> openPersonPage(
  BuildContext context, {
  required QuoteChip chip,
  required ValueChanged<ChipFilter> onFilter,
  PhotoSource? photos,
}) async {
  final dir = PeopleDirectoryScope.of(context);
  final nav = Navigator.of(context);
  ChipFilter? chosen;
  void pick(ChipFilter f) => chosen = f;
  if (chip.kind == ChipKind.character) {
    final c = dir?.character(chip.name);
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) => CharacterScreen(
          id: c?.id ?? 0,
          name: chip.name,
          actor: chip.actor,
          onFilter: pick,
          photos: photos,
        ),
      ),
    );
  } else {
    final p = dir?.person(
      chip.kind == ChipKind.author ? 'author' : 'speaker',
      chip.name,
    );
    await nav.push<void>(
      MaterialPageRoute(
        builder: (_) => PersonScreen(
          id: (p ?? dir?.anyPerson(chip.name))?.id ?? 0,
          name: chip.name,
          kind: chip.kind == ChipKind.author ? 'author' : 'speaker',
          onFilter: pick,
          photos: photos,
        ),
      ),
    );
  }
  final f = chosen;
  if (f != null) onFilter(f);
}

String _years(BuildContext context, String born, String died) {
  if (born.isEmpty && died.isEmpty) return '';
  if (died.isEmpty) return context.tr('app.person.born_born', {'born': born});
  return '${born.isEmpty ? '?' : born} – $died';
}

/// What the people pages share: the big round picture, a section heading, the quotes and the links.
class _Parts {
  static Widget heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    ),
  );

  static Widget portrait(
    BuildContext context,
    String image,
    String name, {
    double size = 104,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = CircleAvatar(
      radius: size / 2,
      backgroundColor: scheme.secondaryContainer,
      child: Text(
        name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
        style: TextStyle(
          fontFamily: quoteFont,
          fontSize: size * 0.4,
          color: scheme.onSecondaryContainer,
        ),
      ),
    );
    final pic = StoredPicture(
      name: image,
      width: size,
      height: size,
      circle: true,
      fallback: fallback,
    );
    if (image.isEmpty) return fallback;
    return Semantics(
      button: true,
      label: context.tr('app.person.show_the_picture_of_name', {'name': name}),
      child: GestureDetector(
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(16),
            child: InteractiveViewer(
              child: StoredPicture(
                name: image,
                fit: BoxFit.contain,
                radius: 20,
                fallback: const SizedBox.shrink(),
              ),
            ),
          ),
        ),
        child: pic,
      ),
    );
  }

  static Widget links(BuildContext context, String text) {
    final links = parseLinks(text);
    if (links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final l in links)
            ActionChip(
              avatar: const Icon(Ti.externalLink, size: IconSizes.inline),
              label: Text(l.label),
              tooltip: l.url,
              onPressed: () => launchUrl(
                Uri.parse(l.url),
                mode: LaunchMode.externalApplication,
              ),
            ),
        ],
      ),
    );
  }

  /// The other spellings. With [onSplit] each is pressable, to make it a record of its own.
  static Widget aliases(
    BuildContext context,
    List<String> aliases, {
    ValueChanged<String>? onSplit,
  }) {
    if (aliases.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(context, context.tr('app.person.also_written_as')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final a in aliases)
                onSplit == null
                    ? Chip(label: Text(a))
                    : ActionChip(
                        label: Text(a),
                        tooltip: context.tr(
                          'app.person.make_this_its_own_record',
                        ),
                        onPressed: () => onSplit(a),
                      ),
            ],
          ),
        ),
      ],
    );
  }

  static Widget lines(
    BuildContext context,
    List<LineOf> lines,
    int total,
    int shared,
  ) {
    if (lines.isEmpty && shared == 0) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(context, context.tr('nav.tab.quotes.label')),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SurfaceCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.text,
                      maxLines: 8,
                      overflow: TextOverflow.ellipsis,
                      style: quoteStyle(context),
                    ),
                    if (l.workTitle.isNotEmpty || l.favourite) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (l.favourite)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(
                                Ti.starFilled,
                                size: IconSizes.inline,
                                color: scheme.primary,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              l.workTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (total > lines.length)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text(
              context.tr('app.person.showing_n_of_total_show_their', {
                'n': lines.length,
                'total': total,
              }),
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (shared > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text(
              trn('app.person.shared_more', shared),
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

/// A person: portrait, dates, bio, links, signature, other spellings, the works they are credited on, the parts
/// they played and the quotes that name them. Where the server allows, it can also be edited.
class PersonScreen extends StatefulWidget {
  const PersonScreen({
    super.key,
    required this.id,
    required this.name,
    required this.onFilter,
    this.kind = 'author',
    this.photos,
    this.readBytes,
  });

  /// The person's id on the server, or 0 when the server has no record of them.
  final int id;
  final String name;

  /// The role a record made from this page is filed under (author, speaker ...).
  final String kind;

  /// Pressing "Show their quotes": the page closes and the caller filters.
  final ValueChanged<ChipFilter> onFilter;

  final PhotoSource? photos;

  /// Reads a chosen picture's bytes; null reads the file. A function so a test needs no real file.
  final Future<Uint8List> Function(String path)? readBytes;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  /// The record's id: the page's own, until the reader makes a record for a name the server did not hold.
  late int _id = widget.id;
  PersonDetail? _p;
  bool _loaded = false;
  String? _error;
  bool _moreBio = false;
  PeopleService? _service;
  PeopleDirectory? _dir;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service == null) {
      _service = PeopleServiceScope.of(context);
      _dir = PeopleDirectoryScope.of(context);
      _load();
    }
  }

  Future<void> _load() async {
    final s = _service;
    if (s == null || !s.available || _id == 0) {
      setState(() => _loaded = true);
      return;
    }
    try {
      final p = await s.person(_id);
      if (!mounted) return;
      setState(() {
        _p = p;
        _error = null;
        _loaded = true;
      });
    } on ServerException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loaded = true;
      });
    }
  }

  Future<void> _run(Future<void> Function(PeopleService s) job) async {
    final s = _service;
    if (s == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await job(s);
      await _dir?.refresh();
      await _load();
    } on ServerException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _choose({required bool signature}) async {
    if (!signature) {
      final pick = await choosePicture(
        context,
        title: context.tr('app.person.choose_a_portrait'),
      );
      if (pick == null || !mounted) return;
      if (pick is FromLink) {
        await _run((s) => s.setPortraitFromLink(_id, pick.url));
        return;
      }
    }
    final path = await (widget.photos ?? DevicePhotos()).choose();
    if (path == null || !mounted) return;
    final bytes = await (widget.readBytes ?? (p) => File(p).readAsBytes())(
      path,
    );
    final fileName = path.split(RegExp(r'[\\/]')).last;
    await _run(
      (s) => signature
          ? s.uploadSignature(_id, bytes, fileName)
          : s.uploadPortrait(_id, bytes, fileName),
    );
  }

  /// Looks for a signature, shows what was found and keeps it only when the reader accepts it.
  Future<void> _lookUpSignature() async {
    final s = _service;
    if (s == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final Uint8List? found;
    try {
      found = await s.lookUpSignature(_id);
    } on ServerException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    if (found == null) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(context.tr('identity.signature.fetch.none'))),
        );
      return;
    }
    final keep = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          context.tr('identity.signature.dialog.title', {
            'name': _p?.name ?? widget.name,
          }),
        ),
        content: Image.memory(found!, fit: BoxFit.contain),
        actions: [
          TextButton(
            style: dangerTextStyle(context),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('app.person.discard')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('identity.signature.save.tip')),
          ),
        ],
      ),
    );
    if (keep != true || !mounted) return;
    await _run(
      (s) =>
          s.uploadSignature(_id, found!, 'signature.png', source: 'wikidata'),
    );
  }

  PeopleConsole? get _console {
    final c = PeopleConsoleScope.of(context);
    return c != null && c.available ? c : null;
  }

  Future<void> _names() async {
    final c = _console, p = _p;
    if (c == null || p == null) return;
    if (await editSpellings(
      context,
      c,
      character: false,
      id: p.id,
      names: [p.name, ...p.aliases],
    )) {
      await _dir?.refresh();
      await _load();
    }
  }

  Future<void> _split(String alias) async {
    final c = _console, p = _p;
    if (c == null || p == null) return;
    if (await splitSpelling(
      context,
      c,
      character: false,
      id: p.id,
      alias: alias,
    )) {
      await _dir?.refresh();
      await _load();
    }
  }

  Future<void> _mergeInto() async {
    final c = _console, p = _p;
    if (c == null || p == null) return;
    final List<PersonRecord> all;
    try {
      all = await c.people();
    } on ServerException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!mounted) return;
    final target = await pickRecord(
      context,
      title: context.tr('app.person.merge_name_into', {'name': p.name}),
      rows: [
        for (final r in all)
          if (r.id != p.id)
            PickRow(
              id: r.id,
              name: r.name,
              hint: countsHint(r.works, r.quotes),
              spellings: r.spellings,
            ),
      ],
    );
    if (target == null || !mounted) return;
    if (await mergeTwo(
      context,
      c,
      character: false,
      a: PickRow(id: p.id, name: p.name),
      b: target,
    )) {
      await _dir?.refresh();
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _remove() async {
    final c = _console, p = _p;
    if (c == null || p == null) return;
    if (await removeRecord(
      context,
      c,
      character: false,
      id: p.id,
      name: p.name,
    )) {
      await _dir?.refresh();
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _edit() async {
    final p = _p;
    if (p == null) return;
    final name = TextEditingController(text: p.name);
    final sortName = TextEditingController(text: p.sortName);
    final born = TextEditingController(text: p.born);
    final died = TextEditingController(text: p.died);
    final bio = TextEditingController(text: p.bio);
    final links = TextEditingController(text: p.links);
    final note = TextEditingController(text: p.note);
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.person.edit_details')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                textCapitalization: TextCapitalization.words,
                controller: name,
                decoration: InputDecoration(
                  labelText: context.tr('common.field.name.label'),
                ),
              ),
              TextField(
                textCapitalization: TextCapitalization.words,
                controller: sortName,
                decoration: InputDecoration(
                  labelText: context.tr('identity.field.sort'),
                  helperText: context.tr('identity.row.sort.sub.person'),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      textCapitalization: TextCapitalization.none,
                      controller: born,
                      decoration: InputDecoration(
                        labelText: context.tr('common.field.born.label'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      textCapitalization: TextCapitalization.none,
                      controller: died,
                      decoration: InputDecoration(
                        labelText: context.tr('common.field.died.label'),
                      ),
                    ),
                  ),
                ],
              ),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: bio,
                minLines: 3,
                maxLines: 8,
                decoration: InputDecoration(
                  labelText: context.tr('app.person.about'),
                ),
              ),
              TextField(
                textCapitalization: TextCapitalization.none,
                controller: links,
                minLines: 2,
                maxLines: 5,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: context.tr('common.field.links.label'),
                  helperText: context.tr(
                    'app.people_console_actions.one_address_per_line',
                  ),
                ),
              ),
              TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: note,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: context.tr('identity.field.note'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('common.action.save.label')),
          ),
        ],
      ),
    );
    if (go != true || name.text.trim().isEmpty) return;
    await _run(
      (s) => s.save(
        _id,
        PersonEdit(
          name: name.text.trim(),
          sortName: sortName.text.trim(),
          born: born.text.trim(),
          died: died.text.trim(),
          bio: bio.text.trim(),
          links: links.text.trim(),
          note: note.text.trim(),
        ),
      ),
    );
  }

  /// Makes the record the server did not hold, then asks its sources for a portrait and details: a name that is
  /// only printed on a quote gets the same page as one the server already knew.
  Future<void> _addToLibrary() async {
    final s = _service;
    if (s == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await s.ensure(widget.kind, widget.name);
      try {
        await s.fetch(id);
      } on ServerException {
        // the record is made; a source that has nothing, or is down, leaves it plain for now
      }
      await _dir?.refresh();
      if (!mounted) return;
      setState(() => _id = id);
      await _load();
    } on ServerException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = _p;
    final name = p?.name.isNotEmpty == true ? p!.name : widget.name;
    final image = p?.image ?? _dir?.anyPerson(widget.name)?.image ?? '';
    final canEdit = p != null && (_service?.available ?? false);
    final years = _years(context, p?.born ?? '', p?.died ?? '');
    final credits = [...?p?.credits]
      ..sort((a, b) {
        if (a.year == 0 || b.year == 0) return b.year.compareTo(a.year);
        return a.year.compareTo(b.year);
      });
    return Scaffold(
      appBar: ShellAppBar(
        actions: [
          if (canEdit)
            PopupMenuButton<String>(
              icon: const Icon(Ti.dotsVertical),
              tooltip: context.tr('settings.appearance.contrast.more.label'),
              onSelected: (v) {
                switch (v) {
                  case 'edit':
                    _edit();
                  case 'fetch':
                    final messenger = ScaffoldMessenger.of(context);
                    _run((s) async {
                      final said = await s.fetch(_id);
                      messenger.showSnackBar(SnackBar(content: Text(said)));
                    });
                  case 'portrait':
                    _choose(signature: false);
                  case 'noportrait':
                    _run((s) => s.clearPortrait(_id));
                  case 'lookupsignature':
                    _lookUpSignature();
                  case 'signature':
                    _choose(signature: true);
                  case 'nosignature':
                    _run((s) => s.clearSignature(_id));
                  case 'names':
                    _names();
                  case 'merge':
                    _mergeInto();
                  case 'remove':
                    _remove();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(context.tr('app.person.edit_details')),
                ),
                PopupMenuItem(
                  value: 'fetch',
                  child: Text(
                    context.tr('app.person.look_up_portrait_and_details'),
                  ),
                ),
                PopupMenuItem(
                  value: 'portrait',
                  child: Text(context.tr('app.person.choose_a_portrait')),
                ),
                if (p.image.isNotEmpty)
                  PopupMenuItem(
                    value: 'noportrait',
                    child: Text(context.tr('app.person.remove_the_portrait')),
                  ),
                PopupMenuItem(
                  value: 'signature',
                  child: Text(context.tr('app.person.choose_a_signature')),
                ),
                PopupMenuItem(
                  value: 'lookupsignature',
                  child: Text(context.tr('app.person.look_up_a_signature')),
                ),
                if (p.signature.isNotEmpty)
                  PopupMenuItem(
                    value: 'nosignature',
                    child: Text(context.tr('app.person.remove_the_signature')),
                  ),
                if (_console != null) ...[
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'names',
                    child: Text(
                      context.tr(
                        'app.people_console_actions.names_and_spellings',
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'merge',
                    child: Text(
                      context.tr('app.person.merge_into_another_person'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'remove',
                    child: Text(context.tr('app.person.remove_this_person')),
                  ),
                ],
              ],
            ),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _Parts.portrait(context, image, name),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontFamily: quoteFont,
                              ),
                            ),
                            if (p != null && p.kinds.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                p.kinds
                                    .map(
                                      (k) =>
                                          k[0].toUpperCase() + k.substring(1),
                                    )
                                    .join(' · '),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                            if (years.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(years, style: theme.textTheme.bodyMedium),
                            ],
                            if (p != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                [
                                  countWords('quote', p.quotes + p.sharedLines),
                                  if (p.favourites > 0)
                                    countWords('favourite', p.favourites),
                                ].join(' · '),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: () {
                        widget.onFilter(ChipFilter(widget.name));
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Ti.quote),
                      label: Text(context.tr('app.person.show_their_quotes')),
                    ),
                  ),
                ),
                if (p == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Text(
                      _error ??
                          (_id == 0
                              ? context.tr(
                                  'app.person.your_server_has_no_page_for',
                                  {'name': name},
                                )
                              : context.tr(
                                  'app.person.the_server_could_not_be_reached',
                                )),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (p == null && _id == 0 && (_service?.available ?? false))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('add-to-library'),
                        onPressed: _addToLibrary,
                        icon: const Icon(Ti.plus),
                        label: Text(
                          context.tr('app.person.add_to_library', {
                            'name': name,
                          }),
                        ),
                      ),
                    ),
                  ),
                if (p != null && p.bio.isNotEmpty) ...[
                  _Parts.heading(context, 'About'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      p.bio,
                      maxLines: _moreBio ? null : 6,
                      overflow: _moreBio ? null : TextOverflow.ellipsis,
                    ),
                  ),
                  if (p.bio.length > 280)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => setState(() => _moreBio = !_moreBio),
                          child: Text(
                            _moreBio
                                ? context.tr('common.action.show-less.label')
                                : context.tr('context.more'),
                          ),
                        ),
                      ),
                    ),
                ],
                if (p != null && p.links.isNotEmpty) ...[
                  _Parts.heading(
                    context,
                    context.tr('common.field.links.label'),
                  ),
                  _Parts.links(context, p.links),
                ],
                if (p != null && p.signature.isNotEmpty) ...[
                  _Parts.heading(
                    context,
                    context.tr('common.field.signature.label'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: StoredPicture(
                      name: p.signature,
                      height: 56,
                      fit: BoxFit.contain,
                      tint: scheme.onSurface,
                    ),
                  ),
                ],
                if (p != null)
                  _Parts.aliases(
                    context,
                    p.aliases,
                    onSplit: _console == null ? null : _split,
                  ),
                if (credits.isNotEmpty) ...[
                  _Parts.heading(
                    context,
                    context.tr('metadata.section.works.label'),
                  ),
                  SizedBox(
                    height: 216,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final c in credits)
                          _WorkCard(
                            title: c.title,
                            cover: c.cover,
                            line: [
                              if (c.role.isNotEmpty) c.role,
                              if (c.year > 0) '${c.year}',
                            ].join(' · '),
                            onTap: () {
                              widget.onFilter(ChipFilter(c.title));
                              Navigator.of(context).pop();
                            },
                          ),
                      ],
                    ),
                  ),
                ],
                if (p != null && p.roles.isNotEmpty) ...[
                  _Parts.heading(
                    context,
                    context.tr('app.person.parts_played'),
                  ),
                  for (final r in p.roles)
                    ListTile(
                      leading: StoredPicture(
                        name: r.characterImage,
                        width: 40,
                        height: 40,
                        circle: true,
                        fallback: CircleAvatar(
                          backgroundColor: scheme.tertiaryContainer,
                          child: Text(
                            r.character.isEmpty
                                ? '?'
                                : r.character.characters.first.toUpperCase(),
                          ),
                        ),
                      ),
                      title: Text(r.character.isEmpty ? '—' : r.character),
                      subtitle: Text(r.workTitle),
                      onTap: () {
                        widget.onFilter(ChipFilter(r.workTitle));
                        Navigator.of(context).pop();
                      },
                    ),
                ],
                if (p != null && p.note.isNotEmpty) ...[
                  _Parts.heading(context, context.tr('identity.field.note')),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(p.note),
                  ),
                ],
                if (p != null)
                  _Parts.lines(context, p.lines, p.quotes, p.sharedLines),
              ],
            ),
    );
  }
}

class _WorkCard extends StatelessWidget {
  const _WorkCard({
    required this.title,
    required this.cover,
    required this.line,
    required this.onTap,
  });

  final String title, cover, line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: SizedBox(
        width: 100,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StoredPicture(
                name: cover,
                width: 100,
                height: 144,
                radius: 10,
                fallback: Container(
                  width: 100,
                  height: 144,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    title.isEmpty ? '?' : title.characters.first.toUpperCase(),
                    style: TextStyle(
                      fontFamily: quoteFont,
                      fontSize: 32,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
              if (line.isNotEmpty)
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A character: picture, description, other names, where they appear and who played them (the same role across
/// adaptations), and the quotes that name them.
class CharacterScreen extends StatefulWidget {
  const CharacterScreen({
    super.key,
    required this.id,
    required this.name,
    required this.onFilter,
    this.actor = '',
    this.photos,
  });

  final int id;
  final String name;

  /// The actor named under the character on the pill that was pressed ('' for none).
  final String actor;
  final ValueChanged<ChipFilter> onFilter;
  final PhotoSource? photos;

  @override
  State<CharacterScreen> createState() => _CharacterScreenState();
}

class _CharacterScreenState extends State<CharacterScreen> {
  late int _id = widget.id;
  CharacterDetail? _c;
  bool _loaded = false;
  String? _error;
  bool _moreText = false;
  PeopleService? _service;
  PeopleDirectory? _dir;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service == null) {
      _service = PeopleServiceScope.of(context);
      _dir = PeopleDirectoryScope.of(context);
      _load();
    }
  }

  Future<void> _load() async {
    final s = _service;
    if (s == null || !s.available || _id == 0) {
      setState(() => _loaded = true);
      return;
    }
    try {
      final c = await s.character(_id);
      if (!mounted) return;
      setState(() {
        _c = c;
        _loaded = true;
      });
    } on ServerException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loaded = true;
      });
    }
  }

  PeopleConsole? get _console {
    final c = PeopleConsoleScope.of(context);
    return c != null && c.available ? c : null;
  }

  /// Makes the character the server did not hold, so the page gets the menu every other character has.
  Future<void> _create() async {
    final c = _console;
    if (c == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await c.ensureCharacter(widget.name);
      await _dir?.refresh();
      if (!mounted) return;
      setState(() => _id = id);
      await _load();
    } on ServerException catch (e) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _afterChange() async {
    await _dir?.refresh();
    await _load();
  }

  Future<void> _editDetails() async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    final e = await characterForm(
      context,
      name: ch.name,
      description: ch.description,
      born: ch.born,
      links: ch.links,
      note: ch.note,
    );
    if (e == null || !mounted) return;
    if (await consoleCall(context, () => c.saveCharacter(ch.id, e))) {
      await _afterChange();
    }
  }

  Future<void> _names() async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    if (await editSpellings(
      context,
      c,
      character: true,
      id: ch.id,
      names: [ch.name, ...ch.aliases],
    )) {
      await _afterChange();
    }
  }

  Future<void> _split(String alias) async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    if (await splitSpelling(
      context,
      c,
      character: true,
      id: ch.id,
      alias: alias,
    )) {
      await _afterChange();
    }
  }

  Future<void> _picture() async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    final pick = await choosePicture(
      context,
      title: context.tr('anthologies.front.cover.choose'),
      stills: [
        for (final a in ch.appearances)
          if (a.castId > 0 && a.characterImage.isNotEmpty) a,
      ],
    );
    if (pick == null || !mounted) return;
    if (pick is FromStill) {
      if (await consoleCall(
        context,
        () => c.promoteAppearance(ch.id, pick.castId),
      )) {
        await _afterChange();
      }
      return;
    }
    if (pick is FromLink) {
      if (await consoleCall(
        context,
        () => c.setCharacterImageFromLink(ch.id, pick.url),
      )) {
        await _afterChange();
      }
      return;
    }
    final path = await (widget.photos ?? DevicePhotos()).choose();
    if (path == null || !mounted) return;
    final bytes = await File(path).readAsBytes();
    if (!mounted) return;
    if (await consoleCall(
      context,
      () => c.uploadCharacterImage(
        ch.id,
        bytes,
        path.split(RegExp(r'[\\/]')).last,
      ),
    )) {
      await _afterChange();
    }
  }

  Future<void> _addToWork() async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    final List<LibraryWork> all;
    try {
      all = await c.libraryWorks();
    } on ServerException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!mounted) return;
    final on = {for (final a in ch.appearances) '${a.kind}:${a.workId}'};
    final open = [
      for (final w in all)
        if (!on.contains('${w.kind}:${w.id}')) w,
    ];
    if (open.isEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(context.tr('identity.character.works.add.none')),
          ),
        );
      return;
    }
    final pick = await pickWorkForCharacter(context, open);
    if (pick == null || !mounted) return;
    final (work, actor) = pick;
    if (await consoleCall(
      context,
      () => c.addToWork(ch.id, work, actor: actor),
    )) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(
                context.tr('identity.character.works.add.done', {
                  'title': work.title,
                }),
              ),
            ),
          );
      }
      await _afterChange();
    }
  }

  /// Takes the character off one work. While quotes there still name them the server refuses and says how many, so
  /// the reader chooses between clearing the speaker and another name, and the same press is made again.
  Future<void> _leaveWork(CastAppearance a) async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    String? quotes;
    var to = '';
    while (true) {
      try {
        await c.removeFromWork(ch.id, a.castId, quotes: quotes, to: to);
        break;
      } on QuotesStillNameThem catch (e) {
        if (!mounted) return;
        final fate = await askQuotesFate(
          context,
          count: e.count,
          work: a.workTitle,
          name: ch.name,
        );
        if (fate == null || !mounted) return;
        quotes = fate.mode;
        to = fate.to;
      } on ServerException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(e.message)));
        }
        return;
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              context.tr('identity.character.works.remove.done', {
                'title': a.workTitle,
              }),
            ),
          ),
        );
    }
    await _afterChange();
  }

  Future<void> _noPicture() async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    if (await consoleCall(context, () => c.clearCharacterImage(ch.id))) {
      await _afterChange();
    }
  }

  Future<void> _mergeInto() async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    final List<CharacterRecord> all;
    try {
      all = await c.characters();
    } on ServerException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
    if (!mounted) return;
    final target = await pickRecord(
      context,
      title: context.tr('app.person.merge_name_into', {'name': ch.name}),
      rows: [
        for (final r in all)
          if (r.id != ch.id)
            PickRow(
              id: r.id,
              name: r.name,
              hint: [
                if (r.worksIn.isNotEmpty)
                  r.worksIn.take(2).map((w) => w.title).join(', '),
                countsHint(r.works, r.quotes),
              ].where((s) => s.isNotEmpty).join(' · '),
            ),
      ],
    );
    if (target == null || !mounted) return;
    if (await mergeTwo(
      context,
      c,
      character: true,
      a: PickRow(id: ch.id, name: ch.name),
      b: target,
    )) {
      await _dir?.refresh();
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _remove() async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    if (await removeRecord(
      context,
      c,
      character: true,
      id: ch.id,
      name: ch.name,
    )) {
      await _dir?.refresh();
      if (mounted) Navigator.of(context).pop();
    }
  }

  void _openActor(String actor) {
    final info = _dir?.person('actor', actor) ?? _dir?.anyPerson(actor);
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PersonScreen(
          id: info?.id ?? 0,
          name: actor,
          kind: 'actor',
          onFilter: (f) {
            widget.onFilter(f);
            Navigator.of(context).pop();
          },
          photos: widget.photos,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = _c;
    final name = c?.name.isNotEmpty == true ? c!.name : widget.name;
    final image = c?.image ?? _dir?.characterImage(widget.name) ?? '';
    // who plays them: each actor once, in the order of the works
    final actors = <String>[];
    for (final a in c?.appearances ?? const <CastAppearance>[]) {
      if (a.actor.isNotEmpty && !actors.contains(a.actor)) actors.add(a.actor);
    }
    if (actors.isEmpty && widget.actor.isNotEmpty) actors.add(widget.actor);
    return Scaffold(
      appBar: ShellAppBar(
        actions: [
          if (c != null && _console != null)
            PopupMenuButton<String>(
              icon: const Icon(Ti.dotsVertical),
              tooltip: context.tr('settings.appearance.contrast.more.label'),
              onSelected: (v) {
                switch (v) {
                  case 'edit':
                    _editDetails();
                  case 'names':
                    _names();
                  case 'picture':
                    _picture();
                  case 'nopicture':
                    _noPicture();
                  case 'addwork':
                    _addToWork();
                  case 'merge':
                    _mergeInto();
                  case 'remove':
                    _remove();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(context.tr('app.person.edit_details')),
                ),
                PopupMenuItem(
                  value: 'names',
                  child: Text(
                    context.tr(
                      'app.people_console_actions.names_and_spellings',
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'picture',
                  child: Text(context.tr('anthologies.front.cover.choose')),
                ),
                if (c.image.isNotEmpty)
                  PopupMenuItem(
                    value: 'nopicture',
                    child: Text(context.tr('anthologies.front.cover.remove')),
                  ),
                PopupMenuItem(
                  value: 'addwork',
                  child: Text(context.tr('identity.character.works.add.label')),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'merge',
                  child: Text(
                    context.tr('app.person.merge_into_another_character'),
                  ),
                ),
                PopupMenuItem(
                  value: 'remove',
                  child: Text(context.tr('app.person.remove_this_character')),
                ),
              ],
            ),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Row(
                    children: [
                      _Parts.portrait(context, image, name),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontFamily: quoteFont,
                              ),
                            ),
                            Text(
                              context.tr('common.field.character.label'),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                            if (c != null && c.born.isNotEmpty)
                              Text(
                                context.tr('app.person.born_born', {
                                  'born': c.born,
                                }),
                                style: theme.textTheme.bodyMedium,
                              ),
                            if (c != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                [
                                  countWords('quote', c.quotes + c.sharedLines),
                                  if (c.favourites > 0)
                                    countWords('favourite', c.favourites),
                                ].join(' · '),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: () {
                        widget.onFilter(ChipFilter(widget.name));
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Ti.quote),
                      label: Text(context.tr('app.person.show_their_quotes')),
                    ),
                  ),
                ),
                if (c == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Text(
                      _error ??
                          (_id == 0
                              ? context.tr(
                                  'app.person.your_server_has_no_page_for',
                                  {'name': name},
                                )
                              : context.tr(
                                  'app.person.the_server_could_not_be_reached',
                                )),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (c == null && _id == 0 && _console != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('add-to-library'),
                        onPressed: _create,
                        icon: const Icon(Ti.plus),
                        label: Text(
                          context.tr('app.person.add_to_library', {
                            'name': name,
                          }),
                        ),
                      ),
                    ),
                  ),
                if (c != null && c.description.isNotEmpty) ...[
                  _Parts.heading(context, 'About'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      c.description,
                      maxLines: _moreText ? null : 6,
                      overflow: _moreText ? null : TextOverflow.ellipsis,
                    ),
                  ),
                  if (c.description.length > 280)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () =>
                              setState(() => _moreText = !_moreText),
                          child: Text(
                            _moreText
                                ? context.tr('common.action.show-less.label')
                                : context.tr('context.more'),
                          ),
                        ),
                      ),
                    ),
                ],
                if (actors.isNotEmpty) ...[
                  _Parts.heading(
                    context,
                    actors.length == 1
                        ? context.tr('identity.seg.played')
                        : context.tr('app.person.played_by_across_adaptations'),
                  ),
                  for (final a in actors)
                    ListTile(
                      leading: StoredPicture(
                        name: _dir?.anyPerson(a)?.image ?? '',
                        width: 40,
                        height: 40,
                        circle: true,
                        fallback: CircleAvatar(
                          backgroundColor: scheme.secondaryContainer,
                          child: Text(a.characters.first.toUpperCase()),
                        ),
                      ),
                      title: Text(a),
                      subtitle: Text(
                        [
                          for (final x
                              in c?.appearances ?? const <CastAppearance>[])
                            if (x.actor == a) x.workTitle,
                        ].join(' · '),
                      ),
                      trailing: const Icon(Ti.chevronRight),
                      onTap: () => _openActor(a),
                    ),
                ],
                if (c != null && c.links.isNotEmpty) ...[
                  _Parts.heading(
                    context,
                    context.tr('common.field.links.label'),
                  ),
                  _Parts.links(context, c.links),
                ],
                if (c != null)
                  _Parts.aliases(
                    context,
                    c.aliases,
                    onSplit: _console == null ? null : _split,
                  ),
                if (c != null && c.appearances.isNotEmpty) ...[
                  _Parts.heading(context, context.tr('app.person.appears_in')),
                  for (final a in c.appearances)
                    ListTile(
                      title: Text(a.workTitle),
                      subtitle: a.actor.isEmpty
                          ? null
                          : Text(
                              context.tr('app.person.played_by_actor', {
                                'actor': a.actor,
                              }),
                            ),
                      trailing: _console != null && a.castId > 0
                          ? IconButton(
                              tooltip: context.tr(
                                'app.person.remove_from_this_work',
                              ),
                              icon: Icon(Ti.unlink),
                              onPressed: () => _leaveWork(a),
                            )
                          : null,
                      onTap: () {
                        widget.onFilter(ChipFilter(a.workTitle));
                        Navigator.of(context).pop();
                      },
                    ),
                ],
                if (c != null && c.note.isNotEmpty) ...[
                  _Parts.heading(context, context.tr('identity.field.note')),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(c.note),
                  ),
                ],
                if (c != null)
                  _Parts.lines(context, c.lines, c.quotes, c.sharedLines),
              ],
            ),
    );
  }
}
