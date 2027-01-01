import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../widgets/date_field.dart';
import '../text/human_date.dart';
import '../detail/empty_fold.dart';
import '../detail/detail_frame.dart';
import '../detail/image_viewer.dart';
import '../detail/inline_edit.dart';
import 'choose_person_screen.dart';
import 'person_parts.dart';
import '../theme/danger.dart';

import '../api/server_call.dart';
import '../capture/photo_source.dart';
import '../library/quote_chips.dart';
import '../lookup/kept_people.dart';
import '../lookup/lookups.dart';
import '../lookup/namesakes.dart' show PersonFamily, familyOf;
import '../lookup/notes.dart';
import '../lookup/people_doors.dart';
import '../people/choices.dart';
import '../people/people_console.dart';
import '../people/people_directory.dart';
import '../people/people_service.dart';
import '../people/frame_dialog.dart';
import '../people/picture.dart';
import '../theme/app_theme.dart';
import 'people_console_actions.dart';
import 'role_name.dart';
import '../l10n/l10n.dart';
import '../widgets/outcome.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../widgets/problem_note.dart';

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
  ChipFilter? chosen;
  void pick(ChipFilter f) => chosen = f;
  if (chip.kind == ChipKind.character) {
    final c = dir?.character(chip.name);
    await showDetailSheet<void>(
      context,
      (_) => CharacterScreen(
        id: c?.id ?? 0,
        name: chip.name,
        actor: chip.actor,
        onFilter: pick,
        photos: photos,
      ),
    );
  } else {
    final p = dir?.person(
      chip.kind == ChipKind.author ? 'author' : 'speaker',
      chip.name,
    );
    await showDetailSheet<void>(
      context,
      (_) => PersonScreen(
        id: (p ?? dir?.anyPerson(chip.name))?.id ?? 0,
        name: chip.name,
        kind: chip.kind == ChipKind.author ? 'author' : 'speaker',
        onFilter: pick,
        photos: photos,
      ),
    );
  }
  final f = chosen;
  if (f != null) onFilter(f);
}

