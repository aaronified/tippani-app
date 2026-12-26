import 'package:flutter/material.dart';

import '../theme/danger.dart';

import '../detail/year_dialog.dart' show workYearText;
import '../api/server_call.dart';
import '../people/people_console.dart';
import '../people/people_service.dart';
import '../l10n/l10n.dart';
import '../widgets/outcome.dart';
import '../theme/tabler.dart';
import '../widgets/dialogs.dart';
import '../widgets/large_text.dart';

void _say(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Runs [job] and says what the server refused with (with [fetching], as a fetch that could not be done). True when
/// it worked.
Future<bool> consoleCall(
  BuildContext context,
  Future<void> Function() job, {
  bool fetching = false,
}) async {
  try {
    await job();
    return true;
  } on ServerException catch (e) {
    if (context.mounted) {
      _say(context, fetching ? notFetchedWords(e) : e.message);
    }
    return false;
  }
}

/// A record in the pickers: a name, a line of counts, and what it is to the picker's caller.
class PickRow {
  const PickRow({
    required this.id,
    required this.name,
    this.hint = '',
    this.spellings = const [],
  });
  final int id;
  final String name, hint;
  final List<String> spellings;
}

String countsHint(int works, int quotes) {
  return [
    if (works > 0) unbroken(countWords('work', works)),
    if (quotes > 0) unbroken(countWords('quote', quotes)),
  ].join('\u00A0· ');
}

/// Edits every spelling of a record in one box, one per line; the first line is the name it prints under.
/// True when saved.
Future<bool> editSpellings(
  BuildContext context,
  PeopleConsole console, {
  required bool character,
  required int id,
  required List<String> names,
}) async {
  final c = TextEditingController(text: names.join('\n'));
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('app.people_console_actions.names_and_spellings')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.tr(
              'app.people_console_actions.one_name_per_line_the_first',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            textCapitalization: TextCapitalization.words,
            controller: c,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.tr('common.action.save.label')),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return false;
  final lines = [
    for (final l in c.text.split('\n'))
      if (l.trim().isNotEmpty) l.trim(),
  ];
  if (lines.isEmpty) {
    _say(
      context,
      context.tr('app.people_console_actions.a_record_needs_at_least_one'),
    );
    return false;
  }
  return consoleCall(
    context,
    () => console.setNames(character: character, id: id, names: lines),
  );
}

/// Turns a spelling into a record of its own (the record it was a spelling of loses it). True when it was.
Future<bool> splitSpelling(
  BuildContext context,
  PeopleConsole console, {
  required bool character,
  required int id,
  required String alias,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        context.tr('app.people_console_actions.make_alias_its_own_record', {
          'alias': alias,
        }),
      ),
      content: Text(
        context.tr('app.people_console_actions.it_stops_being_a_spelling_of'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.tr('app.people_console_actions.split_it_out')),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return consoleCall(
    context,
    () => console.splitSpelling(character: character, id: id, alias: alias),
  );
}

/// Asks which of two records survives a merge; true when merged. The other's name becomes a spelling of it.
Future<bool> mergeTwo(
  BuildContext context,
  PeopleConsole console, {
  required bool character,
  required PickRow a,
  required PickRow b,
}) async {
  var keep = a.id;
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) => AlertDialog(
        title: Text(context.tr('app.bulk_bar.merge_into_one')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(
                'app.people_console_actions.everything_that_points_at_one_points',
              ),
            ),
            RadioGroup<int>(
              groupValue: keep,
              onChanged: (v) => set(() => keep = v ?? keep),
              child: Column(
                children: [
                  for (final r in [a, b])
                    RadioListTile<int>(
                      value: r.id,
                      title: Text(r.name),
                      subtitle: r.hint.isEmpty ? null : Text(r.hint),
                    ),
                ],
              ),
            ),
            Text(
              context.tr(
                'app.people_console_actions.the_merge_can_be_undone_from',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('staging.move.merge.button.label')),
          ),
        ],
      ),
    ),
  );
  if (go != true || !context.mounted) return false;
  final drop = keep == a.id ? b.id : a.id;
  return consoleCall(
    context,
    () => character
        ? console.mergeCharacters(keep, drop)
        : console.mergePeople(keep, drop),
  );
}

/// Lets the reader search the records and pick one; null when they back out.
Future<PickRow?> pickRecord(
  BuildContext context, {
  required String title,
  required List<PickRow> rows,
}) {
  return showModalBottomSheet<PickRow>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) {
      var query = '';
      return StatefulBuilder(
        builder: (context, set) {
          final shown = [
            for (final r in rows)
              if (query.isEmpty ||
                  r.name.toLowerCase().contains(query) ||
                  r.spellings.any((s) => s.toLowerCase().contains(query)))
                r,
          ];
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.75,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    textCapitalization: TextCapitalization.none,
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: Icon(Ti.search),
                      hintText: context.tr('common.help.topbar.search.term'),
                      hintMaxLines: hintLines(context),
                    ),
                    onChanged: (v) => set(() => query = v.trim().toLowerCase()),
                  ),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final r in shown)
                        ListTile(
                          title: Text(r.name),
                          subtitle: r.hint.isEmpty ? null : Text(r.hint),
                          onTap: () => Navigator.pop(context, r),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// Asks before removing a record; true when removed.
Future<bool> removeRecord(
  BuildContext context,
  PeopleConsole console, {
  required bool character,
  required int id,
  required String name,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('cast.remove.confirm.prose', {'name': name})),
      content: Text(
        character
            ? context.tr(
                'app.people_console_actions.the_character_is_removed_from_every',
              )
            : context.tr(
                'app.people_console_actions.the_person_is_removed_and_credits',
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.tr('common.action.remove.label')),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return consoleCall(
    context,
    () => character ? console.deleteCharacter(id) : console.deletePerson(id),
  );
}

/// The form for a new or changed character; null when cancelled.
Future<CharacterEdit?> characterForm(
  BuildContext context, {
  String title = 'app.people_console_actions.edit_the_character',
  String name = '',
  String description = '',
  String born = '',
  String links = '',
  String note = '',
  String yes = 'Save',
}) {
  final n = TextEditingController(text: name);
  final d = TextEditingController(text: description);
  final b = TextEditingController(text: born);
  final l = TextEditingController(text: links);
  final o = TextEditingController(text: note);
  return showDialog<CharacterEdit>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr(title)),
      content: DialogFields(
        children: [
          ValueListenableBuilder(
            valueListenable: n,
            builder: (context, typed, _) => TextField(
              textCapitalization: TextCapitalization.words,
              controller: n,
              autofocus: name.isEmpty,
              decoration: InputDecoration(
                labelText: context.tr('common.field.name.label'),
                // why the button under the form is off (ADR-0132)
                helperText: typed.text.trim().isEmpty
                    ? context.tr('app.people_console_actions.a_name_is_needed')
                    : null,
                helperMaxLines: 3,
              ),
            ),
          ),
          TextField(
            textCapitalization: TextCapitalization.sentences,
            controller: d,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: context.tr('app.people_console_actions.who_they_are'),
            ),
          ),
          TextField(
            textCapitalization: TextCapitalization.none,
            controller: b,
            decoration: InputDecoration(
              labelText: context.tr(
                'app.people_console_actions.born_in_the_story',
              ),
            ),
          ),
          TextField(
            textCapitalization: TextCapitalization.none,
            controller: l,
            minLines: 1,
            maxLines: 4,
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
            controller: o,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: context.tr('identity.field.note'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        ValueListenableBuilder(
          valueListenable: n,
          builder: (context, typed, _) => FilledButton(
            onPressed: typed.text.trim().isEmpty
                ? null
                : () => Navigator.pop(
                    context,
                    CharacterEdit(
                      name: n.text.trim(),
                      description: d.text.trim(),
                      born: b.text.trim(),
                      links: l.text.trim(),
                      note: o.text.trim(),
                    ),
                  ),
            child: Text(yes),
          ),
        ),
      ],
    ),
  );
}

/// Where a picture for a person or character comes from.
sealed class PictureChoice {
  const PictureChoice();
}

/// A file on the phone.
class FromPhone extends PictureChoice {
  const FromPhone();
}

/// A picture at an address, which the server fetches.
class FromLink extends PictureChoice {
  const FromLink(this.url);
  final String url;
}

/// One of the character's appearances, whose picture becomes theirs.
class FromStill extends PictureChoice {
  const FromStill(this.castId);
  final int castId;
}

/// Asks where the picture comes from: this phone, an address (which it then asks for), or one of [stills], the
/// appearances that already hold a picture. Null when the reader backs out of either step.
Future<PictureChoice?> choosePicture(
  BuildContext context, {
  required String title,
  List<CastAppearance> stills = const [],
}) async {
  final from = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ListTile(
            leading: Icon(Ti.fileUpload),
            title: Text(context.tr('app.person.from_this_phone')),
            onTap: () => Navigator.pop(context, 'phone'),
          ),
          ListTile(
            leading: Icon(Ti.externalLink),
            title: Text(context.tr('app.person.from_a_link')),
            onTap: () => Navigator.pop(context, 'link'),
          ),
          if (stills.isNotEmpty) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Text(
                context.tr('app.person.use_a_picture_from_a_work'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final a in stills)
                      ListTile(
                        leading: Icon(Ti.photo),
                        title: Text(a.workTitle),
                        onTap: () =>
                            Navigator.pop(context, 'still:${a.castId}'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
  if (from != null && from.startsWith('still:')) {
    return FromStill(int.parse(from.substring(6)));
  }
  if (from == 'phone') return const FromPhone();
  if (from != 'link' || !context.mounted) return null;
  final field = TextEditingController();
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('app.person.from_a_link')),
      content: TextField(
        controller: field,
        autofocus: true,
        keyboardType: TextInputType.url,
        textCapitalization: TextCapitalization.none,
        decoration: InputDecoration(
          labelText: context.tr('app.person.link_to_a_picture'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.tr('common.action.save.label')),
        ),
      ],
    ),
  );
  final url = field.text.trim();
  if (go != true || url.isEmpty) return null;
  return FromLink(url);
}

/// Asks which work to put a character on, from [works] (the ones they are not on). A film or show then asks who
/// played them, which may stay empty. Null when the reader backs out.
Future<(LibraryWork, String)?> pickWorkForCharacter(
  BuildContext context,
  List<LibraryWork> works,
) async {
  final row = await pickRecord(
    context,
    title: context.tr('identity.character.works.add.label'),
    rows: [
      for (var i = 0; i < works.length; i++)
        PickRow(
          id: i,
          name: works[i].title,
          hint: [
            works[i].kind == 'movie'
                ? context.tr('vocab.kind.movie.label')
                : context.tr('app.person.kind_book'),
            // the year as every other place prints a work's: "375 BCE", "c. 1558" (ADR-0116)
            if (works[i].year != 0)
              workYearText(context, works[i].year, circa: works[i].circa),
            if (works[i].creator.isNotEmpty) works[i].creator,
          ].join(' · '),
        ),
    ],
  );
  if (row == null || !context.mounted) return null;
  final work = works[row.id];
  if (work.kind != 'movie') return (work, '');
  final field = TextEditingController();
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(work.title),
      content: TextField(
        controller: field,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: context.tr('identity.character.works.add.actor.label'),
          helperText: context.tr(
            'identity.character.works.add.actor.placeholder',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.tr('common.action.add.label')),
        ),
      ],
    ),
  );
  if (go != true) return null;
  return (work, field.text.trim());
}

/// What to do with the [count] quotes on [work] that still name [name], before they leave it: clear the speaker
/// on each, or write another name. Null when the reader backs out.
Future<({String mode, String to})?> askQuotesFate(
  BuildContext context, {
  required int count,
  required String work,
  required String name,
}) async {
  final to = TextEditingController();
  final r = await showDialog<({String mode, String to})>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        trn('identity.character.drop.title', count, {
          'title': work,
          'name': name,
        }),
      ),
      content: TextField(
        controller: to,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: context.tr('identity.character.drop.replace.label'),
          hintText: context.tr('identity.character.drop.replace.placeholder'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('common.action.cancel.label')),
        ),
        TextButton(
          style: dangerTextStyle(context),
          onPressed: () => Navigator.pop(context, (mode: 'clear', to: '')),
          child: Text(trn('identity.character.drop.clear.action', count)),
        ),
        FilledButton(
          onPressed: () {
            final said = to.text.trim();
            if (said.isEmpty) return;
            Navigator.pop(context, (mode: 'replace', to: said));
          },
          child: Text(context.tr('identity.character.drop.replace.action')),
        ),
      ],
    ),
  );
  return r;
}