/// What the people pages share: the quotes that name them and the pick of a spelling to split out.
class _Parts {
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
        DetailLabel(context.tr('account.widget.field.quotes')),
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
                                Ti.heartFilled,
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              context.tr('app.person.showing_n_of_total_show_their', {
                'n': lines.length,
                'total': total,
                // the words on the button above, which counts the shared lines too
                'button': trn('app.person.show_n_quotes', total + shared),
              }),
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (shared > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              trn('app.person.shared_more', shared),
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  /// Asks which spelling to make a record of its own; null when the reader backs out.
  static Future<String?> pickSpelling(
    BuildContext context,
    List<String> aliases,
  ) => showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(context.tr('app.person.split_a_spelling_out')),
      children: [
        for (final a in aliases)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(a),
            child: Text(a),
          ),
      ],
    ),
  );

  /// The row under the strip once a work is chosen: it opens that work's quotes, as pressing its tile used to.
  static Widget openWork(
    BuildContext context,
    String title,
    String line,
    VoidCallback onOpen,
  ) => DetailCard(
    child: ListTile(
      title: Text(context.tr('app.person.open_work', {'title': title})),
      subtitle: line.isEmpty ? null : Text(line),
      trailing: const Icon(Ti.chevronRight),
      onTap: onOpen,
    ),
  );

  /// The caption's note that the card under it is the record itself, whichever work was chosen.
  static Widget reaches(BuildContext context) => Text(
    context.tr('app.person.reaches_every_work'),
    style: Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );

  /// Rows with a hairline between them, as the card in the mockup has.
  static Widget divided(BuildContext context, List<Widget> rows) => Column(
    children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0)
          Divider(
            height: 1,
            thickness: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        rows[i],
      ],
    ],
  );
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
  final _emptyDetails = EmptyFold();

  /// The record's id: the page's own, until the reader makes a record for a name the server did not hold.
  late int _id = widget.id;
  PersonDetail? _p;

  /// The work chosen on the strip, an index into the credits; -1 is every work.
  int _scope = -1;
  bool _loaded = false;
  final _bigName = GlobalKey();

  /// The portrait Reframe can work on: the record's, once the phone has shown it can draw it ('' until then).
  String _framable = '';
  ServerException? _error;
  PeopleService? _service;
  PeopleDirectory? _dir;
  PeopleChoices? _choices;

  /// This phone's own question about the name, while it waits.
  ChoiceKey? _phoneAsks;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service == null) {
      _service = PeopleServiceScope.of(context);
      _dir = PeopleDirectoryScope.of(context);
      _choices = PeopleChoicesScope.of(context);
      _choices?.changes.addListener(_choicesChanged);
      _lookForQuestion();
      _load();
    }
  }

  @override
  void dispose() {
    _choices?.changes.removeListener(_choicesChanged);
    super.dispose();
  }

  Future<void> _lookForQuestion() async {
    final key = await _choices?.waitingOnPhone(widget.name);
    if (mounted && key != _phoneAsks) setState(() => _phoneAsks = key);
  }

  /// A question was raised or answered: what the page draws may have changed with it.
  Future<void> _choicesChanged() async {
    // an answer waiting to be sent is known at once: the line goes before anything is read again
    if (mounted) setState(() {});
    await _lookForQuestion();
    await _dir?.refresh();
    if (mounted) await _load();
  }

  /// Several people share the name: the chooser at once, or the line saying it was answered "None of these".
  Future<void> _asked(ChoiceAsked asked) async {
    final choices = _choices;
    if (choices == null) return;
    final kind = await _askKind();
    if (!mounted) return;
    await showAsked(
      context,
      choices,
      asked,
      name: _p?.name.isNotEmpty == true ? _p!.name : widget.name,
      personId: _id,
      kind: kind,
      identified: _identified,
    );
  }

  /// Whether the server's record already says who this is.
  bool get _identified => _p?.sourceId.isNotEmpty ?? false;

  /// Whether the page is about a studio or a publisher, whose words say company: by the record's credits (a game's
  /// director is its studio) or its roles, and before there is either, by the role it was looked up or opened as.
  bool get _company {
    bool company(String kind) => familyOf(kind) == PersonFamily.company;
    final p = _p;
    if (p != null && (p.credits.isNotEmpty || p.kinds.isNotEmpty)) {
      return p.kinds.any(company) ||
          p.credits.any(
            (c) =>
                company(c.role) ||
                (c.role == 'director' && c.mediaType == 'game'),
          );
    }
    return company(_lookups?.kept(widget.name)?.kind ?? widget.kind);
  }

  /// The role the name is asked about as.
  Future<String> _askKind() async {
    final kinds = _p?.kinds ?? const <String>[];
    if (kinds.length == 1) return kinds.first;
    final l = _lookups;
    return l == null ? widget.kind : _role(l);
  }

  /// "Not this person?": everybody of the name, asked for again, whatever the record already says.
  Future<void> _askAgain() async {
    final choices = _choices;
    if (choices == null) return;
    final name = _p?.name.isNotEmpty == true ? _p!.name : widget.name;
    final kind = await _askKind();
    if (!mounted) return;
    await openChooser(
      context,
      choices: choices,
      name: name,
      load: () => choices.askAgain(
        personId: _id,
        name: name,
        kind: kind,
        identified: _identified,
      ),
    );
  }

  /// The question waiting about this name, if one is: the server's on the record, or this phone's own.
  ChoiceKey? get _waiting {
    final theirs = _p?.choice;
    if (theirs != null && theirs.waiting && theirs.options > 0) {
      final key = (id: theirs.id, onPhone: false);
      // answered here and not sent yet: the page does not ask a second time
      return (_choices?.queued(key) ?? false) ? null : key;
    }
    return _phoneAsks;
  }

  Future<void> _chooseWho(ChoiceKey key) async {
    final choices = _choices;
    if (choices == null) return;
    await openChooser(
      context,
      choices: choices,
      name: _p?.name.isNotEmpty == true ? _p!.name : widget.name,
      load: () => choices.choice(key),
    );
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
      _lookAtPortrait(p?.image ?? '');
    } on ServerException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loaded = true;
      });
    }
  }

  Future<void> _lookAtPortrait(String image) async {
    if (image.isEmpty) return;
    final ok = await canReframe(await _dir?.file(image));
    if (mounted) setState(() => _framable = ok ? image : '');
  }

  Future<void> _run(
    Future<void> Function(PeopleService s) job, {
    bool fetching = false,
  }) async {
    final s = _service;
    if (s == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final keys = keysAction(context);
    try {
      await job(s);
      await _dir?.refresh();
      await _load();
    } on ServerException catch (e) {
      _say(messenger, e, keys, fetching: fetching);
    } on ChoiceAsked catch (asked) {
      // the record now says a question stands on it
      await _load();
      await _asked(asked);
    }
  }

  /// The failure in its own words (with [fetching], as a fetch that could not be done), with the way to the keys
  /// where a source lacked one.
  void _say(
    ScaffoldMessengerState messenger,
    ServerException e,
    SnackBarAction? keys, {
    bool fetching = false,
  }) => sayOutcome(
    messenger,
    fetching ? notFetchedWords(e) : e.message,
    action: e is LookupProblem && e.needsKey ? keys : null,
  );

  /// This phone's own lookups of who the page is about, where the app has them.
  PersonLookups? get _lookups {
    final Object? s = _service;
    return s is PersonLookups ? s : null;
  }

  /// A step of a lookup this phone makes with no record to file it on.
  Future<void> _onPhone(Future<String?> Function(PersonLookups l) step) async {
    final l = _lookups;
    if (l == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final keys = keysAction(context);
    try {
      final said = await step(l);
      if (said != null) sayOutcome(messenger, said);
    } on NothingFound {
      sayOutcome(messenger, fetchedWords(const []));
    } on ServerException catch (e) {
      _say(messenger, e, keys, fetching: true);
    } on ChoiceAsked catch (asked) {
      await _lookForQuestion();
      await _asked(asked);
    }
    await _dir?.refresh();
    if (mounted) setState(() {});
  }

  Future<String> _role(PersonLookups l) => l.roleOf(widget.name, widget.kind);

  // that this phone looked is said by the line on the page (PhoneNote), so the message says only what was filled
  Future<void> _lookUpHere() => _onPhone(
    (l) async => fetchedWords(
      await l.lookUp(await _role(l), widget.name, serverId: _id),
    ),
  );

  /// [_lookUpSignature] for a page with no record: found, shown, and kept on the phone when accepted.
  Future<void> _signatureHere() => _onPhone((l) async {
    final none = context.tr('identity.signature.fetch.none');
    final kept = fetchedWords([context.tr('common.field.signature.label')]);
    final role = await _role(l);
    final found = await l.findSignature(role, widget.name);
    if (found == null) return none;
    if (!mounted || !await _wantsSignature(found, widget.name)) return null;
    await l.keepSignature(role, widget.name, found, serverId: _id);
    return kept;
  });

  Future<bool> _wantsSignature(Uint8List found, String name) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            context.tr('identity.signature.dialog.title', {'name': name}),
          ),
          content: Image.memory(found, fit: BoxFit.contain),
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
      ) ==
      true;

  /// What this phone kept about a name with no record to draw.
  List<Widget> _keptRows(BuildContext context, KeptPerson k) {
    final p = k.asDetail();
    final rows = [
      for (final (key, label, value, lived) in [
        ('person-born', 'common.field.born.label', p.born, true),
        ('person-died', 'common.field.died.label', p.died, true),
        ('person-about', 'app.person.about', p.bio, false),
      ])
        if (value.isNotEmpty)
          lived
              ? InlineDate(
                  key: ValueKey(key),
                  label: context.tr(label),
                  value: value,
                  spec: DateSpec.lived,
                  locked: true,
                  onSave: (_, _) async {},
                )
              : InlineText(
                  key: ValueKey(key),
                  label: context.tr(label),
                  value: value,
                  multiline: true,
                  stacked: true,
                  locked: true,
                  onSave: (_) async {},
                ),
    ];
    return [
      const PhoneNote(
        KeptByPhone(),
        padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
      ),
      if (rows.isNotEmpty) ...[
        DetailLabel(context.tr('app.person.about')),
        DetailCard(child: _Parts.divided(context, rows)),
      ],
      if (p.links.isNotEmpty)
        LinksSection(value: p.links, locked: true, onSave: (_) async {}),
      if (p.signature.isNotEmpty) ...[
        DetailLabel(context.tr('common.field.signature.label')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: StoredPicture(
            name: p.signature,
            height: 56,
            fit: BoxFit.contain,
            tint: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    ];
  }

  Future<void> _choose({required bool signature}) async {
    if (!signature) {
      final pick = await choosePicture(
        context,
        title: context.tr('app.person.choose_a_portrait'),
      );
      if (pick == null || !mounted) return;
      if (pick is FromLink) {
        final messenger = ScaffoldMessenger.of(context);
        final got = fetchedWords([
          context.tr('app.metadata_tools.field_portrait'),
        ]);
        await _run((s) async {
          await s.setPortraitFromLink(_id, pick.url);
          sayOutcome(messenger, got);
        }, fetching: true);
        return;
      }
    }
    final path = await (widget.photos ?? DevicePhotos()).choose();
    if (path == null || !mounted) return;
    var bytes = await (widget.readBytes ?? (p) => File(p).readAsBytes())(path);
    var fileName = path.split(RegExp(r'[\\/]')).last;
    if (!signature) {
      // a portrait is shown as a circle: a picture that would be cut is framed first, as on the website
      if (!mounted) return;
      final framed = await frameIfNeeded(context, bytes, widget.name);
      if (framed == null || !mounted) return;
      if (!identical(framed, bytes)) fileName = 'portrait.png';
      bytes = framed;
    }
    await _run(
      (s) => signature
          ? s.uploadSignature(_id, bytes, fileName)
          : s.uploadPortrait(_id, bytes, fileName),
    );
  }

  /// Moves or resizes the portrait already kept, from the phone's own copy of it, and keeps the result in its place.
  Future<void> _reframe(String image) async {
    final file = await _dir?.file(image);
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final framed = await showFrame(
      context,
      bytes: bytes,
      name: widget.name,
      reframing: true,
    );
    if (framed == null) return;
    await _run((s) => s.uploadPortrait(_id, framed, 'portrait.png'));
  }

  /// Looks for a signature, shows what was found and keeps it only when the reader accepts it.
  Future<void> _lookUpSignature() async {
    final s = _service;
    if (s == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final keys = keysAction(context);
    final Uint8List? found;
    try {
      found = await s.lookUpSignature(_id);
    } on ServerException catch (e) {
      _say(messenger, e, keys, fetching: true);
      return;
    } on ChoiceAsked catch (asked) {
      await _asked(asked);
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
    if (!await _wantsSignature(found, _p?.name ?? widget.name) || !mounted) {
      return;
    }
    final bytes = found;
    final kept = fetchedWords([context.tr('common.field.signature.label')]);
    await _run((s) async {
      await s.uploadSignature(_id, bytes, 'signature.png', source: 'wikidata');
      sayOutcome(messenger, kept);
    });
  }

  PeopleConsole? get _console {
    final c = PeopleConsoleScope.of(context);
    return c != null && c.available ? c : null;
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

  /// Saves one field of the record. The server takes only what [PersonEdit] carries, so a single field is a
  /// single-field save; a refusal is said in the server's words and keeps the field open.
  Future<void> _saveField(PersonEdit e) async {
    final s = _service;
    if (s == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await s.save(_id, e);
      await _dir?.refresh();
      await _load();
    } on ServerException catch (x) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(x.message)));
      throw const KeepOpen();
    }
  }

  List<Widget> _rows(BuildContext context, PersonDetail p, bool canEdit) {
    final lock = !canEdit;
    final console = _console;
    return [
      if (lock || console == null)
        ServerKeptNote(context.tr('app.person.kept_on_server')),
      ..._emptyDetails.apply(context, [
        InlineText(
          key: const ValueKey('person-name'),
          label: context.tr('common.field.name.label'),
          value: p.name,
          caps: TextCapitalization.words,
          locked: lock,
          onSave: (v) => v.isEmpty
              ? Future<void>.value()
              : _saveField(PersonEdit(name: v)),
        ),
        InlineText(
          key: const ValueKey('person-sort'),
          label: context.tr('app.person.sort_name'),
          value: p.sortName,
          caps: TextCapitalization.words,
          locked: lock,
          onSave: (v) => _saveField(PersonEdit(sortName: v)),
        ),
        InlineDate(
          key: const ValueKey('person-born'),
          label: context.tr('common.field.born.label'),
          value: p.born,
          spec: DateSpec.lived,
          locked: lock,
          onSave: (v, _) => _saveField(PersonEdit(born: v)),
        ),
        InlineDate(
          key: const ValueKey('person-died'),
          label: context.tr('common.field.died.label'),
          value: p.died,
          spec: DateSpec.lived,
          locked: lock,
          onSave: (v, _) => _saveField(PersonEdit(died: v)),
        ),
        InlineText(
          key: const ValueKey('person-about'),
          label: context.tr('app.person.about'),
          value: p.bio,
          multiline: true,
          stacked: true,
          locked: lock,
          onSave: (v) => _saveField(PersonEdit(bio: v)),
        ),
        InlineText(
          key: const ValueKey('person-aliases'),
          label: context.tr('app.person.also_written_as'),
          value: joinAliases(p.aliases),
          caps: TextCapitalization.words,
          locked: console == null,
          onSave: (v) => _saveAliases(splitAliases(v)),
        ),
        InlineText(
          key: const ValueKey('person-note'),
          label: context.tr('identity.field.note'),
          value: p.note,
          multiline: true,
          stacked: true,
          locked: lock,
          onSave: (v) => _saveField(PersonEdit(note: v)),
        ),
      ], onChanged: () => setState(() {})),
    ];
  }

  /// Keeps the other spellings: the name it prints under stays first, as the server's names box has it.
  Future<void> _saveAliases(List<String> aliases) async {
    final c = _console, p = _p;
    if (c == null || p == null) return;
    final names = [p.name, ...aliases.where((a) => a != p.name)];
    if (!await consoleCall(
      context,
      () => c.setNames(character: false, id: p.id, names: names),
    )) {
      throw const KeepOpen();
    }
    await _dir?.refresh();
    await _load();
  }

  Future<void> _splitOut() async {
    final p = _p;
    if (p == null || p.aliases.isEmpty) return;
    final a = await _Parts.pickSpelling(context, p.aliases);
    if (a != null && mounted) await _split(a);
  }

  /// Makes the record the server did not hold, then asks its sources for a portrait and details: a name that is
  /// only printed on a quote gets the same page as one the server already knew.
  Future<void> _addToLibrary() async {
    final s = _service;
    if (s == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await s.ensure(widget.kind, widget.name);
      var said = '';
      ChoiceAsked? asked;
      try {
        said = await s.fetch(id);
      } on ServerException catch (e) {
        // the record is made all the same: a source that is down leaves it plain for now
        said = notFetchedWords(e);
      } on ChoiceAsked catch (e) {
        asked = e;
      }
      await _dir?.refresh();
      if (!mounted) return;
      setState(() => _id = id);
      await _load();
      if (asked != null) return await _asked(asked);
      sayOutcome(messenger, said);
    } on ServerException catch (e) {
      // no server to file them on: looked up here, and filed when it answers
      if (_lookups != null && mounted && phoneShouldTry(e)) {
        return _lookUpHere();
      }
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
    // with no record, what this phone looked up itself
    final kept = p == null ? _lookups?.kept(widget.name) : null;
    final seen = _dir?.anyPerson(widget.name)?.image ?? '';
    final image = p?.image ?? (seen.isNotEmpty ? seen : kept?.portrait ?? '');
    // offered where there is no server to ask, or it did not answer
    final error = _error;
    final onPhone =
        p == null &&
        _lookups != null &&
        (!(_service?.available ?? false) ||
            (error != null && phoneShouldTry(error)));
    final canEdit = p != null && (_service?.available ?? false);
    final credits = [...?p?.credits]
      ..sort((a, b) {
        if (a.year == 0 || b.year == 0) return b.year.compareTo(a.year);
        return a.year.compareTo(b.year);
      });
    final scope = _scope >= 0 && _scope < credits.length ? _scope : -1;
    String creditLine(PersonCredit c) => [
      if (c.role.isNotEmpty) roleName(context, c.role),
      if (c.year != 0) yearText(c.year),
    ].join(' · ');
    final lived = p == null
        ? ''
        : p.died.isNotEmpty
        ? '${p.born.isEmpty ? '?' : humanPartialDate(p.born)} – '
              '${humanPartialDate(p.died)}'
        : humanPartialDate(p.born);
    // beside the look-ups, well before "Delete this person"
    final notThem =
        (canEdit || kept != null) && (_choices?.canAskAgain ?? false)
        ? ToolPill(
            label: context.tr(
              _company
                  ? 'people.choice.not-this-company.label'
                  : 'people.choice.not-this.label',
            ),
            onPressed: _askAgain,
          )
        : null;
    final pills = <Widget>[
      if (canEdit) ...[
        ToolPill(
          label: context.tr('app.person.choose_a_portrait'),
          onPressed: () => _choose(signature: false),
        ),
        if (p.image.isNotEmpty && p.image == _framable)
          ToolPill(
            label: context.tr('frame.reframe.label'),
            onPressed: () => _reframe(p.image),
          ),
        if (p.image.isNotEmpty)
          ToolPill(
            label: context.tr('app.person.remove_the_portrait'),
            onPressed: () => _run((s) => s.clearPortrait(_id)),
          ),
        ToolPill(
          label: context.tr('app.person.look_up_portrait_and_details'),
          onPressed: () {
            final messenger = ScaffoldMessenger.of(context);
            _run(
              (s) async => sayOutcome(messenger, await s.fetch(_id)),
              fetching: true,
            );
          },
        ),
        ?notThem,
        ToolPill(
          label: context.tr('app.person.choose_a_signature'),
          onPressed: () => _choose(signature: true),
        ),
        ToolPill(
          label: context.tr('app.person.look_up_a_signature'),
          onPressed: _lookUpSignature,
        ),
        if (p.signature.isNotEmpty)
          ToolPill(
            label: context.tr('app.person.remove_the_signature'),
            onPressed: () => _run((s) => s.clearSignature(_id)),
          ),
        if (_console != null && p.aliases.isNotEmpty)
          ToolPill(
            label: context.tr('app.person.split_a_spelling_out'),
            onPressed: _splitOut,
          ),
        if (_console != null)
          ToolPill(
            label: context.tr('app.person.merge_into_another_person'),
            onPressed: _mergeInto,
          ),
        if (_console != null)
          ToolPill(
            label: context.tr('app.person.delete_this_person'),
            icon: Ti.trash,
            danger: true,
            onPressed: _remove,
          ),
      ],
      if (onPhone) ...[
        ToolPill(
          label: context.tr('app.person.look_up_portrait_and_details'),
          onPressed: _lookUpHere,
        ),
        ToolPill(
          label: context.tr('app.person.look_up_a_signature'),
          onPressed: _signatureHere,
        ),
      ],
      if (!canEdit) ?notThem,
      if (kept != null)
        ToolPill(
          label: context.tr('app.lookup.discard_kept'),
          onPressed: () => _onPhone((l) async {
            await l.forget(widget.name);
            return null;
          }),
        ),
    ];
    // no record: the server has none, or there is no server to ask
    final noRecord = p == null && (_id == 0 || _error?.status == 404);
    return DetailFrame(
      title: name,
      bigTitle: _loaded ? _bigName : null,
      subtitle: context.tr('app.person.kind_person'),
      children: !_loaded
          ? const [
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ]
          : [
              PersonHero(
                image: image,
                name: name,
                nameKey: _bigName,
                viewerActions: [
                  if (canEdit) ...[
                    ViewerAction(
                      context.tr('app.person.choose_a_portrait'),
                      () => _choose(signature: false),
                      icon: Ti.photo,
                    ),
                    if (p.image.isNotEmpty && p.image == _framable)
                      ViewerAction(
                        context.tr('frame.reframe.label'),
                        () => _reframe(p.image),
                      ),
                  ],
                ],
                lines: [
                  if (p != null && p.kinds.isNotEmpty)
                    p.kinds.map((k) => roleName(context, k)).join(' · '),
                  if (kept != null) roleName(context, kept.kind),
                  if (lived.isNotEmpty) lived,
                ],
              ),
              // a name several people share says so before anything else on the page
              if (_waiting case final asks?)
                _WhoIsIt(company: _company, onChoose: () => _chooseWho(asks)),
              // what is missing is said before what can still be done about it
              if (p == null && kept == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: _missing(
                    context,
                    _error,
                    _id,
                    name,
                    _load,
                    paired: _service?.available ?? false,
                  ),
                ),
              // nothing to show is not offered: a button that opens an empty list is a dead end
              if (p == null || p.quotes + p.sharedLines > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: () {
                        widget.onFilter(ChipFilter(widget.name));
                        Navigator.of(context).pop();
                      },
                      icon: Icon(noRecord ? Ti.search : Ti.quote),
                      label: Text(
                        noRecord
                            ? context.tr('app.person.search_your_quotes')
                            : p == null
                            ? context.tr('app.person.show_their_quotes')
                            : trn(
                                'app.person.show_n_quotes',
                                p.quotes + p.sharedLines,
                              ),
                      ),
                    ),
                  ),
                ),
              if (credits.isNotEmpty) ...[
                WorksRail(
                  selected: scope + 1,
                  onSelect: (i) => setState(() => _scope = i - 1),
                  tiles: [
                    RailTile(
                      all: true,
                      title: context.tr('app.person.all_works'),
                      line: trn('app.person.n_in_the_library', credits.length),
                    ),
                    for (final c in credits)
                      RailTile(
                        title: c.title,
                        cover: c.cover,
                        line: creditLine(c),
                      ),
                  ],
                ),
                if (scope >= 0)
                  _Parts.openWork(
                    context,
                    credits[scope].title,
                    creditLine(credits[scope]),
                    () {
                      widget.onFilter(ChipFilter(credits[scope].title));
                      Navigator.of(context).pop();
                    },
                  ),
              ],
              if (p == null && _id == 0 && (_service?.available ?? false))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const ValueKey('add-to-library'),
                      onPressed: _addToLibrary,
                      icon: const Icon(Ti.plus),
                      label: Text(
                        context.tr('app.person.add_to_library', {'name': name}),
                      ),
                    ),
                  ),
                ),
              if (kept != null) ..._keptRows(context, kept),
              if (p != null) ...[
                // the server's record, with what this phone added to it
                PhoneNote(
                  _service,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                ),
                DetailLabel(
                  context.tr('app.person.about'),
                  trailing: _Parts.reaches(context),
                ),
                DetailCard(
                  child: _Parts.divided(context, _rows(context, p, canEdit)),
                ),
              ],
              if (p != null && p.roles.isNotEmpty) ...[
                DetailLabel(context.tr('app.person.parts_played')),
                DetailCard(
                  child: _Parts.divided(context, [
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
                  ]),
                ),
              ],
              if (p != null)
                LinksSection(
                  value: p.links,
                  locked: !canEdit,
                  onSave: (v) => _saveField(PersonEdit(links: v)),
                ),
              if (p != null && p.signature.isNotEmpty) ...[
                DetailLabel(context.tr('common.field.signature.label')),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: StoredPicture(
                    name: p.signature,
                    height: 56,
                    fit: BoxFit.contain,
                    tint: scheme.onSurface,
                  ),
                ),
              ],
              if (p != null)
                _Parts.lines(context, p.lines, p.quotes, p.sharedLines),
              if (pills.isNotEmpty) ToolStrip(children: pills),
            ],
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
  final _emptyDetails = EmptyFold();
  late int _id = widget.id;
  CharacterDetail? _c;

  /// The work chosen on the strip, an index into the appearances; -1 is every work.
  int _scope = -1;
  bool _loaded = false;
  final _bigName = GlobalKey();

  /// The picture Reframe can work on, once the phone has shown it can draw it ('' until then).
  String _framable = '';
  ServerException? _error;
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
      _lookAtPicture(c?.image ?? '');
    } on ServerException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loaded = true;
      });
    }
  }

  Future<void> _lookAtPicture(String image) async {
    if (image.isEmpty) return;
    final ok = await canReframe(await _dir?.file(image));
    if (mounted) setState(() => _framable = ok ? image : '');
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

  /// Saves one field of the character. A refusal is said in the server's words and keeps the field open.
  Future<void> _saveField(CharacterEdit e) async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    if (!await consoleCall(context, () => c.saveCharacter(ch.id, e))) {
      throw const KeepOpen();
    }
    await _afterChange();
  }

  List<Widget> _rows(BuildContext context, CharacterDetail ch) {
    final lock = _console == null;
    return [
      if (lock) ServerKeptNote(context.tr('app.person.kept_on_server')),
      ..._emptyDetails.apply(context, [
        InlineText(
          key: const ValueKey('character-name'),
          label: context.tr('common.field.name.label'),
          value: ch.name,
          caps: TextCapitalization.words,
          locked: lock,
          onSave: (v) => v.isEmpty
              ? Future<void>.value()
              : _saveField(CharacterEdit(name: v)),
        ),
        InlineText(
          key: const ValueKey('character-sort'),
          label: context.tr('app.person.sort_name'),
          value: ch.sortName,
          caps: TextCapitalization.words,
          locked: lock,
          onSave: (v) => _saveField(CharacterEdit(sortName: v)),
        ),
        InlineDate(
          key: const ValueKey('character-born'),
          label: context.tr('common.field.born.label'),
          value: ch.born,
          spec: DateSpec.lived,
          locked: lock,
          onSave: (v, _) => _saveField(CharacterEdit(born: v)),
        ),
        InlineText(
          key: const ValueKey('character-about'),
          label: context.tr('app.person.about'),
          value: ch.description,
          multiline: true,
          stacked: true,
          locked: lock,
          onSave: (v) => _saveField(CharacterEdit(description: v)),
        ),
        InlineText(
          key: const ValueKey('character-aliases'),
          label: context.tr('app.person.also_written_as'),
          value: joinAliases(ch.aliases),
          caps: TextCapitalization.words,
          locked: lock,
          onSave: (v) => _saveAliases(splitAliases(v)),
        ),
        InlineText(
          key: const ValueKey('character-note'),
          label: context.tr('identity.field.note'),
          value: ch.note,
          multiline: true,
          stacked: true,
          locked: lock,
          onSave: (v) => _saveField(CharacterEdit(note: v)),
        ),
      ], onChanged: () => setState(() {})),
    ];
  }

  /// Keeps the other names: the name it prints under stays first, as the server's names box has it.
  Future<void> _saveAliases(List<String> aliases) async {
    final c = _console, ch = _c;
    if (c == null || ch == null) return;
    final names = [ch.name, ...aliases.where((a) => a != ch.name)];
    if (!await consoleCall(
      context,
      () => c.setNames(character: true, id: ch.id, names: names),
    )) {
      throw const KeepOpen();
    }
    await _afterChange();
  }

  Future<void> _splitOut() async {
    final ch = _c;
    if (ch == null || ch.aliases.isEmpty) return;
    final a = await _Parts.pickSpelling(context, ch.aliases);
    if (a != null && mounted) await _split(a);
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
      final messenger = ScaffoldMessenger.of(context);
      final got = fetchedWords([
        context.tr('app.metadata_tools.field_portrait'),
      ]);
      if (await consoleCall(
        context,
        () => c.setCharacterImageFromLink(ch.id, pick.url),
        fetching: true,
      )) {
        sayOutcome(messenger, got);
        await _afterChange();
      }
      return;
    }
    final path = await (widget.photos ?? DevicePhotos()).choose();
    if (path == null || !mounted) return;
    final read = await File(path).readAsBytes();
    if (!mounted) return;
    final bytes = await frameIfNeeded(context, read, ch.name);
    if (bytes == null || !mounted) return;
    if (await consoleCall(
      context,
      () => c.uploadCharacterImage(
        ch.id,
        bytes,
        identical(bytes, read)
            ? path.split(RegExp(r'[\\/]')).last
            : 'character.png',
      ),
    )) {
      await _afterChange();
    }
  }

  /// Moves or resizes the picture already kept, from the phone's own copy of it, and keeps the result in its place.
  Future<void> _reframe() async {
    final c = _console, ch = _c;
    if (c == null || ch == null || ch.image.isEmpty) return;
    final file = await _dir?.file(ch.image);
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final framed = await showFrame(
      context,
      bytes: bytes,
      name: ch.name,
      reframing: true,
    );
    if (framed == null || !mounted) return;
    if (await consoleCall(
      context,
      () => c.uploadCharacterImage(ch.id, framed, 'character.png'),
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
    showDetailSheet<void>(
      context,
      (_) => PersonScreen(
        id: info?.id ?? 0,
        name: actor,
        kind: 'actor',
        onFilter: (f) {
          widget.onFilter(f);
          Navigator.of(context).pop();
        },
        photos: widget.photos,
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
    final apps = c?.appearances ?? const <CastAppearance>[];
    final scope = _scope >= 0 && _scope < apps.length ? _scope : -1;
    final canTool = c != null && _console != null;
    final noRecord = c == null && (_id == 0 || _error?.status == 404);
    return DetailFrame(
      title: name,
      bigTitle: _loaded ? _bigName : null,
      subtitle: context.tr('app.person.kind_character'),
      children: !_loaded
          ? const [
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ]
          : [
              PersonHero(
                image: image,
                name: name,
                nameKey: _bigName,
                viewerActions: [
                  if (canTool) ...[
                    ViewerAction(
                      context.tr('app.person.choose_a_picture'),
                      _picture,
                      icon: Ti.photo,
                    ),
                    if (c.image.isNotEmpty && c.image == _framable)
                      ViewerAction(context.tr('frame.reframe.label'), _reframe),
                  ],
                ],
                lines: [
                  if (c != null)
                    trn('app.person.character_in_n_works', apps.length)
                  else
                    context.tr('app.person.kind_character'),
                ],
              ),
              if (c == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: _missing(
                    context,
                    _error,
                    _id,
                    name,
                    _load,
                    paired: _service?.available ?? false,
                  ),
                ),
              // nothing to show is not offered: a button that opens an empty list is a dead end
              if (c == null || c.quotes + c.sharedLines > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: () {
                        widget.onFilter(ChipFilter(widget.name));
                        Navigator.of(context).pop();
                      },
                      icon: Icon(noRecord ? Ti.search : Ti.quote),
                      label: Text(
                        noRecord
                            ? context.tr('app.person.search_your_quotes')
                            : c == null
                            ? context.tr('app.person.show_their_quotes')
                            : trn(
                                'app.person.show_n_quotes',
                                c.quotes + c.sharedLines,
                              ),
                      ),
                    ),
                  ),
                ),
              if (apps.isNotEmpty) ...[
                WorksRail(
                  selected: scope + 1,
                  onSelect: (i) => setState(() => _scope = i - 1),
                  tiles: [
                    RailTile(
                      all: true,
                      title: context.tr('app.person.all_works'),
                      line: trn('app.person.n_in_the_library', apps.length),
                    ),
                    for (final a in apps)
                      RailTile(
                        title: a.workTitle,
                        line: a.actor.isEmpty
                            ? ''
                            : context.tr('app.person.played_by_actor', {
                                'actor': a.actor,
                              }),
                      ),
                  ],
                ),
                if (scope >= 0) ...[
                  _Parts.openWork(context, apps[scope].workTitle, '', () {
                    widget.onFilter(ChipFilter(apps[scope].workTitle));
                    Navigator.of(context).pop();
                  }),
                  if (canTool && apps[scope].castId > 0)
                    ToolStrip(
                      children: [
                        ToolPill(
                          label: context.tr('app.person.remove_from_this_work'),
                          icon: Ti.unlink,
                          danger: true,
                          onPressed: () => _leaveWork(apps[scope]),
                        ),
                      ],
                    ),
                ],
              ],
              if (c == null && _id == 0 && _console != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const ValueKey('add-to-library'),
                      onPressed: _create,
                      icon: const Icon(Ti.plus),
                      label: Text(
                        context.tr('app.person.add_to_library', {'name': name}),
                      ),
                    ),
                  ),
                ),
              if (c != null) ...[
                DetailLabel(
                  context.tr('app.person.the_character'),
                  trailing: _Parts.reaches(context),
                ),
                DetailCard(child: _Parts.divided(context, _rows(context, c))),
              ],
              if (actors.isNotEmpty) ...[
                DetailLabel(
                  actors.length == 1
                      ? context.tr('identity.seg.played')
                      : context.tr('app.person.played_by_across_adaptations'),
                ),
                DetailCard(
                  child: _Parts.divided(context, [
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
                            for (final x in apps)
                              if (x.actor == a) x.workTitle,
                          ].join(' · '),
                        ),
                        trailing: const Icon(Ti.chevronRight),
                        onTap: () => _openActor(a),
                      ),
                  ]),
                ),
              ],
              if (c != null && c.links.isNotEmpty)
                LinksSection(
                  value: c.links,
                  locked: _console == null,
                  onSave: (v) => _saveField(CharacterEdit(links: v)),
                ),
              if (c != null)
                _Parts.lines(context, c.lines, c.quotes, c.sharedLines),
              if (canTool)
                ToolStrip(
                  children: [
                    ToolPill(
                      label: context.tr('app.person.choose_a_picture'),
                      onPressed: _picture,
                    ),
                    if (c.image.isNotEmpty && c.image == _framable)
                      ToolPill(
                        label: context.tr('frame.reframe.label'),
                        onPressed: _reframe,
                      ),
                    if (c.image.isNotEmpty)
                      ToolPill(
                        label: context.tr('anthologies.front.cover.remove'),
                        onPressed: _noPicture,
                      ),
                    ToolPill(
                      label: context.tr('identity.character.works.add.label'),
                      onPressed: _addToWork,
                    ),
                    if (c.aliases.isNotEmpty)
                      ToolPill(
                        label: context.tr('app.person.split_a_spelling_out'),
                        onPressed: _splitOut,
                      ),
                    ToolPill(
                      label: context.tr(
                        'app.person.merge_into_another_character',
                      ),
                      onPressed: _mergeInto,
                    ),
                    ToolPill(
                      label: context.tr('app.person.remove_from_every_work'),
                      icon: Ti.trash,
                      danger: true,
                      onPressed: _remove,
                    ),
                  ],
                ),
            ],
    );
  }
}

/// What a person's or a character's page says when it has no record to draw. No record on the server (no id, or a 404)
/// is a fact, said quietly; a failure is a problem, said in a plain sentence with the server's words behind it and a
/// way to try again, never as the server's raw string ("broken", "not found") on its own.
Widget _missing(
  BuildContext context,
  ServerException? error,
  int id,
  String name,
  VoidCallback retry, {
  required bool paired,
}) {
  final theme = Theme.of(context);
  if (id == 0 || error?.status == 404) {
    // paired, the server was asked and has no record: the person is not in the library, said plainly
    return Text(
      paired
          ? context.tr('app.person.not_in_library', {'name': name})
          : context.tr('app.person.your_server_has_no_page_for', {
              'name': name,
            }),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
  if (error == null) {
    return Text(
      context.tr('app.person.the_server_could_not_be_reached'),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
  return ProblemState(
    // the server's own words are a detail: the sentences are the page's
    title: context.tr('app.person.could_not_load'),
    cause: causeWords(context, error),
    detail: error.detail,
    onRetry: retry,
  );
}

/// On the page of a name several people share, while the reader has not said which is meant.
class _WhoIsIt extends StatelessWidget {
  const _WhoIsIt({required this.company, required this.onChoose});

  final bool company;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: SurfaceCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr(
                company
                    ? 'people.choice.panel.waiting-company'
                    : 'people.choice.panel.waiting',
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonal(
                onPressed: onChoose,
                child: Text(
                  context.tr(
                    company
                        ? 'people.choice.panel.choose-company'
                        : 'people.choice.panel.choose',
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
